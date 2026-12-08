#!/usr/bin/perl
use strict;
use warnings;
use Test::More;
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/lib";
use JSON::PP qw(encode_json decode_json);
use Time::HiRes ();

use FakeCtrlExecApi;
use BridgeHarness qw(start_bridge stop_bridge tempdir http send_request
                     read_response readable rpc_body init_session rpc now);

# The Streamable HTTP transport as a client sees it: the real entry point on an
# ephemeral port in front of a fake ctrl-exec-api. A handful of clients and
# delays of a few seconds - enough to tell a concurrent server from a
# sequential one, never a load test.

my $dir = tempdir();
my $api = FakeCtrlExecApi->start(dir => $dir);
my $br  = start_bridge(api => $api->url, dir => $dir, env => {
    CTRLEXEC_MCP_IDLE_TIMEOUT => 3,
    CTRLEXEC_MCP_API_TIMEOUT  => 2,
});
my $port = $br->{port};

sub call_body {
    my ($id, $name, $args) = @_;
    return encode_json({ jsonrpc => '2.0', id => $id, method => 'tools/call',
                         params => { name => $name, arguments => $args // {} } });
}

sub tool_names { [ sort map { $_->{name} } @{ $_[0]{json}{result}{tools} || [] } ] }

my ($sid_a) = init_session($port, 'tok-a', 8);
my ($sid_b) = init_session($port, 'tok-b', 8);
ok defined $sid_a && defined $sid_b, 'two sessions minted';
isnt $sid_a, $sid_b, 'distinct session ids';

# --- a long tools/call does not hold up another client ---
{
    my $t0 = now();
    my $a = send_request($port, rpc_body('POST',
        { 'Content-Type' => 'application/json', 'Mcp-Session-Id' => $sid_a },
        call_body(10, 'slow', { hosts => ['web-01'] })));

    # Wait until the bridge has dispatched A's run, so A is in flight.
    my $run = $api->wait_for(sub { $_[0][1] eq 'POST' && $_[0][2] eq '/run' && $_[0][4] eq 'slow' }, 8);
    ok $run, "client A's run dispatched";
    my $run_at = $run ? $run->[0] : $t0;

    my $list = rpc($port, $sid_b, 11, 'tools/list', undef, 8);
    my $b_at = now();
    is $list->{status}, 200, 'client B: tools/list answered';
    ok !readable($a), 'client A has no response yet when B is answered';
    cmp_ok $b_at - $run_at, '<', $FakeCtrlExecApi::SLOW,
        "B answered before A's run could complete (" . sprintf('%.2f', $b_at - $run_at) . 's)';

    my $ra = read_response($a, 15);
    ok !$ra->{timeout}, 'client A answered';
    my $body = eval { decode_json($ra->{body}) } || {};
    like $body->{result}{content}[0]{text} // '', qr/\[web-01\] done \(exit 0\)/, 'A got the completed run';
    cmp_ok $ra->{done_at} - $run_at, '>=', $FakeCtrlExecApi::SLOW - 0.1,
        'A completed only after its run did';
    cmp_ok $ra->{done_at}, '>', $b_at, 'A completed after B';
}

# --- session isolation between clients ---
{
    my $la = rpc($port, $sid_a, 20, 'tools/list', undef, 8);
    my $lb = rpc($port, $sid_b, 21, 'tools/list', undef, 8);
    is_deeply tool_names($la), [qw(fast hang multi slow)], "A sees tok-a's tools";
    is_deeply tool_names($lb), [qw(other)],                "B sees tok-b's tools";

    my $cross = http($port, 'POST',
        { 'Content-Type' => 'application/json', 'Mcp-Session-Id' => $sid_b },
        call_body(22, 'slow'), 8);
    is $cross->{json}{error}{code}, -32602, "B cannot call A's tool (unknown tool)";

    my @runs = grep { $_->[2] eq '/run' } @{ $api->requests };
    ok @runs && !grep({ $_->[3] ne 'tok-a' } @runs), 'every run carried the dispatching session token';
    my @disc_b = grep { $_->[2] eq '/discovery' && $_->[3] eq 'tok-b' } @{ $api->requests };
    ok scalar @disc_b, "B's discovery carried B's token";
}

# --- session and auth checks still apply while a call is in flight ---
{
    my $t0 = now();
    my $a = send_request($port, rpc_body('POST',
        { 'Content-Type' => 'application/json', 'Mcp-Session-Id' => $sid_a },
        call_body(30, 'slow', { hosts => ['web-02'] })));
    ok $api->wait_for(sub { $_[0][2] eq '/run' && $_[0][4] eq 'slow' && $_[0][0] >= $t0 }, 8),
        'second long call in flight';

    my $none = rpc($port, undef, 31, 'tools/list', undef, 8);
    is $none->{status}, 404, 'no session -> 404 meanwhile';
    is $none->{json}{id}, 31, '404 error echoes the id';
    my $ghost = rpc($port, 'ghost', 32, 'tools/list', undef, 8);
    is $ghost->{status}, 404, 'unknown session -> 404 meanwhile';

    my ($sid_c) = init_session($port, 'tok-b', 8);
    my $del = http($port, 'DELETE', { 'Mcp-Session-Id' => $sid_c }, undef, 8);
    is $del->{status}, 200, 'DELETE meanwhile';
    is rpc($port, $sid_c, 33, 'tools/list', undef, 8)->{status}, 404, 'deleted session -> 404';

    my $get = http($port, 'GET', { 'Mcp-Session-Id' => $sid_a }, undef, 8);
    is $get->{status}, 406, 'GET without Accept: text/event-stream -> 406';
    my $bad = http($port, 'POST', { 'Mcp-Session-Id' => $sid_a }, 'not json', 8);
    is $bad->{status}, 400, 'malformed body -> 400';

    my $ra = read_response($a, 15);
    ok !$ra->{timeout}, 'the in-flight call still completes';
}

# --- a stalled partial request does not block others, and is timed out ---
{
    my $c = send_request($port, "POST / HTTP/1.1\r\nHost: x\r\nContent-Type: application/json\r\n");
    my $t0 = now();
    my $r = rpc($port, $sid_b, 40, 'tools/list', undef, 8);
    is $r->{status}, 200, 'another client is served while one stalls mid-header';
    cmp_ok $r->{elapsed}, '<', 2.5, 'and promptly';

    my $rc = read_response($c, 10);
    ok !$rc->{timeout}, 'the stalled client is answered';
    is $rc->{status}, 408, 'stalled client -> 408';
    cmp_ok $rc->{done_at} - $t0, '>=', 2.5, 'after the idle timeout';

    # A stall inside the body is the same.
    my $d = send_request($port, "POST / HTTP/1.1\r\nContent-Length: 50\r\n\r\n{\"jsonrpc\"");
    my $rd = read_response($d, 10);
    is $rd->{status}, 408, 'stalled body -> 408';
}

# --- limits ---
{
    my $big = send_request($port, "POST / HTTP/1.1\r\nContent-Length: 2000000\r\n\r\n");
    my $r = read_response($big, 8);
    is $r->{status}, 413, 'body over 1 MiB -> 413';

    my $huge = send_request($port, "POST / HTTP/1.1\r\nX-Pad: " . ('a' x 20000) . "\r\n\r\n");
    is read_response($huge, 8)->{status}, 431, 'header over 16 KiB -> 431';

    my $many = send_request($port, "POST / HTTP/1.1\r\n" . join('', map { "X-H$_: v\r\n" } 1 .. 150) . "\r\n");
    is read_response($many, 8)->{status}, 431, 'over 100 header lines -> 431';

    my $badlen = send_request($port, "POST / HTTP/1.1\r\nContent-Length: abc\r\n\r\n");
    is read_response($badlen, 8)->{status}, 400, 'invalid Content-Length -> 400';
}

# --- a hung API call is bounded and does not stall others ---
{
    my $h = send_request($port, rpc_body('POST',
        { 'Content-Type' => 'application/json', 'Mcp-Session-Id' => $sid_a },
        call_body(50, 'hang', { hosts => ['web-01'] })));
    ok $api->wait_for(sub { $_[0][2] eq '/run' && $_[0][4] eq 'hang' }, 8), 'hanging run dispatched';
    my $r = rpc($port, $sid_b, 51, 'tools/list', undef, 8);
    is $r->{status}, 200, 'another client served while an API call hangs';

    my $rh = read_response($h, 10);
    ok !$rh->{timeout}, 'the hung call is answered';
    my $body = eval { decode_json($rh->{body}) } || {};
    ok $body->{result}{isError}, 'as a tool error';
    like $body->{result}{content}[0]{text} // '', qr/dispatch failed \(HTTP 599\).*timed out after 2s/,
        'naming the API timeout';
}

# --- a client that goes away cancels its polling ---
{
    my $t0 = now();
    my $a = send_request($port, rpc_body('POST',
        { 'Content-Type' => 'application/json', 'Mcp-Session-Id' => $sid_a },
        call_body(60, 'slow', { hosts => ['web-03'] })));
    my $run = $api->wait_for(sub { $_[0][2] eq '/run' && $_[0][4] eq 'slow' && $_[0][0] >= $t0 }, 8);
    ok $run, 'call dispatched';
    close $a;
    Time::HiRes::sleep(1);      # let any poll already under way land
    my $polls = sub { scalar grep { $_->[2] =~ m{^/status/slow-} && $_->[2] =~ /web-03$/ } @{ $api->requests } };
    my $before = $polls->();
    Time::HiRes::sleep(1.5);    # five poll intervals
    is $polls->(), $before, 'no further /status polls after the client disconnected';
    is rpc($port, $sid_b, 61, 'ping', undef, 8)->{status}, 200, 'server still serving';
}

# --- connection limit ---
{
    my $br2 = start_bridge(api => $api->url, dir => $dir, env => {
        CTRLEXEC_MCP_MAX_CONNS => 3, CTRLEXEC_MCP_IDLE_TIMEOUT => 5 });
    my @hold = map { send_request($br2->{port}, "POST / HTTP/1.1\r\n") } 1 .. 3;
    # Each held connection has been accepted once the bridge answers the next.
    my $r = http($br2->{port}, 'POST', { 'Content-Type' => 'application/json' },
        encode_json({ jsonrpc => '2.0', id => 1, method => 'initialize' }), 8);
    is $r->{status}, 503, 'connection over the limit -> 503';
    close $_ for @hold;
    my $ok;
    my $until = now() + 5;
    while (now() < $until) {
        $ok = http($br2->{port}, 'POST', { 'Content-Type' => 'application/json' },
            encode_json({ jsonrpc => '2.0', id => 1, method => 'initialize' }), 8);
        last if ($ok->{status} // 0) == 200;
        Time::HiRes::sleep(0.1);
    }
    is $ok->{status}, 200, 'served again once connections close';
    stop_bridge($br2);
}

stop_bridge($br);
$api->stop;

done_testing;
