#!/bin/bash
# Test suite for the openwrt plugin. Run: bash test/run.sh
#
# Host-side: the four agent scripts run under the host's POSIX sh (dash where
# /bin/sh is dash, and busybox ash too when busybox is installed) against STUB
# ubus, uci, ip, logread and fw4 on PATH and stub init scripts under the
# test-only OWRT_ROOT prefix. Covers each script's output, missing sources,
# argument refusal (service names, actions, --lines bounds, --grep with
# regular-expression characters taken literally), the schema sidecars against
# the scripts' argv, and install.sh in a temp root.
# The same scripts under real busybox on OpenWrt: test/container.sh.
# Needs bash and python3 (schema checks; skipped without it). No network, no
# root.
# shellcheck disable=SC2015,SC2016,SC2001  # A && pass || fail is intended; literal $(id) on purpose
set -u
DIR="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPTS="openwrt-firewall-reload openwrt-clients openwrt-service-restart openwrt-log"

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

cat > "$B/uci" <<'EOF'
#!/bin/sh
echo "uci $*" >> "$STUB_LOG"
[ "$1" = -q ] && shift
[ "$1" = get ] || exit 1
[ -f "$STUB_DATA/uci.$2" ] || exit 1
cat "$STUB_DATA/uci.$2"
EOF
cat > "$B/ubus" <<'EOF'
#!/bin/sh
echo "ubus $*" >> "$STUB_LOG"
case "$1" in
    list) [ -f "$STUB_DATA/ubus.list" ] && cat "$STUB_DATA/ubus.list"; exit 0 ;;
    call) f="$STUB_DATA/ubus.$2.$3"; [ -f "$f" ] || exit 4; cat "$f" ;;
    *) exit 1 ;;
esac
EOF
cat > "$B/ip" <<'EOF'
#!/bin/sh
echo "ip $*" >> "$STUB_LOG"
[ -f "$STUB_DATA/ip.fail" ] && exit 1
[ -f "$STUB_DATA/ip.neigh" ] && cat "$STUB_DATA/ip.neigh"
exit 0
EOF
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

# run SHELL SCRIPT ARGS...: OUT stdout, ERR stderr, RC exit
run() {
    local sh="$1" s="$2"
    shift 2
    # shellcheck disable=SC2086  # "busybox ash" is two words on purpose
    OUT="$($sh "$DIR/$s.sh" "$@" 2> "$T/err" < /dev/null)"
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
        shellcheck -s sh "$f" > "$T/sc" 2>&1 && pass "$s.sh shellcheck -s sh clean" || fail "$s.sh shellcheck -s sh clean" "$(head -n 3 "$T/sc" | tr '\n' ' ')"
    else
        skip "$s.sh shellcheck (not installed)"
    fi
done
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
run "$SH" openwrt-log tail --since 1h
expect_eq "unknown option refused" 2 "$RC"
touch "$D/logread.fail"
run "$SH" openwrt-log tail
expect_eq "logread failure exits 1" 1 "$RC"
expect_has "logread failure explained" "$ERR" "logread failed"
rm -f "$D/logread.fail"

heading "openwrt-clients ($SH)"
rm -f "$D"/uci.* "$D"/ubus.* "$D"/ip.* "$R/tmp/dhcp.leases"
run "$SH" openwrt-clients list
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
run "$SH" openwrt-clients list
expect_eq "clients exit 0" 0 "$RC"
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
run "$SH" openwrt-clients list --json
expect_eq "unknown option refused" 2 "$RC"
run "$SH" openwrt-clients list --text extra
expect_eq "extra argument refused" 2 "$RC"
mkdir -p "$R/var"
mv "$R/tmp/dhcp.leases" "$R/var/leases"
echo /var/leases > "$D/uci.dhcp.@dnsmasq[0].leasefile"
run "$SH" openwrt-clients list --text
expect_has "lease file path taken from uci" "$OUT" "laptop-01"
rm -f "$D/uci.dhcp.@dnsmasq[0].leasefile" "$D/ubus.list"
touch "$D/ip.fail"
run "$SH" openwrt-clients list
expect_eq "no lease file, no wifi, ip failing: still exit 0" 0 "$RC"
expect_has "sources reported" "$OUT" '"sources":{"dhcp":"absent","wifi":"absent","neigh":"failed"}'
rm -f "$D/ip.fail"
mv "$R/var/leases" "$R/tmp/dhcp.leases"
done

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
    check_render openwrt-service-restart '{"name": "dnsmasq"}' 0
    check_render openwrt-service-restart '{"name": "dnsmasq", "action": "reload"}' 0
    check_render openwrt-log '{}' 0
    check_render openwrt-log '{"lines": 5, "grep": "a.b*"}' 0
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
expect_eq "four entries appended, each once" 4 "$(grep -c '^openwrt-.* profile=openwrt$' "$I/etc/ctrl-exec-agent/scripts.conf")"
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
