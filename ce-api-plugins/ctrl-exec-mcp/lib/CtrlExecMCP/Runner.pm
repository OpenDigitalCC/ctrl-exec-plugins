package CtrlExecMCP::Runner;

use strict;
use warnings;
use JSON::PP ();
use Time::HiRes ();
use CtrlExecMCP::Validate ();

# Executes an MCP tools/call against the ctrl-exec API. It resolves the tool to
# its script and target hosts (via the shared catalogue), renders the named
# arguments into the script's positional argv, dispatches asynchronously
# (POST /run with async), polls GET /status until the run completes, and shapes
# the per-host outcome into an MCP tool result.
#
# Dispatching async means a long-running script is not bound by the API read
# timeout: the bridge holds the MCP call open and polls while the agent runs
# the job detached.

sub new {
    my ($class, %opts) = @_;
    die "catalog required" unless $opts{catalog};
    die "api required"     unless $opts{api};
    return bless {
        catalog       => $opts{catalog},
        api           => $opts{api},
        poll_interval => $opts{poll_interval} // 2,
        timeout       => $opts{timeout}       // 300,
        # injectable clock/sleep so the poll loop is testable without waiting
        sleeper       => $opts{sleeper} // sub { Time::HiRes::sleep($_[0]) },
        now           => $opts{now}     // sub { time },
    }, $class;
}

# Returns an MCP tool result: { content => [...], isError, structuredContent }.
# Argument/host errors die and are surfaced as an isError result by the server.
sub call {
    my ($self, $name, $args) = @_;
    my $plan = $self->_plan($name, $args);
    return $plan->{result} if $plan->{result};

    my ($failed, $reqid) = _dispatched($self->{api}->run(%{ $plan->{run} }));
    return $failed if $failed;

    my $record = $self->_poll($reqid);
    return _shape_result($record, $reqid);
}

# The same call for an event-loop transport, which supplies in $ctx:
#   io    => sub { my ($code, $cb) = @_ }   run a blocking API call off the loop;
#                                           $cb->($value) or $cb->(undef, $error)
#   timer => sub { my ($secs, $cb) = @_ }   call $cb after $secs
#   progress => sub { my (%p) = @_ }        optional: called while polling with
#                                           done (hosts finished), total and
#                                           reqid, each time done goes up (the
#                                           first poll reports, from 0)
# $done->($result) receives the MCP tool result, or $done->(undef, $error) when
# the call dies (an unknown tool) - the same outcomes as call(). A failed or
# timed-out API call is treated like an HTTP failure from the API.
sub call_async {
    my ($self, $name, $args, $ctx, $done) = @_;
    my $plan = eval { $self->_plan($name, $args) };
    return $done->(undef, $@) unless $plan;
    return $done->($plan->{result}) if $plan->{result};

    my $api = $self->{api};
    my $run = $plan->{run};
    $ctx->{io}->(sub { _bare($api->run(%$run)) }, sub {
        my ($sub, $err) = @_;
        my ($failed, $reqid) = _dispatched($sub // _io_failure($err));
        return $done->($failed) if $failed;
        my $deadline = $self->{now}->() + $self->{timeout};
        $self->_poll_step($reqid, $deadline, $ctx, $done, -1);
    });
}

# Validate and resolve a call: { result => $error_result } when the arguments
# are rejected, else { run => { hosts, script, args } } for the API. Dies on an
# unknown tool.
sub _plan {
    my ($self, $name, $args) = @_;
    my $tool = $self->{catalog}->tool($name) or die "unknown tool: $name\n";

    # Validate the call arguments against the tool before dispatching anything,
    # so bad input fails fast with a message the model can act on.
    my @errors = _validate_args($tool, $args);
    return { result => _error_result("Invalid arguments for $name: " . join('; ', @errors)) }
        if @errors;

    my $hosts    = _resolve_hosts($tool, $args);
    my $run_args = defined $tool->{argv}
        ? _render_argv($tool->{argv}, $args, _defaults($tool))
        : _generic_args($args);

    return { run => { hosts => $hosts, script => $tool->{script}, args => $run_args } };
}

# From the dispatch response: (error result) or (undef, reqid).
sub _dispatched {
    my ($sub) = @_;
    unless ($sub->{ok}) {
        return _error_result(
            "dispatch failed (HTTP $sub->{status})" .
            (ref $sub->{data} eq 'HASH' && $sub->{data}{error} ? ": $sub->{data}{error}" : ''));
    }
    my $reqid = ref $sub->{data} eq 'HASH' ? $sub->{data}{reqid} : undef;
    return _error_result('dispatch returned no reqid') unless defined $reqid;
    return (undef, $reqid);
}

# --- argument validation ---

# Returns a list of human-readable problems with the call arguments (empty when
# valid): the requested hosts must be a subset of the tool's hosts, and the
# named arguments must satisfy the tool's schema (or, for an untyped tool, the
# positional `args` must be an array).
sub _validate_args {
    my ($tool, $args) = @_;
    my @e;

    my $req = $args->{hosts};
    if (defined $req) {
        if (ref $req ne 'ARRAY') {
            push @e, 'hosts must be an array';
        }
        else {
            my %ok = map { $_ => 1 } @{ $tool->{hosts} || [] };
            my @bad = grep { !$ok{$_} } @$req;
            push @e, 'hosts not available for this tool: ' . join(', ', @bad) if @bad;
        }
    }

    if (ref $tool->{schema} eq 'HASH' && ref $tool->{schema}{arguments} eq 'HASH') {
        my %named = %$args;
        delete $named{hosts};          # bridge-injected, not part of the script schema
        push @e, @{ CtrlExecMCP::Validate::check($tool->{schema}{arguments}, \%named) };
    }
    elsif (exists $args->{args} && ref $args->{args} ne 'ARRAY') {
        push @e, 'args must be an array of strings';
    }

    return @e;
}

# --- host resolution (arguments already validated) ---

sub _resolve_hosts {
    my ($tool, $args) = @_;
    my $req = $args->{hosts};
    return $tool->{hosts} || [] if !defined $req || (ref $req eq 'ARRAY' && !@$req);
    return $req;
}

# --- argv rendering (named MCP arguments -> positional /run args) ---

sub _defaults {
    my ($tool) = @_;
    my $props = eval { $tool->{schema}{arguments}{properties} };
    return {} unless ref $props eq 'HASH';
    my %d;
    for my $p (keys %$props) {
        $d{$p} = $props->{$p}{default} if ref $props->{$p} eq 'HASH' && exists $props->{$p}{default};
    }
    return \%d;
}

sub _render_argv {
    my ($argv, $args, $defaults) = @_;
    $defaults //= {};
    my @out;
    for my $tok (@$argv) {
        if (!ref $tok) { push @out, "$tok"; next; }      # literal
        next unless ref $tok eq 'HASH';
        my $name = $tok->{arg};
        next unless defined $name;

        my $val = exists $args->{$name}     ? $args->{$name}
                : exists $defaults->{$name} ? $defaults->{$name}
                : undef;

        if (defined $tok->{flag}) {
            if (_is_boolish($val)) {
                push @out, $tok->{flag} if _is_true($val);   # boolean flag
            }
            elsif (defined $val) {
                push @out, $tok->{flag}, "$val";              # flag + value
            }
            next;
        }
        if ($tok->{repeat} && ref $val eq 'ARRAY') {
            push @out, map { "$_" } @$val;
            next;
        }
        push @out, "$val" if defined $val;
    }
    return \@out;
}

sub _generic_args {
    my ($args) = @_;
    my $a = $args->{args};
    return ref $a eq 'ARRAY' ? [ map { "$_" } @$a ] : [];
}

sub _is_boolish {
    my ($v) = @_;
    return 1 if ref $v && (ref $v eq 'JSON::PP::Boolean');
    return 0;
}

sub _is_true { my ($v) = @_; return $v ? 1 : 0 }

# --- polling ---

sub _poll {
    my ($self, $reqid) = @_;
    my $deadline = $self->{now}->() + $self->{timeout};
    while (1) {
        my $st  = $self->{api}->status($reqid);
        my $rec = $st->{ok} ? $st->{data} : undef;
        return $rec if ref $rec eq 'HASH' && $rec->{complete};
        return $rec if $self->{now}->() >= $deadline;
        $self->{sleeper}->($self->{poll_interval});
    }
}

# One loop-driven poll: fetch the status off the loop, then finish or arm a
# timer for the next poll. The same stopping rule as _poll. $seen is the
# finished-host count last reported as progress (-1 before the first).
sub _poll_step {
    my ($self, $reqid, $deadline, $ctx, $done, $seen) = @_;
    my $api = $self->{api};
    $ctx->{io}->(sub { _bare($api->status($reqid)) }, sub {
        my ($st) = @_;
        my $rec = ($st && $st->{ok}) ? $st->{data} : undef;
        $seen = _report_progress($ctx, $reqid, $rec, $seen);
        return $done->(_shape_result($rec, $reqid))
            if (ref $rec eq 'HASH' && $rec->{complete})
            || $self->{now}->() >= $deadline;
        $ctx->{timer}->($self->{poll_interval}, sub {
            $self->_poll_step($reqid, $deadline, $ctx, $done, $seen);
        });
    });
}

# Report per-host progress (hosts finished out of hosts targeted) when the
# transport asked for it and the count has gone up; returns the count reported.
# A host is finished once its status is final (done, busy, error, expired).
sub _report_progress {
    my ($ctx, $reqid, $rec, $seen) = @_;
    return $seen unless $ctx->{progress} && ref $rec eq 'HASH' && ref $rec->{hosts} eq 'HASH';
    my $hosts = $rec->{hosts};
    my $total = scalar keys %$hosts;
    my $done  = grep {
        my $st = ref $hosts->{$_} eq 'HASH' ? ($hosts->{$_}{status} // '') : '';
        $st eq 'done' || $st eq 'busy' || $st eq 'error' || $st eq 'expired';
    } keys %$hosts;
    return $seen unless $done > $seen;
    $ctx->{progress}->(done => $done, total => $total, reqid => $reqid);
    return $done;
}

# An API response without the raw HTTP::Tiny response, for passing back from a
# worker process.
sub _bare {
    my ($r) = @_;
    return $r unless ref $r eq 'HASH';
    my %c = %$r;
    delete $c{raw};
    return \%c;
}

# A worker that failed or timed out, shaped like an HTTP::Tiny transport
# failure (status 599) with the reason as the error.
sub _io_failure {
    my ($err) = @_;
    $err //= 'API call failed';
    chomp $err;
    return { ok => 0, status => 599, data => { error => "ctrl-exec API call: $err" } };
}

# --- result shaping ---

sub _text { return { type => 'text', text => $_[0] } }

sub _error_result {
    my ($msg) = @_;
    return { content => [ _text($msg) ], isError => JSON::PP::true };
}

sub _shape_result {
    my ($record, $reqid) = @_;
    unless (ref $record eq 'HASH' && ref $record->{hosts} eq 'HASH') {
        return _error_result(
            "No result for request $reqid (timed out before any host completed).");
    }

    my $hosts    = $record->{hosts};
    my $complete = $record->{complete} ? 1 : 0;
    my $success  = 0;
    my @lines    = ("Request $reqid" . ($complete ? '' : ' (incomplete - timed out while polling)'));

    for my $h (sort keys %$hosts) {
        my $e  = $hosts->{$h};
        my $st = $e->{status} // 'unknown';
        if ($st eq 'done') {
            my $exit = $e->{exit} // -1;
            $success++ if $exit == 0;
            push @lines, "[$h] done (exit $exit)";
            push @lines, $e->{stdout}
                if defined $e->{stdout} && $e->{stdout} =~ /\S/;
            push @lines, "stderr: $e->{stderr}"
                if defined $e->{stderr} && $e->{stderr} =~ /\S/;
        }
        elsif ($st eq 'busy' || $st eq 'error' || $st eq 'expired') {
            push @lines, "[$h] $st" . (defined $e->{error} ? ": $e->{error}" : '');
        }
        else {
            push @lines, "[$h] $st" . ($complete ? '' : ' (still running)');
        }
    }

    my $is_error = (!$complete || $success == 0) ? JSON::PP::true : JSON::PP::false;
    return {
        content           => [ _text(join "\n", @lines) ],
        isError           => $is_error,
        structuredContent => {
            reqid    => $reqid,
            complete => ($complete ? JSON::PP::true : JSON::PP::false),
            hosts    => $hosts,
        },
    };
}

1;
