#!/usr/bin/perl
use strict;
use warnings;
use Test::More;
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/lib";
use IO::Socket::INET;
use IO::Select;
use POSIX ();
use Time::HiRes ();
use JSON::PP qw(encode_json decode_json);

use CtrlExecMCP::Loop;
use CtrlExecMCP::Server;
use CtrlExecMCP::Discovery;
use CtrlExecMCP::Catalog;
use CtrlExecMCP::Api;
use CtrlExecMCP::Runner;
use CtrlExecMCP::Transport::Http;
use CtrlExecMCP::Transport::HttpServer;
use FakeCtrlExecApi;
use BridgeHarness qw(start_bridge stop_bridge tempdir http send_request
                     read_response rpc_body init_session rpc now);

# Server-initiated messages over Streamable HTTP: notifications/progress on
# the POST response of a long tools/call, and notifications/tools/list_changed
# on a session's GET stream. The server runs in a forked child wired as the
# entry point wires it, but with a list_changed check every 0.5 s (the entry
# point holds that to at least 30 s) so the test stays short.

my $dir = tempdir();
my $api = FakeCtrlExecApi->start(dir => $dir);

my $listener = IO::Socket::INET->new(LocalAddr => '127.0.0.1', LocalPort => 0,
    Listen => 16, ReuseAddr => 1, Proto => 'tcp') or die "listen: $!";
my $port = $listener->sockport;
my $srv_pid = fork;
die "fork: $!" unless defined $srv_pid;
if ($srv_pid == 0) {
    $SIG{PIPE} = 'IGNORE';
    my $url = $api->url;
    my $build = sub {
        my ($token) = @_;
        my $disc = CtrlExecMCP::Discovery->new(url => $url, token => $token);
        my $cat  = CtrlExecMCP::Catalog->new(source => sub { $disc->hosts });
        my $run  = CtrlExecMCP::Runner->new(catalog => $cat,
            api => CtrlExecMCP::Api->new(url => $url, token => $token),
            poll_interval => 0.3, timeout => 20);
        return CtrlExecMCP::Server->new(catalog => $cat, runner => $run, list_changed => 1);
    };
    my $httpd = CtrlExecMCP::Transport::HttpServer->new(
        listener => $listener, loop => CtrlExecMCP::Loop->new,
        transport => CtrlExecMCP::Transport::Http->new(make_server => $build),
        refresh => 0.5, keepalive => 0.5, api_timeout => 5, idle_timeout => 5,
    );
    eval { $httpd->run };
    POSIX::_exit(0);
}
close $listener;

my $SSE = 'application/json, text/event-stream';

# An incremental SSE reader over a socket: headers first, then events.
sub sse_open {
    my ($method, $headers, $body) = @_;
    my $s = send_request($port, rpc_body($method, $headers, $body));
    my $r = { sock => $s, buf => '', sel => IO::Select->new($s), comments => 0 };
    return $r;
}

sub sse_fill {
    my ($r, $until) = @_;
    my $left = $until - now();
    return 0 if $left <= 0 || $r->{eof};
    return 0 unless $r->{sel}->can_read($left);
    my $n = sysread $r->{sock}, my $chunk, 65536;
    unless ($n) { $r->{eof} = 1; return 0 }
    $r->{buf} .= $chunk;
    return 1;
}

# Status line and headers ({ status, headers }) or undef on timeout.
sub sse_head {
    my ($r, $timeout) = @_;
    my $until = now() + ($timeout // 5);
    until ($r->{buf} =~ /\r\n\r\n/) { sse_fill($r, $until) or return undef }
    $r->{buf} =~ s/\A(.*?)\r\n\r\n//s;
    my $head = $1;
    my ($status) = $head =~ m{^HTTP/1\.\d (\d{3})};
    my %h;
    for my $l (split /\r\n/, $head) { $h{ lc $1 } = $2 if $l =~ /^([^:]+):\s*(.*)$/ }
    return { status => $status, headers => \%h };
}

# Next event's decoded data (counting comments on the way), or undef.
sub sse_next {
    my ($r, $timeout) = @_;
    my $until = now() + ($timeout // 5);
    while (1) {
        while ($r->{buf} =~ s/\A(.*?)\n\n//s) {
            my $block = $1;
            if ($block =~ /^:/) { $r->{comments}++; next }
            my ($data) = $block =~ /^data: (.*)$/m;
            return { at => now(), msg => decode_json($data) } if defined $data;
        }
        sse_fill($r, $until) or return undef;
    }
}

sub call_body {
    my ($id, $name, $args, $token) = @_;
    my %p = (name => $name, arguments => $args // {});
    $p{_meta} = { progressToken => $token } if defined $token;
    return encode_json({ jsonrpc => '2.0', id => $id, method => 'tools/call', params => \%p });
}

sub hdrs { my ($sid, $accept) = @_; { 'Content-Type' => 'application/json',
    'Mcp-Session-Id' => $sid, Accept => $accept // $SSE } }

sub count_requests { my ($pred) = @_; scalar grep { $pred->($_) } @{ $api->requests } }

my ($sid_a, $init_a) = init_session($port, 'tok-a', 8);
ok $init_a->{json}{result}{capabilities}{tools}{listChanged}, 'listChanged advertised on HTTP';

# --- progress on the POST response ---
{
    my $r = sse_open('POST', hdrs($sid_a), call_body(5, 'multi', {}, 'prog-1'));
    my $h = sse_head($r, 8);
    is $h->{status}, 200, 'progress call: 200';
    is $h->{headers}{'content-type'}, 'text/event-stream', 'answered as an SSE stream';
    my @ev;
    while (my $e = sse_next($r, 10)) {
        push @ev, $e;
        last if exists $e->{msg}{id};
    }
    my @prog = grep { ($_->{msg}{method} // '') eq 'notifications/progress' } @ev;
    my $final = $ev[-1];
    cmp_ok scalar @prog, '>=', 3, 'several progress notifications (' . scalar(@prog) . ')';
    ok !(grep { $_->{msg}{params}{progressToken} ne 'prog-1' } @prog), 'each carries the request token';
    my @vals = map { $_->{msg}{params}{progress} } @prog;
    ok !(grep { $vals[$_] <= $vals[$_ - 1] } 1 .. $#vals), "progress strictly increases (@vals)";
    is $prog[0]{msg}{params}{total}, 3, 'total is the hosts targeted';
    is $final->{msg}{id}, 5, 'the JSON-RPC response is the last event';
    like $final->{msg}{result}{content}[0]{text}, qr/\[web-03\] done/, 'with the completed run';
    cmp_ok $final->{at} - $prog[0]{at}, '>=', 1.5, 'the first progress came well before the result';
    my $rest = read_response($r->{sock}, 3);
    ok !$rest->{timeout}, 'stream closed after the response';
}

# --- no progress without the token or without SSE in Accept ---
{
    my $j = http($port, 'POST', hdrs($sid_a, 'application/json'), call_body(6, 'fast', { hosts => ['web-01'] }, 'p'), 8);
    is $j->{headers}{'content-type'}, 'application/json', 'token but JSON-only Accept: plain JSON';
    my $k = http($port, 'POST', hdrs($sid_a), call_body(7, 'fast', { hosts => ['web-01'] }), 8);
    is $k->{headers}{'content-type'}, 'application/json', 'no token: plain JSON';
    is $k->{json}{id}, 7, 'with the response';
}

# --- a client that disconnects mid-stream cancels the call ---
{
    my $r = sse_open('POST', hdrs($sid_a), call_body(8, 'multi', { hosts => ['web-02', 'web-03'] }, 'gone'));
    sse_head($r, 8);
    my $first = sse_next($r, 8);
    is $first->{msg}{method}, 'notifications/progress', 'first progress received';
    close $r->{sock};
    my $polls = sub { count_requests(sub { $_[0][2] =~ m{^/status/multi-} && $_[0][2] =~ /web-02,web-03$/ }) };
    Time::HiRes::sleep(0.8);
    my $before = $polls->();
    Time::HiRes::sleep(1.5);
    is $polls->(), $before, 'no polls after the client went away mid-stream';
    is rpc($port, $sid_a, 9, 'ping', undef, 8)->{status}, 200, 'still serving';
}

# --- GET stream: list_changed when the fleet changes ---
my ($sid_b) = init_session($port, 'tok-b', 8);
rpc($port, $sid_b, 2, 'tools/list', undef, 8);
{
    my $g = sse_open('GET', { 'Mcp-Session-Id' => $sid_a, Accept => 'text/event-stream' });
    my $h = sse_head($g, 5);
    is $h->{status}, 200, 'GET stream: 200';
    is $h->{headers}{'content-type'}, 'text/event-stream', 'GET stream: event stream';

    # Unchanged fleet: keep-alives, no list_changed.
    my $quiet = sse_next($g, 2);
    ok !$quiet, 'no notification while the fleet is unchanged';
    cmp_ok $g->{comments}, '>=', 1, 'keep-alive comments meanwhile';

    my $disc_b = count_requests(sub { $_[0][2] eq '/discovery' && $_[0][3] eq 'tok-b' });

    open my $fh, '>', "$dir/extra-tok-a" or die;
    print $fh "newscript\n";
    close $fh;
    my $e = sse_next($g, 5);
    is $e && $e->{msg}{method}, 'notifications/tools/list_changed', 'list_changed pushed on the GET stream';
    ok $e && !exists $e->{msg}{id}, 'as a notification';
    my $again = sse_next($g, 1.5);
    ok !$again, 'once per change';

    is count_requests(sub { $_[0][2] eq '/discovery' && $_[0][3] eq 'tok-b' }), $disc_b,
        'a session without a GET stream is not polled';

    my $list = rpc($port, $sid_a, 10, 'tools/list', undef, 8);
    ok((grep { $_->{name} eq 'newscript' } @{ $list->{json}{result}{tools} || [] }), 're-list shows the new tool');

    # Bound: two streams per session.
    my $g2 = sse_open('GET', { 'Mcp-Session-Id' => $sid_a, Accept => 'text/event-stream' });
    is sse_head($g2, 5)->{status}, 200, 'second GET stream';
    my $g3 = http($port, 'GET', { 'Mcp-Session-Id' => $sid_a, Accept => 'text/event-stream' }, undef, 5);
    is $g3->{status}, 429, 'third GET stream -> 429';

    # A disconnected stream frees its slot.
    close $g->{sock};
    my $ok;
    my $until = now() + 5;
    while (now() < $until) {
        my $try = sse_open('GET', { 'Mcp-Session-Id' => $sid_a, Accept => 'text/event-stream' });
        my $th = sse_head($try, 3);
        if ($th && $th->{status} == 200) { $ok = $try; last }
        Time::HiRes::sleep(0.1);
    }
    ok $ok, 'a stream closed by its client frees its slot';

    # With every stream gone, the session is no longer polled and a change is
    # not pushed anywhere - the server carries on.
    close $g2->{sock};
    close $ok->{sock} if $ok;
    Time::HiRes::sleep(1);
    my $disc_a = count_requests(sub { $_[0][2] eq '/discovery' && $_[0][3] eq 'tok-a' });
    unlink "$dir/extra-tok-a";
    Time::HiRes::sleep(1.5);
    is count_requests(sub { $_[0][2] eq '/discovery' && $_[0][3] eq 'tok-a' }), $disc_a,
        'no polling once the session has no stream';
    is rpc($port, $sid_a, 11, 'ping', undef, 8)->{status}, 200, 'still serving after streams went away';

    # DELETE ends the session's open stream.
    my $g4 = sse_open('GET', { 'Mcp-Session-Id' => $sid_b, Accept => 'text/event-stream' });
    is sse_head($g4, 5)->{status}, 200, 'stream on B';
    is http($port, 'DELETE', { 'Mcp-Session-Id' => $sid_b }, undef, 5)->{status}, 200, 'DELETE B';
    1 while sse_next($g4, 0.5);
    my $t = now();
    sse_fill($g4, now() + 3) while !$g4->{eof} && now() - $t < 3;
    ok $g4->{eof}, "DELETE closed B's stream";

    my $none = http($port, 'GET', { Accept => 'text/event-stream' }, undef, 5);
    is $none->{status}, 404, 'GET without a session -> 404';
}

kill 'KILL', $srv_pid;
waitpid $srv_pid, 0;

# --- the entry point: list_changed on HTTP only with CTRLEXEC_MCP_REFRESH, at least 30 s ---
{
    my $off = start_bridge(api => $api->url, dir => $dir);
    my (undef, $i0) = init_session($off->{port}, 'tok-a', 8);
    ok !$i0->{json}{result}{capabilities}{tools}{listChanged}, 'entry point: listChanged off by default';
    stop_bridge($off);

    my $on = start_bridge(api => $api->url, dir => $dir, env => { CTRLEXEC_MCP_REFRESH => 5 });
    my (undef, $i1) = init_session($on->{port}, 'tok-a', 8);
    ok $i1->{json}{result}{capabilities}{tools}{listChanged}, 'entry point: listChanged with CTRLEXEC_MCP_REFRESH';
    stop_bridge($on);
    open my $err, '<', $on->{stderr} or die;
    my $text = do { local $/; <$err> };
    like $text, qr/CTRLEXEC_MCP_REFRESH=5 raised to 30 s on HTTP/, 'entry point: interval held to 30 s';
}

$api->stop;

done_testing;
