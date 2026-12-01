#!/usr/bin/perl
# Tests for ctrl-exec-cli audit (T-126): the client side of the API's /audit
# (core 0.14.13). Stub APIs are forked one-shot servers returning an /audit
# reply with ok, unsupported and denied hosts; the CLI runs as a subprocess.
use strict;
use warnings;
use Test::More;
use FindBin qw($Bin);
use IO::Socket::INET;
use IO::Socket::UNIX;
use JSON::PP qw(encode_json decode_json);
use File::Temp qw(tempdir);

my $cli = "$Bin/../ctrl-exec-cli";
my $tmp = tempdir(CLEANUP => 1);
$ENV{CTRL_EXEC_CLI_SYSLOG_SOCKET} = "$tmp/no-log.sock";

sub spew { my ($f, $c) = @_; open my $o, '>:raw', $f or die $!; print $o $c; close $o; $f }
sub slurp { open my $i, '<:raw', $_[0] or return ''; local $/; scalar <$i> // '' }

sub serve_one {
    my ($srv, $reply) = @_;
    my $cap = "$tmp/cap-" . int(rand 1e9);
    my $pid = fork // die;
    if (!$pid) {
        alarm 15;
        my $c = $srv->accept or exit 1;
        my $hdr = '';
        while ($hdr !~ /\r\n\r\n/) { sysread($c, my $b, 1) or last; $hdr .= $b }
        my ($len) = $hdr =~ /content-length:\s*(\d+)/i;
        my $body = '';
        while (length($body) < ($len // 0)) { sysread($c, my $b, $len - length $body) or last; $body .= $b }
        spew($cap, $hdr . $body);
        my $r = encode_json($reply);
        print $c "HTTP/1.0 200 OK\r\nContent-Type: application/json\r\n"
               . "Content-Length: " . length($r) . "\r\n\r\n$r";
        close $c;
        exit 0;
    }
    close $srv;
    return ($pid, $cap);
}

sub cli {
    my ($args) = @_;
    system('bash', '-c', "env -u CTRL_EXEC_API_URL -u CTRL_EXEC_API_SOCKET -u CTRL_EXEC_API_CA HOME='$tmp/nohome' "
        . "'$cli' --token tok --username u $args > '$tmp/out' 2> '$tmp/err' < /dev/null");
    return ($? >> 8, slurp("$tmp/out"), slurp("$tmp/err"));
}

sub tcp_srv {
    my $srv = IO::Socket::INET->new(Listen => 1, LocalAddr => '127.0.0.1', LocalPort => 0, ReuseAddr => 1) or die $!;
    return ($srv, $srv->sockport);
}

my $T = JSON::PP::true;
my $F = JSON::PP::false;
my $AUDIT = {
    ok => $T,
    results => [
        { host => 'agent-01', status => 'ok', version => '0.14.13', agent_user => 'ctrl-exec-agent',
          executor => $T, executor_available => $T, script_ownership => 'warn',
          scripts => [
            { name => 'backup-db', decision => 'allow', user => 'nobody', caps => [], writable => [],
              nnp => $T, input => 'context', output => 'stored' },
            { name => 'deploy-cert', decision => 'allow', user => 'root', caps => ['CAP_CHOWN'],
              writable => ['/etc/ssl'], nnp => $F, input => 'context', output => 'stored' },
            { name => 'netop', decision => 'allow', user => 'svc', caps => ['CAP_NET_ADMIN'],
              writable => [], nnp => $T, input => 'none', output => 'stored' },
            { name => 'stray', decision => 'deny', reason => 'not-in-script-dirs' },
          ] },
        { host => 'agent-02', status => 'unsupported',
          error => 'the agent has no /audit endpoint (older than 0.14.13)' },
        { host => 'agent-03', status => 'denied', error => 'auth hook denied action audit' },
        { host => 'agent-04', status => 'ok', version => '0.14.13', agent_user => 'ctrl-exec-agent',
          executor => $F, executor_available => $F, script_ownership => 'warn',
          scripts => [ { name => 'plain', decision => 'allow', user => 'ctrl-exec-agent',
                         caps => [], writable => [], nnp => undef, input => 'none', output => 'stored' } ] },
    ],
    summary => {
        hosts => 4, ok => 2, unsupported => ['agent-02'], denied => ['agent-03'], error => [],
        scripts => 5, allowed => 4,
        root => [ { host => 'agent-01', script => 'deploy-cert', caps => ['CAP_CHOWN'] } ],
        caps => [ { host => 'agent-01', script => 'netop', user => 'svc', caps => ['CAP_NET_ADMIN'] } ],
        no_executor => ['agent-04'],
    },
};

# --- all hosts: GET /audit, text table and summary --------------------------------
{
    my ($srv, $port) = tcp_srv();
    my ($pid, $cap) = serve_one($srv, $AUDIT);
    my ($rc, $out, $err) = cli("--url http://127.0.0.1:$port audit");
    waitpid $pid, 0;
    like(slurp($cap), qr{\AGET /audit HTTP/1\.[01]\r\n}, 'no host: GET /audit');
    is($rc, 1, 'a denied host: exit 1') or diag $err;
    like($out, qr/^HOST\s+SCRIPT\s+USER\s+CAPS\s+WRITABLE\s+NNP\s+INPUT\s+OUTPUT$/m, 'table header');
    like($out, qr/^agent-01\s+backup-db\s+nobody\s+-\s+any\s+yes\s+context\s+stored$/m, 'row: nobody, any, nnp yes');
    like($out, qr{^agent-01\s+deploy-cert\s+root\s+CAP_CHOWN\s+/etc/ssl\s+no\s+context\s+stored$}m, 'row: root with caps');
    like($out, qr/^agent-01\s+stray\s+DENY not-in-script-dirs$/m, 'row: DENY and reason');
    like($out, qr/^agent-04\s+plain\s+ctrl-exec-agent\s+-\s+any\s+-\s+none\s+stored$/m, 'row: no executor, nnp -');
    like($out, qr/^agent-02\s+\(unsupported: the agent has no \/audit endpoint/m, 'unsupported host listed');
    like($out, qr/^agent-03\s+\(denied: auth hook denied action audit\)$/m, 'denied host listed');
    like($out, qr/agent-01: version 0\.14\.13, agent user ctrl-exec-agent, executor in use, script_ownership warn/, 'agent line');
    like($out, qr/agent-04: .*no executor: every script runs as ctrl-exec-agent, profiles not applied/, 'no-executor agent line');
    like($out, qr/4 host\(s\): 2 audited, 1 without \/audit, 1 denied, 0 failed; 5 script\(s\), 4 runnable\./, 'counts');
    like($out, qr/Runs as root: 1\n\s+agent-01\s+deploy-cert\s+caps CAP_CHOWN/, 'root entries');
    like($out, qr/Keeps capabilities \(not root\): 1\n\s+agent-01\s+netop\s+svc\s+caps CAP_NET_ADMIN/, 'capability entries');
    like($out, qr/Hosts without an executor: 1\n\s+agent-04/, 'hosts without an executor');
    like($out, qr/^Unsupported hosts: agent-02$/m, 'unsupported summary');
    like($out, qr/^Denied hosts: agent-03$/m, 'denied summary');
}

# --- named hosts: POST /audit with hosts, username, token; --json is the API's object
{
    my ($srv, $port) = tcp_srv();
    my ($pid, $cap) = serve_one($srv, $AUDIT);
    my ($rc, $out) = cli("--url http://127.0.0.1:$port audit agent-01 agent-02 --json");
    waitpid $pid, 0;
    my ($head, $body) = split /\r\n\r\n/, slurp($cap), 2;
    like($head, qr{\APOST /audit HTTP/1\.[01]\r\n}, 'hosts: POST /audit');
    is_deeply(decode_json($body), { hosts => ['agent-01', 'agent-02'], username => 'u', token => 'tok' },
        'body: hosts, username, token');
    my $j = eval { decode_json($out) };
    ok($j, '--json: valid JSON') or diag $out;
    is_deeply($j->{summary}{unsupported}, ['agent-02'], '--json: the API object, summary intact');
    is(scalar @{ $j->{results} }, 4, '--json: results intact');
    is($rc, 1, '--json: exit code as in text');
}

# --- global --json before the command, over --socket ------------------------------
{
    my $sock = "$tmp/api.sock";
    my $srv  = IO::Socket::UNIX->new(Local => $sock, Type => SOCK_STREAM, Listen => 1) or die $!;
    my ($pid, $cap) = serve_one($srv, $AUDIT);
    my ($rc, $out) = cli("--socket '$sock' --json audit");
    waitpid $pid, 0;
    like(slurp($cap), qr{\AGET /audit HTTP/1\.0\r\n}, '--socket: GET /audit');
    ok(eval { decode_json($out) }, 'global --json honoured');
}

# --- clean fleet incl. an unsupported host: exit 0 ---------------------------------
{
    my $ok = { ok => $T,
        results => [ $AUDIT->{results}[0], $AUDIT->{results}[1] ],
        summary => { hosts => 2, ok => 1, unsupported => ['agent-02'], denied => [], error => [],
                     scripts => 4, allowed => 3, root => [], caps => [], no_executor => [] } };
    my ($srv, $port) = tcp_srv();
    my ($pid) = serve_one($srv, $ok);
    my ($rc, $out, $err) = cli("--url http://127.0.0.1:$port audit");
    waitpid $pid, 0;
    is($rc, 0, 'unsupported alone: exit 0') or diag $err;
    like($out, qr/Runs as root: 0/, 'no root entries: 0');
}

# --- unreachable host: exit 1 -------------------------------------------------------
{
    my $bad = { ok => $T, results => [ { host => 'h', status => 'error', error => 'connect timeout' } ],
                summary => { hosts => 1, ok => 0, unsupported => [], denied => [], error => ['h'],
                             scripts => 0, allowed => 0, root => [], caps => [], no_executor => [] } };
    my ($srv, $port) = tcp_srv();
    my ($pid) = serve_one($srv, $bad);
    my ($rc, $out) = cli("--url http://127.0.0.1:$port audit");
    waitpid $pid, 0;
    is($rc, 1, 'unreachable host: exit 1');
    like($out, qr/^h\s+\(error: connect timeout\)$/m, 'error host listed');
}

# --- API error ------------------------------------------------------------
{
    my ($srv, $port) = tcp_srv();
    my ($pid) = serve_one($srv, { ok => $F, error => 'auth denied' });
    my ($rc, undef, $err) = cli("--url http://127.0.0.1:$port audit");
    waitpid $pid, 0;
    isnt($rc, 0, 'ok false: nonzero exit');
    like($err, qr/Error: auth denied/, 'ok false: error shown');
}

done_testing;
