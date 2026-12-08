package CtrlExecMCP::Transport::Http;

use strict;
use warnings;
use JSON::PP qw(encode_json decode_json);
use CtrlExecMCP::JsonRpc qw(rpc_error JR_PARSE_ERROR JR_INVALID_REQUEST JR_INTERNAL_ERROR);

# The MCP Streamable HTTP transport. A single endpoint accepts POSTed JSON-RPC
# messages and returns the JSON-RPC response (application/json); notifications
# return 202 with no body.
#
# Server-initiated messages (on the event loop, handle_request_async):
#   - A tools/call carrying params._meta.progressToken, from a client whose
#     Accept lists text/event-stream, is answered as an SSE stream once there
#     is progress: notifications/progress events (hosts finished out of hosts
#     targeted), then the JSON-RPC response as the last event.
#   - GET with Accept: text/event-stream and a session id opens the session's
#     SSE stream (at most max_streams per session, default 2), which carries
#     notifications/tools/list_changed when check_list_changed finds the
#     session's tool set changed. Each message goes on one stream only.
# Origin: a request carrying an Origin header (a browser) is refused with 403
# before anything else - session lookup, initialize, GET, DELETE - unless the
# origin is in allowed_origins (exact scheme://host[:port], host compared
# case-insensitively). With none allowed, every request with an Origin is
# refused; a request without one (a non-browser client) is unaffected. This is
# the DNS-rebinding guard the Streamable HTTP transport requires.
#
# Session ids are 16 bytes from the random source (/dev/urandom); if it cannot
# supply them the initialize is refused with 500 and no session is created.
#
# There are no event ids, so a dropped stream is not replayed (Last-Event-ID is
# not honoured); a client re-lists instead. The synchronous handle_request has
# no streams and answers GET with 405.
#
# Lifecycle / identity: `initialize` mints a session (returned in the
# Mcp-Session-Id header) and a per-session MCP server bound to the token from
# the request's Authorization: Bearer header - so each HTTP client's identity is
# forwarded to ctrl-exec's auth hook. Subsequent requests carry the session id;
# an unknown/absent session for a non-initialize method is rejected so the
# client re-initialises.
#
# `make_server->($token)` builds a fully-wired MCP server for an identity.
# Socket handling lives in CtrlExecMCP::Transport::HttpServer; this module is
# pure request->response (handle_request, or handle_request_async on the event
# loop) and is unit-tested without networking.

sub new {
    my ($class, %opts) = @_;
    die "make_server required" unless ref $opts{make_server} eq 'CODE';
    return bless {
        make_server     => $opts{make_server},
        idgen           => $opts{idgen},     # tests; default: _random_id(random)
        random          => $opts{random} // \&_urandom,
        allowed_origins => { map { $_ => 1 } grep { defined }
                             map { _norm_origin($_) } @{ $opts{allowed_origins} || [] } },
        max_sessions    => $opts{max_sessions} // 256,
        max_streams     => $opts{max_streams}  // 2,
        sessions        => {},      # id => { server => $srv, seq => $n, streams => [] }
        seq             => 0,
    }, $class;
}

# Handle one parsed HTTP request. Args: method, path, headers (hashref with
# lowercase keys), body (string). Returns { status, headers, body }.
sub handle_request {
    my ($self, %r) = @_;
    if (my $refused = $self->_check_origin($r{headers})) { return $refused }
    my ($resp, $server, $msg, $hdr) = $self->_route_request(%r);
    return $resp if $resp;
    return _reply($server->handle($msg), $hdr);
}

# The same for the event loop: the response goes to $ctx->{respond}->($resp)
# and the MCP server runs with $ctx (io, timer) so its backend calls do not
# block the loop. Sessions, the bearer-token identity mapping and the error
# mapping are shared with handle_request.
#
# A ctx that can stream (stream, event, end, on_close - see
# Transport::HttpServer) also gets GET streams and progress.
sub handle_request_async {
    my ($self, %r) = @_;
    my $ctx = $r{ctx};
    if (my $refused = $self->_check_origin($r{headers})) {
        return $ctx->{respond}->($refused);
    }
    return $self->_open_stream(%r)
        if uc($r{method} // '') eq 'GET' && $ctx->{stream};
    my ($resp, $server, $msg, $hdr) = $self->_route_request(%r, streams => $ctx->{stream});
    return $ctx->{respond}->($resp) if $resp;

    my $token = _progress_token($msg);
    unless (defined $token && $ctx->{stream} && _accepts_sse($r{headers})) {
        return $server->handle_async($msg, $ctx, sub { $ctx->{respond}->(_reply($_[0], $hdr)) });
    }

    # Progress requested: the response turns into an SSE stream at the first
    # progress report; a call that finishes before any is answered as JSON.
    my $open = 0;
    my $pctx = { %$ctx, progress => sub {
        my (%p) = @_;
        $ctx->{stream}->(200, { %$hdr, 'Content-Type' => 'text/event-stream',
                                'Cache-Control' => 'no-cache' }) unless $open++;
        $ctx->{event}->(encode_json({
            jsonrpc => '2.0', method => 'notifications/progress',
            params  => {
                progressToken => $token,
                progress      => $p{done} + 0,
                total         => $p{total} + 0,
                message       => "request $p{reqid}: $p{done} of $p{total} hosts finished",
            },
        }));
    } };
    $server->handle_async($msg, $pctx, sub {
        my ($response) = @_;
        return $ctx->{respond}->(_reply($response, $hdr)) unless $open;
        $ctx->{event}->(encode_json($response)) if defined $response;
        $ctx->{end}->();
    });
}

# Send a server-initiated message on one of the session's GET streams.
# Returns 1 if it went out, 0 if the session has no open stream.
sub notify {
    my ($self, $sid, $msg) = @_;
    my $sess = defined $sid ? $self->{sessions}{$sid} : undef;
    my ($st) = $sess ? @{ $sess->{streams} || [] } : ();
    return 0 unless $st;
    $st->{send}->(encode_json($msg));
    return 1;
}

# Ask every session that has an open GET stream (and is not already being
# checked) whether its tool set changed, pushing tools/list_changed where it
# did. $io runs the discovery fetch off the loop. Sessions without a stream
# are not queried - there is nowhere to deliver. Returns the number checked.
sub check_list_changed {
    my ($self, $io) = @_;
    my $n = 0;
    for my $sid (keys %{ $self->{sessions} }) {
        my $sess = $self->{sessions}{$sid};
        next unless @{ $sess->{streams} || [] } && !$sess->{checking};
        next unless $sess->{server}->can('poll_list_changed_async');
        $sess->{checking} = 1;
        $n++;
        $sess->{server}->poll_list_changed_async($io, sub {
            my ($note) = @_;
            $sess->{checking} = 0;
            my $live = $self->{sessions}{$sid};
            $self->notify($sid, $note) if $note && $live && $live == $sess;
        });
    }
    return $n;
}

# GET: open the session's server-to-client SSE stream.
sub _open_stream {
    my ($self, %r) = @_;
    my $ctx     = $r{ctx};
    my $headers = $r{headers} // {};
    my $sid     = $headers->{'mcp-session-id'};
    my $sess    = defined $sid ? $self->{sessions}{$sid} : undef;
    return $ctx->{respond}->(_json_error(404, 'no active session; send initialize first'))
        unless $sess;
    return $ctx->{respond}->(_json_error(406,
        'GET opens the server-to-client SSE stream; Accept must include text/event-stream'))
        unless _accepts_sse($headers);
    my $streams = $sess->{streams} ||= [];
    return $ctx->{respond}->(_json_error(429,
        "at most $self->{max_streams} open SSE streams per session"))
        if @$streams >= $self->{max_streams};

    my $st = { send => $ctx->{event}, close => $ctx->{end} };
    push @$streams, $st;
    $ctx->{on_close}->(sub { @$streams = grep { $_ != $st } @$streams });
    $ctx->{stream}->(200, { 'Content-Type' => 'text/event-stream',
                            'Cache-Control' => 'no-cache', 'Mcp-Session-Id' => $sid });
}

# Session lookup and request validation. Returns ($response) when the request
# is answered here, or (undef, $server, $msg, \%headers) to dispatch.
sub _route_request {
    my ($self, %r) = @_;
    my $method  = uc($r{method} // '');
    my $headers = $r{headers} // {};
    my $sid     = $headers->{'mcp-session-id'};
    my $allow   = $r{streams} ? 'GET, POST, DELETE' : 'POST, DELETE';

    if ($method eq 'DELETE') {
        $self->_end_session($sid) if defined $sid;
        return _resp(200, {}, '');
    }
    if ($method eq 'GET') {
        return _resp(405, { Allow => 'POST, DELETE' },
            encode_json(rpc_error(undef, JR_INVALID_REQUEST,
                'GET (server-stream) not supported; POST JSON-RPC messages')));
    }
    if ($method ne 'POST') {
        return _resp(405, { Allow => $allow }, '');
    }

    my $msg = eval { decode_json($r{body} // '') };
    if ($@ || !defined $msg) {
        return _resp(400, { 'Content-Type' => 'application/json' },
            encode_json(rpc_error(undef, JR_PARSE_ERROR, 'parse error')));
    }
    my $id = ref $msg eq 'HASH' ? $msg->{id} : undef;

    my ($server, $new_sid);
    if (ref $msg eq 'HASH' && ($msg->{method} // '') eq 'initialize') {
        my $token = _bearer_token($headers);
        ($new_sid, $server) = $self->_new_session($token);
        unless (defined $new_sid) {
            warn "ctrl-exec-mcp: initialize refused: no secure random source for a session id\n";
            return _resp(500, { 'Content-Type' => 'application/json' },
                encode_json(rpc_error($id, JR_INTERNAL_ERROR,
                    'cannot create a session: no secure random source')));
        }
    }
    else {
        my $sess = defined $sid ? $self->{sessions}{$sid} : undef;
        unless ($sess) {
            return _resp(404, { 'Content-Type' => 'application/json' },
                encode_json(rpc_error($id, JR_INVALID_REQUEST,
                    'no active session; send initialize first')));
        }
        $server = $sess->{server};
    }

    my %hdr;
    $hdr{'Mcp-Session-Id'} = $new_sid if defined $new_sid;
    return (undef, $server, $msg, \%hdr);
}

sub _reply {
    my ($response, $hdr) = @_;
    my %hdr = %$hdr;
    return _resp(202, \%hdr, '') unless defined $response;   # notification

    $hdr{'Content-Type'} = 'application/json';
    return _resp(200, \%hdr, encode_json($response));
}

# --- sessions ---

sub _new_session {
    my ($self, $token) = @_;
    # The id first: without one no session is made and none is evicted.
    my $id = $self->{idgen} ? $self->{idgen}->() : _random_id($self->{random});
    return unless defined $id;
    # Bound the session table; evict the oldest when full.
    if (keys %{ $self->{sessions} } >= $self->{max_sessions}) {
        my ($oldest) = sort {
            $self->{sessions}{$a}{seq} <=> $self->{sessions}{$b}{seq}
        } keys %{ $self->{sessions} };
        $self->_end_session($oldest);
    }
    my $srv = $self->{make_server}->($token);
    $self->{sessions}{$id} = { server => $srv, seq => ++$self->{seq}, streams => [] };
    return ($id, $srv);
}

# Drop a session and end its open streams.
sub _end_session {
    my ($self, $sid) = @_;
    my $sess = delete $self->{sessions}{$sid} or return;
    $_->{close}->() for @{ [ @{ $sess->{streams} || [] } ] };
}

# --- helpers ---

# The progress token of a tools/call request, if it asked for progress.
sub _progress_token {
    my ($msg) = @_;
    return undef unless ref $msg eq 'HASH' && ($msg->{method} // '') eq 'tools/call';
    my $meta = ref $msg->{params} eq 'HASH' ? $msg->{params}{_meta} : undef;
    return undef unless ref $meta eq 'HASH';
    my $tok = $meta->{progressToken};
    return (defined $tok && !ref $tok) ? $tok : undef;
}

sub _accepts_sse {
    my ($headers) = @_;
    return (($headers // {})->{accept} // '') =~ m{text/event-stream}i ? 1 : 0;
}

sub _json_error {
    my ($status, $msg) = @_;
    return _resp($status, { 'Content-Type' => 'application/json' },
        encode_json(rpc_error(undef, JR_INVALID_REQUEST, $msg)));
}

sub _bearer_token {
    my ($headers) = @_;
    my $a = $headers->{authorization} // '';
    return $1 if $a =~ /^Bearer\s+(.+?)\s*$/i;
    return '';
}

sub _resp {
    my ($status, $headers, $body) = @_;
    return { status => $status, headers => $headers // {}, body => $body // '' };
}

# A session id: 16 bytes from $random (a reader returning up to n bytes) as
# hex, or undef when it cannot supply them - there is no weaker fallback.
sub _random_id {
    my ($random) = @_;
    my $buf = eval { $random->(16) };
    return unpack('H*', $buf) if defined $buf && length $buf == 16;
    return undef;
}

sub _urandom {
    my ($n) = @_;
    open my $fh, '<:raw', '/dev/urandom' or return undef;
    my $buf;
    my $got = sysread $fh, $buf, $n;
    close $fh;
    return $got ? $buf : undef;
}

# --- origin ---

# Number of origins allowed (for the startup line).
sub allowed_origins { return scalar keys %{ $_[0]{allowed_origins} } }

# Split CTRLEXEC_MCP_ALLOWED_ORIGINS: (\@valid, \@rejected) - a rejected entry
# is not of the scheme://host[:port] shape and allows nothing.
sub parse_origins {
    my ($spec) = @_;
    my (@ok, @bad);
    for my $o (grep { length } map { s/^\s+|\s+\z//gr } split /,/, $spec // '') {
        if (defined _norm_origin($o)) { push @ok, $o } else { push @bad, $o }
    }
    return (\@ok, \@bad);
}

# undef when the request may proceed, else the 403 response.
sub _check_origin {
    my ($self, $headers) = @_;
    my $origin = ($headers // {})->{origin};
    return undef unless defined $origin;
    my $norm = _norm_origin($origin);
    return undef if defined $norm && $self->{allowed_origins}{$norm};
    (my $shown = substr $origin, 0, 200) =~ s/[^\x20-\x7e]/?/g;
    warn "ctrl-exec-mcp: refused request from Origin $shown (not in CTRLEXEC_MCP_ALLOWED_ORIGINS)\n";
    return _json_error(403, 'origin not allowed');
}

# scheme://host[:port] with scheme and host lower-cased, or undef if the value
# is not of that shape (a path, user info or 'null' never matches).
sub _norm_origin {
    my ($o) = @_;
    return undef unless defined $o;
    $o =~ s/^\s+|\s+\z//g;
    return undef unless $o =~ m{^([A-Za-z][A-Za-z0-9+.\-]*)://(\[[0-9A-Fa-f:.]+\]|[A-Za-z0-9.\-]+)(?::(\d+))?\z};
    return lc($1) . '://' . lc($2) . (defined $3 ? ":$3" : '');
}

1;
