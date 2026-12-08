package CtrlExecMCP::Transport::HttpServer;

use strict;
use warnings;
use JSON::PP qw(encode_json);
use CtrlExecMCP::JsonRpc qw(rpc_error JR_INVALID_REQUEST JR_INTERNAL_ERROR);

# The socket side of the Streamable HTTP transport, on a CtrlExecMCP::Loop:
# accept, read each request incrementally, hand it to CtrlExecMCP::Transport::Http
# (sessions, identity, JSON-RPC), and write the response incrementally. Many
# clients are served at once; a request waiting on ctrl-exec-api (discovery, a
# dispatch, the /status poll of a long run) waits on the loop, not in a
# blocking call, so other clients are answered meanwhile.
#
# One request per connection (every response carries Connection: close).
# Bounds, each answered with an HTTP error and a JSON-RPC error body, then the
# connection closes:
#   max_conns         open connections (503 beyond it)              default 64
#   max_header        request line + headers, bytes (431)           default 16 KiB
#   max_header_lines  header lines (431)                            default 100
#   max_body          Content-Length, bytes (413)                   default 1 MiB
#   idle_timeout      seconds without a byte while a request is being
#                     read (408), or without write progress while a
#                     response is being written (closed)            default 30
#   api_timeout       seconds for each ctrl-exec API call (the worker is
#                     killed and the call fails)                    default 30
# A client that closes its connection while its request is in flight cancels
# it: pending API calls are killed and no further polls are made (a dispatched
# job keeps running on the agents, as with any ctrl-exec async run).
#
# SSE streams (a GET stream, or a POST answered with progress): the response
# has no Content-Length and ends when the connection closes; each message is
# an `event: message` with the JSON-RPC message as its data. While open:
#   keepalive         seconds between `: keepalive` comment lines   default 15
#   max_stream_buffer bytes queued for a client not reading (then
#                     closed)                                       default 1 MiB
#   refresh           seconds between list_changed checks of the
#                     sessions holding a GET stream (0 = none)      default 0

my %TEXT = (
    200 => 'OK', 202 => 'Accepted',
    400 => 'Bad Request', 403 => 'Forbidden', 404 => 'Not Found', 405 => 'Method Not Allowed',
    406 => 'Not Acceptable', 408 => 'Request Timeout', 413 => 'Payload Too Large',
    429 => 'Too Many Requests', 431 => 'Request Header Fields Too Large',
    500 => 'Internal Server Error', 503 => 'Service Unavailable',
);

sub new {
    my ($class, %o) = @_;
    for my $k (qw(listener loop transport)) {
        die "$k required" unless $o{$k};
    }
    return bless {
        listener          => $o{listener},
        loop              => $o{loop},
        transport         => $o{transport},
        max_conns         => $o{max_conns}        // 64,
        max_header        => $o{max_header}       // 16384,
        max_header_lines  => $o{max_header_lines} // 100,
        max_body          => $o{max_body}         // 1_048_576,
        idle_timeout      => $o{idle_timeout}     // 30,
        api_timeout       => $o{api_timeout}      // 30,
        keepalive         => $o{keepalive}        // 15,
        max_stream_buffer => $o{max_stream_buffer} // 1_048_576,
        refresh           => $o{refresh}          // 0,
        conns             => {},
    }, $class;
}

sub loop { return $_[0]{loop} }

sub start {
    my ($self) = @_;
    $self->{listener}->blocking(0);
    $self->{loop}->watch_read($self->{listener}, sub { $self->_accept });
    $self->{loop}->timer($self->{refresh}, sub { $self->_refresh_tick })
        if $self->{refresh} > 0 && $self->{transport}->can('check_list_changed');
}

# Periodic list_changed check, re-armed after each round.
sub _refresh_tick {
    my ($self) = @_;
    my $loop = $self->{loop};
    $self->{transport}->check_list_changed(sub {
        my ($code, $cb) = @_;
        $loop->work($code, $self->{api_timeout}, $cb);
    });
    $loop->timer($self->{refresh}, sub { $self->_refresh_tick });
}

sub run {
    my ($self) = @_;
    $self->start;
    $self->{loop}->run;
}

# Open connections (for tests and diagnostics).
sub connections { return scalar keys %{ $_[0]{conns} } }

# --- accept ---

sub _accept {
    my ($self) = @_;
    for (1 .. 16) {                      # a few per wake-up, then back to the loop
        my $fh = $self->{listener}->accept or return;
        $fh->blocking(0);
        binmode $fh;
        if (keys %{ $self->{conns} } >= $self->{max_conns}) {
            syswrite $fh, _format(_error(503, 'too many connections; retry later'));
            close $fh;
            next;
        }
        my $c = { fh => $fh, rbuf => '', wbuf => '', state => 'read',
                  jobs => {}, timers => {} };
        $self->{conns}{"$fh"} = $c;
        $self->{loop}->watch_read($fh, sub { $self->_on_read($c) });
        $self->_arm_idle($c);
    }
}

# --- reading ---

sub _on_read {
    my ($self, $c) = @_;
    return if $c->{closed};
    my $n = sysread $c->{fh}, my $chunk, 65536;
    if (!defined $n) {
        return if $!{EAGAIN} || $!{EWOULDBLOCK} || $!{EINTR};
        return $self->_close($c);
    }
    if ($n == 0) {
        # The client closed its side. While a response is being written, keep
        # writing it; otherwise the client is gone and its request with it.
        return $self->{loop}->unwatch_read($c->{fh}) if $c->{state} eq 'write';
        return $self->_close($c);
    }
    return unless $c->{state} eq 'read';     # bytes after the request are discarded
    $c->{rbuf} .= $chunk;
    $self->_arm_idle($c);
    $self->_parse($c);
}

sub _parse {
    my ($self, $c) = @_;
    unless ($c->{req}) {
        $c->{rbuf} =~ s/\A(?:\r?\n)+//;
        unless ($c->{rbuf} =~ /\r?\n\r?\n/) {
            return $self->_fail($c, 431, 'request header too large')
                if length $c->{rbuf} > $self->{max_header};
            return;
        }
        my ($hlen, $end) = ($-[0], $+[0]);
        return $self->_fail($c, 431, 'request header too large')
            if $hlen > $self->{max_header};
        my $head = substr $c->{rbuf}, 0, $hlen;
        substr($c->{rbuf}, 0, $end, '');

        my @lines = split /\r?\n/, $head;
        my ($method, $path) = split /\s+/, (shift(@lines) // '');
        return $self->_fail($c, 431, 'too many header lines')
            if @lines > $self->{max_header_lines};
        my %headers;
        for my $h (@lines) {
            $headers{ lc $1 } = $2 if $h =~ /^([^:]+):\s*(.*)$/;
        }

        my $len = $headers{'content-length'} // '';
        $len =~ s/\s+\z//;
        $len = 0 if $len eq '';
        return $self->_fail($c, 400, 'invalid Content-Length') unless $len =~ /^\d+$/;
        return $self->_fail($c, 413, "request body over $self->{max_body} bytes")
            if $len > $self->{max_body};
        $c->{req} = { method => $method, path => $path, headers => \%headers, len => $len };
    }
    return if length $c->{rbuf} < $c->{req}{len};

    my $body = substr $c->{rbuf}, 0, $c->{req}{len};
    $c->{rbuf} = '';
    $self->_dispatch($c, $body);
}

# --- dispatch ---

sub _dispatch {
    my ($self, $c, $body) = @_;
    $c->{state} = 'busy';
    $self->{loop}->cancel_timer(delete $c->{idle});
    my $r = $c->{req};
    $self->_guarded($c, sub {
        $self->{transport}->handle_request_async(
            method  => $r->{method},
            path    => $r->{path},
            headers => $r->{headers},
            body    => $body,
            ctx     => $self->_ctx($c),
        );
    });
}

# The per-request context handed to the transport and on to the MCP server:
# io (a ctrl-exec API call in a worker), timer, respond. Every callback is a
# no-op once the connection has closed.
sub _ctx {
    my ($self, $c) = @_;
    my $loop = $self->{loop};
    return {
        io => sub {
            my ($code, $cb) = @_;
            return if $c->{closed};
            my $job;
            $job = $loop->work($code, $self->{api_timeout}, sub {
                my @res = @_;
                delete $c->{jobs}{"$job"} if $job;
                undef $job;
                return if $c->{closed};
                $self->_guarded($c, sub { $cb->(@res) });
            });
            $c->{jobs}{"$job"} = $job;
        },
        timer => sub {
            my ($secs, $cb) = @_;
            return if $c->{closed};
            my $id;
            $id = $loop->timer($secs, sub {
                delete $c->{timers}{$id};
                return if $c->{closed};
                $self->_guarded($c, $cb);
            });
            $c->{timers}{$id} = 1;
        },
        respond => sub {
            my ($resp) = @_;
            return if $c->{closed} || $c->{responded}++;
            $c->{state} = 'write';
            $self->_send($c, _format($resp), 1);
        },
        # Start an SSE response: status and headers now, events as they come.
        stream => sub {
            my ($status, $headers) = @_;
            return if $c->{closed} || $c->{responded}++;
            $c->{state} = 'stream';
            $self->_send($c, _head($status, $headers) . "\r\n");
            $self->_arm_keepalive($c);
        },
        event => sub {
            my ($json) = @_;
            return if $c->{closed} || $c->{state} ne 'stream';
            $self->_send($c, "event: message\ndata: $json\n\n");
            $self->_close($c) if !$c->{closed}
                && length $c->{wbuf} > $self->{max_stream_buffer};
        },
        end => sub {
            return if $c->{closed} || $c->{state} ne 'stream';
            $loop->cancel_timer(delete $c->{ka});
            $c->{state} = 'write';
            $self->_send($c, '', 1);
        },
        on_close => sub { push @{ $c->{on_close} }, $_[0] },
    };
}

sub _arm_keepalive {
    my ($self, $c) = @_;
    $c->{ka} = $self->{loop}->timer($self->{keepalive}, sub {
        delete $c->{ka};
        return if $c->{closed} || $c->{state} ne 'stream';
        $self->_send($c, ": keepalive\n\n");
        $self->_arm_keepalive($c) unless $c->{closed};
    });
}

# Run request code; a failure answers 500 rather than leaving the client hanging.
sub _guarded {
    my ($self, $c, $code) = @_;
    return if eval { $code->(); 1 };
    warn "ctrl-exec-mcp: request failed: $@";
    return if $c->{closed};
    return $self->_close($c) if $c->{responded};
    $c->{responded} = 1;
    $c->{state} = 'write';
    $self->_send($c, _format({
        status  => 500,
        headers => { 'Content-Type' => 'application/json' },
        body    => encode_json(rpc_error(undef, JR_INTERNAL_ERROR, 'internal error')),
    }), 1);
}

# --- writing ---

sub _send {
    my ($self, $c, $bytes, $close_after) = @_;
    return if $c->{closed};
    $c->{wbuf} .= $bytes;
    $c->{close_after} = 1 if $close_after;
    $self->_flush($c);
}

sub _flush {
    my ($self, $c) = @_;
    return if $c->{closed};
    my $progress = 0;
    while (length $c->{wbuf}) {
        my $n = syswrite $c->{fh}, $c->{wbuf};
        if (!defined $n) {
            last if $!{EAGAIN} || $!{EWOULDBLOCK} || $!{EINTR};
            return $self->_close($c);                 # EPIPE, reset: client gone
        }
        substr($c->{wbuf}, 0, $n, '');
        $progress = 1;
    }
    my $loop = $self->{loop};
    if (length $c->{wbuf}) {
        $loop->watch_write($c->{fh}, sub { $self->_flush($c) });
        if ($progress || !$c->{wtimer}) {
            $loop->cancel_timer($c->{wtimer});
            $c->{wtimer} = $loop->timer($self->{idle_timeout}, sub {
                delete $c->{wtimer};
                $self->_close($c);                    # client stopped reading
            });
        }
        return;
    }
    $loop->unwatch_write($c->{fh});
    $loop->cancel_timer(delete $c->{wtimer});
    $self->_close($c) if $c->{close_after};
}

# An HTTP-level refusal while reading a request; the connection then closes.
sub _fail {
    my ($self, $c, $status, $msg) = @_;
    $c->{state} = 'write';
    $c->{responded} = 1;
    $self->{loop}->cancel_timer(delete $c->{idle});
    $self->_send($c, _format(_error($status, $msg)), 1);
}

sub _arm_idle {
    my ($self, $c) = @_;
    my $loop = $self->{loop};
    $loop->cancel_timer($c->{idle});
    $c->{idle} = $loop->timer($self->{idle_timeout}, sub {
        delete $c->{idle};
        return if $c->{closed} || $c->{state} ne 'read';
        $self->_fail($c, 408, "no complete request within $self->{idle_timeout}s");
    });
}

sub _close {
    my ($self, $c) = @_;
    return if $c->{closed};
    $c->{closed} = 1;
    my $loop = $self->{loop};
    my $fh   = $c->{fh};
    $loop->unwatch_read($fh);
    $loop->unwatch_write($fh);
    $loop->cancel_timer(delete $c->{idle});
    $loop->cancel_timer(delete $c->{wtimer});
    $loop->cancel_timer(delete $c->{ka});
    $loop->cancel_timer($_) for keys %{ $c->{timers} };
    for my $job (values %{ $c->{jobs} }) {
        $loop->cancel_work($job);
        delete $job->{cb};
    }
    %{ $c->{timers} } = ();
    %{ $c->{jobs} }   = ();
    delete $self->{conns}{"$fh"};
    close $fh;
    my $hooks = delete $c->{on_close} || [];
    $_->() for @$hooks;
}

# --- formatting ---

sub _error {
    my ($status, $msg) = @_;
    return {
        status  => $status,
        headers => { 'Content-Type' => 'application/json' },
        body    => encode_json(rpc_error(undef, JR_INVALID_REQUEST, $msg)),
    };
}

sub _format {
    my ($resp) = @_;
    my $body = $resp->{body} // '';
    return _head($resp->{status}, $resp->{headers})
         . "Content-Length: " . length($body) . "\r\n\r\n" . $body;
}

# Status line, Connection: close and the given headers (no blank line).
sub _head {
    my ($code, $headers) = @_;
    $code //= 200;
    my $out = "HTTP/1.1 $code " . ($TEXT{$code} // 'OK') . "\r\n";
    $out .= "Connection: close\r\n";
    for my $k (sort keys %{ $headers || {} }) {
        $out .= "$k: $headers->{$k}\r\n";
    }
    return $out;
}

1;
