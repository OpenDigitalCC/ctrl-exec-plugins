#!/bin/bash
# Test suite for the openwrt plugin. Run: bash test/run.sh
#
# Host-side: the four agent scripts run under the host's POSIX sh (dash where
# /bin/sh is dash, and busybox ash too when busybox is installed) against STUB
# ubus, uci, ip, logread and fw4 on PATH and stub init scripts under the
# test-only OWRT_ROOT prefix (and under busybox ash, busybox awk too).
# Covers each script's output, missing sources,
# argument refusal (service names, actions, --lines bounds, --grep with
# regular-expression characters taken literally), the schema sidecars against
# the scripts' argv, and install.sh in a temp root. The openwrt-network-*
# scripts run against a stub ubus that answers like rpcd (one pending apply,
# confirm/rollback by session id, its exit codes): call order, refusals,
# staging and apply failures, preview = applied changes.
# The same scripts under real busybox on OpenWrt: test/container.sh.
# Needs bash and python3 (schema checks; skipped without it). No network, no
# root.
# shellcheck disable=SC2015,SC2016,SC2001  # A && pass || fail is intended; literal $(id) on purpose
set -u
DIR="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPTS="openwrt-firewall-reload openwrt-clients openwrt-service-restart openwrt-log openwrt-network-show openwrt-network-add openwrt-network-remove openwrt-network-confirm"

PASS=0 FAIL=0 SKIP=0
T="$(mktemp -d "${TMPDIR:-/tmp}/openwrt-test.XXXXXX")" || exit 2
cleanup() { [ -n "${KEEP_TMP:-}" ] && echo "kept: $T" >&2 || rm -rf "$T"; }
trap cleanup EXIT
trap 'exit 130' INT TERM

pass() { echo "  PASS  $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1${2:+ ($2)}"; FAIL=$((FAIL + 1)); }
skip() { echo "  SKIP  $1"; SKIP=$((SKIP + 1)); }
heading() { echo; echo "## $1"; echo; }
expect_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "want '$2', got '$3'"; fi; }
expect_has() { if grep -qF -- "$3" <<< "$2"; then pass "$1"; else fail "$1" "missing '$3'"; fi; }
expect_lacks() { if grep -qF -- "$3" <<< "$2"; then fail "$1" "unexpected '$3'"; else pass "$1"; fi; }

echo "# Test report: openwrt (ce-agent-plugins)"
echo "Generated: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"

# --- stubs -----------------------------------------------------------------
# Each stub logs its argv to $STUB_LOG and answers from files under $T/data,
# so a test changes the router's state by writing those files.
B="$T/bin"
R="$T/root"
D="$T/data"
mkdir -p "$B" "$R/etc/init.d" "$R/tmp" "$D"
export STUB_LOG="$T/stub.log" STUB_DATA="$D"
: > "$STUB_LOG"

# uci: "get KEY" from data/uci.KEY, or (config.section) from the export
# file; "export CONFIG" from data/uci.export.CONFIG
cat > "$B/uci" <<'EOF'
#!/bin/sh
echo "uci $*" >> "$STUB_LOG"
[ "$1" = -q ] && shift
case "$1" in
    export) [ -f "$STUB_DATA/uci.export.$2" ] || exit 1; cat "$STUB_DATA/uci.export.$2" ;;
    get)
        [ -f "$STUB_DATA/uci.$2" ] && { cat "$STUB_DATA/uci.$2"; exit 0; }
        c="${2%%.*}" s="${2#*.}"
        case "$s" in *.*) exit 1 ;; esac
        [ -f "$STUB_DATA/uci.export.$c" ] || exit 1
        awk -v s="$s" '$1 == "config" { n = $3; gsub(/\047/, "", n); if (n == s) { print $2; f = 1; exit } } END { exit !f }' "$STUB_DATA/uci.export.$c" ;;
    *) exit 1 ;;
esac
EOF
# ubus: hostapd answers from data/ubus.OBJ.METHOD; session and uci behave
# like rpcd's: one pending apply (data/rpcd.pending holds its session id),
# confirm/rollback by that id only, exit 250 (denied) / 251 (no data) /
# 4 (not found, rpcd down: data/rpcd.down). data/fail.stage.N fails the Nth
# staged change, data/fail.apply the apply, data/fail.session the session.
cat > "$B/ubus" <<'EOF'
#!/bin/sh
echo "ubus $*" >> "$STUB_LOG"
P="$STUB_DATA/rpcd.pending"
sid_of() { printf '%s' "$1" | sed -n 's/.*"ubus_rpc_session":"\([0-9a-f]*\)".*/\1/p'; }
case "$1" in
    list) [ -f "$STUB_DATA/ubus.list" ] && cat "$STUB_DATA/ubus.list"; exit 0 ;;
    call) ;;
    *) exit 1 ;;
esac
case "$2" in
    session|uci) [ -f "$STUB_DATA/rpcd.down" ] && exit 4 ;;
esac
case "$2.$3" in
    session.create)
        [ -f "$STUB_DATA/fail.session" ] && exit 4
        echo '{ "ubus_rpc_session": "0123456789abcdef0123456789abcdef", "timeout": 360 }' ;;
    session.grant|session.destroy) ;;
    uci.add|uci.set|uci.delete)
        n=$(($(cat "$STUB_DATA/stage.n" 2> /dev/null || echo 0) + 1))
        echo "$n" > "$STUB_DATA/stage.n"
        [ -f "$STUB_DATA/fail.stage.$n" ] && exit 2
        echo "$3 $4" >> "$STUB_DATA/staged" ;;
    uci.apply)
        [ -f "$STUB_DATA/fail.apply" ] && exit 2
        [ -f "$P" ] && exit 250
        sid_of "$4" > "$P" ;;
    uci.confirm|uci.rollback)
        [ -f "$P" ] || exit 251
        [ "$(sid_of "$4")" = "$(cat "$P")" ] || exit 250
        rm -f "$P"
        [ "$3" = rollback ] && touch "$STUB_DATA/rolledback" ;;
    *) f="$STUB_DATA/ubus.$2.$3"; [ -f "$f" ] || exit 4; cat "$f" ;;
esac
exit 0
EOF
cat > "$B/ip" <<'EOF'
#!/bin/sh
echo "ip $*" >> "$STUB_LOG"
[ -f "$STUB_DATA/ip.fail" ] && exit 1
case "$*" in
    "addr show"|"-4 addr show") [ -f "$STUB_DATA/ip.addr" ] && cat "$STUB_DATA/ip.addr" ;;
    "-4 route show") [ -f "$STUB_DATA/ip.route4" ] && cat "$STUB_DATA/ip.route4" ;;
    "-6 route show") [ -f "$STUB_DATA/ip.route6" ] && cat "$STUB_DATA/ip.route6" ;;
    *) [ -f "$STUB_DATA/ip.neigh" ] && cat "$STUB_DATA/ip.neigh" ;;
esac
exit 0
EOF
printf '#!/bin/sh\necho "logger $*" >> "$STUB_LOG"\n' > "$B/logger"
cat > "$B/logread" <<'EOF'
#!/bin/sh
echo "logread $*" >> "$STUB_LOG"
[ -f "$STUB_DATA/logread.fail" ] && { echo "Failed to connect to ubus" >&2; exit 1; }
cat "$STUB_DATA/logread.out"
EOF
printf '#!/bin/sh\nexit 0\n' > "$B/fw4"
# init script stub: logs, fails when data/init.<name>.fail exists
cat > "$T/init-stub" <<'EOF'
#!/bin/sh
n="${0##*/}"
echo "init $n $*" >> "$STUB_LOG"
[ -f "$STUB_DATA/init.$n.fail" ] && { echo "$n: something broke" >&2; exit 3; }
echo "$n $1 done"
exit 0
EOF
for s in firewall dnsmasq network odhcpd; do
    cp "$T/init-stub" "$R/etc/init.d/$s"
    chmod 755 "$R/etc/init.d/$s"
done
printf '#!/bin/sh\nexit 0\n' > "$R/etc/init.d/not-executable"
chmod 644 "$R/etc/init.d/not-executable"
chmod 755 "$B"/*
export PATH="$B:$PATH" OWRT_ROOT="$R"

# The shells to run the scripts under: sh, plus busybox ash when present.
SHELLS=(sh)
command -v busybox > /dev/null 2>&1 && busybox ash -c : 2> /dev/null && SHELLS+=("busybox ash")
# under busybox ash the scripts get busybox awk as well, the router's awk
BBAWK=''
if command -v busybox > /dev/null 2>&1 && busybox awk 'BEGIN { exit 0 }' 2> /dev/null; then
    BBAWK="$T/bbawk"
    mkdir -p "$BBAWK"
    ln -s "$(command -v busybox)" "$BBAWK/awk"
fi


# run SHELL SCRIPT ARGS...: OUT stdout, ERR stderr, RC exit
run() {
    local sh="$1" s="$2"
    shift 2
    local p="$PATH"
    [ "$sh" = "busybox ash" ] && [ -n "$BBAWK" ] && p="$BBAWK:$PATH"
    # shellcheck disable=SC2086  # "busybox ash" is two words on purpose
    OUT="$(PATH="$p" $sh "$DIR/$s.sh" "$@" 2> "$T/err" < /dev/null)"
    RC=$?
    ERR="$(cat "$T/err")"
}
calls() { grep -c "^$1" "$STUB_LOG"; }

# --- static checks ----------------------------------------------------------
heading "Static checks"
for s in $SCRIPTS; do
    f="$DIR/$s.sh"
    [ -x "$f" ] && pass "$s.sh is executable" || fail "$s.sh is executable"
    expect_eq "$s.sh shebang is #!/bin/sh" "#!/bin/sh" "$(head -n 1 "$f")"
    sh -n "$f" && pass "$s.sh parses (sh -n)" || fail "$s.sh parses (sh -n)"
    if grep -v '^[[:space:]]*#' "$f" | grep -nE '(^|[[:space:]])\[\[[[:space:]]|\$\{[A-Za-z_]+//|<<<|\blocal\b|\bdeclare\b|\bsource\b' > "$T/bashisms"; then
        fail "$s.sh has no bashisms" "$(head -n 1 "$T/bashisms")"
    else
        pass "$s.sh has no bashisms"
    fi
    if command -v shellcheck > /dev/null 2>&1; then
        shellcheck -s sh -x -P "$DIR" "$f" > "$T/sc" 2>&1 && pass "$s.sh shellcheck -s sh clean" || fail "$s.sh shellcheck -s sh clean" "$(head -n 3 "$T/sc" | tr '\n' ' ')"
    else
        skip "$s.sh shellcheck (not installed)"
    fi
done
sh -n "$DIR/openwrt-network.lib" && pass "openwrt-network.lib parses (sh -n)" || fail "openwrt-network.lib parses (sh -n)"
if command -v shellcheck > /dev/null 2>&1; then
    shellcheck -s sh "$DIR/openwrt-network.lib" > "$T/sc" 2>&1 && pass "openwrt-network.lib shellcheck -s sh clean" || fail "openwrt-network.lib shellcheck -s sh clean" "$(head -n 3 "$T/sc" | tr '\n' ' ')"
fi
[ ! -x "$DIR/openwrt-network.lib" ] && pass "openwrt-network.lib is not executable (sourced, never run)" || fail "openwrt-network.lib is not executable"
sh -n "$DIR/install.sh" && pass "install.sh parses (sh -n)" || fail "install.sh parses (sh -n)"
if command -v shellcheck > /dev/null 2>&1; then
    shellcheck -s sh "$DIR/install.sh" > "$T/sc" 2>&1 && pass "install.sh shellcheck -s sh clean" || fail "install.sh shellcheck -s sh clean" "$(head -n 3 "$T/sc" | tr '\n' ' ')"
fi

for SH in "${SHELLS[@]}"; do
heading "Usage refusals ($SH)"
for s in $SCRIPTS; do
    run "$SH" "$s"
    expect_eq "$s: no args exits 2" 2 "$RC"
    expect_has "$s: no args prints usage on stderr" "$ERR" "usage:"
    run "$SH" "$s" bogus-subcommand
    [ "$RC" = 2 ] || [ "$s" = openwrt-service-restart ] && pass "$s: unknown subcommand refused" || fail "$s: unknown subcommand refused" "exit $RC"
done

heading "openwrt-firewall-reload ($SH)"
: > "$STUB_LOG"
run "$SH" openwrt-firewall-reload reload
expect_eq "reload exits 0" 0 "$RC"
expect_eq "reload names fw4" "firewall reloaded (fw4)" "$OUT"
expect_eq "init script called once with reload" "init firewall reload" "$(grep '^init' "$STUB_LOG")"
run "$SH" openwrt-firewall-reload reload extra
expect_eq "extra argument refused" 2 "$RC"
touch "$D/init.firewall.fail"
run "$SH" openwrt-firewall-reload reload
expect_eq "failed reload exits 1" 1 "$RC"
expect_has "failed reload says so" "$OUT" "firewall reload failed (fw4, exit 3)"
expect_has "failed reload passes the firewall's message on" "$ERR" "something broke"
rm -f "$D/init.firewall.fail"
mv "$R/etc/init.d/firewall" "$T/fw.save"
run "$SH" openwrt-firewall-reload reload
expect_eq "missing firewall exits 1" 1 "$RC"
expect_has "missing firewall named" "$ERR" "not found"
mv "$T/fw.save" "$R/etc/init.d/firewall"
mv "$B/fw4" "$T/fw4.save"
run "$SH" openwrt-firewall-reload reload
expect_eq "without fw4 it reports fw3" "firewall reloaded (fw3)" "$OUT"
mv "$T/fw4.save" "$B/fw4"

heading "openwrt-service-restart ($SH)"
: > "$STUB_LOG"
run "$SH" openwrt-service-restart dnsmasq
expect_eq "default action is restart" "service dnsmasq: restart ok" "$OUT"
expect_eq "init script got restart" "init dnsmasq restart" "$(grep '^init' "$STUB_LOG")"
for a in reload start stop; do
    run "$SH" openwrt-service-restart odhcpd "$a"
    expect_eq "action $a" "service odhcpd: $a ok" "$OUT"
done
: > "$STUB_LOG"
for bad in '-x' '.hidden' '..' '../network' 'a/b' 'a b' 'dns*' '$(id)' 'x;id' ''; do
    run "$SH" openwrt-service-restart "$bad"
    expect_eq "name '$bad' refused (exit 2)" 2 "$RC"
done
for bad in enable disable status '' 'restart;id' '--force'; do
    run "$SH" openwrt-service-restart dnsmasq "$bad"
    expect_eq "action '$bad' refused (exit 2)" 2 "$RC"
done
expect_eq "no init script ran for any refused argument" 0 "$(calls init)"
run "$SH" openwrt-service-restart dnsmasq restart extra
expect_eq "a third argument is refused" 2 "$RC"
run "$SH" openwrt-service-restart no-such-service
expect_eq "unknown service exits 1" 1 "$RC"
expect_has "unknown service named" "$ERR" "no executable /etc/init.d/no-such-service"
run "$SH" openwrt-service-restart not-executable
expect_eq "non-executable init script exits 1" 1 "$RC"
run "$SH" openwrt-service-restart my_svc.v2-x
expect_eq "a name with . _ - passes the shape check (then not found)" 1 "$RC"
touch "$D/init.network.fail"
run "$SH" openwrt-service-restart network reload
expect_eq "failing init script exits 1" 1 "$RC"
expect_has "failure reported" "$OUT" "service network: reload failed (exit 3)"
rm -f "$D/init.network.fail"

heading "openwrt-log ($SH)"
seq 1 1500 | sed 's/^/Mon Dec  1 10:00:00 2026 daemon.info dnsmasq[1]: line /' > "$D/logread.out"
printf '%s\n' 'kern.warn a.b*c[1] literal' 'kern.warn aXbbbc1 regex would match' 'user.notice (^$) parens' >> "$D/logread.out"
run "$SH" openwrt-log tail
expect_eq "default 100 lines" 100 "$(wc -l <<< "$OUT")"
expect_eq "the tail is the newest line" "user.notice (^$) parens" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-log tail --lines 1000
expect_eq "--lines 1000 gives 1000" 1000 "$(wc -l <<< "$OUT")"
run "$SH" openwrt-log tail --lines 1
expect_eq "--lines 1 gives 1" 1 "$(wc -l <<< "$OUT")"
for bad in 0 1001 -5 abc 1e3 ' 5' 0100 99999; do
    run "$SH" openwrt-log tail --lines "$bad"
    expect_eq "--lines '$bad' refused (exit 2)" 2 "$RC"
done
run "$SH" openwrt-log tail --lines
expect_eq "--lines without a value refused" 2 "$RC"
run "$SH" openwrt-log tail --grep ''
expect_eq "empty --grep refused" 2 "$RC"
run "$SH" openwrt-log tail --grep 'a.b*c[1]'
expect_eq "--grep regex characters are literal (one line)" "kern.warn a.b*c[1] literal" "$OUT"
run "$SH" openwrt-log tail --grep '(^$)'
expect_eq "--grep (^\$) is literal" "user.notice (^$) parens" "$OUT"
run "$SH" openwrt-log tail --grep '-v'
expect_eq "--grep -v is a text, not an option" "" "$OUT"
expect_eq "--grep -v exits 0" 0 "$RC"
run "$SH" openwrt-log tail --grep 'line 14' --lines 3
expect_eq "--grep then tail: last 3 matches" "line 1497|line 1498|line 1499" "$(sed 's/.*: //' <<< "$OUT" | paste -sd '|')"
run "$SH" openwrt-log tail --grep 'nothing matches this'
expect_eq "no match: exit 0" 0 "$RC"
expect_eq "no match: no output" "" "$OUT"
run "$SH" openwrt-log tail --text --lines 2
expect_eq "--text is accepted and changes nothing" "kern.warn aXbbbc1 regex would match|user.notice (^$) parens" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-log tail --json --lines 2 --grep 'a.b*c[1] l'
expect_eq "--json: one object, grep text kept" '{"lines":["kern.warn a.b*c[1] literal"],"count":1,"lines_max":2,"grep":"a.b*c[1] l"}' "$OUT"
run "$SH" openwrt-log tail --lines 3 --json
if command -v python3 > /dev/null 2>&1; then
    expect_eq "--json parses: three lines, newest last" "3 user.notice (^$) parens" "$(python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["count"], d["lines"][-1])' <<< "$OUT" 2>&1)"
fi
printf '%s\n' 'quote " and back\\slash' > "$T/log.extra"
cp "$D/logread.out" "$T/log.save"
cat "$T/log.extra" >> "$D/logread.out"
run "$SH" openwrt-log tail --json --grep 'back\\slash'
expect_eq "--json escapes quote and backslash (also in grep)" '{"lines":["quote \" and back\\\\slash"],"count":1,"lines_max":100,"grep":"back\\\\slash"}' "$OUT"
cp "$T/log.save" "$D/logread.out"
run "$SH" openwrt-log tail --json --grep 'nothing matches this'
expect_eq "--json, no match: an empty list, exit 0" '{"lines":[],"count":0,"lines_max":100,"grep":"nothing matches this"}|0' "$OUT|$RC"
run "$SH" openwrt-log tail --since 1h
expect_eq "unknown option refused" 2 "$RC"
touch "$D/logread.fail"
run "$SH" openwrt-log tail
expect_eq "logread failure exits 1" 1 "$RC"
expect_has "logread failure explained" "$ERR" "logread failed"
rm -f "$D/logread.fail"

heading "openwrt-clients ($SH)"
rm -f "$D"/uci.* "$D"/ubus.* "$D"/ip.* "$R/tmp/dhcp.leases"
run "$SH" openwrt-clients list --json
expect_eq "no sources: exit 0" 0 "$RC"
expect_eq "no sources: empty list, all absent but neigh" '{"clients":[],"sources":{"dhcp":"absent","wifi":"absent","neigh":"ok"}}' "$OUT"
printf '%s\n' \
    '1764590000 AA:BB:CC:00:00:01 192.0.2.10 laptop-01 01:aa:bb:cc:00:00:01' \
    '1764590000 aa:bb:cc:00:00:02 192.0.2.11 * *' \
    '1764590000 aa:bb:cc:00:00:03 192.0.2.12 odd"name\x *' > "$R/tmp/dhcp.leases"
printf '%s\n' hostapd.phy0-ap0 hostapd.phy1-ap0 > "$D/ubus.list"
cat > "$D/ubus.hostapd.phy0-ap0.get_clients" <<'EOF'
{ "freq": 2437, "clients": { "aa:bb:cc:00:00:01": { "auth": true, "assoc": true, "signal": -50 }, "aa:bb:cc:00:00:04": { "auth": true } } }
EOF
echo '{ "status": "ENABLED", "ssid": "example-net", "freq": 2437 }' > "$D/ubus.hostapd.phy0-ap0.get_status"
printf '%s\n' \
    '192.0.2.10 dev br-lan lladdr aa:bb:cc:00:00:01 ref 1 used 0/0/0 probes 1 REACHABLE' \
    '192.0.2.13 dev br-lan lladdr aa:bb:cc:00:00:05 STALE' \
    '192.0.2.99 dev br-lan  FAILED' \
    'fe80::1 dev br-lan lladdr aa:bb:cc:00:00:02 router STALE' > "$D/ip.neigh"
run "$SH" openwrt-clients list --json
expect_eq "clients exit 0" 0 "$RC"
CLIENTS_JSON="$OUT"
if command -v python3 > /dev/null 2>&1; then
    got="$(python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
for c in d["clients"]:
    print("|".join([c["mac"], c.get("ip", "-"), c.get("hostname", "-"), c.get("interface", "-"), c.get("ssid", "-"), ",".join(c["sources"])]))
print("sources", d["sources"]["dhcp"], d["sources"]["wifi"], d["sources"]["neigh"])
' <<< "$OUT" 2>&1)"
    expect_eq "merged by MAC: lease + wifi + neigh" "aa:bb:cc:00:00:01|192.0.2.10|laptop-01|phy0-ap0|example-net|dhcp,wifi,neigh" "$(sed -n 1p <<< "$got")"
    expect_eq "lease hostname '*' left out; neigh adds the interface" "aa:bb:cc:00:00:02|192.0.2.11|-|br-lan|-|dhcp,neigh" "$(sed -n 2p <<< "$got")"
    expect_eq "quote and backslash in a hostname survive JSON" 'aa:bb:cc:00:00:03|192.0.2.12|odd"name\x|-|-|dhcp' "$(sed -n 3p <<< "$got")"
    expect_eq "wifi-only client" "aa:bb:cc:00:00:04|-|-|phy0-ap0|example-net|wifi" "$(sed -n 4p <<< "$got")"
    expect_eq "neigh-only client; FAILED entry without lladdr skipped" "aa:bb:cc:00:00:05|192.0.2.13|-|br-lan|-|neigh" "$(sed -n 5p <<< "$got")"
    expect_eq "five clients (and the sources line)" 6 "$(wc -l <<< "$got")"
    expect_eq "a hostapd object that cannot answer marks wifi failed" "sources ok failed ok" "$(tail -n 1 <<< "$got")"
else
    skip "clients JSON checks (python3 not installed)"
fi
expect_eq "default lease file read when uci has none" 1 "$(grep -c "uci -q get dhcp.@dnsmasq\[0\].leasefile" "$STUB_LOG" | awk '{print ($1 > 0)}')"
run "$SH" openwrt-clients list --text
expect_eq "--text first line" "$(printf 'aa:bb:cc:00:00:01\t192.0.2.10\tlaptop-01\tphy0-ap0\texample-net\tdhcp,wifi,neigh')" "$(sed -n 1p <<< "$OUT")"
expect_eq "--text unknown fields are -" "$(printf 'aa:bb:cc:00:00:04\t-\t-\tphy0-ap0\texample-net\twifi')" "$(sed -n 4p <<< "$OUT")"
CLIENTS_TEXT="$OUT"
run "$SH" openwrt-clients list
expect_eq "default output is text (0.3.15): the same as --text" "$CLIENTS_TEXT" "$OUT"
expect_eq "default output: exit 0" 0 "$RC"
run "$SH" openwrt-clients list --text --json
expect_eq "--json wins over the no-op --text" "$CLIENTS_JSON" "$OUT"
run "$SH" openwrt-clients list --json --text
expect_eq "--json wins in either order" "$CLIENTS_JSON" "$OUT"
run "$SH" openwrt-clients list --bogus
expect_eq "unknown option refused" 2 "$RC"
run "$SH" openwrt-clients list --text extra
expect_eq "extra argument refused" 2 "$RC"
run "$SH" openwrt-clients
expect_has "usage names --json" "$ERR" "list [--json]"
mkdir -p "$R/var"
mv "$R/tmp/dhcp.leases" "$R/var/leases"
echo /var/leases > "$D/uci.dhcp.@dnsmasq[0].leasefile"
run "$SH" openwrt-clients list --text
expect_has "lease file path taken from uci" "$OUT" "laptop-01"
rm -f "$D/uci.dhcp.@dnsmasq[0].leasefile" "$D/ubus.list"
touch "$D/ip.fail"
run "$SH" openwrt-clients list --json
expect_eq "no lease file, no wifi, ip failing: still exit 0" 0 "$RC"
expect_has "sources reported" "$OUT" '"sources":{"dhcp":"absent","wifi":"absent","neigh":"failed"}'
rm -f "$D/ip.fail"
mv "$R/var/leases" "$R/tmp/dhcp.leases"
done

# --- openwrt-network-* -------------------------------------------------------
# net_router: a router with lan on br-lan (eth0), mgmt on eth1, wan on eth2,
# a WireGuard and a PPPoE interface with secrets; rpcd idle; nothing staged.
net_router() {
    rm -rf "$R/sys" "$R/proc" "$R/var"
    rm -f "$D"/uci.export.* "$D"/rpcd.* "$D"/fail.* "$D"/stage.n "$D"/staged "$D"/rolledback "$D"/ip.*
    for d in lo eth0 eth1 eth2 br-lan eth2.300; do mkdir -p "$R/sys/class/net/$d"; done
    ln -s ../../devices/virtual/net/br-lan "$R/sys/class/net/eth0/master"
    mkdir -p "$R/proc/net/vlan" "$R/var/run"
    printf '%s\n' 'VLAN Dev name    | VLAN ID' 'Name-Type: VLAN_NAME_TYPE_RAW_PLUS_VID_NO_PAD' 'eth2.300       | 300  | eth2' > "$R/proc/net/vlan/config"
    cat > "$D/uci.export.network" <<'EOF'
package network

config interface 'loopback'
	option device 'lo'
	option proto 'static'
	option ipaddr '127.0.0.1'
	option netmask '255.0.0.0'

config device
	option name 'br-lan'
	option type 'bridge'
	list ports 'eth0'

config interface 'lan'
	option device 'br-lan'
	option proto 'static'
	option ipaddr '192.0.2.1'
	option netmask '255.255.255.0'

config interface 'mgmt'
	option device 'eth1'
	option proto 'static'
	option ipaddr '198.51.100.10/24'

config interface 'wan'
	option device 'eth2'
	option proto 'pppoe'
	option username 'user-01'
	option password 'SECRET-pppoe'

config interface 'wg0'
	option proto 'wireguard'
	option private_key 'SECRET-wg-key'
	list addresses '10.99.0.1/24'

config wireguard_wg0
	option public_key 'PUB-not-secret-but-named-key'
	option preshared_key 'SECRET-psk'
	option description 'it'\''s a peer'
	list allowed_ips '10.99.0.2/32'

config interface 'old'
	option device 'eth2.300'
	option proto 'static'
	option ipaddr '10.200.0.1/16'
EOF
    cat > "$D/uci.export.dhcp" <<'EOF'
package dhcp

config dnsmasq
	option leasefile '/tmp/dhcp.leases'

config dhcp 'lan'
	option interface 'lan'
	option start '100'
	option limit '150'
	option leasetime '12h'
EOF
    cat > "$D/uci.export.firewall" <<'EOF'
package firewall

config zone
	option name 'lan'
	list network 'lan'
	option input 'ACCEPT'
	option output 'ACCEPT'
	option forward 'ACCEPT'

config zone
	option name 'wan'
	list network 'wan'
	option input 'REJECT'
	option output 'ACCEPT'
	option forward 'REJECT'
	option masq '1'

config forwarding
	option src 'lan'
	option dest 'wan'
EOF
    cat > "$D/ip.addr" <<'EOF'
1: lo: <LOOPBACK,UP,LOWER_UP> mtu 65536 qdisc noqueue state UNKNOWN qlen 1000
    link/loopback 00:00:00:00:00:00 brd 00:00:00:00:00:00
    inet 127.0.0.1/8 scope host lo
2: eth0: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc fq_codel master br-lan state UP qlen 1000
    link/ether aa:bb:cc:00:01:00 brd ff:ff:ff:ff:ff:ff
3: eth1: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc fq_codel state UP qlen 1000
    link/ether aa:bb:cc:00:01:01 brd ff:ff:ff:ff:ff:ff
    inet 198.51.100.10/24 brd 198.51.100.255 scope global eth1
4: eth2: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc fq_codel state UP qlen 1000
    link/ether aa:bb:cc:00:01:02 brd ff:ff:ff:ff:ff:ff
5: br-lan: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue state UP qlen 1000
    link/ether aa:bb:cc:00:01:00 brd ff:ff:ff:ff:ff:ff
    inet 192.0.2.1/24 brd 192.0.2.255 scope global br-lan
    inet6 fe80::a8bb:ccff:fe00:100/64 scope link
6: eth2.300@eth2: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue state UP qlen 1000
    link/ether aa:bb:cc:00:01:02 brd ff:ff:ff:ff:ff:ff
7: pppoe-wan: <POINTOPOINT,UP,LOWER_UP> mtu 1492 qdisc fq_codel state UNKNOWN qlen 3
    link/ppp
    inet 203.0.113.200 peer 203.0.113.254/32 scope global pppoe-wan
EOF
    echo 'default via 203.0.113.254 dev pppoe-wan proto static' > "$D/ip.route4"
    echo 'default from 2001:db8::/48 via fe80::1 dev pppoe-wan metric 512' > "$D/ip.route6"
}
NADD="--name vlan201 --device eth0.201 --address 203.0.113.1/25 --dhcp-start 100 --dhcp-limit 20 --forward wan"
staged() { [ -f "$D/staged" ] && wc -l < "$D/staged" | tr -d ' ' || echo 0; }

for SH in "${SHELLS[@]}"; do
heading "openwrt-network-show ($SH)"
net_router
run "$SH" openwrt-network-show show --json
expect_eq "show exits 0" 0 "$RC"
expect_lacks "no secret value printed (WireGuard key)" "$OUT" "SECRET-wg-key"
expect_lacks "no secret value printed (PPPoE password)" "$OUT" "SECRET-pppoe"
expect_lacks "no secret value printed (preshared key)" "$OUT" "SECRET-psk"
if command -v python3 > /dev/null 2>&1; then
    got="$(python3 -c '
import json, sys
d = json.loads(sys.stdin.read())
n = {s["name"]: s for s in d["config"]["network"]}
print(n["lan"]["options"]["device"], n["lan"]["type"], n["lan"]["anonymous"])
print(n["@device[0]"]["options"]["ports"], n["@device[0]"]["anonymous"])
print(n["wg0"]["options"]["addresses"], "private_key" in n["wg0"]["options"])
print(n["@wireguard_wg0[0]"]["options"]["description"])
print(" ".join(d["left_out"]))
print(d["config"]["firewall"][0]["options"]["network"], d["config"]["dhcp"][1]["name"])
dv = {x["name"]: x for x in d["live"]["devices"]}
print(dv["br-lan"]["bridge_ports"], dv["br-lan"]["addresses"], dv["eth0"]["port_of"], dv["eth0"].get("addresses"))
print(dv["eth2.300"]["vlan_id"], dv["eth2.300"]["vlan_parent"], dv["eth1"]["mac"], dv["eth1"]["mtu"], dv["eth1"]["state"])
print(d["live"]["default_routes"])
print(d["sources"])
' <<< "$OUT" 2>&1)"
    expect_eq "lan interface read" "br-lan interface False" "$(sed -n 1p <<< "$got")"
    expect_eq "a one-item list is a list; anonymous section named @device[0]" "['eth0'] True" "$(sed -n 2p <<< "$got")"
    expect_eq "wg0: list kept, private_key left out" "['10.99.0.1/24'] False" "$(sed -n 3p <<< "$got")"
    expect_eq "a quote in a value survives" "it's a peer" "$(sed -n 4p <<< "$got")"
    expect_eq "secrets named as left out (public_key is not one)" "network.wan.password network.wg0.private_key network.@wireguard_wg0[0].preshared_key" "$(sed -n 5p <<< "$got")"
    expect_eq "firewall and dhcp read" "['lan'] lan" "$(sed -n 6p <<< "$got")"
    expect_eq "bridge ports, addresses, port_of" "['eth0'] ['192.0.2.1/24', 'fe80::a8bb:ccff:fe00:100/64'] br-lan []" "$(sed -n 7p <<< "$got")"
    expect_eq "VLAN device (from /proc/net/vlan/config), mac, mtu, state" "300 eth2 aa:bb:cc:00:01:01 1500 UP" "$(sed -n 8p <<< "$got")"
    expect_eq "default routes, both families" "[{'family': 'ipv4', 'via': '203.0.113.254', 'dev': 'pppoe-wan'}, {'family': 'ipv6', 'via': 'fe80::1', 'dev': 'pppoe-wan'}]" "$(sed -n 9p <<< "$got")"
    expect_eq "sources ok" "{'uci': 'ok', 'ip': 'ok'}" "$(sed -n 10p <<< "$got")"
else
    skip "show JSON checks (python3 not installed)"
fi
run "$SH" openwrt-network-show show --text
expect_has "--text: uci-like option" "$OUT" "network.lan.device='br-lan'"
expect_has "--text: list items" "$OUT" "network.@device[0].ports='eth0'"
expect_has "--text: device line" "$OUT" "device br-lan state=UP mtu=1500 mac=aa:bb:cc:00:01:00 bridge_ports=eth0 addresses=192.0.2.1/24,fe80::a8bb:ccff:fe00:100/64"
expect_has "--text: VLAN line" "$OUT" "device eth2.300 state=UP mtu=1500 mac=aa:bb:cc:00:01:02 vlan=300 on=eth2"
expect_has "--text: route line" "$OUT" "route default ipv4 via=203.0.113.254 dev=pppoe-wan"
expect_has "--text: secret named" "$OUT" "left out (secret): network.wg0.private_key"
expect_lacks "--text: no secret value" "$OUT" "SECRET"
SHOW_TEXT="$OUT"
run "$SH" openwrt-network-show show
expect_eq "default output is text (0.3.15): the same as --text" "$SHOW_TEXT" "$OUT"
run "$SH" openwrt-network-show show --text --json
expect_has "--json wins over the no-op --text" "$OUT" '"sources":{"uci":"ok","ip":"ok"}}'
run "$SH" openwrt-network-show show --bogus
expect_eq "unknown option refused" 2 "$RC"
rm -f "$D/uci.export.firewall"
run "$SH" openwrt-network-show show --json
expect_has "a config uci cannot export: uci failed, the rest still shown" "$OUT" '"sources":{"uci":"failed","ip":"ok"}'
expect_has "  and network still read" "$OUT" '"name":"lan"'

heading "openwrt-network-add: arguments ($SH)"
net_router
: > "$STUB_LOG"
for bad in \
    "--name 1abc" "--name Vlan" "--name abcdefghijklm" "--name a-b" \
    "--device -x" "--device eth0.0" "--device eth0.4095" "--device eth0.1.2" "--device eth0." "--device a;b" \
    "--address 203.0.113.1" "--address 203.0.113.1/31" "--address 203.0.113.1/7" "--address 203.0.113.256/24" \
    "--address 203.0.113.01/24" "--address 203.0.113/24" \
    "--dhcp-start 0" "--dhcp-start x" "--dhcp-leasetime 12x" "--dhcp-leasetime 0h" \
    "--zone abcdefghijkl" "--input allow" "--forward wan,wan" "--forward wan," "--forward vlan201" \
    "--window 9" "--window 601" "--window 060" "--bogus x"; do
    # shellcheck disable=SC2086  # NADD then the bad pair, split into words
    run "$SH" openwrt-network-add add $NADD $bad
    expect_eq "add $bad refused (exit 2)" 2 "$RC"
done
run "$SH" openwrt-network-add add --name vlan201 --device eth0.201 --address 203.0.113.1/25
expect_eq "neither --dhcp-* nor --no-dhcp refused" 2 "$RC"
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD --no-dhcp
expect_eq "--no-dhcp with --dhcp-* refused" 2 "$RC"
run "$SH" openwrt-network-add add --name abcdefghijkl --device eth0.201 --address 203.0.113.1/25 --no-dhcp
expect_eq "a 12-character name needs --zone" 2 "$RC"
run "$SH" openwrt-network-add add --name vlan201 --device eth0.201 --address 203.0.113.1/25 --no-dhcp --forward wan --forward lan
expect_eq "--forward twice refused" 2 "$RC"
expect_eq "no ubus call for any usage error" 0 "$(calls ubus)"

heading "openwrt-network-add: preview and refusals ($SH)"
net_router
: > "$STUB_LOG"
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD --preview
expect_eq "preview exits 10" 10 "$RC"
expect_eq "preview heading" "PREVIEW - nothing changed" "$(head -n 1 <<< "$OUT")"
PREVIEW_LINES="$(tail -n +2 <<< "$OUT")"
expect_has "preview: interface" "$OUT" "uci set network.vlan201.ipaddr='203.0.113.1/25'"
expect_has "preview: marker" "$OUT" "uci set network.vlan201.ce_managed='openwrt-network'"
expect_has "preview: DHCP" "$OUT" "uci set dhcp.vlan201.limit='20'"
expect_has "preview: zone lists the network" "$OUT" "uci add_list firewall.ce_vlan201_zone.network='vlan201'"
expect_has "preview: zone input reject by default" "$OUT" "uci set firewall.ce_vlan201_zone.input='REJECT'"
expect_has "preview: forwarding to wan" "$OUT" "uci set firewall.ce_vlan201_fwd_wan.dest='wan'"
expect_has "preview: DNS rule (input is not accept)" "$OUT" "uci set firewall.ce_vlan201_dns.dest_port='53'"
expect_has "preview: DHCP rule" "$OUT" "uci set firewall.ce_vlan201_dhcp.dest_port='67'"
expect_lacks "preview: no forwarding into the new zone" "$OUT" "dest='vlan201'"
expect_eq "preview made no ubus call at all" 0 "$(calls ubus)"
[ ! -e "$R/var/run/openwrt-network.pending" ] && pass "preview wrote no state" || fail "preview wrote no state"
run "$SH" openwrt-network-add add --name vlan201 --device eth0.201 --address 203.0.113.1/25 --no-dhcp --input accept --zone egress --preview
expect_eq "--no-dhcp --input accept preview exits 10" 10 "$RC"
expect_has "--no-dhcp: ignore 1" "$OUT" "uci set dhcp.vlan201.ignore='1'"
expect_lacks "--input accept: no DNS/DHCP rules" "$OUT" "ce_vlan201_dns"
expect_has "--zone names the zone" "$OUT" "uci set firewall.ce_vlan201_zone.name='egress'"
expect_lacks "no --forward: no forwarding" "$OUT" "forwarding"
run "$SH" openwrt-network-add add --name vlan201 --device eth0.201 --address 203.0.113.1/25 --no-dhcp --input drop --preview
expect_has "--input drop: DNS rule, no DHCP rule" "$OUT$(grep -c ce_vlan201_dhcp <<< "$OUT")" "ce_vlan201_dns"
expect_lacks "--input drop --no-dhcp: no DHCP rule" "$OUT" "ce_vlan201_dhcp"
refused() {
    local what="$1" why="$2"
    shift 2
    run "$SH" openwrt-network-add add "$@"
    expect_eq "$what: refused (exit 3)" 3 "$RC"
    expect_has "$what: reason given" "$ERR" "$why"
}
: > "$STUB_LOG"
refused "device of mgmt (eth1)" "device eth1 is used by network.mgmt (device)" --name vlan201 --device eth1 --address 203.0.113.1/25 --no-dhcp
refused "a bridge port (eth0)" "device eth0 is a bridge port (of br-lan)" --name vlan201 --device eth0 --address 203.0.113.1/25 --no-dhcp
refused "a bridge (br-lan)" "device br-lan is used by network.lan" --name vlan201 --device br-lan --address 203.0.113.1/25 --no-dhcp
refused "a live VLAN (eth2.300)" "device eth2.300 exists already" --name vlan201 --device eth2.300 --address 203.0.113.1/25 --no-dhcp
refused "a missing NIC" "device eth9 does not exist" --name vlan201 --device eth9.201 --address 203.0.113.1/25 --no-dhcp
refused "overlap with mgmt (CIDR ipaddr)" "overlaps network.mgmt (198.51.100.10/24)" --name vlan201 --device eth0.201 --address 198.51.100.129/25 --no-dhcp
refused "overlap with lan (ipaddr + netmask)" "overlaps network.lan (192.0.2.1/24)" --name vlan201 --device eth0.201 --address 192.0.2.65/26 --no-dhcp
refused "a supernet of lan" "overlaps network.lan" --name vlan201 --device eth0.201 --address 192.0.0.1/16 --no-dhcp
refused "overlap with a live address only (pppoe)" "overlaps live address (203.0.113.200)" --name vlan201 --device eth0.201 --address 203.0.113.129/25 --no-dhcp
refused "an existing network name" "network.lan exists" --name lan --device eth0.201 --address 203.0.113.1/25 --no-dhcp --zone vlan201
refused "an existing zone" "firewall zone wan exists" --name vlan201 --device eth0.201 --address 203.0.113.1/25 --no-dhcp --zone wan
refused "a missing forward zone" "--forward dmz: no such firewall zone" --name vlan201 --device eth0.201 --address 203.0.113.1/25 --no-dhcp --forward wan,dmz
refused "the network address" "is the network or broadcast address" --name vlan201 --device eth0.201 --address 203.0.113.0/25 --no-dhcp
refused "the broadcast address" "is the network or broadcast address" --name vlan201 --device eth0.201 --address 203.0.113.127/25 --no-dhcp
refused "a DHCP range past the subnet" "does not fit in 203.0.113.0/25" --name vlan201 --device eth0.201 --address 203.0.113.1/25 --dhcp-start 100 --dhcp-limit 28
refused "a DHCP range over the router" "holds the router address 203.0.113.1" --name vlan201 --device eth0.201 --address 203.0.113.1/25 --dhcp-start 1 --dhcp-limit 10
run "$SH" openwrt-network-add add --name vlan201 --device eth0.201 --address 203.0.113.1/25 --dhcp-start 100 --dhcp-limit 27 --preview
expect_eq "the largest DHCP range that fits (.100-.126 of /25) passes" 10 "$RC"
refused "several reasons at once" "device eth1 is used by network.mgmt" --name lan --device eth1 --address 192.0.2.9/24 --no-dhcp --zone wan
expect_has "  all of them listed" "$ERR" "firewall zone wan exists"
expect_eq "no change staged for any refusal" 0 "$(staged)"
expect_eq "no apply for any refusal" 0 "$(grep -c 'call uci apply' "$STUB_LOG")"

heading "openwrt-network-add: apply ($SH)"
net_router
: > "$STUB_LOG"
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD --window 45
expect_eq "add exits 0" 0 "$RC"
expect_eq "add heading" "APPLIED - rollback in 45 s unless confirmed: openwrt-network-confirm confirm vlan201" "$(head -n 1 <<< "$OUT")"
expect_eq "the applied changes are the preview's, line for line" "$PREVIEW_LINES" "$(tail -n +2 <<< "$OUT")"
expect_eq "one staged ubus change per printed uci change" "$(tail -n +2 <<< "$OUT" | wc -l | tr -d ' ')" "$(staged)"
expect_eq "call order: pending probe, session create, grant, stage..., apply, destroy" \
    "confirm create grant stage apply destroy" \
    "$(grep '^ubus call' "$STUB_LOG" | awk '{ m = $4; if (m == "add" || m == "set" || m == "delete") m = "stage"; print m }' | uniq | paste -sd ' ')"
expect_has "apply with rollback and the window" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":true,"timeout":45'
expect_has "the session may write only network, dhcp, firewall" "$(grep 'call session grant' "$STUB_LOG")" '"objects":[["network","read"],["network","write"],["dhcp","read"],["dhcp","write"],["firewall","read"],["firewall","write"]]'
expect_has "a list option is staged as an array" "$(cat "$D/staged")" '"values":{"network":["vlan201"]}'
expect_eq "state file" "op=add|name=vlan201|sid=0123456789abcdef0123456789abcdef|window=45" "$(head -n 4 "$R/var/run/openwrt-network.pending" | paste -sd '|')"
expect_has "logged" "$(grep '^logger' "$STUB_LOG")" "add vlan201 applied, rollback in 45 s unless confirmed"
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
expect_eq "a second add while ours is pending: refused" 3 "$RC"
expect_has "  naming ours" "$ERR" "add vlan201 is still waiting for its confirm"
rm -f "$R/var/run/openwrt-network.pending"
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
expect_eq "another tool's pending apply (no state of ours): refused" 3 "$RC"
expect_has "  saying so" "$ERR" "another apply with rollback is pending"
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD --preview
expect_eq "a preview is not blocked by a pending apply" 10 "$RC"

net_router
: > "$STUB_LOG"
touch "$D/fail.stage.7"
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
expect_eq "a staging failure: exit 1" 1 "$RC"
expect_has "  says nothing changed" "$ERR" "failed, nothing changed: staging change 7"
expect_eq "  no apply" 0 "$(grep -c 'call uci apply' "$STUB_LOG")"
expect_eq "  the session (and its staged changes) destroyed" 1 "$(grep -c 'call session destroy' "$STUB_LOG")"
[ ! -e "$R/var/run/openwrt-network.pending" ] && pass "  no state left" || fail "  no state left"
net_router
: > "$STUB_LOG"
touch "$D/fail.apply"
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
expect_eq "an apply failure: exit 1" 1 "$RC"
expect_has "  says nothing changed" "$ERR" "failed, nothing changed: ubus call uci apply failed"
expect_eq "  a rollback with our session is tried (in case rpcd applied after all)" 1 "$(grep -c 'call uci rollback' "$STUB_LOG")"
[ ! -e "$R/var/run/openwrt-network.pending" ] && pass "  no state left" || fail "  no state left"
net_router
touch "$D/fail.session"
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
expect_eq "no session: exit 1" 1 "$RC"
net_router
touch "$D/rpcd.down"
: > "$STUB_LOG"
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
expect_eq "rpcd not answering: exit 1" 1 "$RC"
expect_has "  says so" "$ERR" "cannot ask rpcd"
expect_eq "  nothing staged" 0 "$(staged)"

heading "openwrt-network-confirm ($SH)"
net_router
run "$SH" openwrt-network-confirm status
expect_eq "status, idle" "NONE pending" "$OUT"
run "$SH" openwrt-network-confirm confirm vlan201
expect_eq "confirm with nothing pending: exit 1" 1 "$RC"
for bad in "confirm" "rollback" "status x" "confirm Vlan" "confirm a b" "keep vlan201"; do
    # shellcheck disable=SC2086
    run "$SH" openwrt-network-confirm $bad
    expect_eq "confirm '$bad' refused (exit 2)" 2 "$RC"
done
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
run "$SH" openwrt-network-confirm status
expect_has "status, ours pending" "$OUT" "PENDING add vlan201: rollback in"
run "$SH" openwrt-network-confirm confirm vlan202
expect_eq "confirm for another name: exit 3" 3 "$RC"
[ -f "$D/rpcd.pending" ] && pass "  and the pending apply is untouched" || fail "  and the pending apply is untouched"
run "$SH" openwrt-network-confirm confirm vlan201
expect_eq "confirm: exit 0" 0 "$RC"
expect_eq "confirm: says so" "CONFIRMED add vlan201: kept" "$OUT"
[ ! -f "$D/rpcd.pending" ] && [ ! -f "$R/var/run/openwrt-network.pending" ] && pass "confirm cleared rpcd and our state" || fail "confirm cleared rpcd and our state"
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
run "$SH" openwrt-network-confirm rollback vlan201
expect_eq "rollback: exit 0" 0 "$RC"
expect_has "rollback: says so" "$OUT" "ROLLED BACK add vlan201"
[ -f "$D/rolledback" ] && pass "rollback went to rpcd" || fail "rollback went to rpcd"
# window passed: rpcd has nothing, the config does not have the network
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
rm -f "$D/rpcd.pending"
run "$SH" openwrt-network-confirm status
expect_has "status after the window: rolled back" "$OUT" "the last change (add vlan201) was rolled back"
run "$SH" openwrt-network-confirm confirm vlan201
expect_eq "a late confirm: exit 1" 1 "$RC"
expect_has "  ROLLED BACK, too late" "$OUT" "ROLLED BACK add vlan201: too late"
# rpcd lost the pending apply but the change is in the config
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
rm -f "$D/rpcd.pending"
printf '\nconfig interface %s\n\toption ce_managed %s\n' "'vlan201'" "'openwrt-network'" >> "$D/uci.export.network"
run "$SH" openwrt-network-confirm confirm vlan201
expect_eq "rpcd lost it, change in place: exit 0" 0 "$RC"
expect_has "  says KEPT" "$OUT" "KEPT add vlan201"
expect_has "  and logs it" "$(grep '^logger' "$STUB_LOG")" "confirm found no pending rollback"
net_router
echo 'ffffffffffffffffffffffffffffffff' > "$D/rpcd.pending"
run "$SH" openwrt-network-confirm status
expect_has "status, another tool's apply" "$OUT" "from another tool"
run "$SH" openwrt-network-confirm rollback vlan201
expect_eq "rollback leaves another tool's apply alone (exit 3)" 3 "$RC"
[ -f "$D/rpcd.pending" ] && [ ! -f "$D/rolledback" ] && pass "  untouched" || fail "  untouched"

heading "openwrt-network-remove ($SH)"
net_router
cat >> "$D/uci.export.network" <<'EOF'

config interface 'vlan201'
	option proto 'static'
	option device 'eth0.201'
	option ipaddr '203.0.113.1/25'
	option ce_managed 'openwrt-network'
EOF
cat >> "$D/uci.export.dhcp" <<'EOF'

config dhcp 'vlan201'
	option interface 'vlan201'
	option ce_managed 'openwrt-network'
EOF
cp "$D/uci.export.firewall" "$T/fw.base"
cat >> "$D/uci.export.firewall" <<'EOF'

config zone 'ce_vlan201_zone'
	option name 'vlan201'
	list network 'vlan201'

config forwarding 'ce_vlan201_fwd_wan'
	option src 'vlan201'
	option dest 'wan'

config rule 'ce_vlan201_dns'
	option src 'vlan201'

config forwarding 'ce_vlan2_fwd_wan'
	option src 'vlan2'
	option dest 'wan'
EOF
cp "$D/uci.export.firewall" "$T/fw.ours"
: > "$STUB_LOG"
run "$SH" openwrt-network-remove remove --name vlan201 --preview
expect_eq "remove preview exits 10" 10 "$RC"
expect_eq "remove preview: exactly our sections, rules and forwardings first" \
    "PREVIEW - nothing changed|uci delete firewall.ce_vlan201_dns|uci delete firewall.ce_vlan201_fwd_wan|uci delete firewall.ce_vlan201_zone|uci delete dhcp.vlan201|uci delete network.vlan201" \
    "$(paste -sd '|' <<< "$OUT")"
expect_eq "remove preview made no ubus call" 0 "$(calls ubus)"
run "$SH" openwrt-network-remove remove --name lan
expect_eq "a network made by hand: refused" 3 "$RC"
expect_has "  saying why" "$ERR" "network.lan was not added by openwrt-network-add"
run "$SH" openwrt-network-remove remove --name mgmt --preview
expect_eq "even a preview of removing mgmt: refused" 3 "$RC"
run "$SH" openwrt-network-remove remove --name nosuch
expect_eq "no such network: refused" 3 "$RC"
run "$SH" openwrt-network-remove remove --name vlan201 --window 5
expect_eq "remove --window 5: usage" 2 "$RC"
printf '\nconfig forwarding\n\toption src %s\n\toption dest %s\n' "'lan'" "'vlan201'" >> "$D/uci.export.firewall"
run "$SH" openwrt-network-remove remove --name vlan201
expect_eq "a hand-made forwarding into the zone: refused" 3 "$RC"
expect_has "  naming it" "$ERR" "firewall.@forwarding[3] refers to zone vlan201"
cp "$T/fw.ours" "$D/uci.export.firewall"
sed -i 's/^\toption ce_managed .openwrt-network.$//' "$D/uci.export.dhcp"
run "$SH" openwrt-network-remove remove --name vlan201
expect_eq "a dhcp.vlan201 without the marker: refused" 3 "$RC"
expect_has "  saying so" "$ERR" "dhcp.vlan201 was not added"
printf '\toption ce_managed %s\n' "'openwrt-network'" >> "$D/uci.export.dhcp"
: > "$STUB_LOG"
run "$SH" openwrt-network-remove remove --name vlan201 --window 30
expect_eq "remove exits 0" 0 "$RC"
expect_eq "remove heading" "APPLIED - rollback in 30 s unless confirmed: openwrt-network-confirm confirm vlan201" "$(head -n 1 <<< "$OUT")"
expect_eq "five deletes staged" 5 "$(grep -c '^delete' "$D/staged")"
expect_lacks "the look-alike ce_vlan2_fwd_wan is not touched" "$(cat "$D/staged")" "ce_vlan2_"
expect_eq "state: op remove" "op=remove" "$(head -n 1 "$R/var/run/openwrt-network.pending")"
done

# --- the network changes fail closed ---------------------------------------------
# An awk that fails (here: one that exits 2 at once) must stop the add and the
# remove before anything is staged: a check that cannot run is no check.
heading "openwrt-network-add and -remove: checks that cannot run"
net_router
mkdir -p "$T/badawk"
printf '#!/bin/sh\nexit 2\n' > "$T/badawk/awk"
chmod 755 "$T/badawk/awk"
: > "$STUB_LOG"
# shellcheck disable=SC2086  # NADD split into words on purpose
OUT="$(PATH="$T/badawk:$PATH" sh "$DIR/openwrt-network-add.sh" add $NADD 2> "$T/err" < /dev/null)"
RC=$?
expect_eq "add: failing checks exit 1" 1 "$RC"
expect_has "add: says so" "$(cat "$T/err")" "failed: the checks could not run"
expect_eq "add: nothing staged or applied" 0 "$(grep -cE '^ubus call uci (add|set|delete|apply)' "$STUB_LOG")"
cat >> "$D/uci.export.network" <<'EOF2'

config interface 'vlan201'
	option device 'eth0.201'
	option proto 'static'
	option ipaddr '203.0.113.1/25'
	option ce_managed 'openwrt-network'
EOF2
: > "$STUB_LOG"
OUT="$(PATH="$T/badawk:$PATH" sh "$DIR/openwrt-network-remove.sh" remove --name vlan201 2> "$T/err" < /dev/null)"
RC=$?
expect_eq "remove: failing checks exit 1" 1 "$RC"
expect_has "remove: says so" "$(cat "$T/err")" "failed: the checks could not run"
expect_eq "remove: nothing staged or applied" 0 "$(grep -cE '^ubus call uci (add|set|delete|apply)' "$STUB_LOG")"

# --- schema sidecars ---------------------------------------------------------
heading "Schema sidecars"
if command -v python3 > /dev/null 2>&1; then
    for s in $SCRIPTS; do
        out="$(python3 - "$DIR/$s.sh.schema.json" <<'EOF' 2>&1
import json, sys
d = json.load(open(sys.argv[1]))
props = d["arguments"]["properties"]
names = [a["arg"] for a in d["argv"] if isinstance(a, dict)]
assert sorted(names) == sorted(props), "argv args %s != properties %s" % (names, list(props))
for k in d.get("arguments", {}).get("required", []):
    assert k in props, "required %s not a property" % k
print("ok")
EOF
)"
        expect_eq "$s schema: argv covers exactly the properties" ok "$out"
    done
    # render each sidecar's argv for a sample input and run the script with it:
    # the schema's argv must be what the script accepts
    render() { python3 - "$DIR/$1.sh.schema.json" "$2" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1])); inp = json.loads(sys.argv[2]); props = d["arguments"]["properties"]
out = []
for a in d["argv"]:
    if isinstance(a, str): out.append(a); continue
    v = inp.get(a["arg"], props[a["arg"]].get("default"))
    if v is None: continue
    if "flag" in a:
        if props[a["arg"]].get("type") == "boolean":
            if v: out.append(a["flag"])
            continue
        out.append(a["flag"])
    out.append(str(v))
print("\n".join(out))
EOF
    }
    check_render() {
        local s="$1" inp="$2" want_rc="$3" args=()
        mapfile -t args < <(render "$s" "$inp")
        run sh "$s" "${args[@]}"
        expect_eq "$s schema argv for $inp runs (exit $want_rc)" "$want_rc" "$RC"
    }
    check_render openwrt-firewall-reload '{}' 0
    check_render openwrt-clients '{}' 0
    check_render openwrt-clients '{"text": true}' 0
    check_render openwrt-clients '{"json": true}' 0
    check_render openwrt-clients '{"json": true, "text": true}' 0
    check_render openwrt-service-restart '{"name": "dnsmasq"}' 0
    check_render openwrt-service-restart '{"name": "dnsmasq", "action": "reload"}' 0
    check_render openwrt-log '{}' 0
    check_render openwrt-log '{"lines": 5, "grep": "a.b*"}' 0
    check_render openwrt-log '{"json": true, "lines": 5}' 0
    net_router
    check_render openwrt-network-show '{}' 0
    check_render openwrt-network-show '{"text": true}' 0
    check_render openwrt-network-show '{"json": true}' 0
    check_render openwrt-network-add '{"name": "vlan201", "device": "eth0.201", "address": "203.0.113.1/25", "dhcp_start": 100, "dhcp_limit": 20, "forward": "wan", "preview": true}' 10
    check_render openwrt-network-add '{"name": "vlan201", "device": "eth0.201", "address": "203.0.113.1/25", "no_dhcp": true, "zone": "egress", "input": "drop", "forward": "wan,lan", "window": 90, "dhcp_leasetime": "1h", "preview": true}' 2
    check_render openwrt-network-add '{"name": "vlan201", "device": "eth0.201", "address": "203.0.113.1/25", "no_dhcp": true, "zone": "egress", "input": "drop", "forward": "wan,lan", "window": 90, "preview": true}' 10
    check_render openwrt-network-remove '{"name": "lan", "preview": true}' 3
    check_render openwrt-network-confirm '{"action": "status"}' 0
    check_render openwrt-network-confirm '{"action": "confirm", "name": "vlan201"}' 1
    expect_eq "add schema window bounds = script bounds" "10 600" "$(python3 -c 'import json,sys; p=json.load(open(sys.argv[1]))["arguments"]["properties"]["window"]; print(p["minimum"], p["maximum"])' "$DIR/openwrt-network-add.sh.schema.json")"
    expect_eq "confirm schema actions = script actions" "confirm rollback status" "$(python3 -c 'import json,sys; print(" ".join(sorted(json.load(open(sys.argv[1]))["arguments"]["properties"]["action"]["enum"])))' "$DIR/openwrt-network-confirm.sh.schema.json")"
    # the schema's own bounds agree with the script's
    expect_eq "log schema lines bounds = script bounds" "1 1000" "$(python3 -c 'import json,sys; p=json.load(open(sys.argv[1]))["arguments"]["properties"]["lines"]; print(p["minimum"], p["maximum"])' "$DIR/openwrt-log.sh.schema.json")"
    expect_eq "service schema action enum = script actions" "reload restart start stop" "$(python3 -c 'import json,sys; print(" ".join(sorted(json.load(open(sys.argv[1]))["arguments"]["properties"]["action"]["enum"])))' "$DIR/openwrt-service-restart.sh.schema.json")"
else
    skip "schema checks (python3 not installed)"
fi

# --- install.sh --------------------------------------------------------------
heading "install.sh"
I="$T/inst"
inst() { OUT="$(OWRT_INSTALL_ROOT="$I" OWRT_ALLOW_NONROOT=1 sh "$DIR/install.sh" "$@" 2>&1)"; RC=$?; }
mkdir -p "$I/etc/ctrl-exec-agent"
echo "DISTRIB_DESCRIPTION='OpenWrt 24.10.4 r28959-29397011cc'" > "$I/etc/openwrt_release"
printf '# allowlist\nother = /opt/ctrl-exec-scripts/other.sh' > "$I/etc/ctrl-exec-agent/scripts.conf"
printf '[agent]\nexecutor_socket = /run/ctrl-exec-agent/exec.sock\n' > "$I/etc/ctrl-exec-agent/agent.conf"
cp "$I/etc/ctrl-exec-agent/scripts.conf" "$T/sc.before"
cp "$I/etc/ctrl-exec-agent/agent.conf" "$T/ac.before"
inst --dry-run
expect_eq "dry-run exits 0" 0 "$RC"
expect_has "dry-run reports the release" "$OUT" "ok OpenWrt: OpenWrt 24.10.4"
expect_has "dry-run would add the entries" "$OUT" "added openwrt-log = /opt/ctrl-exec-scripts/openwrt-log.sh profile=openwrt to scripts.conf (dry-run: not done)"
expect_has "dry-run prints the profile snippet" "$OUT" "[profile openwrt]"
[ ! -e "$I/opt" ] && pass "dry-run created no script dir" || fail "dry-run created no script dir"
cmp -s "$T/sc.before" "$I/etc/ctrl-exec-agent/scripts.conf" && pass "dry-run left scripts.conf alone" || fail "dry-run left scripts.conf alone"
inst
expect_eq "install exits 0" 0 "$RC"
for s in $SCRIPTS; do
    [ -x "$I/opt/ctrl-exec-scripts/$s.sh" ] && cmp -s "$DIR/$s.sh" "$I/opt/ctrl-exec-scripts/$s.sh" && pass "installed $s.sh" || fail "installed $s.sh"
done
expect_eq "eight entries appended, each once" 8 "$(grep -c '^openwrt-.* profile=openwrt$' "$I/etc/ctrl-exec-agent/scripts.conf")"
[ -f "$I/opt/ctrl-exec-scripts/openwrt-network.lib" ] && [ ! -x "$I/opt/ctrl-exec-scripts/openwrt-network.lib" ] && cmp -s "$DIR/openwrt-network.lib" "$I/opt/ctrl-exec-scripts/openwrt-network.lib" && pass "openwrt-network.lib installed beside the scripts, not executable" || fail "openwrt-network.lib installed beside the scripts, not executable"
expect_lacks "no scripts.conf entry for the library" "$(cat "$I/etc/ctrl-exec-agent/scripts.conf")" "openwrt-network.lib"
expect_has "the library checked with sh -n" "$OUT" "ok sh -n /opt/ctrl-exec-scripts/openwrt-network.lib"
expect_has "missing final newline handled" "$(cat "$I/etc/ctrl-exec-agent/scripts.conf")" "$(printf 'other.sh\nopenwrt-firewall-reload = ')"
cmp -s "$T/ac.before" "$I/etc/ctrl-exec-agent/agent.conf" && pass "agent.conf never edited" || fail "agent.conf never edited"
expect_has "missing profile warned" "$OUT" "agent.conf has no [profile openwrt]"
expect_has "executor present noted" "$OUT" "executor_socket is set"
expect_has "installed scripts checked with sh -n" "$OUT" "ok sh -n /opt/ctrl-exec-scripts/openwrt-log.sh"
cp "$I/etc/ctrl-exec-agent/scripts.conf" "$T/sc.after1"
inst
expect_eq "second run exits 0" 0 "$RC"
expect_has "second run: nothing changed" "$OUT" "done: 0 changed"
cmp -s "$T/sc.after1" "$I/etc/ctrl-exec-agent/scripts.conf" && pass "second run leaves scripts.conf as it is" || fail "second run leaves scripts.conf as it is"
sed -i 's|^openwrt-log = .*|openwrt-log = /srv/mine/log.sh|' "$I/etc/ctrl-exec-agent/scripts.conf"
echo '# local change' >> "$I/opt/ctrl-exec-scripts/openwrt-clients.sh"
printf '[profile openwrt]\nno_new_privileges = yes\n' >> "$I/etc/ctrl-exec-agent/agent.conf"
inst
expect_has "an operator's own entry is kept and reported" "$OUT" "scripts.conf has openwrt-log = /srv/mine/log.sh, left as is"
expect_eq "the operator's entry is unchanged" "openwrt-log = /srv/mine/log.sh" "$(grep '^openwrt-log' "$I/etc/ctrl-exec-agent/scripts.conf")"
expect_has "our changed script is replaced" "$OUT" "replaced /opt/ctrl-exec-scripts/openwrt-clients.sh"
cmp -s "$DIR/openwrt-clients.sh" "$I/opt/ctrl-exec-scripts/openwrt-clients.sh" && pass "replaced script equals the plugin's" || fail "replaced script equals the plugin's"
expect_has "profile found" "$OUT" "ok [profile openwrt] defined"
printf 'run_as = nobody\n' >> "$I/etc/ctrl-exec-agent/agent.conf"
inst
expect_has "run_as in the profile warned" "$OUT" "sets run_as"
printf 'script_dirs = /usr/local/lib/ctrl-exec-scripts\n' >> "$I/etc/ctrl-exec-agent/agent.conf"
inst
expect_eq "script dir outside script_dirs refused" 1 "$RC"
expect_has "script_dirs refusal explained" "$OUT" "is not under agent.conf script_dirs"
inst --script-dir /usr/local/lib/ctrl-exec-scripts
expect_eq "--script-dir under script_dirs installs" 0 "$RC"
[ -x "$I/usr/local/lib/ctrl-exec-scripts/openwrt-log.sh" ] && pass "--script-dir used" || fail "--script-dir used"
inst --script-dir relative/dir
expect_eq "relative --script-dir refused" 2 "$RC"
inst --bogus
expect_eq "unknown option refused" 2 "$RC"
sed -i '/executor_socket/d' "$I/etc/ctrl-exec-agent/agent.conf"
inst --script-dir /usr/local/lib/ctrl-exec-scripts
expect_has "no executor warned" "$OUT" "executor_socket is not set"
rm -f "$I/etc/ctrl-exec-agent/scripts.conf"
inst --script-dir /usr/local/lib/ctrl-exec-scripts
expect_eq "no scripts.conf: exit 1" 1 "$RC"
expect_has "no scripts.conf explained" "$OUT" "ctrl-exec agent not installed?"
OUT="$(OWRT_INSTALL_ROOT="$I" sh "$DIR/install.sh" 2>&1)"
RC=$?
if [ "$(id -u)" != 0 ]; then
    expect_eq "non-root without --dry-run refused" 1 "$RC"
fi

echo
echo "Results: $PASS passed, $FAIL failed, $SKIP skipped"
[ "$FAIL" -eq 0 ] && echo "VERDICT: PASS" || echo "VERDICT: FAIL"
[ "$FAIL" -eq 0 ]
