#!/usr/bin/perl
use strict;
use warnings;
use Test::More;
use FindBin qw($Bin);
use lib "$Bin/../lib", "$Bin/lib";
use IPC::Open2 ();
use IO::Select;
use POSIX ();
use Time::HiRes ();
use JSON::PP qw(encode_json decode_json);

use FakeCtrlExecApi;
use BridgeHarness qw(tempdir);

# The stdio transport end to end: the real entry point as a subprocess, one
# JSON-RPC message per line, in front of a fake ctrl-exec-api. The HTTP
# event loop must leave it as it was.

my $dir   = tempdir();
my $api   = FakeCtrlExecApi->start(dir => $dir);
my $entry = $ENV{CE_MCP_TEST_ENTRY} // "$Bin/../ctrl-exec-mcp";

local $ENV{CTRLEXEC_API_URL}           = $api->url;
local $ENV{CTRLEXEC_TOKEN}             = 'tok-a';
local $ENV{CTRLEXEC_MCP_POLL_INTERVAL} = '0.3';
delete local $ENV{CTRLEXEC_MCP_HTTP};
delete local $ENV{CTRLEXEC_MCP_REFRESH};

my $pid = IPC::Open2::open2(my $out, my $in, $^X, $entry);
$in->autoflush(1);
my $sel = IO::Select->new($out);
my $buf = '';

sub send_msg { print $in encode_json($_[0]), "\n" }

# Read one response line, bounded so a hung bridge fails the test.
sub next_msg {
    my $until = Time::HiRes::time() + ($_[0] // 10);
    while ($buf !~ /\n/) {
        my $left = $until - Time::HiRes::time();
        return undef if $left <= 0;
        next unless $sel->can_read($left);
        my $n = sysread $out, my $chunk, 65536;
        return undef unless $n;
        $buf .= $chunk;
    }
    $buf =~ s/^([^\n]*)\n//;
    return decode_json($1);
}

send_msg({ jsonrpc => '2.0', id => 1, method => 'initialize', params => {} });
my $init = next_msg();
is $init->{id}, 1, 'initialize answered';
ok !$init->{result}{capabilities}{tools}{listChanged}, 'listChanged off by default on stdio';

send_msg({ jsonrpc => '2.0', method => 'notifications/initialized' });
send_msg({ jsonrpc => '2.0', id => 2, method => 'tools/list' });
my $list = next_msg();
is $list->{id}, 2, 'tools/list answered (the notification got no reply)';
is_deeply [ sort map { $_->{name} } @{ $list->{result}{tools} } ], [qw(fast hang multi slow)],
    'tools from discovery with the operator token';

send_msg({ jsonrpc => '2.0', id => 3, method => 'tools/call',
           params => { name => 'fast', arguments => { hosts => ['web-02'] } } });
my $call = next_msg();
is $call->{id}, 3, 'tools/call answered';
like $call->{result}{content}[0]{text}, qr/\[web-02\] done \(exit 0\)/, 'run result shaped';

print $in "this is not json\n";
my $bad = next_msg();
is $bad->{error}{code}, -32700, 'parse error on a bad line';

my @runs = grep { $_->[2] eq '/run' } @{ $api->requests };
is $runs[0][3], 'tok-a', 'CTRLEXEC_TOKEN forwarded';

close $in;
my $exited = 0;
my $until = Time::HiRes::time() + 5;
while (Time::HiRes::time() < $until) {
    if (waitpid($pid, POSIX::WNOHANG()) == $pid) { $exited = 1; last }
    Time::HiRes::sleep(0.05);
}
ok $exited, 'exits at end of input';
kill 'KILL', $pid unless $exited;
$api->stop;

done_testing;
