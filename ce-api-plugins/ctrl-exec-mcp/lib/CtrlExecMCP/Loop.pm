package CtrlExecMCP::Loop;

use strict;
use warnings;
use IO::Select;
use POSIX ();
use Time::HiRes ();
use JSON::PP ();

# A small single-process event loop for the Streamable HTTP transport: one
# IO::Select over read and write interest, one-shot timers, and workers.
#
# A worker runs one blocking call (an HTTP::Tiny request to ctrl-exec-api) in a
# short-lived forked child and hands the result back over a pipe the loop
# watches, so a slow or hung API call never stalls the loop. Sessions and every
# other piece of state stay in this (the parent) process; the child only runs
# the call, encodes its return value as JSON and exits. Workers are bounded
# (max_workers running at once, the rest queued) and each is bounded in time:
# the deadline runs from submission, and a child still running at its deadline
# is killed and the call reported as failed.
#
#   watch_read($fh, $cb) / unwatch_read($fh)   readiness callbacks
#   watch_write($fh, $cb) / unwatch_write($fh)
#   timer($secs, $cb) -> $id, cancel_timer($id)
#   work($code, $timeout, $cb) -> $job          $cb->($value) or $cb->(undef, $error)
#   cancel_work($job)
#   run / run_once($max_wait) / stop

sub new {
    my ($class, %opts) = @_;
    return bless {
        rsel        => IO::Select->new,
        wsel        => IO::Select->new,
        on_read     => {},          # fileno => cb
        on_write    => {},
        timers      => {},          # id => [ due, cb ]
        tseq        => 0,
        max_workers => $opts{max_workers} // 8,
        max_result  => $opts{max_result}  // 32 * 1024 * 1024,
        workers     => {},          # pid => job
        queue       => [],
        stop        => 0,
    }, $class;
}

sub now { return Time::HiRes::time() }

# --- readiness ---

sub watch_read {
    my ($self, $fh, $cb) = @_;
    $self->{rsel}->add($fh) unless $self->{rsel}->exists($fh);
    $self->{on_read}{ fileno $fh } = $cb;
}

sub unwatch_read {
    my ($self, $fh) = @_;
    my $fn = fileno $fh;
    return unless defined $fn;
    $self->{rsel}->remove($fh);
    delete $self->{on_read}{$fn};
}

sub watch_write {
    my ($self, $fh, $cb) = @_;
    $self->{wsel}->add($fh) unless $self->{wsel}->exists($fh);
    $self->{on_write}{ fileno $fh } = $cb;
}

sub unwatch_write {
    my ($self, $fh) = @_;
    my $fn = fileno $fh;
    return unless defined $fn;
    $self->{wsel}->remove($fh);
    delete $self->{on_write}{$fn};
}

# --- timers (one-shot) ---

sub timer {
    my ($self, $secs, $cb) = @_;
    my $id = ++$self->{tseq};
    $self->{timers}{$id} = [ now() + ($secs > 0 ? $secs : 0), $cb ];
    return $id;
}

sub cancel_timer {
    my ($self, $id) = @_;
    delete $self->{timers}{$id} if defined $id;
}

# --- the loop ---

sub stop { $_[0]{stop} = 1 }

sub run {
    my ($self) = @_;
    $self->{stop} = 0;
    $self->run_once(1) until $self->{stop};
}

# One iteration: wait for readiness or the next timer (at most $max_wait
# seconds), dispatch ready handles, fire due timers, reap exited workers.
sub run_once {
    my ($self, $max_wait) = @_;
    my $wait = $max_wait // 1;
    my $now  = now();
    for my $t (values %{ $self->{timers} }) {
        my $d = $t->[0] - $now;
        $wait = $d if $d < $wait;
    }
    $wait = 0 if $wait < 0;

    my ($r, $w) = ([], []);
    if ($self->{rsel}->count || $self->{wsel}->count) {
        my @ready = IO::Select->select($self->{rsel}, $self->{wsel}, undef, $wait);
        ($r, $w) = ($ready[0] || [], $ready[1] || []) if @ready;
    }
    elsif ($wait > 0) {
        Time::HiRes::sleep($wait);
    }

    # A callback may close or replace another handle in the ready set, so each
    # is looked up afresh and callbacks tolerate a spurious wake-up.
    for my $fh (@$w) {
        my $fn = fileno $fh;
        next unless defined $fn;
        my $cb = $self->{on_write}{$fn} or next;
        _guard($cb);
    }
    for my $fh (@$r) {
        my $fn = fileno $fh;
        next unless defined $fn;
        my $cb = $self->{on_read}{$fn} or next;
        _guard($cb);
    }

    $now = now();
    my @due = sort { $self->{timers}{$a}[0] <=> $self->{timers}{$b}[0] || $a <=> $b }
              grep { $self->{timers}{$_}[0] <= $now } keys %{ $self->{timers} };
    for my $id (@due) {
        my $t = delete $self->{timers}{$id} or next;   # cancelled by an earlier one
        _guard($t->[1]);
    }

    1 while waitpid(-1, POSIX::WNOHANG()) > 0;          # reap finished workers
}

sub _guard {
    my ($cb, @args) = @_;
    eval { $cb->(@args); 1 } or warn "ctrl-exec-mcp: callback failed: $@";
}

# --- workers ---

sub work {
    my ($self, $code, $timeout, $cb) = @_;
    my $job = { code => $code, cb => $cb, timeout => $timeout,
                deadline => now() + $timeout };
    if (keys %{ $self->{workers} } < $self->{max_workers}) {
        $self->_start($job);
    }
    else {
        push @{ $self->{queue} }, $job;
    }
    return $job;
}

# Number of workers running and queued (for tests and diagnostics).
sub workers_running { return scalar keys %{ $_[0]{workers} } }
sub workers_queued  { return scalar @{ $_[0]{queue} } }

sub cancel_work {
    my ($self, $job) = @_;
    return if !$job || $job->{finished};
    $job->{finished} = 1;
    if ($job->{pid}) {
        kill 'KILL', $job->{pid};
        $self->_retire($job);
        $self->_drain;
    }
    else {
        $self->{queue} = [ grep { $_ != $job } @{ $self->{queue} } ];
    }
}

sub _start {
    my ($self, $job) = @_;
    my $left = $job->{deadline} - now();
    return $self->_fail($job, "timed out after $job->{timeout}s (queued)") if $left <= 0;

    my ($rd, $wr);
    pipe($rd, $wr) or return $self->_fail($job, "pipe failed: $!");
    my $pid = fork;
    unless (defined $pid) {
        close $rd;
        close $wr;
        return $self->_fail($job, "fork failed: $!");
    }

    if ($pid == 0) {
        # Child: drop every handle the loop watches (listener, client sockets,
        # other workers' pipes) so a client sees its connection close when the
        # parent closes it, then run the call and report.
        close $rd;
        close $_ for $self->{rsel}->handles, $self->{wsel}->handles;
        my $json = JSON::PP->new->allow_nonref->allow_blessed->allow_unknown;
        my $out  = eval { $json->encode({ value => $job->{code}->() }) };
        unless (defined $out) {
            my $err = $@ || 'worker failed';
            $out = eval { $json->encode({ error => "$err" }) } // '{"error":"worker failed"}';
        }
        binmode $wr;
        my $off = 0;
        while ($off < length $out) {
            my $n = syswrite $wr, $out, length($out) - $off, $off;
            last unless $n;
            $off += $n;
        }
        close $wr;
        POSIX::_exit(0);
    }

    close $wr;
    $rd->blocking(0);
    binmode $rd;
    @$job{qw(pid rd buf)} = ($pid, $rd, '');
    $self->{workers}{$pid} = $job;
    $self->watch_read($rd, sub { $self->_worker_read($job) });
    $job->{timer} = $self->timer($left, sub {
        return if $job->{finished};
        $job->{finished} = 1;
        kill 'KILL', $job->{pid};
        $self->_retire($job);
        $self->_drain;
        _guard($job->{cb}, undef, "timed out after $job->{timeout}s");
    });
}

sub _worker_read {
    my ($self, $job) = @_;
    return if $job->{finished};
    my $n = sysread $job->{rd}, my $chunk, 65536;
    if (!defined $n) {
        return if $!{EAGAIN} || $!{EWOULDBLOCK} || $!{EINTR};
    }
    elsif ($n > 0) {
        $job->{buf} .= $chunk;
        return if length $job->{buf} <= $self->{max_result};
        $job->{finished} = 1;
        kill 'KILL', $job->{pid};
        $self->_retire($job);
        $self->_drain;
        return _guard($job->{cb}, undef, 'result too large');
    }

    # EOF (or a read error): the child has written all it will.
    $job->{finished} = 1;
    my $buf = $job->{buf};
    $self->_retire($job);
    $self->_drain;
    my $res = eval { JSON::PP->new->allow_nonref->decode($buf) };
    if (ref $res ne 'HASH') {
        return _guard($job->{cb}, undef, 'worker exited without a result');
    }
    return _guard($job->{cb}, undef, $res->{error}) if exists $res->{error};
    return _guard($job->{cb}, $res->{value});
}

sub _retire {
    my ($self, $job) = @_;
    $self->cancel_timer(delete $job->{timer});
    if (my $rd = delete $job->{rd}) {
        $self->unwatch_read($rd);
        close $rd;
    }
    delete $self->{workers}{ $job->{pid} } if $job->{pid};
    delete $job->{buf};
}

sub _fail {
    my ($self, $job, $err) = @_;
    $job->{finished} = 1;
    # Report on the next iteration so a caller never sees its callback run
    # before work() has returned.
    $self->timer(0, sub { $job->{cb}->(undef, $err) });
    return;
}

sub _drain {
    my ($self) = @_;
    while (@{ $self->{queue} } && keys %{ $self->{workers} } < $self->{max_workers}) {
        $self->_start(shift @{ $self->{queue} });
    }
}

1;
