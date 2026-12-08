#!/usr/bin/perl
use strict;
use warnings;
use Test::More;
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/lib";
use JSON::PP qw(encode_json decode_json);

use FakeCtrlExecApi;
use BridgeHarness qw(start_bridge stop_bridge tempdir http send_request
                     read_response rpc_body init_session rpc now);

# Origin validation as a client sees it, against the real entry point: a
# request carrying an Origin is refused with 403 unless the origin is listed
# in CTRLEXEC_MCP_ALLOWED_ORIGINS - the guard against DNS rebinding, where a
# page on another site reaches a bridge on 127.0.0.1.

my $dir = tempdir();
my $api = FakeCtrlExecApi->start(dir => $dir);

my $INIT = encode_json({ jsonrpc => '2.0', id => 1, method => 'initialize', params => {} });
my $LIST = encode_json({ jsonrpc => '2.0', id => 2, method => 'tools/list' });
sub json_h { { 'Content-Type' => 'application/json', %{ $_[0] || {} } } }

# --- default: no origin allowed ---
{
    my $br   = start_bridge(api => $api->url, dir => $dir);
    my $port = $br->{port};
    my $evil = 'http://evil.example';

    my ($sid, $init) = init_session($port, 'tok-a', 8);
    is $init->{status}, 200, 'no Origin: initialize as before';
    is rpc($port, $sid, 2, 'tools/list', undef, 8)->{status}, 200, 'no Origin: session request as before';

    my $r = http($port, 'POST', json_h({ Origin => $evil }), $INIT, 8);
    is $r->{status}, 403, 'Origin not allowed: POST initialize -> 403';
    is $r->{json}{error}{code}, -32600, 'with a JSON-RPC error body';
    ok !$r->{headers}{'mcp-session-id'}, 'and no session';

    is http($port, 'POST', json_h({ Origin => $evil, 'Mcp-Session-Id' => $sid }), $LIST, 8)->{status},
        403, 'Origin not allowed: POST with a session -> 403';
    is http($port, 'GET', { Origin => $evil, 'Mcp-Session-Id' => $sid, Accept => 'text/event-stream' },
        undef, 8)->{status}, 403, 'Origin not allowed: GET stream -> 403';
    is http($port, 'DELETE', { Origin => $evil, 'Mcp-Session-Id' => $sid }, undef, 8)->{status},
        403, 'Origin not allowed: DELETE -> 403';
    is rpc($port, $sid, 3, 'tools/list', undef, 8)->{status}, 200, 'the session was not ended';

    # DNS rebinding: the browser thinks it talks to evil.example, which now
    # resolves to 127.0.0.1 - Host is the bridge, Origin is the attacker.
    my $raw = "POST / HTTP/1.1\r\nHost: 127.0.0.1:$port\r\nOrigin: http://evil.example\r\n"
            . "Content-Type: application/json\r\nContent-Length: " . length($INIT) . "\r\n\r\n$INIT";
    is read_response(send_request($port, $raw), 8)->{status}, 403, 'DNS-rebinding shape refused';
    is http($port, 'POST', json_h({ Origin => "http://127.0.0.1:$port" }), $INIT, 8)->{status}, 403,
        "even the bridge's own address is refused when not listed";

    stop_bridge($br);
    open my $err, '<', $br->{stderr} or die;
    my $text = do { local $/; <$err> };
    like $text, qr/Streamable HTTP on 127\.0\.0\.1:\d+, 0 browser origin\(s\) allowed/, 'startup line: 0 origins';
    my $n = () = $text =~ /refused request from Origin/g;
    is $n, 6, 'one stderr line per refusal';
}

# --- an allowed origin passes; others are still refused ---
{
    my $br = start_bridge(api => $api->url, dir => $dir, env => {
        CTRLEXEC_MCP_ALLOWED_ORIGINS => 'https://app.example.com, http://localhost:3000,not-an-origin' });
    my $port = $br->{port};

    my $ok = http($port, 'POST', json_h({ Origin => 'https://APP.example.com' }), $INIT, 8);
    is $ok->{status}, 200, 'allowed origin: initialize';
    my $sid = $ok->{headers}{'mcp-session-id'};
    is http($port, 'POST', json_h({ Origin => 'http://localhost:3000', 'Mcp-Session-Id' => $sid }),
        $LIST, 8)->{status}, 200, 'second allowed origin: session request';
    is http($port, 'POST', json_h({ Origin => 'http://localhost:3001' }), $INIT, 8)->{status}, 403,
        'a different port is not allowed';
    is http($port, 'POST', json_h({ Origin => 'http://evil.example' }), $INIT, 8)->{status}, 403,
        'other origins still refused';

    stop_bridge($br);
    open my $err, '<', $br->{stderr} or die;
    my $text = do { local $/; <$err> };
    like $text, qr/2 browser origin\(s\) allowed/, 'startup line names the allowed count';
    like $text, qr/ignoring 'not-an-origin'/, 'a malformed entry is reported and allows nothing';
}

$api->stop;

done_testing;
