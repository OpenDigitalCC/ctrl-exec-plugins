package FakeCtrlExecApi;

use strict;
use warnings;
use IO::Socket::INET;
use POSIX ();
use Time::HiRes ();
use JSON::PP qw(encode_json decode_json);

# A fake ctrl-exec-api for the bridge's socket-level tests, on an ephemeral
# 127.0.0.1 port. It runs in its own process group and forks one child per
# connection (at most 16 at once), so a deliberately slow answer does not hold
# up the others. State that must be shared between children lives in files
# under the test's directory, and every request is logged there.
#
#   POST /discovery  hosts by token: tok-a -> web-01..03 running slow, fast,
#                    hang, multi; tok-b -> web-09 running other. A file
#                    extra-<token> adds the script named in it to every host.
#   POST /run        202 { reqid }; the reqid encodes script, start time and
#                    hosts, so /status is stateless. Script "hang" never
#                    answers (the child sleeps 30 s).
#   GET /status/ID   slow: complete 3 s after the run; fast: at once;
#                    multi: host n of the run is done n seconds after the run.
#
# Log lines (api.log): "<epoch> <METHOD> <path> token=<t> script=<s>".

our $SLOW = 3;

sub start {
    my ($class, %o) = @_;
    my $dir = $o{dir} or die 'dir required';
    my $l = IO::Socket::INET->new(
        LocalAddr => '127.0.0.1', LocalPort => 0, Listen => 32,
        ReuseAddr => 1, Proto => 'tcp',
    ) or die "fake api: cannot listen: $!";
    my $port = $l->sockport;

    my $pid = fork;
    die "fork: $!" unless defined $pid;
    if ($pid == 0) {
        setpgrp(0, 0);
        my %kids;
        while (1) {
            while ((my $k = waitpid(-1, POSIX::WNOHANG())) > 0) {
                delete $kids{$k};
            }
            my $c = $l->accept or next;
            while (keys %kids >= 16) {
                my $k = waitpid(-1, 0);
                last if $k <= 0;
                delete $kids{$k};
            }
            my $kid = fork;
            if (!defined $kid) { close $c; next }
            if ($kid == 0) {
                close $l;
                eval { _serve($c, $dir) };
                POSIX::_exit(0);
            }
            $kids{$kid} = 1;
            close $c;
        }
    }
    close $l;
    return bless { pid => $pid, port => $port, dir => $dir, owner => $$,
                   url => "http://127.0.0.1:$port", log => "$dir/api.log" }, __PACKAGE__;
}

sub url { $_[0]{url} }

sub stop {
    my ($self) = @_;
    return unless $self->{pid};
    kill 'KILL', -$self->{pid};
    kill 'KILL', $self->{pid};
    waitpid $self->{pid}, 0;
    delete $self->{pid};
}

sub DESTROY { $_[0]->stop if $_[0]{pid} && $$ == ($_[0]{owner} // $$) }

# The logged requests, as [ epoch, method, path, token, script ].
sub requests {
    my ($self) = @_;
    open my $fh, '<', $self->{log} or return [];
    my @r;
    while (my $line = <$fh>) {
        chomp $line;
        my ($t, $m, $p, $tok, $s) = split / /, $line;
        $tok =~ s/^token=// if defined $tok;
        $s   =~ s/^script=// if defined $s;
        push @r, [ $t, $m, $p, $tok, $s ];
    }
    return \@r;
}

# Wait (polling, up to $timeout s) until a logged request satisfies $pred.
sub wait_for {
    my ($self, $pred, $timeout) = @_;
    my $until = Time::HiRes::time() + ($timeout // 5);
    while (Time::HiRes::time() < $until) {
        my @hit = grep { $pred->($_) } @{ $self->requests };
        return $hit[0] if @hit;
        Time::HiRes::sleep(0.05);
    }
    return undef;
}

# --- serving one connection (in a child) ---

sub _serve {
    my ($c, $dir) = @_;
    local $SIG{ALRM} = sub { POSIX::_exit(0) };
    alarm 40;
    my $line = <$c> // return;
    my ($method, $path) = split /\s+/, $line;
    my %h;
    while (my $hl = <$c>) {
        $hl =~ s/\r?\n\z//;
        last if $hl eq '';
        $h{ lc $1 } = $2 if $hl =~ /^([^:]+):\s*(.*)$/;
    }
    my $body = '';
    read $c, $body, $h{'content-length'} if $h{'content-length'};
    my $req = eval { decode_json($body) } || {};
    my $token  = $req->{token} // '-';
    my $script = $req->{script} // '-';
    if ($path =~ m{^/status/([^-]+)-}) { $script = $1 }

    _log($dir, sprintf '%.3f %s %s token=%s script=%s',
        Time::HiRes::time(), $method, $path, $token, $script);

    my ($code, $out) = (404, { error => 'not found' });
    if ($method eq 'POST' && $path eq '/discovery') {
        ($code, $out) = (200, { hosts => _hosts($dir, $token) });
    }
    elsif ($method eq 'POST' && $path eq '/run') {
        if ($script eq 'hang') {
            sleep 30;
            POSIX::_exit(0);
        }
        my $hosts = ref $req->{hosts} eq 'ARRAY' ? $req->{hosts} : [];
        my $reqid = sprintf '%s-%.3f-%s', $script, Time::HiRes::time(), join(',', @$hosts);
        ($code, $out) = (202, { ok => JSON::PP::true, async => JSON::PP::true, reqid => $reqid });
    }
    elsif ($method eq 'GET' && $path =~ m{^/status/([^-]+)-([\d.]+)-(.*)$}) {
        ($code, $out) = (200, _status($1, $2, [ split /,/, $3 ]));
    }

    my $json = encode_json($out);
    print $c "HTTP/1.1 $code X\r\nContent-Type: application/json\r\n"
           . "Content-Length: " . length($json) . "\r\nConnection: close\r\n\r\n$json";
    close $c;
}

sub _hosts {
    my ($dir, $token) = @_;
    my (@names, @scripts);
    if ($token eq 'tok-a') {
        @names   = qw(web-01 web-02 web-03);
        @scripts = qw(slow fast hang multi);
    }
    elsif ($token eq 'tok-b') {
        @names   = qw(web-09);
        @scripts = qw(other);
    }
    if (open my $fh, '<', "$dir/extra-$token") {
        my $extra = <$fh>;
        chomp $extra if defined $extra;
        push @scripts, $extra if defined $extra && length $extra;
    }
    return { map { $_ => { status => 'ok', scripts => [ map { { name => $_ } } @scripts ] } } @names };
}

sub _status {
    my ($script, $start, $hosts) = @_;
    my $elapsed = Time::HiRes::time() - $start;
    my %rec;
    my $all = 1;
    my $n = 0;
    for my $h (@$hosts) {
        $n++;
        my $done = $script eq 'fast'  ? 1
                 : $script eq 'slow'  ? $elapsed >= $SLOW
                 : $script eq 'multi' ? $elapsed >= $n
                 : 1;
        $all &&= $done;
        $rec{$h} = $done
            ? { status => 'done', exit => 0, stdout => "ok $script on $h\n", stderr => '' }
            : { status => 'running' };
    }
    return { complete => ($all ? JSON::PP::true : JSON::PP::false), hosts => \%rec };
}

sub _log {
    my ($dir, $line) = @_;
    open my $fh, '>>', "$dir/api.log" or return;
    syswrite $fh, "$line\n";
    close $fh;
}

1;
