#!/usr/bin/perl
use strict;
use warnings;
use Test::More;
use FindBin qw($Bin);
use lib "$Bin/../lib";

use CtrlExecMCP::Server;

# --- fakes: a fixed catalogue and an echoing runner ---
{
    package FakeCatalog;
    sub new { bless { tools => $_[1], refresh => $_[2] }, $_[0] }
    sub list_tools { $_[0]{tools} }
    sub has_tool {
        my ($self, $name) = @_;
        return scalar grep { $_->{name} eq $name } @{ $self->{tools} };
    }
    sub refresh { $_[0]{refresh} ? 1 : 0 }

    package FakeRunner;
    sub new { bless {}, shift }
    sub call {
        my ($self, $name, $args) = @_;
        die "boom\n" if $name eq 'explode';
        return { content => [ { type => 'text', text => "ran $name" } ] };
    }
}

sub new_server {
    my $tools = [
        { name => 'check-disk', description => 'check disk', inputSchema => { type => 'object' } },
        { name => 'pg-backup',  description => 'backup',     inputSchema => { type => 'object' } },
    ];
    return CtrlExecMCP::Server->new(
        catalog => FakeCatalog->new($tools),
        runner  => FakeRunner->new,
        name    => 'ctrl-exec-mcp',
        version => '9.9.9',
        list_changed => 1,
    );
}

# Drive initialize so tools/* are unlocked.
sub init { $_[0]->handle({ jsonrpc => '2.0', id => 0, method => 'initialize', params => {} }) }

# --- initialize handshake ---
{
    my $s = new_server();
    my $r = init($s);
    is $r->{id}, 0, 'initialize echoes id';
    is $r->{result}{protocolVersion}, $CtrlExecMCP::Server::PROTOCOL_VERSION,
        'advertises protocol version';
    ok $r->{result}{capabilities}{tools}{listChanged}, 'declares tools.listChanged';
    is $r->{result}{serverInfo}{name},    'ctrl-exec-mcp', 'serverInfo name';
    is $r->{result}{serverInfo}{version}, '9.9.9',         'serverInfo version';
}

# --- ping ---
{
    my $s = new_server();
    my $r = $s->handle({ jsonrpc => '2.0', id => 1, method => 'ping' });
    is_deeply $r->{result}, {}, 'ping returns empty result';
}

# --- tools/* gated on initialize ---
{
    my $s = new_server();
    my $r = $s->handle({ jsonrpc => '2.0', id => 2, method => 'tools/list' });
    is $r->{error}{code}, CtrlExecMCP::JsonRpc::JR_INVALID_REQUEST(),
        'tools/list before initialize is rejected';
}

# --- tools/list ---
{
    my $s = new_server();
    init($s);
    my $r = $s->handle({ jsonrpc => '2.0', id => 3, method => 'tools/list' });
    is scalar @{ $r->{result}{tools} }, 2, 'lists both tools';
    is $r->{result}{tools}[0]{name}, 'check-disk', 'tool name surfaced';
    ok exists $r->{result}{tools}[0]{inputSchema}, 'inputSchema surfaced';
}

# --- tools/call: success ---
{
    my $s = new_server();
    init($s);
    my $r = $s->handle({ jsonrpc => '2.0', id => 4, method => 'tools/call',
        params => { name => 'check-disk', arguments => { threshold => 90 } } });
    is $r->{result}{content}[0]{text}, 'ran check-disk', 'runner result returned';
    ok !$r->{result}{isError}, 'success is not an error';
}

# --- tools/call: unknown tool -> invalid params ---
{
    my $s = new_server();
    init($s);
    my $r = $s->handle({ jsonrpc => '2.0', id => 5, method => 'tools/call',
        params => { name => 'nope' } });
    is $r->{error}{code}, CtrlExecMCP::JsonRpc::JR_INVALID_PARAMS(), 'unknown tool -> -32602';
}

# --- tools/call: missing name -> invalid params ---
{
    my $s = new_server();
    init($s);
    my $r = $s->handle({ jsonrpc => '2.0', id => 6, method => 'tools/call', params => {} });
    is $r->{error}{code}, CtrlExecMCP::JsonRpc::JR_INVALID_PARAMS(), 'missing name -> -32602';
}

# --- tools/call: runner failure -> isError result, not a protocol error ---
{
    my $s = new_server();
    init($s);
    # 'explode' is not in the catalogue, so add it via a catalogue that knows it.
    $s = CtrlExecMCP::Server->new(
        catalog => FakeCatalog->new([ { name => 'explode' } ]),
        runner  => FakeRunner->new,
    );
    init($s);
    my $r = $s->handle({ jsonrpc => '2.0', id => 7, method => 'tools/call',
        params => { name => 'explode' } });
    ok !exists $r->{error}, 'execution failure is not a JSON-RPC error';
    ok $r->{result}{isError}, 'execution failure sets isError';
    like $r->{result}{content}[0]{text}, qr/boom/, 'failure detail surfaced';
}

# --- unknown method -> method not found ---
{
    my $s = new_server();
    init($s);
    my $r = $s->handle({ jsonrpc => '2.0', id => 8, method => 'resources/list' });
    is $r->{error}{code}, CtrlExecMCP::JsonRpc::JR_METHOD_NOT_FOUND(), 'unknown method -> -32601';
}

# --- notifications get no reply ---
{
    my $s = new_server();
    is $s->handle({ jsonrpc => '2.0', method => 'notifications/initialized' }), undef,
        'initialized notification returns nothing';
    is $s->handle({ jsonrpc => '2.0', method => 'notifications/whatever' }), undef,
        'unknown notification ignored';
    # initialized via notification also unlocks tools/*
    my $r = $s->handle({ jsonrpc => '2.0', id => 9, method => 'tools/list' });
    ok $r->{result}, 'initialized notification unlocked tools/list';
}

# --- malformed request -> invalid request ---
{
    my $s = new_server();
    my $r = $s->handle({ jsonrpc => '2.0' });   # no method
    is $r->{error}{code}, CtrlExecMCP::JsonRpc::JR_INVALID_REQUEST(), 'no method -> -32600';
}

# --- listChanged capability reflects whether the server can push ---
{
    my $with = new_server();   # built with list_changed => 1
    ok init($with)->{result}{capabilities}{tools}{listChanged},
        'listChanged advertised true when the server can push';

    my $without = CtrlExecMCP::Server->new(
        catalog => FakeCatalog->new([]), runner => FakeRunner->new);
    ok !init($without)->{result}{capabilities}{tools}{listChanged},
        'listChanged advertised false by default';
}

# --- poll_list_changed: notifies only when advertised and the set changed ---
{
    my $changed = CtrlExecMCP::Server->new(
        catalog => FakeCatalog->new([], 1), runner => FakeRunner->new, list_changed => 1);
    my $note = $changed->poll_list_changed;
    is $note->{method}, 'notifications/tools/list_changed', 'change -> notification object';
    ok !exists $note->{id}, 'notification has no id';

    my $unchanged = CtrlExecMCP::Server->new(
        catalog => FakeCatalog->new([], 0), runner => FakeRunner->new, list_changed => 1);
    is $unchanged->poll_list_changed, undef, 'no change -> no notification';

    my $disabled = CtrlExecMCP::Server->new(
        catalog => FakeCatalog->new([], 1), runner => FakeRunner->new);  # list_changed off
    is $disabled->poll_list_changed, undef, 'not advertised -> never notifies';
}

# --- handle_async: the same routing and answers, backends through $ctx ---
{
    package AsyncCatalog;
    our @ISA = ('FakeCatalog');
    sub refresh_async {
        my ($self, $io, $cb) = @_;
        $self->{fetches}++;
        $io->(sub { 1 }, sub { $self->{built} = 1; $cb->(0) });
    }
    sub tools { $_[0]{tools} }
    sub built { $_[0]{built} ? 1 : 0 }

    package AsyncRunner;
    our @ISA = ('FakeRunner');
    sub call_async {
        my ($self, $name, $args, $ctx, $done) = @_;
        return $done->(undef, "boom\n") if $name eq 'explode';
        $ctx->{io}->(sub { 1 }, sub { $done->({ content => [ { type => 'text', text => "ran $name" } ] }) });
    }
}

sub async_server {
    my ($tools) = @_;
    my $cat = AsyncCatalog->new($tools // [
        { name => 'check-disk', inputSchema => { type => 'object' } },
        { name => 'explode',    inputSchema => { type => 'object' } },
    ]);
    return (CtrlExecMCP::Server->new(catalog => $cat, runner => AsyncRunner->new), $cat);
}

sub run_async {
    my ($s, $msg) = @_;
    my ($ios, @out) = (0);
    my $ctx = { io => sub { my ($code, $cb) = @_; $ios++; $cb->($code->()) },
                timer => sub { $_[1]->() } };
    my $called = 0;
    $s->handle_async($msg, $ctx, sub { $called++; @out = @_ });
    return ($out[0], $ios, $called);
}

{
    my ($s, $cat) = async_server();
    my ($r, $ios, $called) = run_async($s, { jsonrpc => '2.0', id => 1, method => 'tools/list' });
    is $r->{error}{code}, CtrlExecMCP::JsonRpc::JR_INVALID_REQUEST(), 'async: tools/list gated on initialize';
    is $ios, 0, 'async: gate answered without a backend call';

    ($r) = run_async($s, { jsonrpc => '2.0', id => 0, method => 'initialize', params => {} });
    is $r->{result}{serverInfo}{name}, 'ctrl-exec-mcp', 'async: initialize';

    ($r, undef, $called) = run_async($s, { jsonrpc => '2.0', method => 'notifications/initialized' });
    ok $called && !defined $r, 'async: notification -> done(undef)';

    ($r) = run_async($s, { jsonrpc => '2.0', id => 2, method => 'ping' });
    is_deeply $r->{result}, {}, 'async: ping';

    ($r, $ios) = run_async($s, { jsonrpc => '2.0', id => 3, method => 'tools/list' });
    is scalar @{ $r->{result}{tools} }, 2, 'async: tools/list from the refreshed catalogue';
    is $ios, 1, 'async: tools/list re-queries discovery through io';

    ($r, $ios) = run_async($s, { jsonrpc => '2.0', id => 4, method => 'tools/call',
        params => { name => 'check-disk' } });
    is $r->{result}{content}[0]{text}, 'ran check-disk', 'async: tools/call result';
    is $cat->{fetches}, 1, 'async: a built catalogue is not re-fetched for a call';

    ($r) = run_async($s, { jsonrpc => '2.0', id => 5, method => 'tools/call', params => { name => 'nope' } });
    is $r->{error}{code}, CtrlExecMCP::JsonRpc::JR_INVALID_PARAMS(), 'async: unknown tool -> -32602';

    ($r) = run_async($s, { jsonrpc => '2.0', id => 6, method => 'tools/call', params => {} });
    is $r->{error}{code}, CtrlExecMCP::JsonRpc::JR_INVALID_PARAMS(), 'async: missing name -> -32602';

    ($r) = run_async($s, { jsonrpc => '2.0', id => 7, method => 'tools/call', params => { name => 'explode' } });
    ok $r->{result}{isError} && $r->{result}{content}[0]{text} =~ /tool execution failed: boom/,
        'async: runner failure -> isError result';

    ($r) = run_async($s, { jsonrpc => '2.0', id => 8, method => 'resources/list' });
    is $r->{error}{code}, CtrlExecMCP::JsonRpc::JR_METHOD_NOT_FOUND(), 'async: unknown method -> -32601';
}

{
    my ($s, $cat) = async_server();
    run_async($s, { jsonrpc => '2.0', id => 0, method => 'initialize' });
    my ($r, $ios) = run_async($s, { jsonrpc => '2.0', id => 1, method => 'tools/call',
        params => { name => 'check-disk' } });
    is $cat->{fetches}, 1, 'async: first tools/call builds the catalogue through io';
    is $r->{result}{content}[0]{text}, 'ran check-disk', 'async: then runs the call';
}

# --- poll_list_changed_async ---
{
    my $io = sub { my ($code, $cb) = @_; $cb->($code->()) };
    package ChangingCatalog;
    sub new { bless { built => $_[1], changed => $_[2] }, $_[0] }
    sub built { $_[0]{built} }
    sub refresh_async { my ($self, $io, $cb) = @_; $self->{refreshed}++; $io->(sub { 1 }, sub { $self->{built} = 1; $cb->($self->{changed}) }) }
    package main;

    my $note;
    my $s = CtrlExecMCP::Server->new(catalog => ChangingCatalog->new(1, 1),
                                     runner => FakeRunner->new, list_changed => 1);
    $s->poll_list_changed_async($io, sub { $note = shift });
    is $note->{method}, 'notifications/tools/list_changed', 'async poll: change -> notification';

    $note = 'unset';
    $s = CtrlExecMCP::Server->new(catalog => ChangingCatalog->new(1, 0),
                                  runner => FakeRunner->new, list_changed => 1);
    $s->poll_list_changed_async($io, sub { $note = shift });
    is $note, undef, 'async poll: no change -> nothing';

    $note = 'unset';
    $s = CtrlExecMCP::Server->new(catalog => ChangingCatalog->new(0, 1),
                                  runner => FakeRunner->new, list_changed => 1);
    $s->poll_list_changed_async($io, sub { $note = shift });
    is $note, undef, 'async poll: first build only primes the baseline';

    my $cat = ChangingCatalog->new(1, 1);
    $note = 'unset';
    $s = CtrlExecMCP::Server->new(catalog => $cat, runner => FakeRunner->new);
    $s->poll_list_changed_async($io, sub { $note = shift });
    is $note, undef, 'async poll: not advertised -> nothing';
    ok !$cat->{refreshed}, 'and discovery is not queried';
}

done_testing;
