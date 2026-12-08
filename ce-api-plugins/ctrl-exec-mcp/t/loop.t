#!/usr/bin/perl
use strict;
use warnings;
use Test::More;
use FindBin qw($Bin);
use lib "$Bin/../lib";
use Socket qw(AF_UNIX SOCK_STREAM PF_UNSPEC);
use IO::Handle;
use IO::Select;
use Time::HiRes ();

use CtrlExecMCP::Loop;

# Run the loop until $cond is true or $secs pass.
sub spin {
    my ($loop, $cond, $secs) = @_;
    my $until = Time::HiRes::time() + ($secs // 5);
    $loop->run_once(0.05) until $cond->() || Time::HiRes::time() > $until;
    return $cond->();
}

# --- timers fire in due order; a cancelled one never fires ---
{
    my $loop = CtrlExecMCP::Loop->new;
    my @fired;
    $loop->timer(0.2, sub { push @fired, 'b' });
    $loop->timer(0.1, sub { push @fired, 'a' });
    my $c = $loop->timer(0.15, sub { push @fired, 'x' });
    $loop->cancel_timer($c);
    spin($loop, sub { @fired == 2 }, 3);
    is_deeply \@fired, [qw(a b)], 'timers in due order, cancelled one skipped';
}

# --- a worker returns its value; a dying worker reports the error ---
{
    my $loop = CtrlExecMCP::Loop->new;
    my (@ok, @err);
    $loop->work(sub { return { answer => 42, list => [1, 2] } }, 5, sub { @ok = @_ });
    $loop->work(sub { die "no route\n" }, 5, sub { @err = @_ });
    ok spin($loop, sub { @ok && @err }), 'both workers reported';
    is_deeply $ok[0], { answer => 42, list => [1, 2] }, 'value passed back over the pipe';
    is $err[0], undef, 'no value from a dying worker';
    like $err[1], qr/no route/, 'its error is passed back';
}

# --- a worker past its deadline is killed and reported as timed out ---
{
    my $loop = CtrlExecMCP::Loop->new;
    my (@res, $pid);
    my $job = $loop->work(sub { sleep 20; 1 }, 0.5, sub { @res = @_ });
    $pid = $job->{pid};
    my $t0 = Time::HiRes::time();
    ok spin($loop, sub { @res }, 5), 'timed-out worker reported';
    cmp_ok Time::HiRes::time() - $t0, '<', 3, 'at its deadline, not when the call ends';
    like $res[1], qr/timed out after 0\.5s/, 'as a timeout';
    spin($loop, sub { !kill 0, $pid }, 3);
    ok !kill(0, $pid), 'the worker process is gone';
}

# --- workers are bounded; the rest queue and run in turn ---
{
    my $loop = CtrlExecMCP::Loop->new(max_workers => 1);
    my @done;
    $loop->work(sub { Time::HiRes::sleep(0.3); 'first' }, 5, sub { push @done, $_[0] });
    $loop->work(sub { 'second' }, 5, sub { push @done, $_[0] });
    is $loop->workers_running, 1, 'one running';
    is $loop->workers_queued, 1,  'one queued';
    spin($loop, sub { @done == 2 });
    is_deeply \@done, [qw(first second)], 'queued worker ran after the first';
}

# --- the deadline runs from submission, so a long queue wait fails the call ---
{
    my $loop = CtrlExecMCP::Loop->new(max_workers => 1);
    my (@a, @b);
    $loop->work(sub { Time::HiRes::sleep(0.6); 'slow' }, 5, sub { @a = @_ });
    $loop->work(sub { 'late' }, 0.2, sub { @b = @_ });
    spin($loop, sub { @a && @b });
    is $a[0], 'slow', 'running worker finished';
    like $b[1], qr/timed out after 0\.2s \(queued\)/, 'queued past its deadline -> timed out';
}

# --- cancel: no callback, process killed ---
{
    my $loop = CtrlExecMCP::Loop->new;
    my $called = 0;
    my $job = $loop->work(sub { sleep 20; 1 }, 30, sub { $called++ });
    my $pid = $job->{pid};
    $loop->cancel_work($job);
    spin($loop, sub { !kill 0, $pid }, 3);
    ok !kill(0, $pid), 'cancelled worker killed';
    $loop->run_once(0.1);
    is $called, 0, 'cancelled worker never calls back';
    is $loop->workers_running, 0, 'slot released';
}

# --- a worker does not keep the loop's handles open ---
# A client must see its connection close when the parent closes it, even while
# a worker forked earlier is still running.
{
    my $loop = CtrlExecMCP::Loop->new;
    socketpair(my $mine, my $peer, AF_UNIX, SOCK_STREAM, PF_UNSPEC) or die "socketpair: $!";
    $loop->watch_read($mine, sub { });
    my $job = $loop->work(sub { sleep 3; 1 }, 10, sub { });
    $loop->unwatch_read($mine);
    close $mine;
    my $t0 = Time::HiRes::time();
    my $eof = IO::Select->new($peer)->can_read(2) && !sysread($peer, my $buf, 1);
    ok $eof, 'peer sees EOF at once, not when the worker exits';
    cmp_ok Time::HiRes::time() - $t0, '<', 1.5, 'promptly';
    $loop->cancel_work($job);
}

done_testing;
