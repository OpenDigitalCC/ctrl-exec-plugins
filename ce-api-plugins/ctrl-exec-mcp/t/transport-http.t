#!/usr/bin/perl
use strict;
use warnings;
use Test::More;
use FindBin qw($Bin);
use lib "$Bin/../lib";
use JSON::PP qw(encode_json decode_json);

use CtrlExecMCP::Transport::Http;

# A fake MCP server that records the token it was built with and the messages
# it handled; notifications (no id) get no reply.
{
    package FakeServer;
    sub new { bless { token => $_[1], handled => [] }, $_[0] }
    sub handle {
        my ($self, $msg) = @_;
        push @{ $self->{handled} }, $msg;
        return undef unless exists $msg->{id};
        return { jsonrpc => '2.0', id => $msg->{id},
                 result => { method => $msg->{method} } };
    }
}

# Build a transport with a deterministic id and a make_server that records
# every server it creates (so we can assert token mapping and session reuse).
sub transport {
    my @created;
    my $ids = ['sess-1', 'sess-2', 'sess-3'];
    my $t = CtrlExecMCP::Transport::Http->new(
        make_server => sub { my $s = FakeServer->new($_[0]); push @created, $s; $s },
        idgen       => sub { shift @$ids },
    );
    return ($t, \@created);
}

sub post {
    my ($t, $headers, $obj) = @_;
    return $t->handle_request(method => 'POST', path => '/', headers => $headers,
                              body => encode_json($obj));
}

# --- initialize mints a session, maps the bearer token, returns the result ---
{
    my ($t, $created) = transport();
    my $r = post($t, { authorization => 'Bearer op-token' },
        { jsonrpc => '2.0', id => 1, method => 'initialize', params => {} });

    is $r->{status}, 200,                       'initialize -> 200';
    is $r->{headers}{'Mcp-Session-Id'}, 'sess-1','session id returned';
    my $body = decode_json($r->{body});
    is $body->{result}{method}, 'initialize',    'initialize dispatched to the server';
    is scalar(@$created), 1,                     'one server created';
    is $created->[0]{token}, 'op-token',         'bearer token bound to the session server';
}

# --- subsequent request with the session id reuses the same server ---
{
    my ($t, $created) = transport();
    post($t, { authorization => 'Bearer tok' },
        { jsonrpc => '2.0', id => 1, method => 'initialize' });

    my $r = post($t, { 'mcp-session-id' => 'sess-1' },
        { jsonrpc => '2.0', id => 2, method => 'tools/list' });
    is $r->{status}, 200,                'session request -> 200';
    is scalar(@$created), 1,             'no new server created for the session';
    is scalar(@{ $created->[0]{handled} }), 2, 'same server handled both messages';
}

# --- non-initialize without a known session is rejected ---
{
    my ($t) = transport();
    my $r = post($t, {}, { jsonrpc => '2.0', id => 9, method => 'tools/list' });
    is $r->{status}, 404, 'no session -> 404';
    my $body = decode_json($r->{body});
    is $body->{error}{code}, CtrlExecMCP::JsonRpc::JR_INVALID_REQUEST(), 'JSON-RPC error in body';
    is $body->{id}, 9, 'error echoes the request id';

    my $r2 = post($t, { 'mcp-session-id' => 'ghost' },
        { jsonrpc => '2.0', id => 9, method => 'tools/list' });
    is $r2->{status}, 404, 'unknown session id -> 404';
}

# --- notification gets 202 and no body ---
{
    my ($t) = transport();
    post($t, {}, { jsonrpc => '2.0', id => 1, method => 'initialize' });
    my $r = $t->handle_request(method => 'POST', path => '/',
        headers => { 'mcp-session-id' => 'sess-1' },
        body => encode_json({ jsonrpc => '2.0', method => 'notifications/initialized' }));
    is $r->{status}, 202, 'notification -> 202';
    is $r->{body}, '',    'notification has no body';
}

# --- DELETE terminates the session ---
{
    my ($t) = transport();
    post($t, {}, { jsonrpc => '2.0', id => 1, method => 'initialize' });
    my $d = $t->handle_request(method => 'DELETE', path => '/',
        headers => { 'mcp-session-id' => 'sess-1' }, body => '');
    is $d->{status}, 200, 'DELETE -> 200';
    my $r = post($t, { 'mcp-session-id' => 'sess-1' },
        { jsonrpc => '2.0', id => 2, method => 'tools/list' });
    is $r->{status}, 404, 'session gone after DELETE';
}

# --- GET (server stream) is not supported ---
{
    my ($t) = transport();
    my $r = $t->handle_request(method => 'GET', path => '/', headers => {}, body => '');
    is $r->{status}, 405, 'GET -> 405';
    like $r->{headers}{Allow}, qr/POST/, 'Allow header advertises POST';
}

# --- malformed body -> 400 parse error ---
{
    my ($t) = transport();
    my $r = $t->handle_request(method => 'POST', path => '/', headers => {}, body => 'not json');
    is $r->{status}, 400, 'bad body -> 400';
    my $body = decode_json($r->{body});
    is $body->{error}{code}, CtrlExecMCP::JsonRpc::JR_PARSE_ERROR(), 'parse error code';
}

# --- session table is bounded (oldest evicted) ---
{
    my @ids = map { "s$_" } 1 .. 5;
    my $t = CtrlExecMCP::Transport::Http->new(
        make_server  => sub { FakeServer->new($_[0]) },
        idgen        => sub { shift @ids },
        max_sessions => 2,
    );
    post($t, {}, { jsonrpc => '2.0', id => 1, method => 'initialize' });  # s1
    post($t, {}, { jsonrpc => '2.0', id => 1, method => 'initialize' });  # s2
    post($t, {}, { jsonrpc => '2.0', id => 1, method => 'initialize' });  # s3 -> evicts s1
    my $r = post($t, { 'mcp-session-id' => 's1' },
        { jsonrpc => '2.0', id => 2, method => 'tools/list' });
    is $r->{status}, 404, 'oldest session evicted past the cap';
    my $r2 = post($t, { 'mcp-session-id' => 's3' },
        { jsonrpc => '2.0', id => 2, method => 'tools/list' });
    is $r2->{status}, 200, 'newest session still valid';
}

# --- handle_request_async: the same sessions and answers, via ctx->{respond} ---
{
    package AsyncFakeServer;
    our @ISA = ('FakeServer');
    sub handle_async {
        my ($self, $msg, $ctx, $done) = @_;
        $self->{ctx} = $ctx;
        $done->($self->handle($msg));
    }
}

{
    my @created;
    my $ids = ['as-1'];
    my $t = CtrlExecMCP::Transport::Http->new(
        make_server => sub { my $s = AsyncFakeServer->new($_[0]); push @created, $s; $s },
        idgen       => sub { shift @$ids },
    );
    my $req = sub {
        my ($method, $headers, $body) = @_;
        my @resp;
        my $ctx = { respond => sub { push @resp, @_ }, io => sub { }, timer => sub { } };
        $t->handle_request_async(method => $method, path => '/', headers => $headers,
                                 body => $body, ctx => $ctx);
        is scalar @resp, 1, "async $method: exactly one response";
        return $resp[0];
    };

    my $r = $req->('POST', { authorization => 'Bearer tok-x' },
        encode_json({ jsonrpc => '2.0', id => 1, method => 'initialize' }));
    is $r->{status}, 200,                         'async: initialize -> 200';
    is $r->{headers}{'Mcp-Session-Id'}, 'as-1',   'async: session id returned';
    is $created[0]{token}, 'tok-x',               'async: bearer token bound to the session server';
    ok $created[0]{ctx}{io},                      'async: server handed the io context';

    $r = $req->('POST', { 'mcp-session-id' => 'as-1' },
        encode_json({ jsonrpc => '2.0', method => 'notifications/initialized' }));
    is $r->{status}, 202, 'async: notification -> 202';

    $r = $req->('POST', { 'mcp-session-id' => 'nope' },
        encode_json({ jsonrpc => '2.0', id => 3, method => 'tools/list' }));
    is $r->{status}, 404, 'async: unknown session -> 404';

    $r = $req->('POST', {}, 'not json');
    is $r->{status}, 400, 'async: bad body -> 400';

    $r = $req->('GET', {}, '');
    is $r->{status}, 405, 'async: GET -> 405';
}

# --- streams: a ctx that can stream gets GET streams and progress ---
{
    package StreamFakeServer;
    our @ISA = ('FakeServer');
    sub handle_async {
        my ($self, $msg, $ctx, $done) = @_;
        if (($msg->{method} // '') eq 'tools/call' && $ctx->{progress}) {
            $ctx->{progress}->(done => 0, total => 2, reqid => 'r9');
            $ctx->{progress}->(done => 2, total => 2, reqid => 'r9');
        }
        $done->($self->handle($msg));
    }
    sub poll_list_changed_async {
        my ($self, $io, $cb) = @_;
        $self->{polled}++;
        $cb->($self->{changed} ? { jsonrpc => '2.0', method => 'notifications/tools/list_changed' } : undef);
    }
}

{
    my @created;
    my $ids = ['st-1', 'st-2'];
    my $t = CtrlExecMCP::Transport::Http->new(
        make_server => sub { my $s = StreamFakeServer->new($_[0]); push @created, $s; $s },
        idgen       => sub { shift @$ids },
    );
    # A fake connection: records what the transport does with it.
    my $conn = sub {
        my $c = { events => [], closed => 0, hooks => [] };
        $c->{ctx} = {
            respond  => sub { $c->{response} = $_[0] },
            stream   => sub { $c->{stream} = [@_] },
            event    => sub { push @{ $c->{events} }, decode_json($_[0]) },
            end      => sub { $c->{ended}++; $_->() for @{ $c->{hooks} } },
            on_close => sub { push @{ $c->{hooks} }, $_[0] },
            io => sub { }, timer => sub { },
        };
        return $c;
    };
    my $req = sub {
        my ($method, $headers, $body) = @_;
        my $c = $conn->();
        $t->handle_request_async(method => $method, path => '/', headers => $headers,
                                 body => $body // '', ctx => $c->{ctx});
        return $c;
    };
    my $sse = 'application/json, text/event-stream';

    my $init = $req->('POST', {}, encode_json({ jsonrpc => '2.0', id => 1, method => 'initialize' }));
    is $init->{response}{headers}{'Mcp-Session-Id'}, 'st-1', 'stream: session minted';

    my $g0 = $req->('GET', { accept => 'text/event-stream' });
    is $g0->{response}{status}, 404, 'GET without a session -> 404';
    my $g1 = $req->('GET', { 'mcp-session-id' => 'st-1' });
    is $g1->{response}{status}, 406, 'GET without Accept: text/event-stream -> 406';

    my $s1 = $req->('GET', { 'mcp-session-id' => 'st-1', accept => 'text/event-stream' });
    ok !$s1->{response}, 'GET stream: no ordinary response';
    is $s1->{stream}[0], 200, 'GET stream opened with 200';
    is $s1->{stream}[1]{'Content-Type'}, 'text/event-stream', 'as text/event-stream';
    my $s2 = $req->('GET', { 'mcp-session-id' => 'st-1', accept => 'text/event-stream' });
    ok $s2->{stream}, 'a second stream on the session';
    my $s3 = $req->('GET', { 'mcp-session-id' => 'st-1', accept => 'text/event-stream' });
    is $s3->{response}{status}, 429, 'a third -> 429 (two per session)';

    ok $t->notify('st-1', { jsonrpc => '2.0', method => 'notifications/x' }), 'notify delivered';
    is scalar @{ $s1->{events} } + scalar @{ $s2->{events} }, 1, 'on exactly one stream';

    $_->() for @{ $s1->{hooks} };                     # the first stream's client goes away
    my $s4 = $req->('GET', { 'mcp-session-id' => 'st-1', accept => 'text/event-stream' });
    ok $s4->{stream}, 'a closed stream frees its slot';

    $created[0]{changed} = 1;
    is $t->check_list_changed(sub { }), 1, 'check_list_changed polls the session with a stream';
    my @lc = grep { $_->{method} eq 'notifications/tools/list_changed' }
             map { @{ $_->{events} } } $s2, $s4;
    is scalar @lc, 1, 'list_changed pushed once';

    my $init2 = $req->('POST', {}, encode_json({ jsonrpc => '2.0', id => 1, method => 'initialize' }));
    is $t->check_list_changed(sub { }), 1, 'a session without a stream is not polled';
    ok !$created[1]{polled}, 'second session never queried';

    # progress: SSE response with progress events, then the result
    my $call = encode_json({ jsonrpc => '2.0', id => 7, method => 'tools/call',
        params => { name => 'x', _meta => { progressToken => 'tok-7' } } });
    my $p = $req->('POST', { 'mcp-session-id' => 'st-1', accept => $sse }, $call);
    is $p->{stream}[1]{'Content-Type'}, 'text/event-stream', 'progress: answered as SSE';
    my @ev = @{ $p->{events} };
    is scalar @ev, 3, 'two progress events and the response';
    is $ev[0]{method}, 'notifications/progress', 'progress notification';
    is $ev[0]{params}{progressToken}, 'tok-7', 'carries the request token';
    is_deeply [ map { $_->{params}{progress} } @ev[0, 1] ], [0, 2], 'progress values';
    is $ev[1]{params}{total}, 2, 'total hosts';
    is $ev[2]{id}, 7, 'the response is the last event';
    ok $p->{ended}, 'stream ended after the response';

    my $pj = $req->('POST', { 'mcp-session-id' => 'st-1', accept => 'application/json' }, $call);
    is $pj->{response}{status}, 200, 'progress without SSE in Accept: plain JSON';
    ok !$pj->{stream}, 'no stream';
    my $np = $req->('POST', { 'mcp-session-id' => 'st-1', accept => $sse },
        encode_json({ jsonrpc => '2.0', id => 8, method => 'tools/call', params => { name => 'x' } }));
    is $np->{response}{status}, 200, 'no progress token: plain JSON';

    my $del = $req->('DELETE', { 'mcp-session-id' => 'st-1' });
    ok $s2->{ended} && $s4->{ended}, 'DELETE ends the session streams';
}

# --- session ids come only from the random source; no weaker fallback ---
{
    my @warn;
    local $SIG{__WARN__} = sub { push @warn, @_ };
    for my $case ([ 'nothing', sub { undef } ], [ 'a short read', sub { 'x' x 8 } ],
                  [ 'a dying reader', sub { die "no device\n" } ]) {
        my ($label, $reader) = @$case;
        my $built = 0;
        my $t = CtrlExecMCP::Transport::Http->new(
            make_server => sub { $built++; FakeServer->new($_[0]) }, random => $reader);
        my $r = post($t, {}, { jsonrpc => '2.0', id => 4, method => 'initialize' });
        is $r->{status}, 500, "random source gives $label -> initialize 500";
        my $body = decode_json($r->{body});
        is $body->{error}{code}, CtrlExecMCP::JsonRpc::JR_INTERNAL_ERROR(), "$label: JSON-RPC internal error";
        is $body->{id}, 4, "$label: error echoes the id";
        ok !exists $r->{headers}{'Mcp-Session-Id'}, "$label: no session id returned";
        is $built, 0, "$label: no server built";
        is scalar keys %{ $t->{sessions} }, 0, "$label: no session created";
    }
    is scalar(grep { /initialize refused: no secure random source/ } @warn), 3, 'one stderr line per refusal';

    # A failed initialize does not evict a live session from a full table.
    my $fail = 0;
    my $t = CtrlExecMCP::Transport::Http->new(make_server => sub { FakeServer->new($_[0]) },
        random => sub { $fail ? undef : 'k' x 16 }, max_sessions => 1);
    my $ok = post($t, {}, { jsonrpc => '2.0', id => 1, method => 'initialize' });
    my $sid = $ok->{headers}{'Mcp-Session-Id'};
    is $sid, unpack('H*', 'k' x 16), 'session id is the 16 random bytes as hex';
    $fail = 1;
    post($t, {}, { jsonrpc => '2.0', id => 2, method => 'initialize' });
    is post($t, { 'mcp-session-id' => $sid }, { jsonrpc => '2.0', id => 3, method => 'tools/list' })->{status},
        200, 'a refused initialize evicts nothing';

    my $real = CtrlExecMCP::Transport::Http->new(make_server => sub { FakeServer->new($_[0]) });
    like post($real, {}, { jsonrpc => '2.0', id => 1, method => 'initialize' })->{headers}{'Mcp-Session-Id'},
        qr/^[0-9a-f]{32}$/, 'default reader: 32 hex digits from /dev/urandom';
}

# --- Origin: refused (403) unless allowed, before anything else ---
{
    my @warn;
    local $SIG{__WARN__} = sub { push @warn, @_ };
    my @created;
    my $ids = ['o-1', 'o-2', 'o-3'];
    my $t = CtrlExecMCP::Transport::Http->new(
        make_server => sub { my $s = FakeServer->new($_[0]); push @created, $s; $s },
        idgen => sub { shift @$ids },
        allowed_origins => ['https://App.Example.com', 'http://127.0.0.1:8080', 'not an origin'],
    );
    my $init = { jsonrpc => '2.0', id => 1, method => 'initialize' };

    my $r = post($t, { origin => 'http://evil.example' }, $init);
    is $r->{status}, 403, 'disallowed Origin: initialize -> 403';
    is decode_json($r->{body})->{error}{code}, CtrlExecMCP::JsonRpc::JR_INVALID_REQUEST(), 'JSON-RPC error body';
    is scalar @created, 0, 'no session made for it';

    is post($t, {}, $init)->{status}, 200, 'no Origin: as before';
    is post($t, { origin => 'https://app.EXAMPLE.com' }, $init)->{status}, 200,
        'allowed origin passes (host case-insensitive)';
    is post($t, { origin => 'HTTPS://app.example.com' }, $init)->{status}, 200, 'scheme case-insensitive';

    for my $o ('https://app.example.com:8443', 'http://app.example.com', 'https://app.example.com/x',
               'null', 'http://127.0.0.1:9090', 'https://app.example.com.evil.example') {
        is post($t, { origin => $o }, $init)->{status}, 403, "not an exact match: $o -> 403";
    }

    my $list = { jsonrpc => '2.0', id => 2, method => 'tools/list' };
    is post($t, { 'mcp-session-id' => 'o-1', origin => 'http://evil.example' }, $list)->{status},
        403, 'disallowed Origin with a valid session -> 403';
    is $t->handle_request(method => 'DELETE', path => '/',
        headers => { 'mcp-session-id' => 'o-1', origin => 'http://evil.example' }, body => '')->{status},
        403, 'disallowed Origin: DELETE -> 403';
    is post($t, { 'mcp-session-id' => 'o-1' }, $list)->{status}, 200, 'and the session was not ended';

    my $resp;
    $t->handle_request_async(method => 'GET', path => '/',
        headers => { 'mcp-session-id' => 'o-1', origin => 'http://evil.example', accept => 'text/event-stream' },
        body => '', ctx => { respond => sub { $resp = $_[0] }, stream => sub { $resp = 'streamed' },
                             event => sub { }, end => sub { }, on_close => sub { } });
    is ref $resp && $resp->{status}, 403, 'disallowed Origin: GET stream -> 403';

    ok scalar(grep { /refused request from Origin http:\/\/evil\.example/ } @warn), 'refusal logged';
    my $n = grep { /refused request from Origin/ } @warn;
    is $n, 10, 'one stderr line per refusal';
}

done_testing;
