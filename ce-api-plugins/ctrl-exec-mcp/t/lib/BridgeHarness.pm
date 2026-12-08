package BridgeHarness;

use strict;
use warnings;
use Exporter 'import';
use IO::Socket::INET;
use IO::Select;
use POSIX ();
use Time::HiRes ();
use File::Temp ();
use FindBin ();
use JSON::PP qw(encode_json decode_json);

# Launch the real ctrl-exec-mcp entry point on an ephemeral 127.0.0.1 port and
# talk raw HTTP to it, so the socket-level behaviour (concurrency, stalls,
# limits) is tested as a client sees it. Every read is bounded by a deadline,
# so a bridge that blocks fails the test instead of hanging it.

our @EXPORT_OK = qw(start_bridge stop_bridge free_port tempdir
                    http send_request read_response readable
                    rpc_body init_session rpc now);

sub now { Time::HiRes::time() }

sub tempdir { return File::Temp::tempdir('ce-mcp-t-XXXXXX', TMPDIR => 1, CLEANUP => 1) }

# A port that was free a moment ago (bind to 0, read it, release it).
sub free_port {
    my $s = IO::Socket::INET->new(LocalAddr => '127.0.0.1', LocalPort => 0,
                                  Listen => 1, ReuseAddr => 1) or die "free_port: $!";
    my $p = $s->sockport;
    close $s;
    return $p;
}

# start_bridge(api => $url, dir => $dir, env => { ... }) -> { pid, port, stderr }
sub start_bridge {
    my (%o) = @_;
    my $port   = free_port();
    my $stderr = "$o{dir}/bridge-$port.err";
    # CE_MCP_TEST_ENTRY runs the same tests against another copy of the bridge.
    my $entry  = $o{entry} // $ENV{CE_MCP_TEST_ENTRY} // "$FindBin::Bin/../ctrl-exec-mcp";
    my %env = (
        CTRLEXEC_MCP_HTTP          => "127.0.0.1:$port",
        CTRLEXEC_API_URL           => $o{api},
        CTRLEXEC_MCP_POLL_INTERVAL => '0.3',
        CTRLEXEC_TIMEOUT           => '20',
        %{ $o{env} || {} },
    );
    my $pid = fork;
    die "fork: $!" unless defined $pid;
    if ($pid == 0) {
        setpgrp(0, 0);
        open STDERR, '>', $stderr or POSIX::_exit(1);
        open STDIN, '<', '/dev/null';
        $ENV{$_} = $env{$_} for keys %env;
        { exec $^X, $entry }
        POSIX::_exit(1);
    }
    # Readiness: poll until the port accepts a connection (no fixed sleep).
    my $until = now() + 10;
    while (now() < $until) {
        my $s = IO::Socket::INET->new(PeerAddr => '127.0.0.1', PeerPort => $port, Proto => 'tcp');
        if ($s) { close $s; last }
        Time::HiRes::sleep(0.05);
    }
    return { pid => $pid, port => $port, stderr => $stderr };
}

sub stop_bridge {
    my ($b) = @_;
    return unless $b && $b->{pid};
    kill 'TERM', -$b->{pid};
    kill 'TERM', $b->{pid};
    waitpid $b->{pid}, 0;
    delete $b->{pid};
}

# Open a connection and send raw bytes; returns the socket.
sub send_request {
    my ($port, $raw) = @_;
    my $s = IO::Socket::INET->new(PeerAddr => '127.0.0.1', PeerPort => $port, Proto => 'tcp')
        or die "connect: $!";
    $s->autoflush(1);
    print $s $raw if defined $raw && length $raw;
    return $s;
}

# Read until EOF or $timeout seconds. Returns { status, headers, body, raw,
# done_at } or { timeout => 1, raw } when the deadline passed first.
# $on_chunk, if given, sees each chunk as it arrives.
sub read_response {
    my ($s, $timeout, $on_chunk) = @_;
    my $sel   = IO::Select->new($s);
    my $until = now() + ($timeout // 10);
    my $raw   = '';
    while (1) {
        my $left = $until - now();
        return { timeout => 1, raw => $raw } if $left <= 0;
        next unless $sel->can_read($left);
        my $n = sysread $s, my $chunk, 65536;
        last unless $n;
        $raw .= $chunk;
        $on_chunk->($chunk, $raw) if $on_chunk;
    }
    my $done_at = now();
    close $s;
    my ($head, $body) = split /\r\n\r\n/, $raw, 2;
    $head //= '';
    my ($status) = $head =~ m{^HTTP/1\.\d (\d{3})};
    my %h;
    for my $l (split /\r\n/, $head) {
        $h{ lc $1 } = $2 if $l =~ /^([^:]+):\s*(.*)$/;
    }
    return { status => $status, headers => \%h, body => $body // '', raw => $raw,
             done_at => $done_at };
}

# True if the socket has something to read (or EOF) right now.
sub readable {
    my ($s, $wait) = @_;
    return IO::Select->new($s)->can_read($wait // 0) ? 1 : 0;
}

# Build a raw HTTP request.
sub rpc_body {
    my ($method, $headers, $body) = @_;
    my $raw = "$method / HTTP/1.1\r\nHost: 127.0.0.1\r\n";
    $raw .= "$_: $headers->{$_}\r\n" for sort keys %{ $headers || {} };
    $body //= '';
    $raw .= "Content-Length: " . length($body) . "\r\n" if length $body || $method eq 'POST';
    return "$raw\r\n$body";
}

# One request/response; returns read_response's hash plus elapsed and json.
sub http {
    my ($port, $method, $headers, $body, $timeout) = @_;
    my $t0 = now();
    my $s  = send_request($port, rpc_body($method, $headers, $body));
    my $r  = read_response($s, $timeout);
    $r->{elapsed} = now() - $t0;
    $r->{json} = eval { decode_json($r->{body}) } if !$r->{timeout} && length($r->{body} // '');
    return $r;
}

# A JSON-RPC call on a session: rpc($port, $sid, $id, $method, $params, $timeout, \%extra_headers).
sub rpc {
    my ($port, $sid, $id, $method, $params, $timeout, $extra) = @_;
    my %h = ('Content-Type' => 'application/json', %{ $extra || {} });
    $h{'Mcp-Session-Id'} = $sid if defined $sid;
    my %msg = (jsonrpc => '2.0', method => $method);
    $msg{id}     = $id if defined $id;
    $msg{params} = $params if $params;
    return http($port, 'POST', \%h, encode_json(\%msg), $timeout);
}

# initialize + notifications/initialized; returns the session id.
sub init_session {
    my ($port, $token, $timeout) = @_;
    my $r = rpc($port, undef, 1, 'initialize', {}, $timeout,
                { Authorization => "Bearer $token" });
    my $sid = $r->{headers}{'mcp-session-id'};
    rpc($port, $sid, undef, 'notifications/initialized', undef, $timeout) if defined $sid;
    return wantarray ? ($sid, $r) : $sid;
}

1;
