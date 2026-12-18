#!/bin/bash
# Test suite for the openwrt plugin. Run: bash test/run.sh
#
# Host-side: the four agent scripts run under the host's POSIX sh (dash where
# /bin/sh is dash, and busybox ash too when busybox is installed) against STUB
# ubus, uci, ip, logread and fw4 on PATH and stub init scripts under the
# test-only OWRT_ROOT prefix (and under busybox ash, busybox awk too). The
# read scripts (T-114) also against stub nft, nslookup, ping, traceroute, nc,
# tcpdump, dmesg, wg, iwinfo and opkg. Covers each script's output, missing sources,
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
SCRIPTS="openwrt-firewall-reload openwrt-clients openwrt-service-restart openwrt-log openwrt-network-show openwrt-network-add openwrt-network-remove openwrt-network-confirm openwrt-status openwrt-interfaces openwrt-routes openwrt-ipv6 openwrt-firewall-show openwrt-dhcp-leases openwrt-dns openwrt-reach openwrt-capture openwrt-conntrack openwrt-kernel-log openwrt-vpn openwrt-wifi openwrt-packages openwrt-dhcp-static-list openwrt-dhcp-static-change openwrt-dns-host-list openwrt-dns-host-change openwrt-port-forward-list openwrt-port-forward-change openwrt-firewall-rule-list openwrt-firewall-rule-change openwrt-block-list openwrt-block-change openwrt-reboot openwrt-vpn-change openwrt-vpn-psk openwrt-interface-config openwrt-interface-change openwrt-config-backup openwrt-config-restore openwrt-package-install openwrt-egress-list openwrt-egress-change openwrt-traffic openwrt-vrrp openwrt-conntrack-flush openwrt-dns-domain-change openwrt-dns-address-change openwrt-dns-serve-change openwrt-route-list openwrt-route-change openwrt-dns-forward-list openwrt-dns-forward-change openwrt-dns-alias-change"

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
[ "$1" = -X ] && shift
case "$1" in
    show)
        [ -f "$STUB_DATA/uci.export.$2" ] || exit 1
        awk -v c="$2" '$1 == "config" { n = $3; gsub(/\047/, "", n); if (n == "") printf "%s.cfg%02x%04x=%s\n", c, i, i, $2; else printf "%s.%s=%s\n", c, n, $2; i++ }' "$STUB_DATA/uci.export.$2" ;;
    export) [ -f "$STUB_DATA/uci.export.$2" ] || exit 1; cat "$STUB_DATA/uci.export.$2" ;;
    get)
        [ -f "$STUB_DATA/uci.$2" ] && { cat "$STUB_DATA/uci.$2"; exit 0; }
        c="${2%%.*}" s="${2#*.}"
        # config.section.option: the option's value from the export (a list: its items, space-separated)
        case "$s" in *.*)
            [ -f "$STUB_DATA/uci.export.$c" ] || exit 1
            awk -v s="${s%%.*}" -v o="${s#*.}" '
                $1 == "config" { n = $3; gsub(/\047/, "", n); if (n == "") n = sprintf("cfg%02x%04x", i, i); i++; cur = (n == s); next }
                cur && ($1 == "option" || $1 == "list") && $2 == o { v = $0; sub(/^[ \t]*(option|list)[ \t]+[^ \t]+[ \t]+/, "", v); gsub(/\047/, "", v); r = (f ? r " " : "") v; f = 1 }
                END { if (f) print r; exit !f }' "$STUB_DATA/uci.export.$c"
            exit ;;
        esac
        [ -f "$STUB_DATA/uci.export.$c" ] || exit 1
        awk -v s="$s" '$1 == "config" { n = $3; gsub(/\047/, "", n); if (n == s) { print $2; f = 1; exit } } END { exit !f }' "$STUB_DATA/uci.export.$c" ;;
    *) exit 1 ;;
esac
EOF
# ucode -e PROGRAM (stage_secret: rpcd's uci set over ubus, from stdin):
# logs its argv (the program, never stdin: the secret), keeps the session id
# it got from the environment in data/ucode.sid and what stdin said in
# data/secret.staged. data/fail.ucode: fails as a denied uci set does.
cat > "$B/ucode" <<'EOF'
#!/bin/sh
echo "ucode $*" >> "$STUB_LOG"
printf '%s\n' "${CE_SID:-}" > "$STUB_DATA/ucode.sid"
[ "$1" = -e ] || exit 2
case "$2" in *'c.call("uci", "set"'*) ;; *) exit 2 ;; esac
if [ -f "$STUB_DATA/fail.ucode" ]; then
    cat > /dev/null
    echo "uci set network.cewg_lap.preshared_key: Permission denied"
    exit 1
fi
cat >> "$STUB_DATA/secret.staged"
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
    list)
        [ -f "$STUB_DATA/ubus.list" ] || exit 4
        case "$2" in
            *'*'*) cat "$STUB_DATA/ubus.list" ;;
            *) grep -qx -- "$2" "$STUB_DATA/ubus.list" || exit 4 ;;
        esac
        exit 0 ;;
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
        case "$4" in
            *'"rollback":true'*) sid_of "$4" > "$P" ;;
            *) echo "now" >> "$STUB_DATA/applied" ;;
        esac ;;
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
f="$STUB_DATA/ip.args.$(printf '%s' "$*" | tr ' ' '_')"
[ -f "$f" ] && { cat "$f"; exit 0; }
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
# fw4: logs; data/fw4.fail makes it fail
printf '#!/bin/sh\necho "fw4 $*" >> "$STUB_LOG"\n[ -f "$STUB_DATA/fw4.fail" ] && exit 1\nexit 0\n' > "$B/fw4"
# the read scripts' tools: each logs its argv, answers from data/<tool>.*
cat > "$B/nft" <<'EOF'
#!/bin/sh
echo "nft $*" >> "$STUB_LOG"
[ -f "$STUB_DATA/nft.fail" ] && { echo "Operation not permitted (you must be root)" >&2; exit 1; }
[ -f "$STUB_DATA/nft.missing" ] && { echo "Error: No such file or directory; did you mean table 'fw4' in family inet?" >&2; exit 1; }
# delete chain inet fw4 NAME: data/nft.busy.NAME makes it fail like a chain
# in use; else the chain and its closing line go from data/nft.out
if [ "$1 $2" = "delete chain" ]; then
    [ -f "$STUB_DATA/nft.busy.$5" ] && { echo "Error: Could not process rule: Device or resource busy" >&2; exit 1; }
    awk -v c="$5" '$0 == "\tchain " c " {" { skip = 1; next } skip && $0 == "\t}" { skip = 0; next } !skip' "$STUB_DATA/nft.out" > "$STUB_DATA/nft.out.new"
    mv "$STUB_DATA/nft.out.new" "$STUB_DATA/nft.out"
    exit 0
fi
cat "$STUB_DATA/nft.out" 2> /dev/null
EOF
for t in nslookup ping traceroute; do
    cat > "$B/$t" <<EOF
#!/bin/sh
echo "$t \$*" >> "\$STUB_LOG"
cat "\$STUB_DATA/$t.out" 2> /dev/null
exit "\$(cat "\$STUB_DATA/$t.rc" 2> /dev/null || echo 0)"
EOF
done
# jsonfilter (the dnsmasq health check, T-158): the procd instance states from data/hd.running and data/hd.pid
# (one word per line), an interface's address from data/hd.addr; netstat -lnu from data/netstat.out
cat > "$B/jsonfilter" <<'EOF'
#!/bin/sh
echo "jsonfilter $*" >> "$STUB_LOG"
case "$*" in
    *'.running'*) cat "$STUB_DATA/hd.running" 2> /dev/null ;;
    *'.pid'*) cat "$STUB_DATA/hd.pid" 2> /dev/null ;;
    *'ipv4-address'*) cat "$STUB_DATA/hd.addr" 2> /dev/null ;;
esac
exit 0
EOF
printf '#!/bin/sh\ncat "$STUB_DATA/netstat.out" 2> /dev/null\n' > "$B/netstat"
export CE_HEALTH_SLEEP=0
cat > "$B/nc" <<'EOF'
#!/bin/sh
echo "nc $*" >> "$STUB_LOG"
case "$(cat "$STUB_DATA/nc.mode" 2> /dev/null)" in
    refused) echo "nc: can't connect to remote host ($1): Connection refused" >&2; exit 1 ;;
    closed) exit 0 ;;
    hang) exec sleep 30 ;;
esac
exit 1
EOF
cat > "$B/tcpdump" <<'EOF'
#!/bin/sh
echo "tcpdump $*" >> "$STUB_LOG"
cat "$STUB_DATA/tcpdump.out" 2> /dev/null
[ -f "$STUB_DATA/tcpdump.hang" ] && exec sleep 30
exit "$(cat "$STUB_DATA/tcpdump.rc" 2> /dev/null || echo 0)"
EOF
cat > "$B/dmesg" <<'EOF'
#!/bin/sh
echo "dmesg $*" >> "$STUB_LOG"
[ -f "$STUB_DATA/dmesg.fail" ] && { echo "dmesg: klogctl: Operation not permitted" >&2; exit 1; }
cat "$STUB_DATA/dmesg.out"
EOF
cat > "$B/wg" <<'EOF'
#!/bin/sh
echo "wg $*" >> "$STUB_LOG"
[ -f "$STUB_DATA/wg.fail" ] && exit 1
case "$*" in
    "show interfaces") cut -f 1 "$STUB_DATA/wg.dump" 2> /dev/null | sort -u ;;
    "show all dump") cat "$STUB_DATA/wg.dump" 2> /dev/null ;;
    *) exit 1 ;;
esac
EOF
cat > "$B/iwinfo" <<'EOF'
#!/bin/sh
echo "iwinfo $*" >> "$STUB_LOG"
cat "$STUB_DATA/iwinfo.$1" 2> /dev/null || exit 1
EOF
cat > "$B/opkg" <<'EOF'
#!/bin/sh
echo "opkg $*" >> "$STUB_LOG"
[ -f "$STUB_DATA/opkg.fail" ] && { echo " * opkg_conf_load: Could not lock /var/lock/opkg.lock" >&2; exit 255; }
case "$1" in
    list-installed) cat "$STUB_DATA/opkg.installed" 2> /dev/null ;;
    list-upgradable) cat "$STUB_DATA/opkg.upgradable" 2> /dev/null ;;
    print-architecture) printf 'arch all 1\narch noarch 1\narch x86_64 10\n' ;;
    install) [ -f "$STUB_DATA/opkg.install.fail" ] && { echo " * pkg_run_script: package postinst script returned status 1." >&2; exit 255; }; echo "Installing (stub)" ;;
    *) exit 1 ;;
esac
EOF
# apk (apk-tools 3, OpenWrt 25.12+): used only where a test moves the opkg
# stub away (a router has one or the other)
cat > "$B/apk" <<'EOF'
#!/bin/sh
echo "apk $*" >> "$STUB_LOG"
[ -f "$STUB_DATA/apk.fail" ] && { echo "ERROR: Unable to lock database: Resource temporarily unavailable" >&2; exit 99; }
case "$*" in
    "--no-network list --installed") cat "$STUB_DATA/apk.installed" 2> /dev/null ;;
    "--no-network list --available")
        [ -s "$STUB_DATA/apk.available" ] || echo "WARNING: opening from cache https://feed.example/packages.adb: No such file or directory" >&2
        cat "$STUB_DATA/apk.available" 2> /dev/null ;;
    "--no-network list --upgradable") cat "$STUB_DATA/apk.upgradable" 2> /dev/null ;;
    "--print-arch") echo x86_64 ;;
    adbdump\ *) f="${2##*/}"; [ -f "$STUB_DATA/adbdump.$f" ] || { echo "ERROR: $2: ADB header error" >&2; exit 99; }; cat "$STUB_DATA/adbdump.$f" ;;
    add\ *)
        # data/apk.add.warn: what apk says of each feed it cannot read offline
        if [ -f "$STUB_DATA/apk.add.warn" ]; then
            echo "WARNING: opening from cache https://feed.example/base/packages.adb: No such file or directory" >&2
            echo "WARNING: opening from cache https://feed.example/luci/packages.adb: No such file or directory" >&2
            echo "WARNING: opening from cache https://feed.example/base/packages.adb: Permission denied" >&2
        fi
        [ -f "$STUB_DATA/apk.add.fail" ] && { echo "ERROR: cepkg: post-install script failed" >&2; exit 1; }; echo "(1/1) Installing (stub)"; echo "OK: 11.3 MiB in 137 packages" ;;
    *) exit 1 ;;
esac
EOF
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
    if grep -v '^[[:space:]]*#' "$f" | grep -nE '(^|[[:space:]])\[\[[[:space:]]|\$\{[A-Za-z_]+//|<<<|^[[:space:]]*local[[:space:]]|\bdeclare\b|\bsource\b' > "$T/bashisms"; then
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
sh -n "$DIR/openwrt-read.lib" && pass "openwrt-read.lib parses (sh -n)" || fail "openwrt-read.lib parses (sh -n)"
if command -v shellcheck > /dev/null 2>&1; then
    shellcheck -s sh "$DIR/openwrt-read.lib" > "$T/sc" 2>&1 && pass "openwrt-read.lib shellcheck -s sh clean" || fail "openwrt-read.lib shellcheck -s sh clean" "$(head -n 3 "$T/sc" | tr '\n' ' ')"
fi
[ ! -x "$DIR/openwrt-read.lib" ] && pass "openwrt-read.lib is not executable (sourced, never run)" || fail "openwrt-read.lib is not executable"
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
    rm -f "$D"/uci.export.* "$D"/rpcd.* "$D"/fail.* "$D"/stage.n "$D"/staged "$D"/rolledback "$D"/ip.* "$D"/nft.* "$D"/fw4.*
    printf 'table inet fw4 {\n}\n' > "$D/nft.out"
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
    expect_eq "sources ok" "{'uci': 'ok', 'ip': 'ok', 'nft': 'ok'}" "$(sed -n 10p <<< "$got")"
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
expect_has "--json wins over the no-op --text" "$OUT" '"sources":{"uci":"ok","ip":"ok","nft":"ok"}}'
run "$SH" openwrt-network-show show --bogus
expect_eq "unknown option refused" 2 "$RC"
rm -f "$D/uci.export.firewall"
run "$SH" openwrt-network-show show --json
expect_has "a config uci cannot export: uci failed, the rest still shown" "$OUT" '"sources":{"uci":"failed","ip":"ok","nft":"ok"}'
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
expect_eq "confirm: says so, then the firewall" "CONFIRMED add vlan201: kept|firewall: reloaded, 0 stale chains deleted" "$(paste -sd '|' <<< "$OUT")"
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

heading "fw4 chains left behind: confirm deletes them, the shows report them ($SH)"
# the ruleset fw4 reload leaves after network vlan201's zone went: its
# chains are still there, empty and unreferenced. helper_lan is empty and
# unreferenced too but lan is configured; user_x is no zone chain; input_old
# holds a rule; accept_to_gone is jumped to: none of those is stale.
stale_ruleset() {
    cat > "$D/nft.out" <<'EOF'
table inet fw4 {
	chain input {
		type filter hook input priority filter; policy drop;
		iifname "br-lan" jump input_lan comment "!fw4: Handle lan IPv4/IPv6 input traffic"
	}
	chain input_lan {
		jump accept_from_lan
	}
	chain helper_lan {
	}
	chain user_x {
	}
	chain input_old {
		jump accept_to_gone
	}
	chain accept_to_gone {
	}
	chain input_vlan201 {
	}
	chain forward_vlan201 {
	}
	chain reject_to_vlan201 {
	}
	set ce_x {
		type ipv4_addr
	}
}
EOF
}
net_router
stale_ruleset
run "$SH" openwrt-network-show show
expect_has "network-show names the stale chains" "$OUT" "stale chains: input_vlan201,forward_vlan201,reject_to_vlan201 (zones no longer configured"
expect_has "  nft ok in sources" "$OUT" "sources: uci=ok ip=ok nft=ok"
run "$SH" openwrt-network-show show --json
expect_has "network-show --json: stale_chains" "$OUT" '"stale_chains":["input_vlan201","forward_vlan201","reject_to_vlan201"]},"sources":{"uci":"ok","ip":"ok","nft":"ok"}}'
touch "$D/nft.fail"
run "$SH" openwrt-network-show show --json
expect_has "network-show: nft refused (no CAP_NET_ADMIN): failed, the rest shown" "$OUT" '"stale_chains":[]},"sources":{"uci":"ok","ip":"ok","nft":"failed"}}'
rm -f "$D/nft.fail"
touch "$D/nft.missing"
run "$SH" openwrt-network-show show
expect_has "network-show: no fw4 table: notloaded" "$OUT" "nft=notloaded"
rm -f "$D/nft.missing"
run "$SH" openwrt-firewall-show show
expect_has "firewall-show names the stale chains" "$OUT" "stale chains: input_vlan201,forward_vlan201,reject_to_vlan201 ("
expect_has "  and counts them" "$(tail -n 1 <<< "$OUT")" ", 3 stale chains"
run "$SH" openwrt-firewall-show show --json
expect_has "firewall-show --json: stale_chains" "$OUT" '"stale_chains":["input_vlan201","forward_vlan201","reject_to_vlan201"]},"sources"'
# an add of vlan201, then confirm: fw4 reloaded, the three chains deleted
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
: > "$STUB_LOG"
run "$SH" openwrt-network-confirm confirm vlan201
expect_eq "confirm: exit 0" 0 "$RC"
expect_eq "confirm: the result line, then the firewall line" "CONFIRMED add vlan201: kept|firewall: reloaded, 3 stale chains deleted" "$(paste -sd '|' <<< "$OUT")"
expect_eq "  fw4 reloaded once, after the confirm" "ubus call uci confirm|fw4 -q reload" "$(grep -E '^(ubus call uci confirm|fw4)' "$STUB_LOG" | sed 's/ {.*//' | paste -sd '|')"
expect_eq "  exactly the stale chains deleted" "nft delete chain inet fw4 input_vlan201|nft delete chain inet fw4 forward_vlan201|nft delete chain inet fw4 reject_to_vlan201" "$(grep '^nft delete' "$STUB_LOG" | paste -sd '|')"
expect_lacks "  nothing else deleted" "$(cat "$D/nft.out")" "vlan201"
expect_has "  helper_lan kept" "$(cat "$D/nft.out")" "chain helper_lan {"
expect_has "  logged" "$(grep '^logger' "$STUB_LOG")" "deleted 3 firewall chains of zones no longer configured"
# rollback: also settled; a chain nft refuses (in use) is named, not fatal
stale_ruleset
touch "$D/nft.busy.forward_vlan201"
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
run "$SH" openwrt-network-confirm rollback vlan201
expect_eq "rollback: exit 0" 0 "$RC"
expect_eq "rollback: a chain nft would not delete is named" "firewall: reloaded, 2 stale chains deleted; not deleted: forward_vlan201" "$(sed -n 2p <<< "$OUT")"
rm -f "$D/nft.busy.forward_vlan201"
# the window closed (rpcd rolled back by itself): a late confirm still tidies
stale_ruleset
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
rm -f "$D/rpcd.pending"
run "$SH" openwrt-network-confirm confirm vlan201
expect_eq "late confirm: exit 1, rolled back, firewall tidied" "1|ROLLED BACK add vlan201: too late, rpcd restored the configs when the window closed|firewall: reloaded, 3 stale chains deleted" "$RC|$(paste -sd '|' <<< "$OUT")"
# fw4 not loaded (reload fails): said, not fatal
stale_ruleset
touch "$D/fw4.fail"
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
: > "$STUB_LOG"
run "$SH" openwrt-network-confirm confirm vlan201
expect_eq "fw4 reload fails: still confirmed, exit 0" 0 "$RC"
expect_has "  says the chains were not checked" "$OUT" "firewall: fw4 reload failed"
expect_eq "  no chain deleted" 0 "$(calls 'nft delete')"
rm -f "$D/fw4.fail"
# no fw4 (fw3): one line, as before
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
mv "$B/fw4" "$T/fw4.save"
run "$SH" openwrt-network-confirm confirm vlan201
expect_eq "fw3: the one result line only" "CONFIRMED add vlan201: kept" "$OUT"
mv "$T/fw4.save" "$B/fw4"
# refused or nothing pending: no firewall work
net_router
: > "$STUB_LOG"
run "$SH" openwrt-network-confirm confirm vlan201
expect_eq "nothing pending: no fw4 reload" 0 "$(calls fw4)"
# shellcheck disable=SC2086
run "$SH" openwrt-network-add add $NADD
: > "$STUB_LOG"
run "$SH" openwrt-network-confirm confirm vlan202
expect_eq "confirm for another name (refused): no fw4 reload" "3|0" "$RC|$(calls fw4)"
run "$SH" openwrt-network-confirm status
expect_eq "status: no fw4 reload" 0 "$(calls fw4)"
done

# --- the 0.3.16 change scripts (T-120) ----------------------------------------
# chg_router: net_router plus two pins (one by hand, anonymous; one of ours),
# a DNS host record and the leases pin-current reads.
chg_router() {
    net_router
    rm -f "$D/applied" "$D"/init.*.fail
    cat >> "$D/uci.export.dhcp" <<'EOF'

config host
	option name 'nas-01'
	option mac 'AA:BB:CC:00:00:01'
	option ip '192.0.2.20'

config host 'cepin_printer_01'
	option name 'printer-01'
	option mac 'aa:bb:cc:00:00:02'
	option ip '192.0.2.21'
	option ce_managed 'openwrt-dhcp-static'

config domain
	option name 'nas'
	option ip '192.0.2.20'

config domain 'cedns_nas6'
	option name 'nas'
	option ip '2001:db8::20'
	option ce_managed 'openwrt-dns-host'
EOF
    printf '%s\n' \
        '1764590000 aa:bb:cc:00:00:01 192.0.2.20 nas-01 *' \
        '1764590000 aa:bb:cc:00:00:02 192.0.2.150 printer-01 *' \
        '1764590000 AA:BB:CC:00:00:03 192.0.2.233 sw-01 *' \
        '1764590000 aa:bb:cc:00:00:04 192.0.2.234 * *' > "$R/tmp/dhcp.leases"
}
pending_state() { cat "$R/var/run/openwrt-network.pending" 2> /dev/null; }
# order: the ubus calls of a change, staging calls folded into "stage"
order() { grep '^ubus call' "$STUB_LOG" | awk '{ m = $4; if (m == "add" || m == "set" || m == "delete") m = "stage"; print m }' | uniq | paste -sd ' '; }
# chg_refused WHAT WHY SCRIPT ARGS...: exit 3 with WHY on stderr
chg_refused() {
    local what="$1" why="$2"
    shift 2
    run "$SH" "$@"
    expect_eq "$what: refused (exit 3)" 3 "$RC"
    expect_has "$what: reason given" "$ERR" "$why"
}

for SH in "${SHELLS[@]}"; do
heading "openwrt-dhcp-static-list ($SH)"
chg_router
run "$SH" openwrt-dhcp-static-list list
expect_eq "list exits 0" 0 "$RC"
expect_eq "a pin made by hand: anonymous, held now, MAC in lower case" "pin nas-01 mac=aa:bb:cc:00:00:01 address=192.0.2.20 held=yes section=@host[0] ours=no" "$(sed -n 1p <<< "$OUT")"
expect_eq "our pin: not held, the device still on its old lease" "pin printer-01 mac=aa:bb:cc:00:00:02 address=192.0.2.21 held=no lease_address=192.0.2.150 section=cepin_printer_01 ours=yes" "$(sed -n 2p <<< "$OUT")"
expect_eq "result line last" "ok: 2 pins" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-dhcp-static-list list --json
if command -v python3 > /dev/null 2>&1; then
    expect_eq "--json parses" "2 nas-01 True False aa:bb:cc:00:00:02 192.0.2.150 ok" "$(python3 -c '
import json, sys
d = json.load(sys.stdin); p = d["pins"]
print(len(p), p[0]["name"], p[0]["held"], p[1]["held"], p[1]["mac"][0], p[1]["lease_address"], d["leases"])' <<< "$OUT" 2>&1)"
fi
rm -f "$R/tmp/dhcp.leases"
run "$SH" openwrt-dhcp-static-list list
expect_has "no lease file: said so" "$OUT" "leases: absent (held cannot be known)"
expect_has "  and the pins still listed, held=no" "$OUT" "pin nas-01 mac=aa:bb:cc:00:00:01 address=192.0.2.20 held=no"
run "$SH" openwrt-dhcp-static-list list --bogus
expect_eq "unknown option refused" 2 "$RC"

heading "openwrt-dhcp-static-change: arguments ($SH)"
chg_router
: > "$STUB_LOG"
for bad in "pin --name sw-01 --mac aa:bb:cc:00:00:03" "pin --mac aa:bb:cc:00:00:03 --address 192.0.2.50" \
    "pin --name Sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50" "pin --name -sw --mac aa:bb:cc:00:00:03 --address 192.0.2.50" \
    "pin --name sw- --mac aa:bb:cc:00:00:03 --address 192.0.2.50" "pin --name sw_01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50" \
    "pin --name abcdefghijabcdefghijabcdefghijabc --mac aa:bb:cc:00:00:03 --address 192.0.2.50" \
    "pin --name sw-01 --mac aa:bb:cc:00:00 --address 192.0.2.50" "pin --name sw-01 --mac aa-bb-cc-00-00-03 --address 192.0.2.50" \
    "pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.256" "pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.0/24" \
    "pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.050" "pin --name sw-01 --mac aa:bb:cc:00:00:03 --address" \
    "pin-current" "pin-current --mac aa:bb:cc:00:00:03 --address 192.0.2.233" \
    "remove" "remove --name sw-01 --mac aa:bb:cc:00:00:03" "remove --address 192.0.2.20" \
    "add --name sw-01" "pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50 --bogus"; do
    # shellcheck disable=SC2086  # the case is split into words on purpose
    run "$SH" openwrt-dhcp-static-change $bad
    expect_eq "dhcp-static '$bad' refused (exit 2)" 2 "$RC"
done
expect_eq "no ubus call for any usage error" 0 "$(calls ubus)"

heading "openwrt-dhcp-static-change: preview and refusals ($SH)"
chg_router
: > "$STUB_LOG"
run "$SH" openwrt-dhcp-static-change pin --name sw-01 --mac AA:BB:CC:00:00:03 --address 192.0.2.50 --preview
expect_eq "preview exits 10" 10 "$RC"
expect_eq "preview: heading and the uci changes" "PREVIEW - nothing changed|uci set dhcp.cepin_sw_01=host|uci set dhcp.cepin_sw_01.name='sw-01'|uci set dhcp.cepin_sw_01.mac='aa:bb:cc:00:00:03'|uci set dhcp.cepin_sw_01.ip='192.0.2.50'|uci set dhcp.cepin_sw_01.ce_managed='openwrt-dhcp-static'" "$(paste -sd '|' <<< "$OUT")"
PIN_PREVIEW="$(tail -n +2 <<< "$OUT")"
expect_eq "preview made no ubus call" 0 "$(calls ubus)"
run "$SH" openwrt-dhcp-static-change pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 10.200.5.5 --preview
expect_eq "an address in a /16 network (old) passes" 10 "$RC"
P="openwrt-dhcp-static-change pin --mac aa:bb:cc:00:00:03"
# shellcheck disable=SC2086  # $P split into words on purpose
{
chg_refused "a name pinned already" "the name nas-01 is pinned already (dhcp.@host[0])" $P --name nas-01 --address 192.0.2.50
chg_refused "a MAC pinned already (any case)" "MAC aa:bb:cc:00:00:01 is pinned already (dhcp.@host[0], 192.0.2.20)" openwrt-dhcp-static-change pin --name sw-01 --mac AA:bb:CC:00:00:01 --address 192.0.2.50
chg_refused "an address pinned already" "address 192.0.2.21 is pinned already (dhcp.cepin_printer_01, printer-01)" $P --name sw-01 --address 192.0.2.21
chg_refused "an address outside every network" "address 203.0.113.9 lies outside every network of the router" $P --name sw-01 --address 203.0.113.9
chg_refused "a loopback address" "lies outside every network" $P --name sw-01 --address 127.0.0.5
chg_refused "the network address" "is the network or broadcast address of network lan (192.0.2.0/24)" $P --name sw-01 --address 192.0.2.0
chg_refused "the broadcast address" "is the network or broadcast address of network lan" $P --name sw-01 --address 192.0.2.255
chg_refused "the router's lan address" "address 192.0.2.1 is the router address of network lan" $P --name sw-01 --address 192.0.2.1
chg_refused "the router's mgmt address (CIDR ipaddr)" "address 198.51.100.10 is the router address of network mgmt" $P --name sw-01 --address 198.51.100.10
chg_refused "several reasons" "the name nas-01 is pinned already" openwrt-dhcp-static-change pin --name nas-01 --mac aa:bb:cc:00:00:02 --address 192.0.2.20 --preview
}
expect_has "  all listed" "$ERR" "address 192.0.2.20 is pinned already"
expect_eq "no change staged for any refusal" 0 "$(staged)"
: > "$STUB_LOG"
run "$SH" openwrt-dhcp-static-change pin --name printer-01 --mac AA:BB:CC:00:00:02 --address 192.0.2.21
expect_eq "the same pin again: exit 0" 0 "$RC"
expect_eq "  NO CHANGE, naming it" "NO CHANGE - printer-01 is pinned already: mac=aa:bb:cc:00:00:02 address=192.0.2.21 (section cepin_printer_01)" "$OUT"
expect_eq "  nothing staged or applied" 0 "$(grep -cE '^ubus call uci (add|set|delete|apply)' "$STUB_LOG")"

heading "openwrt-dhcp-static-change: apply ($SH)"
chg_router
: > "$STUB_LOG"
run "$SH" openwrt-dhcp-static-change pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50
expect_eq "pin exits 0" 0 "$RC"
expect_eq "heading" "APPLIED - dhcp-static pin sw-01" "$(head -n 1 <<< "$OUT")"
expect_eq "the applied changes are the preview's" "$PIN_PREVIEW" "$(sed -n '2,6p' <<< "$OUT")"
expect_eq "then the resulting pin and the reload" "pin sw-01 mac=aa:bb:cc:00:00:03 address=192.0.2.50 section=cepin_sw_01|dnsmasq: reloaded" "$(tail -n 2 <<< "$OUT" | paste -sd '|')"
expect_eq "call order: pending probe, session, grant, stage, apply, destroy" "confirm create grant stage apply destroy" "$(order)"
expect_has "applied without rollback" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":false'
[ ! -f "$D/rpcd.pending" ] && [ ! -e "$R/var/run/openwrt-network.pending" ] && pass "nothing left pending, no state file" || fail "nothing left pending, no state file"
expect_eq "dnsmasq reloaded once" "init dnsmasq reload" "$(grep '^init' "$STUB_LOG")"
expect_has "logged" "$(grep '^logger' "$STUB_LOG")" "dhcp-static pin sw-01 applied"
chg_router
touch "$D/init.dnsmasq.fail"
run "$SH" openwrt-dhcp-static-change pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50
expect_eq "a failing dnsmasq reload: still exit 0 (the pin is committed)" 0 "$RC"
expect_eq "  and said" "dnsmasq: reload failed; procd reloads it from the committed config" "$(tail -n 1 <<< "$OUT")"
chg_router
: > "$STUB_LOG"
run "$SH" openwrt-dhcp-static-change pin-current --mac aa:bb:cc:00:00:03 --preview
expect_eq "pin-current by MAC: preview" 10 "$RC"
expect_has "  the lease's address and host name" "$OUT" "uci set dhcp.cepin_sw_01.ip='192.0.2.233'"
expect_has "  the MAC in lower case" "$OUT" "uci set dhcp.cepin_sw_01.mac='aa:bb:cc:00:00:03'"
run "$SH" openwrt-dhcp-static-change pin-current --address 192.0.2.233 --name switch-1 --preview
expect_has "pin-current by address, --name given" "$OUT" "uci set dhcp.cepin_switch_1.name='switch-1'"
chg_refused "pin-current: a lease without a host name" "has no usable host name (*); give --name" openwrt-dhcp-static-change pin-current --address 192.0.2.234
run "$SH" openwrt-dhcp-static-change pin-current --address 192.0.2.234 --name cam-01 --preview
expect_eq "  with --name: preview" 10 "$RC"
run "$SH" openwrt-dhcp-static-change pin-current --mac aa:bb:cc:00:00:09
expect_eq "pin-current: no lease: exit 4" 4 "$RC"
expect_has "  said" "$ERR" "not found: no current lease for aa:bb:cc:00:00:09"
run "$SH" openwrt-dhcp-static-change pin-current --mac aa:bb:cc:00:00:01
expect_eq "pin-current of a device pinned to its lease: NO CHANGE, exit 0" "0|NO CHANGE - nas-01 is pinned already: mac=aa:bb:cc:00:00:01 address=192.0.2.20 (section @host[0])" "$RC|$OUT"
chg_refused "pin-current under another name" "MAC aa:bb:cc:00:00:01 is pinned already" openwrt-dhcp-static-change pin-current --mac aa:bb:cc:00:00:01 --name nas-02
: > "$STUB_LOG"
run "$SH" openwrt-dhcp-static-change pin-current --mac aa:bb:cc:00:00:03
expect_eq "pin-current applied" "APPLIED - dhcp-static pin-current sw-01" "$(head -n 1 <<< "$OUT")"
expect_eq "  the resulting pin" "pin sw-01 mac=aa:bb:cc:00:00:03 address=192.0.2.233 section=cepin_sw_01" "$(tail -n 2 <<< "$OUT" | head -n 1)"

heading "openwrt-dhcp-static-change: remove ($SH)"
chg_router
: > "$STUB_LOG"
run "$SH" openwrt-dhcp-static-change remove --name nas-01 --preview
expect_eq "remove a pin made by hand, by name: preview, by its real section name" "PREVIEW - nothing changed|uci delete dhcp.cfg020002" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dhcp-static-change remove --mac AA:BB:CC:00:00:02
expect_eq "remove ours by MAC: exit 0" 0 "$RC"
expect_eq "  heading, change, the removed pin, reload" "APPLIED - dhcp-static remove aa:bb:cc:00:00:02|uci delete dhcp.cepin_printer_01|removed: pin printer-01 mac=aa:bb:cc:00:00:02 address=192.0.2.21 section=cepin_printer_01 ours=yes|dnsmasq: reloaded" "$(paste -sd '|' <<< "$OUT")"
expect_has "  staged as a delete" "$(cat "$D/staged")" '"section":"cepin_printer_01"'
run "$SH" openwrt-dhcp-static-change remove --name nosuch
expect_eq "remove of no such pin: exit 4" 4 "$RC"
expect_has "  said" "$ERR" "not found: no pin with name nosuch"
printf '\nconfig host\n\toption name %s\n\toption mac %s\n' "'nas-01'" "'aa:bb:cc:00:00:07'" >> "$D/uci.export.dhcp"
chg_refused "remove: a name two pins have" "more than one pin matches; nothing removed" openwrt-dhcp-static-change remove --name nas-01

heading "openwrt-dhcp-static-change: pending and failures ($SH)"
chg_router
echo 'ffffffffffffffffffffffffffffffff' > "$D/rpcd.pending"
chg_refused "a pin while an apply with rollback is pending" "another apply with rollback is pending" openwrt-dhcp-static-change pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50
run "$SH" openwrt-dhcp-static-change pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50 --preview
expect_eq "  a preview is not blocked" 10 "$RC"
chg_router
touch "$D/fail.apply"
: > "$STUB_LOG"
run "$SH" openwrt-dhcp-static-change pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50
expect_eq "an apply failure: exit 1" 1 "$RC"
expect_has "  says nothing changed" "$ERR" "failed, nothing changed: ubus call uci apply failed"
expect_eq "  no reload" 0 "$(calls init)"
chg_router
touch "$D/fail.stage.3"
run "$SH" openwrt-dhcp-static-change pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50
expect_eq "a staging failure: exit 1" 1 "$RC"
expect_has "  says which" "$ERR" "staging change 3"
done

for SH in "${SHELLS[@]}"; do
heading "openwrt-dns-host-list ($SH)"
chg_router
run "$SH" openwrt-dns-host-list list
expect_eq "list: a record by hand, one of ours, the result line" "host nas address=192.0.2.20 section=@domain[0] ours=no|host nas address=2001:db8::20 section=cedns_nas6 ours=yes|ok: 2 records" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns-host-list list --json
expect_eq "--json" '{"records":[{"section":"@domain[0]","name":"nas","address":"192.0.2.20","family":"ipv4","ours":false},{"section":"cedns_nas6","name":"nas","address":"2001:db8::20","family":"ipv6","ours":true}]}' "$OUT"
run "$SH" openwrt-dns-host-list list extra
expect_eq "an extra argument refused" 2 "$RC"

heading "openwrt-dns-host-change ($SH)"
chg_router
: > "$STUB_LOG"
for bad in "add --name Nas --address 192.0.2.30" "add --name nas..lan --address 192.0.2.30" "add --name .nas --address 192.0.2.30" \
    "add --name nas. --address 192.0.2.30" "add --name -nas --address 192.0.2.30" "add --name nas-.lan --address 192.0.2.30" \
    "add --name na_s --address 192.0.2.30" "add --name a234567890123456789012345678901234567890123456789012345678901234.lan --address 192.0.2.30" \
    "add --name nas --address 192.0.2.300" "add --name nas --address 2001:db8::/64" "add --name nas --address nas" \
    "add --name nas" "remove --address 192.0.2.20" "remove --name nas --bogus" "list"; do
    # shellcheck disable=SC2086  # the case is split into words on purpose
    run "$SH" openwrt-dns-host-change $bad
    expect_eq "dns-host '$bad' refused (exit 2)" 2 "$RC"
done
expect_eq "no ubus call for any usage error" 0 "$(calls ubus)"
run "$SH" openwrt-dns-host-change add --name printer.lan --address 192.0.2.30 --preview
expect_eq "add preview" "PREVIEW - nothing changed|uci set dhcp.cedns_printer_lan=domain|uci set dhcp.cedns_printer_lan.name='printer.lan'|uci set dhcp.cedns_printer_lan.ip='192.0.2.30'|uci set dhcp.cedns_printer_lan.ce_managed='openwrt-dns-host'" "$(paste -sd '|' <<< "$OUT")"
expect_eq "  exit 10, no ubus call" "10 0" "$RC $(calls ubus)"
run "$SH" openwrt-dns-host-change add --name nas6 --address 192.0.2.40 --preview
expect_has "a section name taken: the next free one" "$OUT" "uci set dhcp.cedns_nas6_2=domain"
run "$SH" openwrt-dns-host-change add --name nas --address 192.0.2.20
expect_eq "the same record again: NO CHANGE, exit 0" "0|NO CHANGE - nas has address 192.0.2.20 already (section @domain[0])" "$RC|$OUT"
run "$SH" openwrt-dns-host-change add --name nas --address 2001:DB8::20
expect_eq "  the same in upper case too" "0|NO CHANGE - nas has address 2001:db8::20 already (section cedns_nas6)" "$RC|$OUT"
chg_refused "another IPv4 address for the name" "nas has IPv4 address 192.0.2.20 already (dhcp.@domain[0]); remove that first" openwrt-dns-host-change add --name nas --address 192.0.2.21
chg_refused "another IPv6 address for the name" "nas has IPv6 address 2001:db8::20 already (dhcp.cedns_nas6)" openwrt-dns-host-change add --name nas --address 2001:db8::21
: > "$STUB_LOG"
run "$SH" openwrt-dns-host-change add --name printer.lan --address 192.0.2.30
expect_eq "add: exit 0" 0 "$RC"
expect_eq "  heading, changes, the record" "APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_host|uci set dhcp.cedns_printer_lan=domain|uci set dhcp.cedns_printer_lan.name='printer.lan'|uci set dhcp.cedns_printer_lan.ip='192.0.2.30'|uci set dhcp.cedns_printer_lan.ce_managed='openwrt-dns-host'|host printer.lan address=192.0.2.30 section=cedns_printer_lan ours=yes" "$(paste -sd '|' <<< "$OUT")"
expect_has "  with rollback and the default window" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":true,"timeout":60'
expect_eq "  call order" "confirm create grant stage apply destroy" "$(order)"
expect_has "  the state: op, token, check, health" "$(pending_state)" "op=dns-host-add"
expect_has "  the state names the confirm" "$(pending_state)" "name=dns_host"
expect_has "  the state checks the section and its address" "$(pending_state)" "check=dhcp.cedns_printer_lan=present dhcp.cedns_printer_lan.ip==192.0.2.30"
expect_has "  the state carries health=dns" "$(pending_state)" "health=dns"
rm -f "$D/rpcd.pending" "$R/var/run/openwrt-network.pending"
run "$SH" openwrt-dns-host-change add --name printer.lan --address 192.0.2.30 --window 45
expect_has "  --window: the heading" "$OUT" "APPLIED - rollback in 45 s unless confirmed: openwrt-network-confirm confirm dns_host"
expect_has "  --window: to rpcd" "$(grep 'call uci apply' "$STUB_LOG" | tail -n 1)" '"rollback":true,"timeout":45'
rm -f "$D/rpcd.pending" "$R/var/run/openwrt-network.pending"
run "$SH" openwrt-dns-host-change add --name printer.lan --address 192.0.2.30 --window 5
expect_eq "  --window 5 refused (exit 2)" 2 "$RC"
rm -f "$D/rpcd.pending" "$R/var/run/openwrt-network.pending"
run "$SH" openwrt-dns-host-change add --name printer.lan --address 192.0.2.30
rm -f "$D/rpcd.pending"
run "$SH" openwrt-network-confirm confirm dns_host
expect_eq "  no confirm in the window: a late confirm says ROLLED BACK" "1|ROLLED BACK dns-host-add dns_host: too late, rpcd restored the configs when the window closed" "$RC|$(head -n 1 <<< "$OUT")"
run "$SH" openwrt-dns-host-change remove --name nas --preview
expect_eq "remove both records of a name (one by hand: its real name)" "PREVIEW - nothing changed|uci delete dhcp.cfg040004|uci delete dhcp.cedns_nas6" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns-host-change remove --name nas --address 2001:db8::20
expect_eq "remove one record by address" "APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_host|uci delete dhcp.cedns_nas6|removed: host nas address=2001:db8::20 section=cedns_nas6 ours=yes" "$(paste -sd '|' <<< "$OUT")"
expect_has "  the state checks the section gone" "$(pending_state)" "check=dhcp.cedns_nas6=absent"
rm -f "$D/rpcd.pending" "$R/var/run/openwrt-network.pending"
run "$SH" openwrt-dns-host-change remove --name nas
expect_has "remove both: the state checks both gone" "$(pending_state)" "check=dhcp.cfg040004=absent dhcp.cedns_nas6=absent"
expect_has "  health=dns" "$(pending_state)" "health=dns"
rm -f "$D/rpcd.pending" "$R/var/run/openwrt-network.pending"
run "$SH" openwrt-dns-host-change remove --name nas --address 192.0.2.99
expect_eq "remove of no such record: exit 4" 4 "$RC"
expect_has "  said" "$ERR" "not found: no host record nas with address 192.0.2.99"
# names stored with capitals (T-169): LuCI keeps them as typed, DNS ignores case
cat >> "$D/uci.export.dhcp" <<'EOF'

config domain
	option name 'Grandstream-cordless'
	option ip '192.0.2.103'

config domain
	option name 'archer-MR600'
	option ip '192.0.2.2'

config domain 'archer6'
	option name 'Archer-mr600'
	option ip '2001:db8::2'
EOF
while IFS='|' read -r given want; do
    # shellcheck disable=SC2086  # the case is split into words on purpose
    run "$SH" openwrt-dns-host-change remove --name $given
    expect_eq "remove --name $given: found, the name printed as stored" "0|$want" "$RC|$(tail -n +2 <<< "$OUT" | paste -sd '|')"
    rm -f "$D/rpcd.pending" "$R/var/run/openwrt-network.pending"
done <<'NAMES'
Grandstream-cordless|uci delete dhcp.cfg060006|removed: host Grandstream-cordless address=192.0.2.103 section=cfg060006 ours=no
grandstream-cordless|uci delete dhcp.cfg060006|removed: host Grandstream-cordless address=192.0.2.103 section=cfg060006 ours=no
Grandstream-cordless --address 192.0.2.103|uci delete dhcp.cfg060006|removed: host Grandstream-cordless address=192.0.2.103 section=cfg060006 ours=no
grandstream-cordless --address 192.0.2.103|uci delete dhcp.cfg060006|removed: host Grandstream-cordless address=192.0.2.103 section=cfg060006 ours=no
archer-MR600|uci delete dhcp.cfg070007|uci delete dhcp.archer6|removed: host archer-MR600 address=192.0.2.2 section=cfg070007 ours=no|removed: host Archer-mr600 address=2001:db8::2 section=archer6 ours=no
archer-mr600|uci delete dhcp.cfg070007|uci delete dhcp.archer6|removed: host archer-MR600 address=192.0.2.2 section=cfg070007 ours=no|removed: host Archer-mr600 address=2001:db8::2 section=archer6 ours=no
archer-MR600 --address 192.0.2.2|uci delete dhcp.cfg070007|removed: host archer-MR600 address=192.0.2.2 section=cfg070007 ours=no
archer-mr600 --address 192.0.2.2|uci delete dhcp.cfg070007|removed: host archer-MR600 address=192.0.2.2 section=cfg070007 ours=no
NAS --address 192.0.2.20|uci delete dhcp.cfg040004|removed: host nas address=192.0.2.20 section=cfg040004 ours=no
NAMES
run "$SH" openwrt-dns-host-change remove --name Archer-MR600 --address 192.0.2.99
expect_eq "remove, another address: exit 4, the name as given" "4|not found: no host record Archer-MR600 with address 192.0.2.99; nothing changed" "$RC|$ERR"
run "$SH" openwrt-dns-host-change remove --name Archer
expect_eq "remove, only the start of a stored name: exit 4" "4|not found: no host record Archer; nothing changed" "$RC|$ERR"
for bad in "remove --name Nas..lan" "remove --name -Nas" "remove --name Nas-.lan" "remove --name Na_s" \
    "remove --name A234567890123456789012345678901234567890123456789012345678901234.lan"; do
    # shellcheck disable=SC2086
    run "$SH" openwrt-dns-host-change $bad
    expect_eq "dns-host '$bad' refused (exit 2)" 2 "$RC"
done
run "$SH" openwrt-dns-host-change remove --name "nas
"
expect_eq "remove of a name ending in a newline refused (exit 2)" 2 "$RC"
run "$SH" openwrt-dns-host-change add --name Printer.lan --address 192.0.2.30
expect_has "add keeps the lower-case rule, and says so" "$RC $ERR" "2 openwrt-dns-host-change: --name: a DNS name in lower case (nas.lan)"
run "$SH" openwrt-dns-host-change add --name archer-mr600 --address 192.0.2.2
expect_eq "add of a name stored with capitals, the same address: NO CHANGE" "0|NO CHANGE - archer-MR600 has address 192.0.2.2 already (section @domain[3])" "$RC|$OUT"
rm -f "$D/rpcd.pending" "$R/var/run/openwrt-network.pending"
chg_refused "add of a name stored with capitals, another IPv4 address" "archer-MR600 has IPv4 address 192.0.2.2 already (dhcp.@domain[3]); remove that first" openwrt-dns-host-change add --name archer-mr600 --address 192.0.2.3
rm -f "$D/rpcd.pending" "$R/var/run/openwrt-network.pending"
chg_refused "add of a name stored with capitals, another IPv6 address" "Archer-mr600 has IPv6 address 2001:db8::2 already (dhcp.archer6); remove that first" openwrt-dns-host-change add --name archer-mr600 --address 2001:db8::3
rm -f "$D/rpcd.pending" "$R/var/run/openwrt-network.pending"
run "$SH" openwrt-dns-host-change add --name grandstream-cordless --address 2001:db8::103 --preview
expect_has "  an address of the other family is added, in lower case" "$RC $OUT" "uci set dhcp.cedns_grandstream_cordless.name='grandstream-cordless'"
echo 'ffffffffffffffffffffffffffffffff' > "$D/rpcd.pending"
chg_refused "an add while an apply with rollback is pending" "another apply with rollback is pending" openwrt-dns-host-change add --name printer.lan --address 192.0.2.30
done

# fw_router: chg_router plus firewall sections the firewall changes look at:
# a forward by hand, one of ours, an SNAT redirect (no port forward), a rule
# by hand, a rule of ours and a block of ours.
fw_router() {
    chg_router
    cat >> "$D/uci.export.firewall" <<'EOF'

config redirect
	option name 'byhand'
	option target 'DNAT'
	option src 'wan'
	option proto 'tcp'
	option src_dport '2222'
	option dest_ip '192.0.2.10'
	option dest_port '22'

config redirect 'cepf_dns'
	option name 'dns'
	option target 'DNAT'
	option src 'wan'
	option proto 'tcp udp'
	option src_dport '5353'
	option dest 'lan'
	option dest_ip '192.0.2.53'
	option dest_port '53'
	option family 'ipv4'

config redirect
	option name 'snat-out'
	option target 'SNAT'
	option src 'lan'
	option dest 'wan'
	option src_dip '203.0.113.200'

config rule
	option name 'Allow-agent'
	option src 'lan'
	option proto 'tcp'
	option dest_port '7443'
	option target 'ACCEPT'

config rule 'cerule_ssh6'
	option name 'ssh6'
	option src 'wan'
	option dest 'lan'
	list src_ip '2001:db8:5::/48'
	list dest_ip '2001:db8::20'
	option proto 'tcp'
	option dest_port '22'
	option family 'ipv6'
	option target 'ACCEPT'

config rule 'ceblock_aabbcc000009'
	option name 'ce-block-aa:bb:cc:00:00:09'
	option src '*'
	option dest 'wan'
	option src_mac 'aa:bb:cc:00:00:09'
	option proto 'all'
	option target 'REJECT'
EOF
}
PF="add --name web --zone wan --proto tcp --port 8080 --to 192.0.2.20 --to-port 80"

for SH in "${SHELLS[@]}"; do
heading "openwrt-port-forward-list ($SH)"
fw_router
run "$SH" openwrt-port-forward-list list
expect_eq "list: by hand, ours (proto list joined by ,); SNAT left out" "forward byhand src=wan proto=tcp port=2222 to=192.0.2.10:22 section=@redirect[0] ours=no|forward dns src=wan proto=tcp,udp port=5353 to=192.0.2.53:53 dest=lan family=ipv4 section=cepf_dns ours=yes|ok: 2 forwards" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-port-forward-list list --json
expect_eq "--json" '{"forwards":[{"section":"@redirect[0]","name":"byhand","ours":false,"src":"wan","proto":"tcp","src_dport":"2222","dest_ip":"192.0.2.10","dest_port":"22"},{"section":"cepf_dns","name":"dns","ours":true,"src":"wan","proto":"tcp udp","src_dport":"5353","dest":"lan","dest_ip":"192.0.2.53","dest_port":"53","family":"ipv4"}]}' "$OUT"

heading "openwrt-port-forward-change: arguments ($SH)"
fw_router
: > "$STUB_LOG"
for bad in "--name Web" "--name web_" "--name a__b" "--name abcdefghijabcdefghijk" "--zone w-an" "--zone abcdefghijkl" \
    "--proto sctp" "--proto all" "--port 0" "--port 65536" "--port 10-5" "--port 5-5" "--port 8080-" "--to 192.0.2" "--to 2001:db8::1" \
    "--to-port 0" "--from 203.0.113.0/33" "--from 203.0.113.5,203.0.113.5" "--from 203.0.113.5,,203.0.113.6" \
    "--from 1.0.0.1,1.0.0.2,1.0.0.3,1.0.0.4,1.0.0.5,1.0.0.6,1.0.0.7,1.0.0.8,1.0.0.9" "--from 2001:db8::/48" "--window 9" "--bogus x"; do
    # shellcheck disable=SC2086  # PF then the bad pair, split into words
    run "$SH" openwrt-port-forward-change $PF $bad
    expect_eq "port-forward add $bad refused (exit 2)" 2 "$RC"
done
run "$SH" openwrt-port-forward-change add --name web --zone wan --proto tcp --port 8080-8090 --to 192.0.2.20 --to-port 80
expect_eq "--to-port with a port range refused" 2 "$RC"
run "$SH" openwrt-port-forward-change add --name web --zone wan --proto tcp --to 192.0.2.20
expect_eq "add without --port refused" 2 "$RC"
run "$SH" openwrt-port-forward-change remove --name web --zone wan
expect_eq "remove with --zone refused" 2 "$RC"
expect_eq "no ubus call for any usage error" 0 "$(calls ubus)"

heading "openwrt-port-forward-change: preview and refusals ($SH)"
fw_router
: > "$STUB_LOG"
# shellcheck disable=SC2086
run "$SH" openwrt-port-forward-change $PF --from 203.0.113.5,198.51.100.0/24 --preview
expect_eq "preview exits 10" 10 "$RC"
expect_eq "preview: one section per source, the inner zone found" "PREVIEW - nothing changed|uci set firewall.cepf_web=redirect|uci set firewall.cepf_web.name='web'|uci set firewall.cepf_web.target='DNAT'|uci set firewall.cepf_web.src='wan'|uci set firewall.cepf_web.proto='tcp'|uci set firewall.cepf_web.src_dport='8080'|uci set firewall.cepf_web.dest='lan'|uci set firewall.cepf_web.dest_ip='192.0.2.20'|uci set firewall.cepf_web.dest_port='80'|uci set firewall.cepf_web.family='ipv4'|uci set firewall.cepf_web.src_ip='203.0.113.5'|uci set firewall.cepf_web__2=redirect|uci set firewall.cepf_web__2.name='web'|uci set firewall.cepf_web__2.target='DNAT'|uci set firewall.cepf_web__2.src='wan'|uci set firewall.cepf_web__2.proto='tcp'|uci set firewall.cepf_web__2.src_dport='8080'|uci set firewall.cepf_web__2.dest='lan'|uci set firewall.cepf_web__2.dest_ip='192.0.2.20'|uci set firewall.cepf_web__2.dest_port='80'|uci set firewall.cepf_web__2.family='ipv4'|uci set firewall.cepf_web__2.src_ip='198.51.100.0/24'" "$(paste -sd '|' <<< "$OUT")"
expect_eq "preview made no ubus call" 0 "$(calls ubus)"
run "$SH" openwrt-port-forward-change add --name web --zone wan --proto tcpudp --port 8000-8010 --to 192.0.2.20 --preview
expect_has "a range, tcpudp, no --to-port: inner ports = outer" "$OUT" "uci set firewall.cepf_web.dest_port='8000-8010'"
expect_has "  proto as fw4 writes it" "$OUT" "uci set firewall.cepf_web.proto='tcp udp'"
expect_lacks "  no src_ip without --from" "$OUT" "src_ip"
run "$SH" openwrt-port-forward-change add --name web --zone wan --proto udp --port 2200-2300 --to 192.0.2.20 --preview
expect_eq "udp over a tcp forward's port: no conflict" 10 "$RC"
W="--name web --proto tcp --port 8080"
# shellcheck disable=SC2086
{
chg_refused "a zone that does not exist" "zone dmz does not exist" openwrt-port-forward-change add $W --zone dmz --to 192.0.2.20
chg_refused "an inner address in no network (a live address only)" "203.0.113.9 lies in no network of the router" openwrt-port-forward-change add $W --zone wan --to 203.0.113.9
chg_refused "the router's own address" "192.0.2.1 is the router address of network lan" openwrt-port-forward-change add $W --zone wan --to 192.0.2.1
chg_refused "a broadcast address" "192.0.2.255 is the network or broadcast address of network lan" openwrt-port-forward-change add $W --zone wan --to 192.0.2.255
chg_refused "a network in no zone" "network mgmt (which holds 198.51.100.20) is in no firewall zone" openwrt-port-forward-change add $W --zone wan --to 198.51.100.20
chg_refused "an inner address in the outer zone" "192.0.2.20 is in zone lan itself (network lan)" openwrt-port-forward-change add $W --zone lan --to 192.0.2.20
chg_refused "a port a hand-made forward has" "firewall.@redirect[0] (byhand) forwards tcp port 2222 from wan already" openwrt-port-forward-change add --name web --zone wan --proto tcp --port 2200-2300 --to 192.0.2.20
chg_refused "a port another forward of ours has (tcpudp)" "firewall.cepf_dns (dns) forwards tcp udp port 5353 from wan already" openwrt-port-forward-change add --name web --zone wan --proto udp --port 5353 --to 192.0.2.20
chg_refused "a forward of that name, made otherwise" "firewall.cepf_dns exists (a port forward named dns, made otherwise)" openwrt-port-forward-change add --name dns --zone wan --proto tcpudp --port 5354 --to 192.0.2.53 --to-port 53
}
expect_eq "no change staged for any refusal" 0 "$(staged)"
: > "$STUB_LOG"
run "$SH" openwrt-port-forward-change add --name dns --zone wan --proto tcpudp --port 5353 --to 192.0.2.53 --to-port 53
expect_eq "the same forward again: NO CHANGE, exit 0" 0 "$RC"
expect_eq "  says so and shows it" "NO CHANGE - port forward dns is there already|uci set firewall.cepf_dns=redirect" "$(head -n 2 <<< "$OUT" | paste -sd '|')"
expect_eq "  nothing staged or applied" 0 "$(grep -cE '^ubus call uci (add|set|delete|apply)' "$STUB_LOG")"

heading "openwrt-port-forward-change: apply, confirm, remove ($SH)"
fw_router
: > "$STUB_LOG"
# shellcheck disable=SC2086
run "$SH" openwrt-port-forward-change $PF --window 30
expect_eq "add exits 0" 0 "$RC"
expect_eq "heading names the confirm" "APPLIED - rollback in 30 s unless confirmed: openwrt-network-confirm confirm web" "$(head -n 1 <<< "$OUT")"
expect_eq "call order" "confirm create grant stage apply destroy" "$(order)"
expect_has "applied with rollback" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":true,"timeout":30'
expect_eq "state: kind, name, check" "op=port-forward-add|name=web|check=firewall.cepf_web=present" "$(grep -E '^(op|name|check)=' "$R/var/run/openwrt-network.pending" | paste -sd '|')"
run "$SH" openwrt-network-confirm status
expect_has "status names it" "$OUT" "PENDING port-forward-add web: rollback in"
# shellcheck disable=SC2086
run "$SH" openwrt-port-forward-change add --name web2 --zone wan --proto tcp --port 8081 --to 192.0.2.20
expect_eq "a second change while it is pending: refused" 3 "$RC"
expect_has "  naming it" "$ERR" "port-forward-add web is still waiting for its confirm"
run "$SH" openwrt-dns-host-change add --name printer.lan --address 192.0.2.30
expect_eq "  so is a dns host change" 3 "$RC"
run "$SH" openwrt-network-confirm confirm web
expect_eq "confirm web" "CONFIRMED port-forward-add web: kept|firewall: reloaded, 0 stale chains deleted" "$(paste -sd '|' <<< "$OUT")"
# shellcheck disable=SC2086
run "$SH" openwrt-port-forward-change $PF
rm -f "$D/rpcd.pending"
run "$SH" openwrt-network-confirm confirm web
expect_eq "rpcd's window passed, no cepf_web in the config: too late" "1|ROLLED BACK port-forward-add web: too late, rpcd restored the configs when the window closed" "$RC|$(head -n 1 <<< "$OUT")"
# shellcheck disable=SC2086
run "$SH" openwrt-port-forward-change $PF
rm -f "$D/rpcd.pending"
printf '\nconfig redirect %s\n\toption name %s\n' "'cepf_web'" "'web'" >> "$D/uci.export.firewall"
run "$SH" openwrt-network-confirm confirm web
expect_eq "rpcd lost it, cepf_web in the config: KEPT (the state's check)" "0|KEPT port-forward-add web: rpcd had no rollback pending (restarted?), and the change is in place" "$RC|$(head -n 1 <<< "$OUT")"
fw_router
: > "$STUB_LOG"
run "$SH" openwrt-port-forward-change remove --name dns --preview
expect_eq "remove preview" "PREVIEW - nothing changed|uci delete firewall.cepf_dns" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-port-forward-change remove --name dns --window 10
expect_eq "remove applied" "APPLIED - rollback in 10 s unless confirmed: openwrt-network-confirm confirm dns|uci delete firewall.cepf_dns" "$(paste -sd '|' <<< "$OUT")"
expect_has "  state check: gone" "$(cat "$R/var/run/openwrt-network.pending")" "check=firewall.cepf_dns=absent"
run "$SH" openwrt-network-confirm rollback dns
expect_has "rollback dns" "$OUT" "ROLLED BACK port-forward-remove dns"
chg_refused "remove of a hand-made forward" "the forward named byhand (firewall.@redirect[0]) was not made by openwrt-port-forward-change: not removed" openwrt-port-forward-change remove --name byhand
run "$SH" openwrt-port-forward-change remove --name nosuch
expect_eq "remove of no such forward: exit 4" 4 "$RC"
expect_has "  said" "$ERR" "not found: no port forward named nosuch"
fw_router
touch "$D/fail.apply"
# shellcheck disable=SC2086
run "$SH" openwrt-port-forward-change $PF
expect_eq "an apply failure: exit 1, no state" "1|no" "$RC|$([ -e "$R/var/run/openwrt-network.pending" ] && echo yes || echo no)"
done

SSH6="add --name ssh6 --src wan --dest lan --src-ip 2001:db8:5::/48 --dest-ip 2001:db8::20 --proto tcp --port 22 --target accept"
for SH in "${SHELLS[@]}"; do
heading "openwrt-firewall-rule-list ($SH)"
fw_router
run "$SH" openwrt-firewall-rule-list list
expect_eq "list: by hand (to the router), ours (IPv6), a block" "rule Allow-agent src=lan dest=router proto=tcp dest_port=7443 target=ACCEPT section=@rule[0] ours=no|rule ssh6 src=wan dest=lan src_ip=2001:db8:5::/48 dest_ip=2001:db8::20 proto=tcp dest_port=22 family=ipv6 target=ACCEPT section=cerule_ssh6 ours=yes|rule ce-block-aa:bb:cc:00:00:09 src=* dest=wan src_mac=aa:bb:cc:00:00:09 proto=all target=REJECT section=ceblock_aabbcc000009 ours=block|ok: 3 rules" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-firewall-rule-list list --json
expect_has "--json: lists as arrays" "$OUT" '{"section":"cerule_ssh6","name":"ssh6","ours":true,"block":false,"src":"wan","dest":"lan","src_ip":["2001:db8:5::/48"],"dest_ip":["2001:db8::20"],"proto":["tcp"],"dest_port":"22","family":"ipv6","target":"ACCEPT"}'
if command -v python3 > /dev/null 2>&1; then
    expect_eq "--json parses" "3 router True" "$(python3 -c 'import json,sys; d=json.load(sys.stdin)["rules"]; print(len(d), d[0]["dest"], d[2]["block"])' <<< "$OUT" 2>&1)"
fi

heading "openwrt-firewall-rule-change: arguments ($SH)"
fw_router
: > "$STUB_LOG"
for bad in "--name Ssh6" "--name ssh__6" "--src a-b" "--dest a-b" "--target allow" "--proto sctp" "--port 0" "--port 23-22" \
    "--src-ip 2001:db8::/129" "--src-ip 192.0.2.0/33" "--src-ip host.example" "--src-ip 2001:db8:5::/48,2001:db8:5::/48" \
    "--src-ip 192.0.2.1/24/1" "--dest-ip 192.0.2.20" "--family 5" "--family 4" "--window 601" "--bogus x" "--src-mac"; do
    # shellcheck disable=SC2086  # SSH6 then the bad pair, split into words
    run "$SH" openwrt-firewall-rule-change $SSH6 $bad
    expect_eq "rule add $bad refused (exit 2)" 2 "$RC"
done
for bad in "add --name r1 --src wan --dest lan" "add --name r1 --src wan --target accept" \
    "add --name r1 --src wan --dest lan --target accept --port 22" "add --name r1 --src wan --dest lan --target accept --proto icmp --port 22" \
    "add --name r1 --src wan --dest lan --target accept --src-ip 1.0.0.1,1.0.0.2,1.0.0.3,1.0.0.4,1.0.0.5,1.0.0.6,1.0.0.7,1.0.0.8,1.0.0.9,1.0.0.10,1.0.0.11,1.0.0.12,1.0.0.13,1.0.0.14,1.0.0.15,1.0.0.16,1.0.0.17" \
    "add --name r1 --src wan --dest lan --target accept --src-ip 203.0.113.5 --dest-ip 2001:db8::20" \
    "add --name r1 --src wan --dest lan --target accept --src-ip 2001:db8::5 --family 4" \
    "remove --name r1 --src wan" "remove --name r1 --src-mac aa:bb:cc:00:00:05" "remove"; do
    # shellcheck disable=SC2086
    run "$SH" openwrt-firewall-rule-change $bad
    expect_eq "rule '$bad' refused (exit 2)" 2 "$RC"
done
# a port list: each bad entry is refused, named
while IFS='|' read -r plist named; do
    run "$SH" openwrt-firewall-rule-change add --name r1 --src wan --dest lan --target accept --proto tcp --port "$plist"
    expect_eq "port list '$plist' refused (exit 2)" 2 "$RC"
    expect_has "  names '$named'" "$ERR" "$named"
done <<'PLISTS'
80,443,0,7443|--port: 0 is not a port 1-65535
80,65536|--port: 65536 is not a port 1-65535
80,http|--port: http is not a port 1-65535
80,080|--port: 080 is not a port 1-65535
80,8010-8000|--port: 8010-8000 runs backwards
80,1-2-3|--port: 1-2-3 is not a port or a range P1-P2
80,8000-x|--port: 8000-x is not a range P1-P2
80,443,80|--port names 80 twice
8000-8010,8000-8010|--port names 8000-8010 twice
8000-8010,8005|--port: 8005 overlaps 8000-8010
8005,8000-8010|--port: 8000-8010 overlaps 8005
8000-8010,8010-8020|--port: 8010-8020 overlaps 8000-8010
80,,443|--port: an empty entry
80,443,|--port: an empty entry
,80|--port: an empty entry
1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17|--port: at most 16 ports or ranges
PLISTS
# a MAC list: each bad entry is refused, named (T-170)
while IFS='|' read -r mlist named; do
    run "$SH" openwrt-firewall-rule-change add --name r1 --src lan --dest router --target accept --src-mac "$mlist"
    expect_eq "MAC list '$mlist' refused (exit 2)" 2 "$RC"
    expect_has "  says '$named'" "$ERR" "$named"
done <<'MACLISTS'
|--src-mac: an empty entry
aa:bb:cc:00:00:05,|--src-mac: an empty entry
,aa:bb:cc:00:00:05|--src-mac: an empty entry
aa:bb:cc:00:00:05,,aa:bb:cc:00:00:06|--src-mac: an empty entry
aa:bb:cc:00:00|--src-mac: aa:bb:cc:00:00 is not six pairs
aa:bb:cc:00:00:05:06|--src-mac: aa:bb:cc:00:00:05:06 is not six pairs
aa:bb:cc:0:0:5|--src-mac: aa:bb:cc:0:0:5 is not six pairs
aa-bb-cc-00-00-05|--src-mac: aa-bb-cc-00-00-05 is not six pairs
aabbcc000005|--src-mac: aabbcc000005 is not six pairs
aa:bb:cc:00:00:0g|--src-mac: aa:bb:cc:00:00:0g is not six pairs
!aa:bb:cc:00:00:05|--src-mac: !aa:bb:cc:00:00:05 is not six pairs
aa:bb:cc:00:00:05 aa:bb:cc:00:00:06|is not six pairs
aa:bb:cc:00:00:05,192.0.2.10|--src-mac: 192.0.2.10 is not six pairs
aa:bb:cc:00:00:05,aa:bb:cc:00:00:06,aa:bb:cc:00:00:05|--src-mac names aa:bb:cc:00:00:05 twice
aa:bb:cc:00:00:05,AA:BB:CC:00:00:05|--src-mac names aa:bb:cc:00:00:05 twice
aa:bb:cc:00:01:00,aa:bb:cc:00:01:01,aa:bb:cc:00:01:02,aa:bb:cc:00:01:03,aa:bb:cc:00:01:04,aa:bb:cc:00:01:05,aa:bb:cc:00:01:06,aa:bb:cc:00:01:07,aa:bb:cc:00:01:08,aa:bb:cc:00:01:09,aa:bb:cc:00:01:0a,aa:bb:cc:00:01:0b,aa:bb:cc:00:01:0c,aa:bb:cc:00:01:0d,aa:bb:cc:00:01:0e,aa:bb:cc:00:01:0f,aa:bb:cc:00:01:10|--src-mac: at most 16 MAC addresses
MACLISTS
expect_has "the usage says what a MAC can and cannot do" "$(paste -sd ' ' <<< "$ERR" | tr -s ' ')" "A MAC matches only a machine on the same layer-2 segment as the router, and its owner can set it: it identifies a machine, it does not authenticate it"
run "$SH" openwrt-firewall-rule-change add --name r1 --src wan --dest lan --target accept --proto icmp --port 80,443
expect_eq "a port list needs tcp, udp or tcpudp (exit 2)" 2 "$RC"
run "$SH" openwrt-firewall-rule-change add --name r1 --src wan --dest lan --target accept --port 80,443
expect_has "the usage names the name rule" "$ERR" "NAME: a-z first, then a-z 0-9 _, at most 20 characters"
run "$SH" openwrt-firewall-rule-change add --name abcdefghij_klmnopqrst1 --src wan --dest lan --target accept
expect_eq "a name of 22 characters refused (exit 2)" 2 "$RC"
expect_has "  the reason names the limit" "$ERR" "at most 20 characters"
expect_eq "no ubus call for any usage error" 0 "$(calls ubus)"

heading "openwrt-firewall-rule-change: preview and refusals ($SH)"
fw_router
: > "$STUB_LOG"
run "$SH" openwrt-firewall-rule-change add --name ssh_in --src wan --dest lan --src-ip 2001:DB8:5::7,2001:db8:6::/48 --dest-ip 2001:db8::20 --proto tcp --port 22 --target accept --preview
expect_eq "an inbound IPv6 rule naming the outside hosts" "PREVIEW - nothing changed|uci set firewall.cerule_ssh_in=rule|uci set firewall.cerule_ssh_in.name='ssh_in'|uci set firewall.cerule_ssh_in.src='wan'|uci set firewall.cerule_ssh_in.dest='lan'|uci add_list firewall.cerule_ssh_in.src_ip='2001:db8:5::7'|uci add_list firewall.cerule_ssh_in.src_ip='2001:db8:6::/48'|uci add_list firewall.cerule_ssh_in.dest_ip='2001:db8::20'|uci set firewall.cerule_ssh_in.proto='tcp'|uci set firewall.cerule_ssh_in.dest_port='22'|uci set firewall.cerule_ssh_in.family='ipv6'|uci set firewall.cerule_ssh_in.target='ACCEPT'" "$(paste -sd '|' <<< "$OUT")"
expect_eq "  exit 10, no ubus call" "10 0" "$RC $(calls ubus)"
run "$SH" openwrt-firewall-rule-change add --name no_agent --src lan --dest router --proto tcp --port 7443 --target reject --preview
expect_eq "a rule to the router: no dest, no family" "PREVIEW - nothing changed|uci set firewall.cerule_no_agent=rule|uci set firewall.cerule_no_agent.name='no_agent'|uci set firewall.cerule_no_agent.src='lan'|uci set firewall.cerule_no_agent.proto='tcp'|uci set firewall.cerule_no_agent.dest_port='7443'|uci set firewall.cerule_no_agent.target='REJECT'" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-firewall-rule-change add --name mixed --src wan --dest lan --src-ip 203.0.113.5,2001:db8::5 --target drop --preview
expect_lacks "mixed families: no family option" "$OUT" "family"
expect_has "  proto any" "$OUT" "uci set firewall.cerule_mixed.proto='all'"
run "$SH" openwrt-firewall-rule-change add --name icmp6 --src wan --dest router --proto icmp --family 6 --target accept --preview
expect_has "--family 6 without addresses" "$OUT" "uci set firewall.cerule_icmp6.family='ipv6'"
run "$SH" openwrt-firewall-rule-change add --name v4 --src wan --dest lan --dest-ip 192.0.2.20 --proto tcpudp --port 8000-8010 --target accept --preview
expect_has "IPv4 addresses: family ipv4, tcpudp, a range" "$OUT$(grep -c . <<< "$OUT")" "uci set firewall.cerule_v4.family='ipv4'"
expect_has "  tcp udp" "$OUT" "uci set firewall.cerule_v4.proto='tcp udp'"
expect_has "  the range as given" "$OUT" "uci set firewall.cerule_v4.dest_port='8000-8010'"
run "$SH" openwrt-firewall-rule-change add --name web_site --src wan --dest lan --src-ip 203.0.113.7 --dest-ip 192.0.2.30 --proto tcp --port 80,443,2222,7443 --target accept --preview
expect_eq "a port list: one rule, one dest_port naming every port" "PREVIEW - nothing changed|uci set firewall.cerule_web_site=rule|uci set firewall.cerule_web_site.name='web_site'|uci set firewall.cerule_web_site.src='wan'|uci set firewall.cerule_web_site.dest='lan'|uci add_list firewall.cerule_web_site.src_ip='203.0.113.7'|uci add_list firewall.cerule_web_site.dest_ip='192.0.2.30'|uci set firewall.cerule_web_site.proto='tcp'|uci set firewall.cerule_web_site.dest_port='80 443 2222 7443'|uci set firewall.cerule_web_site.family='ipv4'|uci set firewall.cerule_web_site.target='ACCEPT'" "$(paste -sd '|' <<< "$OUT")"
expect_eq "  exit 10" 10 "$RC"
run "$SH" openwrt-firewall-rule-change add --name mix --src wan --dest router --proto tcpudp --port 22,8000-8010,53,53000-53010,5353-5353 --target accept --preview
expect_has "ports and ranges mixed, in the order given" "$OUT" "uci set firewall.cerule_mix.dest_port='22 8000-8010 53 53000-53010 5353-5353'"
run "$SH" openwrt-firewall-rule-change add --name by_mac --src lan --dest router --src-mac AA:bb:CC:00:00:05 --target accept --preview
expect_eq "a rule by one MAC: a src_mac list, lower case, no family" "PREVIEW - nothing changed|uci set firewall.cerule_by_mac=rule|uci set firewall.cerule_by_mac.name='by_mac'|uci set firewall.cerule_by_mac.src='lan'|uci add_list firewall.cerule_by_mac.src_mac='aa:bb:cc:00:00:05'|uci set firewall.cerule_by_mac.proto='all'|uci set firewall.cerule_by_mac.target='ACCEPT'" "$(paste -sd '|' <<< "$OUT")"
expect_eq "  exit 10, no ubus call" "10 0" "$RC $(calls ubus)"
run "$SH" openwrt-firewall-rule-change add --name by_both --src lan --dest wan --src-mac AA:BB:CC:00:00:06,aa:bb:cc:00:00:05 --src-ip 192.0.2.10,192.0.2.11 --dest-ip 203.0.113.7 --proto tcp --port 22,80 --target accept --preview
expect_eq "several MACs with addresses and ports: in the order given, the family the addresses'" "PREVIEW - nothing changed|uci set firewall.cerule_by_both=rule|uci set firewall.cerule_by_both.name='by_both'|uci set firewall.cerule_by_both.src='lan'|uci set firewall.cerule_by_both.dest='wan'|uci add_list firewall.cerule_by_both.src_ip='192.0.2.10'|uci add_list firewall.cerule_by_both.src_ip='192.0.2.11'|uci add_list firewall.cerule_by_both.src_mac='aa:bb:cc:00:00:06'|uci add_list firewall.cerule_by_both.src_mac='aa:bb:cc:00:00:05'|uci add_list firewall.cerule_by_both.dest_ip='203.0.113.7'|uci set firewall.cerule_by_both.proto='tcp'|uci set firewall.cerule_by_both.dest_port='22 80'|uci set firewall.cerule_by_both.family='ipv4'|uci set firewall.cerule_by_both.target='ACCEPT'" "$(paste -sd '|' <<< "$OUT")"
for mopt in "--family 6:ipv6" "--family 4:ipv4" "--src-ip 2001:db8::5:ipv6" "--src-ip 192.0.2.10,2001:db8::5:none" "--proto icmp:none" "--proto tcpudp --port 53:none"; do
    # shellcheck disable=SC2086  # the options are split into words on purpose
    run "$SH" openwrt-firewall-rule-change add --name m --src lan --dest router --src-mac aa:bb:cc:00:00:05 ${mopt%:*} --target drop --preview
    expect_eq "a MAC with ${mopt%:*}: the family is ${mopt##*:}" "10 ${mopt##*:}" "$RC $(sed -n "s/.*\.family='\(.*\)'/\1/p" <<< "$OUT" | grep . || echo none)"
done
run "$SH" openwrt-firewall-rule-change add --name m16 --src lan --dest router --src-mac aa:bb:cc:00:01:00,aa:bb:cc:00:01:01,aa:bb:cc:00:01:02,aa:bb:cc:00:01:03,aa:bb:cc:00:01:04,aa:bb:cc:00:01:05,aa:bb:cc:00:01:06,aa:bb:cc:00:01:07,aa:bb:cc:00:01:08,aa:bb:cc:00:01:09,aa:bb:cc:00:01:0a,aa:bb:cc:00:01:0b,aa:bb:cc:00:01:0c,aa:bb:cc:00:01:0d,aa:bb:cc:00:01:0e,aa:bb:cc:00:01:0f --target accept --preview
expect_eq "16 MACs are accepted, one add_list each" "10 16" "$RC $(grep -c 'add_list firewall.cerule_m16.src_mac=' <<< "$OUT")"
chg_refused "a source zone that does not exist" "zone dmz does not exist (--src)" openwrt-firewall-rule-change add --name r1 --src dmz --dest lan --target accept
chg_refused "a destination zone that does not exist" "zone dmz does not exist (--dest)" openwrt-firewall-rule-change add --name r1 --src wan --dest dmz --target accept
chg_refused "a rule of that name, made otherwise" "firewall.cerule_ssh6 exists (a rule named ssh6, made otherwise)" openwrt-firewall-rule-change add --name ssh6 --src wan --dest lan --proto tcp --port 23 --target accept
expect_eq "no change staged for any refusal" 0 "$(staged)"
: > "$STUB_LOG"
# shellcheck disable=SC2086
run "$SH" openwrt-firewall-rule-change $SSH6
expect_eq "the same rule again: NO CHANGE, exit 0" "0|NO CHANGE - firewall rule ssh6 is there already" "$RC|$(head -n 1 <<< "$OUT")"
expect_eq "  nothing staged or applied" 0 "$(grep -cE '^ubus call uci (add|set|delete|apply)' "$STUB_LOG")"
printf '\nconfig rule %s\n\toption name %s\n\toption src %s\n\toption dest %s\n\toption proto %s\n\toption dest_port %s\n\toption target %s\n' \
    "'cerule_web4'" "'web4'" "'wan'" "'lan'" "'tcp'" "'80 443 2222 7443'" "'ACCEPT'" >> "$D/uci.export.firewall"
: > "$STUB_LOG"
run "$SH" openwrt-firewall-rule-change add --name web4 --src wan --dest lan --proto tcp --port 80,443,2222,7443 --target accept
expect_eq "a port list rule again: NO CHANGE, exit 0" "0|NO CHANGE - firewall rule web4 is there already" "$RC|$(head -n 1 <<< "$OUT")"
expect_eq "  nothing staged or applied" 0 "$(grep -cE '^ubus call uci (add|set|delete|apply)' "$STUB_LOG")"
chg_refused "the same name, the ports in another order" "firewall.cerule_web4 exists (a rule named web4, made otherwise)" openwrt-firewall-rule-change add --name web4 --src wan --dest lan --proto tcp --port 443,80,2222,7443 --target accept
run "$SH" openwrt-firewall-rule-list list
expect_has "rule list prints the port list back as given" "$OUT" "rule web4 src=wan dest=lan proto=tcp dest_port=80,443,2222,7443 target=ACCEPT section=cerule_web4 ours=yes"
run "$SH" openwrt-firewall-rule-list list --json
expect_has "  --json: the uci value" "$OUT" '"dest_port":"80 443 2222 7443"'
# a rule by MAC that is there (T-170)
printf '\nconfig rule %s\n\toption name %s\n\toption src %s\n\tlist src_mac %s\n\tlist src_mac %s\n\toption proto %s\n\toption target %s\n' \
    "'cerule_macs'" "'macs'" "'lan'" "'aa:bb:cc:00:00:05'" "'aa:bb:cc:00:00:06'" "'all'" "'ACCEPT'" >> "$D/uci.export.firewall"
: > "$STUB_LOG"
run "$SH" openwrt-firewall-rule-change add --name macs --src lan --dest router --src-mac AA:BB:CC:00:00:05,aa:bb:cc:00:00:06 --target accept
expect_eq "a rule by MAC again, in another case: NO CHANGE, exit 0" "0|NO CHANGE - firewall rule macs is there already" "$RC|$(head -n 1 <<< "$OUT")"
expect_eq "  nothing staged or applied" 0 "$(grep -cE '^ubus call uci (add|set|delete|apply)' "$STUB_LOG")"
chg_refused "the same name, another MAC" "firewall.cerule_macs exists (a rule named macs, made otherwise)" openwrt-firewall-rule-change add --name macs --src lan --dest router --src-mac aa:bb:cc:00:00:07 --target accept
chg_refused "the same name, no MAC" "firewall.cerule_macs exists (a rule named macs, made otherwise)" openwrt-firewall-rule-change add --name macs --src lan --dest router --target accept
run "$SH" openwrt-firewall-rule-list list
expect_has "rule list shows every MAC" "$OUT" "rule macs src=lan dest=router src_mac=aa:bb:cc:00:00:05,aa:bb:cc:00:00:06 proto=all target=ACCEPT section=cerule_macs ours=yes"
run "$SH" openwrt-firewall-rule-list list --json
expect_has "  --json: an array" "$OUT" '"src_mac":["aa:bb:cc:00:00:05","aa:bb:cc:00:00:06"]'

heading "openwrt-firewall-rule-change: apply, confirm, remove ($SH)"
fw_router
: > "$STUB_LOG"
run "$SH" openwrt-firewall-rule-change add --name ssh_in --src wan --dest lan --src-ip 2001:db8:5::7,2001:db8:6::/48 --dest-ip 2001:db8::20 --proto tcp --port 22 --target accept --window 20
expect_eq "add exits 0" 0 "$RC"
expect_eq "heading names the confirm" "APPLIED - rollback in 20 s unless confirmed: openwrt-network-confirm confirm ssh_in" "$(head -n 1 <<< "$OUT")"
expect_has "a list staged as one array" "$(cat "$D/staged")" '"values":{"src_ip":["2001:db8:5::7","2001:db8:6::/48"]}'
expect_has "applied with rollback" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":true,"timeout":20'
expect_eq "state" "op=rule-add|name=ssh_in|check=firewall.cerule_ssh_in=present" "$(grep -E '^(op|name|check)=' "$R/var/run/openwrt-network.pending" | paste -sd '|')"
run "$SH" openwrt-network-confirm confirm ssh_in
expect_eq "confirm" "CONFIRMED rule-add ssh_in: kept" "$(head -n 1 <<< "$OUT")"
run "$SH" openwrt-firewall-rule-change remove --name ssh6 --window 10
expect_eq "remove ours" "APPLIED - rollback in 10 s unless confirmed: openwrt-network-confirm confirm ssh6|uci delete firewall.cerule_ssh6" "$(paste -sd '|' <<< "$OUT")"
expect_has "  state check: gone" "$(cat "$R/var/run/openwrt-network.pending")" "check=firewall.cerule_ssh6=absent"
run "$SH" openwrt-network-confirm rollback ssh6
expect_has "rollback on request" "$OUT" "ROLLED BACK rule-remove ssh6"
printf '\nconfig rule\n\toption name %s\n\toption src %s\n\toption target %s\n' "'web_in'" "'wan'" "'ACCEPT'" >> "$D/uci.export.firewall"
chg_refused "remove of a hand-made rule" "the rule named web_in (firewall.@rule[3]) was not made by openwrt-firewall-rule-change: not removed" openwrt-firewall-rule-change remove --name web_in
run "$SH" openwrt-firewall-rule-change remove --name nosuch
expect_eq "remove of no such rule: exit 4" 4 "$RC"
: > "$STUB_LOG"
run "$SH" openwrt-firewall-rule-change add --name web_site --src wan --dest lan --dest-ip 192.0.2.30 --proto tcp --port 80,443,2222,7443 --target accept --window 30
expect_eq "a port list applies as one rule, one window" "0|APPLIED - rollback in 30 s unless confirmed: openwrt-network-confirm confirm web_site" "$RC|$(head -n 1 <<< "$OUT")"
expect_has "  one dest_port staged" "$(cat "$D/staged")" '"dest_port":"80 443 2222 7443"'
expect_eq "  one apply with rollback" 1 "$(grep -c 'call uci apply' "$STUB_LOG")"
rm -f "$D/rpcd.pending" "$R/var/run/openwrt-network.pending"
: > "$STUB_LOG"
run "$SH" openwrt-firewall-rule-change add --name by_mac --src lan --dest router --src-mac AA:BB:CC:00:00:05,aa:bb:cc:00:00:06 --target accept --window 30
expect_eq "a rule by MAC applies with rollback" "0|APPLIED - rollback in 30 s unless confirmed: openwrt-network-confirm confirm by_mac" "$RC|$(head -n 1 <<< "$OUT")"
expect_has "  the MACs staged as one array" "$(cat "$D/staged")" '"values":{"src_mac":["aa:bb:cc:00:00:05","aa:bb:cc:00:00:06"]}'
run "$SH" openwrt-network-confirm confirm by_mac
expect_eq "  confirmed" "CONFIRMED rule-add by_mac: kept" "$(head -n 1 <<< "$OUT")"
done

for SH in "${SHELLS[@]}"; do
heading "openwrt-block-list ($SH)"
fw_router
run "$SH" openwrt-block-list list
expect_eq "list: our block only" "block aa:bb:cc:00:00:09 by=mac zone=wan section=ceblock_aabbcc000009|ok: 1 blocks" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-block-list list --json
expect_eq "--json" '{"blocks":[{"section":"ceblock_aabbcc000009","client":"aa:bb:cc:00:00:09","by":"mac","zone":"wan","enabled":true}]}' "$OUT"

heading "openwrt-block-change ($SH)"
fw_router
: > "$STUB_LOG"
for bad in "block" "block --mac aa:bb:cc:00:00:05 --address 192.0.2.10" "block --mac aa:bb:cc:00:00" "block --address 192.0.2.256" \
    "block --address 192.0.2.0/24" "block --mac aa:bb:cc:00:00:05 --zone w-an" "lift --mac aa:bb:cc:00:00:05 --zone wan" \
    "block --mac aa:bb:cc:00:00:05 --bogus" "unblock --mac aa:bb:cc:00:00:05"; do
    # shellcheck disable=SC2086
    run "$SH" openwrt-block-change $bad
    expect_eq "block '$bad' refused (exit 2)" 2 "$RC"
done
expect_eq "no ubus call for any usage error" 0 "$(calls ubus)"
run "$SH" openwrt-block-change block --mac AA:BB:CC:00:00:05 --preview
expect_eq "block by MAC: preview" "PREVIEW - nothing changed|uci set firewall.ceblock_aabbcc000005=rule|uci set firewall.ceblock_aabbcc000005.name='ce-block-aa:bb:cc:00:00:05'|uci set firewall.ceblock_aabbcc000005.src='*'|uci set firewall.ceblock_aabbcc000005.dest='wan'|uci set firewall.ceblock_aabbcc000005.src_mac='aa:bb:cc:00:00:05'|uci set firewall.ceblock_aabbcc000005.proto='all'|uci set firewall.ceblock_aabbcc000005.target='REJECT'" "$(paste -sd '|' <<< "$OUT")"
BLOCK_PREVIEW="$(tail -n +2 <<< "$OUT")"
run "$SH" openwrt-block-change block --address 192.0.2.10 --preview
expect_has "block by IPv4 address: its section" "$OUT" "uci set firewall.ceblock_192_0_2_10.src_ip='192.0.2.10'"
expect_has "  and family" "$OUT" "uci set firewall.ceblock_192_0_2_10.family='ipv4'"
run "$SH" openwrt-block-change block --address 2001:DB8::10 --zone lan --preview
expect_has "block by IPv6 address towards another zone" "$OUT" "uci set firewall.ceblock_2001_db8__10.dest='lan'"
expect_has "  family ipv6" "$OUT" "uci set firewall.ceblock_2001_db8__10.family='ipv6'"
run "$SH" openwrt-block-change block --mac aa:bb:cc:00:00:09
expect_eq "the same block again: NO CHANGE" "0|NO CHANGE - aa:bb:cc:00:00:09 is blocked from wan already (section ceblock_aabbcc000009)" "$RC|$OUT"
chg_refused "a client blocked towards another zone" "aa:bb:cc:00:00:09 is blocked already towards wan (firewall.ceblock_aabbcc000009); lift it first" openwrt-block-change block --mac aa:bb:cc:00:00:09 --zone lan
chg_refused "a zone that does not exist" "zone dmz does not exist" openwrt-block-change block --mac aa:bb:cc:00:00:05 --zone dmz
: > "$STUB_LOG"
run "$SH" openwrt-block-change block --mac aa:bb:cc:00:00:05
expect_eq "block: exit 0" 0 "$RC"
expect_eq "  heading" "APPLIED - block aa:bb:cc:00:00:05" "$(head -n 1 <<< "$OUT")"
expect_eq "  the changes are the preview's" "$BLOCK_PREVIEW" "$(sed -n '2,8p' <<< "$OUT")"
expect_eq "  the block and the reload" "block aa:bb:cc:00:00:05 to=wan section=ceblock_aabbcc000005|firewall: reloaded" "$(tail -n 2 <<< "$OUT" | paste -sd '|')"
expect_has "  without rollback" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":false'
expect_eq "  fw4 reloaded" "fw4 -q reload" "$(grep '^fw4' "$STUB_LOG")"
[ ! -e "$R/var/run/openwrt-network.pending" ] && pass "  no state file" || fail "  no state file"
touch "$D/fw4.fail"
run "$SH" openwrt-block-change block --mac aa:bb:cc:00:00:05
expect_eq "fw4 reload failing: still exit 0, said" "0|firewall: fw4 reload failed (no CAP_NET_ADMIN?); procd reloads it from the committed config" "$RC|$(tail -n 1 <<< "$OUT")"
rm -f "$D/fw4.fail"
run "$SH" openwrt-block-change lift --mac aa:bb:cc:00:00:09
expect_eq "lift" "APPLIED - lift aa:bb:cc:00:00:09|uci delete firewall.ceblock_aabbcc000009|lifted: aa:bb:cc:00:00:09 section=ceblock_aabbcc000009|firewall: reloaded" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-block-change lift --address 192.0.2.10
expect_eq "lift of a client not blocked: exit 4" 4 "$RC"
expect_has "  said" "$ERR" "not found: 192.0.2.10 is not blocked (no firewall.ceblock_192_0_2_10)"
echo 'ffffffffffffffffffffffffffffffff' > "$D/rpcd.pending"
chg_refused "a block while an apply with rollback is pending" "another apply with rollback is pending" openwrt-block-change block --mac aa:bb:cc:00:00:05

done

printf '#!/bin/sh\necho "reboot $*" >> "$STUB_LOG"\n' > "$B/reboot"
chmod 755 "$B/reboot"
for SH in "${SHELLS[@]}"; do
heading "openwrt-reboot ($SH)"
net_router
printf '3725.12 7000.00\n' > "$R/proc/uptime"
: > "$STUB_LOG"
for bad in "" "now" "reboot --delay 2" "reboot --delay 61" "reboot --delay 05" "reboot --delay x" "reboot --delay" "reboot extra"; do
    # shellcheck disable=SC2086
    run "$SH" openwrt-reboot $bad
    expect_eq "reboot '$bad' refused (exit 2)" 2 "$RC"
done
run "$SH" openwrt-reboot reboot --preview
expect_eq "preview" "10|PREVIEW - nothing changed: the router would reboot in 5 s (uptime 3725 s)" "$RC|$OUT"
echo 'ffffffffffffffffffffffffffffffff' > "$D/rpcd.pending"
run "$SH" openwrt-reboot reboot --delay 3
expect_eq "an apply with rollback pending: refused (exit 3)" 3 "$RC"
expect_has "  saying why" "$ERR" "a reboot now would keep it unconfirmed"
rm -f "$D/rpcd.pending"
: > "$STUB_LOG"
t0="$(date +%s)"
run "$SH" openwrt-reboot reboot --delay 3
t1="$(date +%s)"
expect_eq "reboot: exit 0, the answer first" "0|REBOOTING in 3 s (uptime 3725 s); the connection drops then" "$RC|$OUT"
[ $((t1 - t0)) -lt 3 ] && pass "  the run returned before the reboot ($((t1 - t0)) s)" || fail "  the run returned before the reboot" "$((t1 - t0)) s"
expect_eq "  no reboot yet" 0 "$(calls reboot)"
expect_has "  logged" "$(grep '^logger' "$STUB_LOG")" "reboot requested: in 3 s (uptime 3725 s)"
sleep 4
expect_eq "  the detached job rebooted once, after the delay" 1 "$(calls reboot)"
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

# --- the read scripts (T-114) ------------------------------------------------------
# read_router: net_router plus what the reads look at: netifd's dump, sysfs
# files, /proc files, the tools' answers.
read_router() {
    net_router
    rm -f "$D"/ubus.* "$D"/nslookup.* "$D"/ping.* "$D"/traceroute.* "$D"/nc.* "$D"/tcpdump.* "$D"/dmesg.* "$D"/wg.* "$D"/iwinfo.* "$D"/opkg.* "$D"/nft.* "$D"/uci.system.*
    rm -rf "$R/var" "$R/tmp/sysinfo" "$R/etc/opkg.conf" "$R/tmp/resolv.conf.d" "$R/etc/hosts"
    printf '%s\n' "DISTRIB_ID='OpenWrt'" "DISTRIB_RELEASE='24.10.4'" "DISTRIB_REVISION='r28959-29397011cc'" "DISTRIB_TARGET='x86/64'" "DISTRIB_DESCRIPTION='OpenWrt 24.10.4 r28959-29397011cc'" > "$R/etc/openwrt_release"
    mkdir -p "$R/proc/sys/kernel" "$R/proc/123" "$R/proc/sys/net/netfilter" "$R/proc/net" "$R/var/state" "$R/var/run"
    echo '3725.12 7000.00' > "$R/proc/uptime"
    echo '0.10 0.20 0.30 1/100 1234' > "$R/proc/loadavg"
    printf '%s\n' 'MemTotal:         245000 kB' 'MemFree:          100000 kB' 'MemAvailable:     150000 kB' > "$R/proc/meminfo"
    echo router-01 > "$R/proc/sys/kernel/hostname"
    echo ntpd > "$R/proc/123/comm"
    echo 'ntpd says time is valid' > "$R/var/state/dnsmasqsec"
    echo '{ "kernel": "6.6.110", "hostname": "router-01", "system": "Example CPU", "model": "Example Router X1", "board_name": "example,x1", "release": { "target": "x86/64" } }' > "$D/ubus.system.board"
    echo timeserver > "$D/uci.system.ntp"
    echo 1 > "$D/uci.system.ntp.enabled"
    echo '0.openwrt.pool.ntp.org 1.openwrt.pool.ntp.org' > "$D/uci.system.ntp.server"
    echo UTC > "$D/uci.system.@system[0].zonename"
    # sysfs: what the devices tell
    for d in lo eth0 eth1 eth2 br-lan; do
        mkdir -p "$R/sys/class/net/$d/statistics"
        echo up > "$R/sys/class/net/$d/operstate"
        echo 1 > "$R/sys/class/net/$d/carrier"
        echo 1500 > "$R/sys/class/net/$d/mtu"
        for c in rx_bytes tx_bytes rx_packets tx_packets rx_errors tx_errors rx_dropped tx_dropped; do echo 0 > "$R/sys/class/net/$d/statistics/$c"; done
    done
    echo aa:bb:cc:00:01:02 > "$R/sys/class/net/eth2/address"
    echo 1000 > "$R/sys/class/net/eth2/speed"
    echo full > "$R/sys/class/net/eth2/duplex"
    echo 3 > "$R/sys/class/net/eth2/statistics/rx_errors"
    echo 123456 > "$R/sys/class/net/eth2/statistics/rx_bytes"
    echo down > "$R/sys/class/net/eth1/operstate"
    echo 0 > "$R/sys/class/net/eth1/carrier"
    echo -1 > "$R/sys/class/net/eth1/speed"
    # netifd: lan, wan (DHCP lease), wan6 (delegated prefix), mgmt down
    cat > "$D/ubus.network.interface.dump" <<'EOF'
{
	"interface": [
		{
			"interface": "lan",
			"up": true,
			"uptime": 3700,
			"l3_device": "br-lan",
			"proto": "static",
			"device": "br-lan",
			"ipv4-address": [ { "address": "192.0.2.1", "mask": 24 } ],
			"ipv6-address": [ ],
			"ipv6-prefix-assignment": [ { "address": "2001:db8:100::", "mask": 64, "preferred": 1800, "valid": 7200, "local-address": { "address": "2001:db8:100::1", "mask": 64 } } ],
			"route": [ ],
			"dns-server": [ ],
			"data": { }
		},
		{
			"interface": "wan",
			"up": true,
			"uptime": 3600,
			"l3_device": "eth2",
			"proto": "dhcp",
			"device": "eth2",
			"ipv4-address": [ { "address": "203.0.113.2", "mask": 24 } ],
			"route": [ { "target": "0.0.0.0", "mask": 0, "nexthop": "203.0.113.1", "source": "203.0.113.2/32" } ],
			"dns-server": [ "198.51.100.53" ],
			"data": { "leasetime": 86400, "dhcpserver": "203.0.113.1", "auth_key": "SECRET-data" }
		},
		{
			"interface": "wan6",
			"up": true,
			"uptime": 3500,
			"l3_device": "eth2",
			"proto": "dhcpv6",
			"device": "eth2",
			"ipv6-address": [ { "address": "2001:db8:1::2", "mask": 64, "preferred": 1800, "valid": 3600 } ],
			"ipv6-prefix": [ { "address": "2001:db8:100::", "mask": 56, "preferred": 3600, "valid": 7200, "class": "wan6", "assigned": { "lan": { "address": "2001:db8:100::", "mask": 64 } } } ],
			"route": [ { "target": "::", "mask": 0, "nexthop": "fe80::1", "source": "2001:db8:1::2/64" } ],
			"dns-server": [ "2001:db8::53" ]
		},
		{
			"interface": "mgmt",
			"up": false,
			"proto": "static",
			"device": "eth1"
		}
	]
}
EOF
    echo '{ "up": true, "l3_device": "br-lan", "device": "br-lan" }' > "$D/ubus.network.interface.lan.status"
    echo '{ "up": true, "l3_device": "eth2", "device": "eth2" }' > "$D/ubus.network.interface.wan.status"
}
# rrun SHELL SCRIPT ARGS...: run, then JSON-check OUT with python when --json
# was among the arguments ("json ok" or the error in JOUT)
pyj() { python3 -c "import json, sys
d = json.loads(sys.stdin.read())
$1" <<< "$OUT" 2>&1; }

for SH in "${SHELLS[@]}"; do
heading "openwrt-status ($SH)"
read_router
run "$SH" openwrt-status show
expect_eq "status exits 0" 0 "$RC"
expect_has "status: release and target" "$OUT" "release OpenWrt 24.10.4 r28959-29397011cc target=x86/64"
expect_has "status: board from procd (ubus system board)" "$OUT" "board model=Example Router X1 board_name=example,x1 hostname=router-01 kernel=6.6.110"
expect_has "status: uptime" "$OUT" "uptime 3725 s (1h 2m)"
expect_has "status: load" "$OUT" "load 0.10 0.20 0.30"
expect_has "status: memory" "$OUT" "memory total_kb=245000 available_kb=150000 free_kb=100000"
expect_has "status: zone" "$OUT" "zone=UTC"
expect_has "status: NTP" "$OUT" "ntp enabled=yes server=0.openwrt.pool.ntp.org,1.openwrt.pool.ntp.org ntpd=running synced_since_boot=yes"
expect_has "status: storage lines" "$OUT" "storage / filesystem="
expect_eq "status: result line last" "ok: router-01, up 1h 2m" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-status show --json
if command -v python3 > /dev/null 2>&1; then
    expect_eq "status --json" "x86/64 example,x1 3725 [0.1, 0.2, 0.3] 150000 True True True ['0.openwrt.pool.ntp.org', '1.openwrt.pool.ntp.org']" "$(pyj 'n = d["ntp"]; print(d["release"]["target"], d["board"]["board_name"], d["uptime_s"], d["load"], d["memory_kb"]["available"], n["enabled"], n["ntpd_running"], n["synced_since_boot"], n["server"])')"
fi
rm -f "$D/ubus.system.board" "$R/var/state/dnsmasqsec" "$R/proc/123/comm"
mkdir -p "$R/tmp/sysinfo"
echo 'Example Router X2' > "$R/tmp/sysinfo/model"
run "$SH" openwrt-status show
expect_has "status: without procd's board, /tmp/sysinfo and /proc" "$OUT" "board model=Example Router X2 board_name=- hostname=router-01"
expect_has "status: no ntpd, no stratum yet" "$OUT" "ntpd=not-running synced_since_boot=no"
run "$SH" openwrt-status show extra
expect_eq "status: extra argument refused" 2 "$RC"

heading "openwrt-interfaces ($SH)"
read_router
run "$SH" openwrt-interfaces show
expect_eq "interfaces exits 0" 0 "$RC"
expect_has "interfaces: lan" "$OUT" "interface lan up=yes proto=static device=br-lan uptime=1h1m ipv4=192.0.2.1/24 ipv6_assigned=2001:db8:100::/64"
expect_has "interfaces: wan with gateway, DNS and the lease" "$OUT" "interface wan up=yes proto=dhcp device=eth2 uptime=1h0m ipv4=203.0.113.2/24 gateway=203.0.113.1 dns=198.51.100.53 leasetime=86400 dhcpserver=203.0.113.1"
expect_has "interfaces: wan6 with its delegated prefix" "$OUT" "ipv6=2001:db8:1::2/64 ipv6_prefix=2001:db8:100::/56 gateway6=fe80::1"
expect_has "interfaces: a down interface" "$OUT" "interface mgmt up=no proto=static device=eth1"
expect_has "interfaces: device with speed, duplex and errors" "$OUT" "device eth2 operstate=up carrier=1 mac=aa:bb:cc:00:01:02 mtu=1500 speed=1000Mb/s duplex=full rx_bytes=123456 tx_bytes=0 rx_errors=3"
expect_has "interfaces: no link, no speed" "$OUT" "device eth1 operstate=down carrier=0 mac=- mtu=1500 rx_bytes"
expect_has "interfaces: bridge port" "$OUT" "port_of=br-lan"
expect_has "interfaces: secret data named" "$OUT" "left out (secret): wan.data.auth_key"
expect_lacks "interfaces: secret data not printed" "$OUT" "SECRET"
expect_eq "interfaces: result line" "ok: 4 interfaces (3 up), 6 devices" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-interfaces show --json
expect_lacks "interfaces --json: no secret" "$OUT" "SECRET"
if command -v python3 > /dev/null 2>&1; then
    expect_eq "interfaces --json" "wan dhcp ['203.0.113.2/24'] 203.0.113.1 86400 | eth2 1000 3 True | ['wan.data.auth_key'] ok ok" "$(pyj 'i = d["interfaces"][1]; v = {x["name"]: x for x in d["devices"]}["eth2"]; print(i["name"], i["proto"], i["ipv4"], i["gateway"], i["data"]["leasetime"], "|", v["name"], v["speed_mbps"], v["rx_errors"], v["carrier"], "|", d["left_out"], d["sources"]["netifd"], d["sources"]["sysfs"])')"
fi
rm -f "$D/ubus.network.interface.dump"
run "$SH" openwrt-interfaces show
expect_eq "interfaces: netifd not answering: still exit 0" 0 "$RC"
expect_has "interfaces: netifd failure reported" "$OUT" "netifd: failed"

heading "openwrt-routes ($SH)"
read_router
printf '%s\n' 'default via 203.0.113.1 dev eth2 proto static src 203.0.113.2' '192.0.2.0/24 dev br-lan proto kernel scope link src 192.0.2.1' 'unreachable 10.0.0.0/8 proto static metric 5' > "$D/ip.args.-4_route_show_table_main"
printf '%s\n' 'default from 2001:db8::/48 via fe80::1 dev eth2 proto static metric 512' '2001:db8:100::/64 dev br-lan proto static metric 1024' > "$D/ip.args.-6_route_show_table_main"
printf '%s\n' '192.0.2.10 dev br-lan lladdr aa:bb:cc:00:00:01 ref 1 used 0/0/0 probes 1 REACHABLE' '192.0.2.99 dev br-lan  FAILED' > "$D/ip.args.-4_neigh_show"
echo 'fe80::1 dev eth2 lladdr aa:bb:cc:00:09:09 router STALE' > "$D/ip.args.-6_neigh_show"
run "$SH" openwrt-routes routes
expect_eq "routes exits 0" 0 "$RC"
expect_has "routes: default route" "$OUT" "route ipv4 default via=203.0.113.1 dev=eth2 proto=static src=203.0.113.2 table=main"
expect_has "routes: route type kept" "$OUT" "route ipv4 unreachable 10.0.0.0/8 proto=static metric=5 table=main"
expect_has "routes: IPv6" "$OUT" "route ipv6 2001:db8:100::/64 dev=br-lan proto=static metric=1024 table=main"
expect_eq "routes: result line" "ok: 5 routes (2 default), table main" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-routes routes --json
if command -v python3 > /dev/null 2>&1; then
    expect_eq "routes --json" "5 2 unreachable 1024" "$(pyj 'r = d["routes"]; print(len(r), sum(1 for x in r if x["default"]), r[2]["type"], r[4]["metric"])')"
fi
run "$SH" openwrt-routes routes --table all
expect_eq "--table all asks ip for all tables (no stub answer: empty)" "ok: 0 routes (0 default), table all" "$(tail -n 1 <<< "$OUT")"
expect_has "--table all reached ip" "$(cat "$STUB_LOG")" "ip -4 route show table all"
for bad in 'a;b' 'Main' '' '../x'; do
    run "$SH" openwrt-routes routes --table "$bad"
    expect_eq "routes --table '$bad' refused" 2 "$RC"
done
run "$SH" openwrt-routes neighbours --table main
expect_eq "neighbours takes no --table" 2 "$RC"
run "$SH" openwrt-routes neighbours
expect_has "neighbours: reachable" "$OUT" "neighbour ipv4 192.0.2.10 dev=br-lan mac=aa:bb:cc:00:00:01 state=REACHABLE"
expect_has "neighbours: failed, no MAC" "$OUT" "neighbour ipv4 192.0.2.99 dev=br-lan state=FAILED"
expect_has "neighbours: IPv6 router" "$OUT" "neighbour ipv6 fe80::1 dev=eth2 mac=aa:bb:cc:00:09:09 router state=STALE"
expect_eq "neighbours: result line" "ok: 3 neighbours" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-routes neighbours --json
if command -v python3 > /dev/null 2>&1; then
    expect_eq "neighbours --json" "3 True FAILED False" "$(pyj 'n = d["neighbours"]; print(len(n), n[2]["router"], n[1]["state"], "mac" in n[1])')"
fi
touch "$D/ip.fail"
run "$SH" openwrt-routes routes
expect_eq "routes: ip failing exits 1" 1 "$RC"
rm -f "$D/ip.fail"

heading "openwrt-ipv6 ($SH)"
read_router
printf '\nconfig globals %s\n\toption ula_prefix %s\n' "'globals'" "'fd00:db8:1::/48'" >> "$D/uci.export.network"
sed -i "s/^\toption netmask '255.255.255.0'\$/&\n\toption ip6assign '60'/" "$D/uci.export.network"
printf '\toption ra %s\n\toption dhcpv6 %s\n\tlist ra_flags %s\n\tlist ra_flags %s\n\nconfig odhcpd %s\n\toption maindhcp %s\n' "'server'" "'server'" "'managed-config'" "'other-config'" "'odhcpd'" "'0'" >> "$D/uci.export.dhcp"
run "$SH" openwrt-ipv6 show
expect_eq "ipv6 exits 0" 0 "$RC"
expect_has "ipv6: ULA prefix" "$OUT" "ula_prefix fd00:db8:1::/48"
expect_has "ipv6: outer address and delegated prefix" "$OUT" "interface wan6 up=yes device=eth2 addresses=2001:db8:1::2/64(valid 3600s) delegated=2001:db8:100::/56(valid 7200s)"
expect_has "ipv6: the prefix handed to lan" "$OUT" "interface lan up=yes device=br-lan assigned=2001:db8:100::/64(valid 7200s)"
expect_has "ipv6: ip6assign" "$OUT" "network lan proto=static ip6assign=60"
expect_has "ipv6: RA and DHCPv6 settings" "$OUT" "dhcp lan interface=lan ra=server dhcpv6=server ra_flags=managed-config,other-config"
expect_has "ipv6: odhcpd" "$OUT" "odhcpd maindhcp=0"
expect_has "ipv6: default route" "$OUT" "route6 default via=fe80::1 dev=pppoe-wan"
expect_eq "ipv6: result line" "ok: 2 interfaces with IPv6, delegated 2001:db8:100::/56(valid 7200s), 1 default routes" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-ipv6 show --json
if command -v python3 > /dev/null 2>&1; then
    expect_eq "ipv6 --json" "fd00:db8:1::/48 2001:db8:100::/56 7200 ['managed-config', 'other-config'] 60 ok" "$(pyj 'w = [i for i in d["interfaces"] if i["name"] == "wan6"][0]; l = [x for x in d["dhcp"] if x["name"] == "lan"][0]; n = [x for x in d["networks"] if x["name"] == "lan"][0]; print(d["ula_prefix"], w["delegated"][0]["address"], w["delegated"][0]["valid"], l["options"]["ra_flags"], n["options"]["ip6assign"], d["sources"]["netifd"])')"
fi

heading "openwrt-firewall-show ($SH)"
read_router
printf '\nconfig zone\n\toption name %s\n\tlist network %s\n\toption input %s\n\nconfig redirect\n\toption name %s\n\toption src %s\n\toption src_dport %s\n\toption dest_ip %s\n\toption dest_port %s\n\nconfig rule\n\toption name %s\n\toption src %s\n\toption proto %s\n\toption dest_port %s\n\toption target %s\n' \
    "'guest'" "'guest'" "'REJECT'" "'ssh-to-nas'" "'wan'" "'2222'" "'192.0.2.10'" "'22'" "'Allow-DHCP-Renew'" "'wan'" "'udp'" "'68'" "'ACCEPT'" >> "$D/uci.export.firewall"
cat > "$D/nft.out" <<'EOF'
table inet fw4 {
	chain input {
		type filter hook input priority filter; policy drop;
		iif "lo" accept comment "!fw4: Accept traffic from loopback"
		iifname "br-lan" jump input_lan comment "!fw4: Handle lan IPv4/IPv6 input traffic"
		iifname { "eth2", "pppoe-wan" } jump input_wan comment "!fw4: Handle wan IPv4/IPv6 input traffic"
	}
	chain input_lan {
		jump accept_from_lan
	}
	chain input_wan {
		meta nfproto ipv4 udp dport 68 counter packets 12 bytes 4100 accept comment "!fw4: Allow-DHCP-Renew"
		jump reject_from_wan
	}
	chain forward_lan {
		jump accept_to_wan comment "!fw4: Accept lan to wan forwarding"
		jump accept_to_lan
	}
	chain forward_wan {
		jump drop_to_wan
	}
	chain output_lan {
		jump accept_to_lan
	}
	chain output_wan {
		jump accept_to_wan
	}
	chain accept_from_lan {
		iifname "br-lan" counter packets 500 bytes 64000 accept comment "!fw4: accept lan IPv4/IPv6 traffic"
	}
	chain srcnat_wan {
		meta nfproto ipv4 masquerade comment "!fw4: Masquerade IPv4 wan traffic"
	}
	chain dstnat_wan {
		meta nfproto ipv4 tcp dport 2222 counter packets 3 bytes 180 dnat ip to 192.0.2.10:22 comment "!fw4: ssh-to-nas"
	}
}
EOF
run "$SH" openwrt-firewall-show show
expect_eq "firewall-show exits 0" 0 "$RC"
expect_has "firewall-show: lan configured and applied" "$OUT" "zone @zone[0] name=lan network=lan input=ACCEPT output=ACCEPT forward=ACCEPT | applied: loaded devices=br-lan input=accept output=accept forward=accept masq=no"
expect_has "firewall-show: wan applied: devices, policies, masquerade" "$OUT" "| applied: loaded devices=eth2,pppoe-wan input=reject output=accept forward=drop masq=yes"
expect_has "firewall-show: a zone fw4 did not load" "$OUT" "zone @zone[2] name=guest network=guest input=REJECT | applied: NOT LOADED"
expect_has "firewall-show: forwarding" "$OUT" "forwarding @forwarding[0] src=lan dest=wan"
expect_has "firewall-show: port forward" "$OUT" "redirect @redirect[0] name=ssh-to-nas src=wan src_dport=2222 dest_ip=192.0.2.10 dest_port=22"
expect_has "firewall-show: rule counter" "$OUT" 'counter input_wan "Allow-DHCP-Renew" packets=12 bytes=4100'
expect_has "firewall-show: redirect counter" "$OUT" 'counter dstnat_wan "ssh-to-nas" packets=3 bytes=180'
expect_eq "firewall-show: result line" "ok: fw4 loaded, 3 zones configured, 2 loaded, 3 counters" "$(tail -n 1 <<< "$OUT")"
expect_has "firewall-show: nft asked for the fw4 table only" "$(grep '^nft' "$STUB_LOG" | tail -n 1)" "nft list table inet fw4"
run "$SH" openwrt-firewall-show show --json
if command -v python3 > /dev/null 2>&1; then
    expect_eq "firewall-show --json" "fw4 True ['eth2', 'pppoe-wan'] reject drop True False 3 ssh-to-nas" "$(pyj 'a = d["applied"]; z = {x["name"]: x for x in a["zones"]}; print(d["engine"], a["loaded"], z["wan"]["devices"], z["wan"]["input"], z["wan"]["forward"], z["wan"]["masq"], z["guest"]["loaded"], len(a["counters"]), [x for x in d["config"] if x["type"] == "redirect"][0]["options"]["name"])')"
fi
touch "$D/nft.missing"
run "$SH" openwrt-firewall-show show
expect_eq "firewall-show: fw4 table not loaded: reported, exit 0" "ok: fw4 table NOT LOADED; 3 zones configured|0" "$(tail -n 1 <<< "$OUT")|$RC"
rm -f "$D/nft.missing"
touch "$D/nft.fail"
run "$SH" openwrt-firewall-show show
expect_has "firewall-show: nft refused (not root): configuration only" "$(tail -n 1 <<< "$OUT")" "configuration only: nft could not read the ruleset"
rm -f "$D/nft.fail"
mv "$B/nft" "$T/nft.save"
run "$SH" openwrt-firewall-show show
expect_has "firewall-show: no nft: absent with its package" "$(tail -n 1 <<< "$OUT")" "nft absent (package nftables-json)"
mv "$T/nft.save" "$B/nft"
mv "$B/fw4" "$T/fw4.save"
run "$SH" openwrt-firewall-show show
expect_has "firewall-show: fw3 is configuration only" "$(tail -n 1 <<< "$OUT")" "ok: fw3 (iptables): configuration only"
mv "$T/fw4.save" "$B/fw4"

heading "openwrt-dhcp-leases ($SH)"
read_router
printf '\nconfig dhcp %s\n\toption interface %s\n\toption start %s\n\toption limit %s\n\nconfig dhcp %s\n\toption interface %s\n\toption ignore %s\n' "'old'" "'old'" "'10'" "'5'" "'wan'" "'wan'" "'1'" >> "$D/uci.export.dhcp"
future=$(( $(date +%s) + 3600 ))
printf '%s\n' "$future AA:BB:CC:00:00:01 192.0.2.10 laptop-01 01:aa:bb:cc:00:00:01" '0 aa:bb:cc:00:00:02 192.0.2.11 * *' '1000 aa:bb:cc:00:00:03 10.200.0.12 printer-01 *' '1000 aa:bb:cc:00:00:04 198.51.100.77 stray *' > "$R/tmp/dhcp.leases"
echo '{ "device": { "br-lan": { "leases": [ { "duid": "000100012f8a", "iaid": 1, "hostname": "laptop-01", "assigned": 4660, "flags": [ "bound" ], "ipv6-addr": [ { "address": "2001:db8:100::1234", "preferred-lifetime": 3600, "valid-lifetime": 7200 } ], "valid": 7000 } ] } } }' > "$D/ubus.dhcp.ipv6leases"
run "$SH" openwrt-dhcp-leases list
expect_eq "dhcp-leases exits 0" 0 "$RC"
expect_has "dhcp-leases: lan pool with its range" "$OUT" "pool lan interface=lan subnet=192.0.2.0/24 range=192.0.2.100-192.0.2.249 leasetime=12h"
expect_has "dhcp-leases: a /16 pool" "$OUT" "pool old interface=old subnet=10.200.0.0/16 range=10.200.0.10-10.200.0.14 leasetime=12h"
expect_has "dhcp-leases: a pool with ignore" "$OUT" "pool wan interface=wan subnet=- ignore=1 (no DHCPv4)"
expect_has "dhcp-leases: a lease with time left" "$OUT" "lease ipv4 192.0.2.10 mac=aa:bb:cc:00:00:01 hostname=laptop-01 network=lan expires_in="
expect_has "dhcp-leases: an infinite lease, hostname * unknown" "$OUT" "lease ipv4 192.0.2.11 mac=aa:bb:cc:00:00:02 hostname=- network=lan expires_in=never"
expect_has "dhcp-leases: expired, in the /16" "$OUT" "lease ipv4 10.200.0.12 mac=aa:bb:cc:00:00:03 hostname=printer-01 network=old expires_in=expired"
expect_has "dhcp-leases: an address in no pool" "$OUT" "lease ipv4 198.51.100.77 mac=aa:bb:cc:00:00:04 hostname=stray network=- expires_in=expired"
expect_has "dhcp-leases: DHCPv6 lease, network by device" "$OUT" "lease ipv6 2001:db8:100::1234 duid=000100012f8a iaid=1 hostname=laptop-01 device=br-lan network=lan valid=7000s"
expect_eq "dhcp-leases: result line" "ok: 5 leases" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-dhcp-leases list --network old
expect_has "dhcp-leases --network: its pool" "$OUT" "pool old interface=old"
expect_lacks "dhcp-leases --network: no other pool" "$OUT" "pool lan"
expect_lacks "dhcp-leases --network: no other network's lease" "$OUT" "192.0.2.10"
expect_eq "dhcp-leases --network: result line" "ok: 1 leases on old" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-dhcp-leases list --network nosuch
expect_eq "dhcp-leases --network unknown: exit 4" 4 "$RC"
run "$SH" openwrt-dhcp-leases list --network 'a;b'
expect_eq "dhcp-leases --network 'a;b' refused" 2 "$RC"
run "$SH" openwrt-dhcp-leases list --json
if command -v python3 > /dev/null 2>&1; then
    expect_eq "dhcp-leases --json" "3 5 192.0.2.100 True 0 ['2001:db8:100::1234'] lan ok ok" "$(pyj 'p = d["pools"]; l = d["leases"]; print(len(p), len(l), p[0]["first"], 0 < l[0]["remaining_s"] <= 3600, l[1]["expires"], l[4]["addresses"], l[4]["network"], d["sources"]["dnsmasq"], d["sources"]["odhcpd"])')"
fi
rm -f "$D/ubus.dhcp.ipv6leases" "$R/tmp/dhcp.leases"
run "$SH" openwrt-dhcp-leases list
expect_eq "dhcp-leases: no lease file, no odhcpd: exit 0" 0 "$RC"
expect_has "dhcp-leases: sources reported" "$OUT" "sources: dnsmasq=absent odhcpd=absent"

heading "openwrt-dns ($SH)"
read_router
printf '%s\n' 'Server:		127.0.0.1' 'Address:	127.0.0.1:53' '' 'Name:	nas.lan' 'Address: 192.0.2.20' '' 'Name:	nas.lan' 'Address: 2001:db8:100::20' '' > "$D/nslookup.out"
run "$SH" openwrt-dns resolve nas.lan
expect_eq "resolve exits 0" 0 "$RC"
expect_eq "resolve: the addresses, then the result" "address 192.0.2.20|address 2001:db8:100::20|ok: nas.lan has 2 addresses (server 127.0.0.1)" "$(paste -sd '|' <<< "$OUT")"
expect_eq "resolve: the router's own resolver (no server argument)" "nslookup nas.lan" "$(grep '^nslookup' "$STUB_LOG" | tail -n 1)"
run "$SH" openwrt-dns resolve nas.lan --type aaaa --json
expect_eq "resolve --type aaaa asks for AAAA" "nslookup -type=aaaa nas.lan" "$(grep '^nslookup' "$STUB_LOG" | tail -n 1)"
if command -v python3 > /dev/null 2>&1; then
    expect_eq "resolve --json" "127.0.0.1 ['192.0.2.20', '2001:db8:100::20'] ok" "$(pyj 'print(d["server"], d["addresses"], d["result"])')"
fi
printf '%s\n' 'Server:		127.0.0.1' 'Address:	127.0.0.1:53' '' 'www.example.com	canonical name = example.com' 'Name:	example.com' 'Address: 198.51.100.80' > "$D/nslookup.out"
run "$SH" openwrt-dns resolve www.example.com
expect_has "resolve: a CNAME" "$OUT" "cname example.com"
printf '%s\n' 'Server:		127.0.0.1' 'Address:	127.0.0.1:53' '' "** server can't find nosuch.example: NXDOMAIN" > "$D/nslookup.out"
echo 1 > "$D/nslookup.rc"
run "$SH" openwrt-dns resolve nosuch.example
expect_eq "resolve: NXDOMAIN is not found (exit 4)" "4|not found: nosuch.example does not exist (NXDOMAIN, server 127.0.0.1)" "$RC|$OUT"
printf '%s\n' ';; connection timed out; no servers could be reached' > "$D/nslookup.out"
run "$SH" openwrt-dns resolve nas.lan --json
expect_eq "resolve: no server is failed (exit 1)" '1|{"name":"nas.lan","type":"a+aaaa","addresses":[],"cnames":[],"result":"timeout"}' "$RC|$OUT"
rm -f "$D/nslookup.rc"
: > "$STUB_LOG"
for bad in 'a;b' '-x' 'a b' '$(id)' '.lan' 'a..b' "$(printf 'x%.0s' $(seq 1 254))"; do
    run "$SH" openwrt-dns resolve "$bad"
    expect_eq "resolve name '${bad:0:20}' refused" 2 "$RC"
done
run "$SH" openwrt-dns resolve nas.lan --type mx
expect_eq "resolve --type mx refused" 2 "$RC"
run "$SH" openwrt-dns show --type a
expect_eq "show takes no --type" 2 "$RC"
expect_eq "no nslookup ran for any refused argument" 0 "$(calls nslookup)"
printf '\toption domain %s\n\toption local %s\n\tlist server %s\n\tlist address %s\n\nconfig domain\n\toption name %s\n\toption ip %s\n\nconfig host\n\toption name %s\n\toption mac %s\n\toption ip %s\n\nconfig cname\n\toption cname %s\n\toption target %s\n' \
    "'lan'" "'/lan/'" "'/corp.example/192.0.2.53'" "'/ads.example/0.0.0.0'" "'nas'" "'192.0.2.20'" "'printer-01'" "'aa:bb:cc:00:00:03'" "'192.0.2.30'" "'files.lan'" "'nas.lan'" > "$T/dnsmasq.add"
awk -v add="$T/dnsmasq.add" '{ print } /^config dnsmasq$/ { while ((getline l < add) > 0) { if (l == "") break; print l } }' "$D/uci.export.dhcp" > "$T/dhcp.new"
sed -n '/^config domain$/,$p' "$T/dnsmasq.add" | sed '1s/^/\n/' >> "$T/dhcp.new"
cp "$T/dhcp.new" "$D/uci.export.dhcp"
mkdir -p "$R/tmp/resolv.conf.d"
printf '%s\n' '# Interface wan' 'nameserver 198.51.100.53' '# Interface wan6' 'nameserver 2001:db8::53' > "$R/tmp/resolv.conf.d/resolv.conf.auto"
printf '127.0.0.1\tlocalhost\n::1 localhost ip6-localhost # loopback\n' > "$R/etc/hosts"
run "$SH" openwrt-dns show
expect_eq "show exits 0" 0 "$RC"
expect_has "show: a uci upstream" "$OUT" "upstream /corp.example/192.0.2.53 from=uci"
expect_has "show: upstream from the resolv file, by interface" "$OUT" "upstream 198.51.100.53 from=/tmp/resolv.conf.d/resolv.conf.auto interface=wan"
expect_has "show: dnsmasq settings" "$OUT" "dnsmasq domain=lan local=/lan/ noresolv=0"
expect_has "show: domain record" "$OUT" "record domain nas 192.0.2.20 from=uci"
expect_has "show: host record" "$OUT" "record host printer-01 192.0.2.30 mac=aa:bb:cc:00:00:03 from=uci"
expect_has "show: cname" "$OUT" "record cname files.lan nas.lan from=uci"
expect_has "show: address entry" "$OUT" "record address /ads.example/0.0.0.0 from=uci"
expect_has "show: /etc/hosts, tab or space, comment dropped" "$OUT" "record hosts ip6-localhost ::1 from=/etc/hosts"
expect_eq "show: result line" "ok: 3 upstream servers, 7 local records" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-dns show --json
if command -v python3 > /dev/null 2>&1; then
    expect_eq "show --json" "3 wan 7 host aa:bb:cc:00:00:03" "$(pyj 'u = d["upstream"]; r = d["records"]; print(len(u), u[1]["interface"], len(r), r[1]["kind"], r[1]["mac"])')"
fi

heading "openwrt-reach ($SH)"
read_router
printf '%s\n' 'PING 192.0.2.10 (192.0.2.10): 56 data bytes' '64 bytes from 192.0.2.10: seq=0 ttl=64 time=0.512 ms' '' '--- 192.0.2.10 ping statistics ---' '3 packets transmitted, 3 packets received, 0% packet loss' 'round-trip min/avg/max = 0.500/0.600/0.800 ms' > "$D/ping.out"
: > "$STUB_LOG"
run "$SH" openwrt-reach ping 192.0.2.10
expect_eq "ping exits 0" 0 "$RC"
expect_eq "ping: bounded count, wait and deadline" "ping -c 3 -W 2 -w 6 192.0.2.10" "$(grep '^ping' "$STUB_LOG")"
expect_eq "ping: result line" "ok: 192.0.2.10 replied 3/3, rtt min/avg/max 0.500/0.600/0.800 ms" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-reach ping 192.0.2.10 --from lan --count 10 --family 4 --json
expect_eq "ping --from a logical interface: its device" "ping -c 10 -W 2 -w 13 -I br-lan -4 192.0.2.10" "$(grep '^ping' "$STUB_LOG" | tail -n 1)"
if command -v python3 > /dev/null 2>&1; then
    expect_eq "ping --json" "3 3 0 0.6 br-lan reached" "$(pyj 'print(d["sent"], d["received"], d["loss_pct"], d["rtt_ms"]["avg"], d["device"], d["result"])')"
fi
run "$SH" openwrt-reach ping 2001:db8::1 --from eth1
expect_eq "ping --from a device; IPv6 host" "ping -c 3 -W 2 -w 6 -I eth1 2001:db8::1" "$(grep '^ping' "$STUB_LOG" | tail -n 1)"
run "$SH" openwrt-reach ping 192.0.2.10 --from nosuch0
expect_eq "ping --from an unknown interface: exit 4" 4 "$RC"
printf '%s\n' 'PING 192.0.2.99 (192.0.2.99): 56 data bytes' '' '--- 192.0.2.99 ping statistics ---' '3 packets transmitted, 0 packets received, 100% packet loss' > "$D/ping.out"
echo 1 > "$D/ping.rc"
run "$SH" openwrt-reach ping 192.0.2.99
expect_eq "ping: no reply exits 1" "1|failed: no reply from 192.0.2.99, 0/3" "$RC|$(tail -n 1 <<< "$OUT")"
rm -f "$D/ping.rc"
: > "$STUB_LOG"
for bad in "ping 192.0.2.1 --count 0" "ping 192.0.2.1 --count 11" "ping 192.0.2.1 --family 5" "ping 192.0.2.1 --hops 3" "ping a;b" "ping 192.0.2.1 --from ../x" "ping 192.0.2.1 --from -x" "trace 192.0.2.1 --hops 31" "trace 192.0.2.1 --count 3" "tcp 192.0.2.1" "tcp 192.0.2.1 0" "tcp 192.0.2.1 65536" "tcp 192.0.2.1 22 --timeout 16" "tcp 192.0.2.1 22 --from lan" "nmap 192.0.2.1"; do
    # shellcheck disable=SC2086  # split into words on purpose
    run "$SH" openwrt-reach $bad
    expect_eq "reach $bad refused (exit 2)" 2 "$RC"
done
expect_eq "no tool ran for any refused argument" 0 "$(grep -cE '^(ping|traceroute|nc) ' "$STUB_LOG")"
printf '%s\n' 'traceroute to 192.0.2.99 (192.0.2.99), 20 hops max, 46 byte packets' ' 1  192.0.2.1  0.512 ms' ' 2  *' ' 3  192.0.2.99  1.204 ms' > "$D/traceroute.out"
run "$SH" openwrt-reach trace 192.0.2.99 --from wan
expect_eq "trace exits 0 when it reaches HOST" 0 "$RC"
expect_eq "trace: bounded, numeric, from the device" "traceroute -n -q 1 -w 2 -m 20 -i eth2 192.0.2.99" "$(grep '^traceroute' "$STUB_LOG" | tail -n 1)"
expect_has "trace: a silent hop" "$OUT" " 2  *"
expect_eq "trace: result line" "ok: reached 192.0.2.99 (192.0.2.99) in 3 hops (from eth2)" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-reach trace 192.0.2.99 --json --hops 5
if command -v python3 > /dev/null 2>&1; then
    expect_eq "trace --json" "3 None 1.204 True" "$(pyj 'h = d["hops"]; print(len(h), h[1]["address"], h[2]["rtt_ms"], d["reached"])')"
fi
printf '%s\n' 'traceroute to 192.0.2.99 (192.0.2.99), 2 hops max, 46 byte packets' ' 1  192.0.2.1  0.512 ms' ' 2  *' > "$D/traceroute.out"
run "$SH" openwrt-reach trace 192.0.2.99 --hops 2
expect_eq "trace: not reached exits 1" "1|failed: 192.0.2.99 not reached in 2 hops" "$RC|$(tail -n 1 <<< "$OUT")"
echo refused > "$D/nc.mode"
run "$SH" openwrt-reach tcp 192.0.2.10 22
expect_eq "tcp: refused exits 1" 1 "$RC"
expect_has "tcp: refused named" "$OUT" "failed: refused: 192.0.2.10 port 22"
echo closed > "$D/nc.mode"
run "$SH" openwrt-reach tcp 192.0.2.10 22 --json
expect_eq "tcp: connected (nc ended cleanly)" '0|{"host":"192.0.2.10","port":22,"result":"connected"}' "$RC|$OUT"
echo hang > "$D/nc.mode"
run "$SH" openwrt-reach tcp 192.0.2.10 22 --timeout 1
expect_eq "tcp: no answer within the timeout exits 1" "1|failed: no answer from 192.0.2.10 port 22 within 1 s" "$RC|$OUT"
rm -f "$D/nc.mode"

heading "openwrt-capture ($SH)"
read_router
printf '%s\n' '12:00:00.000001 IP6 2001:db8::1 > 2001:db8:1::2: ICMP6, echo request, id 1, seq 1, length 64' '12:00:01.000001 IP6 2001:db8::1 > 2001:db8:1::2: ICMP6, echo request, id 1, seq 2, length 64' > "$D/tcpdump.out"
: > "$STUB_LOG"
run "$SH" openwrt-capture capture --interface wan --family 6 --proto icmp6 --host 2001:db8::1
expect_eq "capture exits 0" 0 "$RC"
expect_eq "capture: the filter built from the fixed words; device from netifd" "tcpdump -n -l -p -i eth2 -c 50 -s 96 ip6 and icmp6 and host 2001:db8::1" "$(grep '^tcpdump' "$STUB_LOG")"
expect_has "capture: packet lines" "$OUT" "ICMP6, echo request, id 1, seq 2"
expect_eq "capture: result line" "ok: 2 packets on wan (eth2), filter: ip6 and icmp6 and host 2001:db8::1; stopped: ended (at most 50 packets, 10 s)" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-capture capture --interface eth1 --proto tcp --port 443 --count 2 --json
expect_eq "capture: tcp port filter on a device" "tcpdump -n -l -p -i eth1 -c 2 -s 96 tcp and port 443" "$(grep '^tcpdump' "$STUB_LOG" | tail -n 1)"
if command -v python3 > /dev/null 2>&1; then
    expect_eq "capture --json: count reached" "2 count tcp and port 443" "$(pyj 'print(d["captured"], d["stopped"], d["filter"])')"
fi
touch "$D/tcpdump.hang"
run "$SH" openwrt-capture capture --interface eth1 --seconds 1
expect_eq "capture: stopped at the time limit" "ok: 2 packets on eth1 (eth1), filter: none; stopped: time (at most 50 packets, 1 s)" "$(tail -n 1 <<< "$OUT")"
rm -f "$D/tcpdump.hang"
: > "$STUB_LOG"
for bad in "--host 192.0.2.1" "--interface eth1 --proto icmp --port 22" "--interface eth1 --family 4 --proto icmp6" "--interface eth1 --family 6 --proto arp" "--interface eth1 --host example.com" "--interface eth1 --host 192.0.2.1 --family 6" "--interface eth1 --count 1001" "--interface eth1 --count 0" "--interface eth1 --seconds 61" "--interface eth1 --proto ip" "--interface eth1 --filter tcp" "--interface eth1 --port 1;id" "--interface eth1 --port 0" "--interface a/b"; do
    # shellcheck disable=SC2086  # split into words on purpose
    run "$SH" openwrt-capture capture $bad
    expect_eq "capture $bad refused (exit 2)" 2 "$RC"
done
run "$SH" openwrt-capture capture --interface eth1 --host 'host 192.0.2.1 or port 22'
expect_eq "capture: a raw expression in --host refused" 2 "$RC"
expect_eq "no tcpdump ran for any refused argument" 0 "$(calls tcpdump)"
run "$SH" openwrt-capture capture --interface nosuch0
expect_eq "capture: unknown interface exits 4" 4 "$RC"
echo 1 > "$D/tcpdump.rc"
echo 'tcpdump: eth1: You do not have permission to capture on that device' > "$D/tcpdump.out"
run "$SH" openwrt-capture capture --interface eth1
expect_eq "capture: tcpdump failing exits 1" 1 "$RC"
expect_has "capture: its message passed on" "$OUT" "failed: tcpdump on eth1 exited 1: tcpdump: eth1: You do not have permission"
rm -f "$D/tcpdump.rc"
mv "$B/tcpdump" "$T/tcpdump.save"
run "$SH" openwrt-capture capture --interface eth1
expect_eq "capture: no tcpdump: absent with its package, exit 0" "0|absent: tcpdump (install package tcpdump-mini or tcpdump); nothing captured" "$RC|$OUT"
run "$SH" openwrt-capture capture --interface eth1 --json
expect_eq "capture --json: absent" '{"absent":{"tool":"tcpdump","package":"tcpdump-mini or tcpdump"}}' "$OUT"
mv "$T/tcpdump.save" "$B/tcpdump"

heading "openwrt-conntrack ($SH)"
read_router
echo 4 > "$R/proc/sys/net/netfilter/nf_conntrack_count"
echo 15360 > "$R/proc/sys/net/netfilter/nf_conntrack_max"
cat > "$R/proc/net/nf_conntrack" <<'EOF'
ipv4     2 tcp      6 431999 ESTABLISHED src=192.0.2.10 dst=198.51.100.20 sport=51234 dport=443 packets=10 bytes=1200 src=198.51.100.20 dst=203.0.113.2 sport=443 dport=51234 packets=8 bytes=9000 [ASSURED] mark=0 zone=0 use=2
ipv4     2 udp      17 29 src=192.0.2.10 dst=198.51.100.53 sport=40000 dport=53 packets=1 bytes=60 src=198.51.100.53 dst=203.0.113.2 sport=53 dport=40000 packets=1 bytes=120 mark=0 zone=0 use=2
ipv4     2 udp      17 25 src=192.0.2.11 dst=198.51.100.53 sport=40001 dport=53 [UNREPLIED] src=198.51.100.53 dst=203.0.113.2 sport=53 dport=40001 mark=0 zone=0 use=2
ipv6     10 tcp      6 100 SYN_SENT src=2001:0db8:0100:0000:0000:0000:0000:1234 dst=2001:0db8:0000:0000:0000:0000:0000:0001 sport=50000 dport=22 [UNREPLIED] src=2001:0db8:0000:0000:0000:0000:0000:0001 dst=2001:0db8:0100:0000:0000:0000:0000:1234 sport=22 dport=50000 mark=0 zone=0 use=2
EOF
run "$SH" openwrt-conntrack count
expect_eq "conntrack count" "0|ok: 4 connections tracked, limit 15360 (0.0%)" "$RC|$OUT"
run "$SH" openwrt-conntrack count --json
expect_eq "conntrack count --json" '{"count":4,"max":15360,"use_pct":0.0}' "$OUT"
run "$SH" openwrt-conntrack host 192.0.2.10
expect_eq "conntrack host: its entries" "ipv4 tcp ESTABLISHED 431999s: 192.0.2.10 port 51234 -> 198.51.100.20 port 443 (10 pkts, 1200 bytes) | reply 198.51.100.20 port 443 -> 203.0.113.2 port 51234 (8 pkts, 9000 bytes) [ASSURED]" "$(head -n 1 <<< "$OUT")"
expect_eq "conntrack host: result line" "ok: 2 entries for 192.0.2.10, 4 in the table" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-conntrack host 203.0.113.2 --limit 1
expect_has "conntrack host: the reply side counts too; --limit lists fewer" "$OUT" "truncated: 2 more entries for 203.0.113.2 (at most 1 listed)"
run "$SH" openwrt-conntrack host 2001:db8:100::1234 --json
if command -v python3 > /dev/null 2>&1; then
    expect_eq "conntrack host: IPv6 in short form matches the kernel's full form" "1 SYN_SENT 22 ['UNREPLIED']" "$(pyj 'e = d["entries"][0]; print(d["matched"], e["state"], e["orig"]["dport"], e["flags"])')"
fi
run "$SH" openwrt-conntrack top
expect_eq "conntrack top" "client 192.0.2.10 entries=2|client 192.0.2.11 entries=1|client 2001:0db8:0100:0000:0000:0000:0000:1234 entries=1|ok: 3 clients listed, 4 entries in the table" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-conntrack top --limit 1 --json
expect_eq "conntrack top --json --limit 1" '{"clients":[{"address":"192.0.2.10","entries":2}],"total":4}' "$OUT"
for bad in "host example.com" "host 192.0.2.300" "host" "host 192.0.2.1 --limit 501" "top --limit 101" "count --limit 5" "flush 192.0.2.1"; do
    # shellcheck disable=SC2086  # split into words on purpose
    run "$SH" openwrt-conntrack $bad
    expect_eq "conntrack $bad refused (exit 2)" 2 "$RC"
done
rm -f "$R/proc/net/nf_conntrack"
run "$SH" openwrt-conntrack top
expect_eq "conntrack: no table: absent with its package, exit 0" "0|absent: /proc/net/nf_conntrack (package kmod-nf-conntrack)" "$RC|$OUT"

heading "openwrt-kernel-log ($SH)"
read_router
seq 1 1200 | sed 's/^/[    1.000000] e1000e: line /' > "$D/dmesg.out"
printf '%s\n' '[    2.000000] a.b*c[1] literal' '[    3.000000] eth2: Link is Up - 1Gbps/Full' >> "$D/dmesg.out"
run "$SH" openwrt-kernel-log tail
expect_eq "kernel-log: default 100 lines, newest last" "100|[    3.000000] eth2: Link is Up - 1Gbps/Full" "$(wc -l <<< "$OUT")|$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-kernel-log tail --grep 'a.b*c[1]'
expect_eq "kernel-log --grep is literal" "[    2.000000] a.b*c[1] literal" "$OUT"
run "$SH" openwrt-kernel-log tail --lines 1 --json
expect_eq "kernel-log --json" '{"lines":["[    3.000000] eth2: Link is Up - 1Gbps/Full"],"count":1,"lines_max":1}' "$OUT"
for bad in "--lines 0" "--lines 1001" "--lines x" "--grep" "--since 1h"; do
    # shellcheck disable=SC2086  # split into words on purpose
    run "$SH" openwrt-kernel-log tail $bad
    expect_eq "kernel-log $bad refused (exit 2)" 2 "$RC"
done
touch "$D/dmesg.fail"
run "$SH" openwrt-kernel-log tail
expect_eq "kernel-log: dmesg failing exits 1" 1 "$RC"
expect_has "kernel-log: its message passed on" "$ERR" "dmesg failed"
rm -f "$D/dmesg.fail"

heading "openwrt-vpn ($SH)"
read_router
mkdir -p "$R/sys/class/net/wg0"
echo unknown > "$R/sys/class/net/wg0/operstate"
hs=$(( $(date +%s) - 100 ))
printf 'wg0\tSECRET-priv-live\tPUBSRV0000000000000000000000000000000000000=\t51820\toff\n' > "$D/wg.dump"
printf 'wg0\tPUB-not-secret-but-named-key\tSECRET-psk-live\t203.0.113.50:51820\t10.99.0.2/32\t%s\t1000\t2000\t25\n' "$hs" >> "$D/wg.dump"
printf 'wg0\tPUBLIVEONLY000000000000000000000000000000000=\t(none)\t(none)\t10.99.0.3/32,2001:db8:99::3/128\t0\t0\t0\toff\n' >> "$D/wg.dump"
run "$SH" openwrt-vpn status
expect_eq "vpn exits 0" 0 "$RC"
expect_lacks "vpn: no secret printed" "$OUT" "SECRET"
expect_has "vpn: interface" "$OUT" "interface wg0 state=unknown listen_port=51820 public_key=PUBSRV0000000000000000000000000000000000000= addresses=10.99.0.1/24"
expect_has "vpn: a configured peer, joined with the live one" "$OUT" "peer wg0 description=it's a peer public_key=PUB-not-secret-but-named-key endpoint=203.0.113.50:51820 allowed_ips=10.99.0.2/32 handshake=10"
expect_has "vpn: its traffic and keepalive" "$OUT" "s-ago rx_bytes=1000 tx_bytes=2000 keepalive=25"
expect_has "vpn: a live peer not in the config" "$OUT" "public_key=PUBLIVEONLY000000000000000000000000000000000= endpoint=- allowed_ips=10.99.0.3/32,2001:db8:99::3/128 handshake=never rx_bytes=0 tx_bytes=0 keepalive=- configured=no"
expect_has "vpn: the secrets named" "$OUT" "left out (secret): network.wg0.private_key,network.@wireguard_wg0[0].preshared_key,wg0: private key (wg show),wg0: pre-shared keys of its peers (wg show)"
expect_eq "vpn: result line" "ok: 1 WireGuard interface, 2 peers, 1 with a handshake in the last 180 s" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-vpn status --json
expect_lacks "vpn --json: no secret" "$OUT" "SECRET"
if command -v python3 > /dev/null 2>&1; then
    expect_eq "vpn --json" "wg0 51820 2 True True True ['10.99.0.3/32', '2001:db8:99::3/128'] False ok" "$(pyj 'i = d["interfaces"][0]; p = i["peers"]; print(i["name"], i["listen_port"], len(p), p[0]["configured"], p[0]["live"], 99 <= p[0]["handshake_age_s"] <= 105, p[1]["allowed_ips"], p[1]["configured"], d["sources"]["wg"])')"
fi
run "$SH" openwrt-vpn status --interface wg9
expect_eq "vpn: unknown interface exits 4" 4 "$RC"
run "$SH" openwrt-vpn status --interface 'wg0;id'
expect_eq "vpn: bad interface name refused" 2 "$RC"
mv "$B/wg" "$T/wg.save"
run "$SH" openwrt-vpn status
expect_has "vpn: no wg: config only, absent with its package" "$OUT" "wg: absent (package wireguard-tools): configuration only, no live state"
expect_has "vpn: no wg: the configured peer still listed" "$OUT" "public_key=PUB-not-secret-but-named-key endpoint=- allowed_ips=10.99.0.2/32 handshake=-"
expect_lacks "vpn: no wg: no secret" "$OUT" "SECRET"
mv "$T/wg.save" "$B/wg"

heading "openwrt-wifi ($SH)"
read_router
cat > "$D/ubus.network.wireless.status" <<'EOF'
{
	"radio0": {
		"up": true, "pending": false, "autostart": true, "disabled": false, "retry_setup_failed": false,
		"config": { "channel": "6", "band": "2g", "htmode": "HT20", "country": "DE" },
		"interfaces": [
			{ "section": "default_radio0", "ifname": "phy0-ap0", "config": { "mode": "ap", "ssid": "example-net", "encryption": "psk2", "key": "SECRET-wifi", "network": [ "lan" ] }, "vlans": [ ], "stations": [ ] },
			{ "section": "wwan", "ifname": "phy0-sta0", "config": { "mode": "sta", "ssid": "upstream-net", "encryption": "sae", "sae_password": "SECRET-sta", "network": [ "wwan" ] }, "vlans": [ ], "stations": [ ] }
		]
	}
}
EOF
for d in phy0-ap0 phy0-sta0; do mkdir -p "$R/sys/class/net/$d"; done
echo up > "$R/sys/class/net/phy0-ap0/operstate"
echo 1 > "$R/sys/class/net/phy0-ap0/carrier"
echo down > "$R/sys/class/net/phy0-sta0/operstate"
echo 0 > "$R/sys/class/net/phy0-sta0/carrier"
printf '%s\n' 'phy0-sta0 ESSID: unknown' '          Access Point: Not-Associated' '          Mode: Client  Channel: unknown (unknown)  HT Mode: unknown' '          Signal: unknown  Link Quality: unknown/70' '          Bit Rate: unknown' > "$D/iwinfo.phy0-sta0"
printf '%s\n' 'phy0-ap0  ESSID: "example-net"' '          Access Point: AA:BB:CC:00:0A:01' '          Mode: Master  Channel: 6 (2.437 GHz)  HT Mode: HT20' '          Signal: -40 dBm  Link Quality: 70/70' '          Bit Rate: 72.2 MBit/s' > "$D/iwinfo.phy0-ap0"
run "$SH" openwrt-wifi status
expect_eq "wifi exits 0" 0 "$RC"
expect_lacks "wifi: no key printed" "$OUT" "SECRET"
expect_has "wifi: radio" "$OUT" "radio radio0 up=yes disabled=no channel=6 band=2g htmode=HT20 country=DE"
expect_has "wifi: access point" "$OUT" "wifi-iface default_radio0 radio=radio0 ifname=phy0-ap0 mode=ap ssid=example-net encryption=psk2 network=lan | operstate=up carrier=1 essid=example-net access_point=AA:BB:CC:00:0A:01 channel=6 signal=-40 quality=70/70 bitrate=72.2 MBit/s"
expect_has "wifi: a client without carrier" "$OUT" "wifi-iface wwan radio=radio0 ifname=phy0-sta0 mode=sta ssid=upstream-net encryption=sae network=wwan | operstate=down carrier=0 essid=unknown access_point=Not-Associated"
expect_has "wifi: the keys named" "$OUT" "left out (secret): wireless.default_radio0.key,wireless.wwan.sae_password"
expect_eq "wifi: result line" "ok: 1 radio (1 up), 2 Wi-Fi networks" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-wifi status --json
expect_lacks "wifi --json: no key" "$OUT" "SECRET"
if command -v python3 > /dev/null 2>&1; then
    expect_eq "wifi --json" "radio0 6 ['lan'] Not-Associated False 2" "$(pyj 'r = d["radios"][0]; print(r["name"], r["config"]["channel"], r["interfaces"][0]["config"]["network"], r["interfaces"][1]["live"]["access_point"], r["interfaces"][1]["carrier"], len(d["left_out"]))')"
fi
mv "$B/iwinfo" "$T/iwinfo.save"
run "$SH" openwrt-wifi status
expect_has "wifi: no iwinfo: absent with its package" "$OUT" "iwinfo: absent (package iwinfo): no live radio state"
mv "$T/iwinfo.save" "$B/iwinfo"
echo '{ }' > "$D/ubus.network.wireless.status"
run "$SH" openwrt-wifi status
expect_eq "wifi: a router without Wi-Fi" "0|ok: 0 radios (0 up), 0 Wi-Fi networks" "$RC|$OUT"
# OpenWrt 25.12 with no /etc/config/wireless: netifd registers no
# network.wireless object (ubus exit 4, not listed): no Wi-Fi, netifd ok
rm -f "$D/ubus.network.wireless.status"
echo network > "$D/ubus.list"
run "$SH" openwrt-wifi status
expect_eq "wifi: no network.wireless object: no Wi-Fi, not failed" "0|ok: 0 radios (0 up), 0 Wi-Fi networks" "$RC|$OUT"
run "$SH" openwrt-wifi status --json
expect_eq "  --json: netifd ok" '{"radios":[],"left_out":[],"sources":{"netifd":"ok","iwinfo":"ok"}}' "$OUT"
# the object listed but the call fails: netifd failed
printf '%s\n' network network.wireless > "$D/ubus.list"
run "$SH" openwrt-wifi status
expect_eq "wifi: network.wireless there but its status fails: netifd failed" "0|netifd: failed|ok: 0 radios (0 up), 0 Wi-Fi networks" "$RC|$(paste -sd '|' <<< "$OUT")"
# netifd itself not on ubus: failed, never "no Wi-Fi"
rm -f "$D/ubus.list"
run "$SH" openwrt-wifi status
expect_has "wifi: no network object either: netifd failed" "$OUT" "netifd: failed"

heading "openwrt-packages ($SH)"
read_router
printf '%s\n' 'base-files - 1665~29397011cc' 'busybox - 1.36.1-r2' 'ctrl-exec-plugin-openwrt - 0.3.15' > "$D/opkg.installed"
echo 'busybox - 1.36.1-r2 - 1.36.1-r3' > "$D/opkg.upgradable"
run "$SH" openwrt-packages installed
expect_eq "packages installed" "base-files 1665~29397011cc|busybox 1.36.1-r2|ctrl-exec-plugin-openwrt 0.3.15|ok: 3 packages installed (opkg)" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-packages installed --json
expect_eq "packages installed --json" '{"manager":"opkg","packages":[{"name":"base-files","version":"1665~29397011cc"},{"name":"busybox","version":"1.36.1-r2"},{"name":"ctrl-exec-plugin-openwrt","version":"0.3.15"}],"count":3,"truncated":0}' "$OUT"
: > "$STUB_LOG"
run "$SH" openwrt-packages upgradable
expect_eq "packages upgradable without lists: unknown, never none" "0|ok: upgradable unknown: no package lists (opkg update has not run since boot)" "$RC|$OUT"
expect_eq "  and opkg list-upgradable not run" 0 "$(calls opkg)"
mkdir -p "$R/var/opkg-lists"
touch "$R/var/opkg-lists/openwrt_core"
run "$SH" openwrt-packages upgradable --json
expect_eq "packages upgradable with lists" '{"manager":"opkg","lists":"present","packages":[{"name":"busybox","installed":"1.36.1-r2","available":"1.36.1-r3"}],"count":1,"truncated":0}' "$OUT"
rm -rf "$R/var/opkg-lists"
mkdir -p "$R/srv/lists"
touch "$R/srv/lists/x"
printf 'dest root /\nlists_dir ext /srv/lists\n' > "$R/etc/opkg.conf"
run "$SH" openwrt-packages upgradable
expect_eq "packages: lists_dir from /etc/opkg.conf" "busybox 1.36.1-r2 -> 1.36.1-r3|ok: 1 packages upgradable (opkg lists)" "$(paste -sd '|' <<< "$OUT")"
touch "$D/opkg.fail"
run "$SH" openwrt-packages installed
expect_eq "packages: opkg failing exits 1" 1 "$RC"
rm -f "$D/opkg.fail" "$R/etc/opkg.conf"
run "$SH" openwrt-packages list
expect_eq "packages: unknown subcommand refused" 2 "$RC"

heading "openwrt-packages on apk ($SH)"
read_router
mv "$B/opkg" "$T/opkg.save"
printf '%s\n' 'apk-mbedtls-3.0.5-r3 x86_64 {feeds/base/system/apk} (GPL-2.0-only) [installed]' \
    'base-files-1718~981c978eff x86_64 {feeds/base/base-files} (GPL-2.0) [installed]' \
    'attendedsysupgrade-common-10 noarch {feeds/packages/utils/attendedsysupgrade-common} (GPL-2.0) [installed]' \
    'busybox-1.37.0-r6 x86_64 {feeds/base/utils/busybox} (GPL-2.0) [installed]' > "$D/apk.installed"
run "$SH" openwrt-packages installed
expect_eq "apk installed: name and version, versions with and without a release" "0|apk-mbedtls 3.0.5-r3|base-files 1718~981c978eff|attendedsysupgrade-common 10|busybox 1.37.0-r6|ok: 4 packages installed (apk)" "$RC|$(paste -sd '|' <<< "$OUT")"
: > "$STUB_LOG"
run "$SH" openwrt-packages upgradable
expect_eq "apk upgradable without an index: unknown, never none" "0|ok: upgradable unknown: no package index (apk update has not run)" "$RC|$OUT"
expect_eq "  read offline; list --upgradable not run; no update" "apk --no-network list --available" "$(paste -sd '|' "$STUB_LOG")"
run "$SH" openwrt-packages upgradable --json
expect_eq "  --json: lists missing" '{"manager":"apk","lists":"missing","packages":[],"count":0,"truncated":0}' "$OUT"
printf '%s\n' 'busybox-1.37.0-r7 x86_64 {feeds/base/utils/busybox} (GPL-2.0) [upgradable from: busybox-1.37.0-r6]' \
    'base-files-1719~aaaaaaaaaa x86_64 {feeds/base/base-files} (GPL-2.0) [upgradable from: base-files-1718~981c978eff]' > "$D/apk.upgradable"
printf '%s\n' 'busybox-1.37.0-r7 x86_64 {feeds/base/utils/busybox} (GPL-2.0) [upgradable from: busybox-1.37.0-r6]' 'zlib-1.3.1-r1 x86_64 {feeds/base/zlib} (Zlib)' > "$D/apk.available"
: > "$STUB_LOG"
run "$SH" openwrt-packages upgradable
expect_eq "apk upgradable with an index" "0|busybox 1.37.0-r6 -> 1.37.0-r7|base-files 1718~981c978eff -> 1719~aaaaaaaaaa|ok: 2 packages upgradable (apk indexes)" "$RC|$(paste -sd '|' <<< "$OUT")"
expect_lacks "  never apk update" "$(cat "$STUB_LOG")" "update"
expect_eq "  every apk call offline" 0 "$(grep -vc -- '--no-network' "$STUB_LOG")"
run "$SH" openwrt-packages upgradable --json
expect_eq "  --json" '{"manager":"apk","lists":"present","packages":[{"name":"busybox","installed":"1.37.0-r6","available":"1.37.0-r7"},{"name":"base-files","installed":"1718~981c978eff","available":"1719~aaaaaaaaaa"}],"count":2,"truncated":0}' "$OUT"
touch "$D/apk.fail"
run "$SH" openwrt-packages installed
expect_eq "apk failing exits 1, its words passed on" "1|failed: apk exited 99: ERROR: Unable to lock database: Resource temporarily unavailable" "$RC|$ERR"
rm -f "$D"/apk.*
mv "$T/opkg.save" "$B/opkg"
done

# --- the 0.3.17 scripts (T-122) ----------------------------------------------------
# shellcheck source=run-0317.sh
. "$DIR/test/run-0317.sh"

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
    chg_router
    check_render openwrt-dhcp-static-list '{}' 0
    check_render openwrt-dhcp-static-list '{"json": true, "text": true}' 0
    check_render openwrt-dhcp-static-change '{"action": "pin", "name": "sw-01", "mac": "aa:bb:cc:00:00:03", "address": "192.0.2.50", "preview": true}' 10
    check_render openwrt-dhcp-static-change '{"action": "pin-current", "mac": "aa:bb:cc:00:00:03", "preview": true}' 10
    check_render openwrt-dhcp-static-change '{"action": "remove", "name": "nas-01", "preview": true}' 10
    check_render openwrt-dhcp-static-change '{"action": "remove", "mac": "aa:bb:cc:00:00:09"}' 4
    check_render openwrt-dns-host-list '{"json": true}' 0
    check_render openwrt-dns-host-change '{"action": "add", "name": "printer.lan", "address": "2001:db8::30", "preview": true}' 10
    check_render openwrt-dns-host-change '{"action": "remove", "name": "nas", "address": "192.0.2.20", "preview": true}' 10
    check_render openwrt-dns-host-change '{"action": "remove", "name": "NAS", "preview": true}' 10
    expect_eq "dns-host-change schema: the name pattern takes capitals (remove), and no other new character" "True True False False" "$(python3 -c '
import json, re, sys
p = json.load(open(sys.argv[1]))["arguments"]["properties"]["name"]["pattern"]
print(*[bool(re.search(p, n)) for n in ("Grandstream-cordless", "nas.lan", "Na_s", "-Nas")])' "$DIR/openwrt-dns-host-change.sh.schema.json")"
    check_render openwrt-dns-alias-change '{"action": "remove", "name": "Registry.example.internal", "preview": true}' 4
    expect_eq "dns-alias-change schema: the name pattern takes capitals (remove), and no other new character; the target pattern does not" "True True False False False|False True" "$(python3 -c '
import json, re, sys
a = json.load(open(sys.argv[1]))["arguments"]["properties"]
p = a["name"]["pattern"]; t = a["target"]["pattern"]
print(*[bool(re.search(p, n)) for n in ("Registry.example.internal", "registry.example.internal", "Re_g", "-Reg", "*.reg")], end="|")
print(*[bool(re.search(t, n)) for n in ("Node1.lab", "node1.lab")])' "$DIR/openwrt-dns-alias-change.sh.schema.json")"
    fw_router
    check_render openwrt-port-forward-list '{"json": true}' 0
    check_render openwrt-port-forward-change '{"action": "add", "name": "web", "zone": "wan", "proto": "tcpudp", "port": "8080", "to": "192.0.2.20", "to_port": 80, "from": "203.0.113.5,198.51.100.0/24", "window": 90, "preview": true}' 10
    check_render openwrt-port-forward-change '{"action": "remove", "name": "dns", "preview": true}' 10
    check_render openwrt-firewall-rule-list '{"json": true}' 0
    check_render openwrt-firewall-rule-change '{"action": "add", "name": "ssh_in", "src": "wan", "dest": "lan", "target": "accept", "proto": "tcp", "port": "22", "src_ip": "2001:db8:5::7,2001:db8:6::/48", "dest_ip": "2001:db8::20", "family": "6", "window": 30, "preview": true}' 10
    check_render openwrt-firewall-rule-change '{"action": "add", "name": "icmp_in", "src": "wan", "dest": "router", "target": "drop", "proto": "icmp", "preview": true}' 10
    check_render openwrt-firewall-rule-change '{"action": "add", "name": "by_mac", "src": "lan", "dest": "router", "target": "accept", "src_mac": "AA:BB:CC:00:00:05,aa:bb:cc:00:00:06", "src_ip": "192.0.2.10", "preview": true}' 10
    expect_eq "firewall-rule-change schema: the src_mac pattern" "True True True False False False" "$(python3 -c '
import json, re, sys
p = json.load(open(sys.argv[1]))["arguments"]["properties"]["src_mac"]["pattern"]
m = "aa:bb:cc:00:00:05"
print(*[bool(re.search(p, v)) for v in (m, m.upper() + "," + m, ",".join([m] * 16), ",".join([m] * 17), "aa:bb:cc:00:00", m + ",")])' "$DIR/openwrt-firewall-rule-change.sh.schema.json")"
    check_render openwrt-firewall-rule-change '{"action": "remove", "name": "ssh6", "preview": true}' 10
    check_render openwrt-block-list '{}' 0
    check_render openwrt-block-change '{"action": "block", "mac": "aa:bb:cc:00:00:05", "zone": "wan", "preview": true}' 10
    check_render openwrt-block-change '{"action": "lift", "address": "192.0.2.10"}' 4
    # the 0.3.17 scripts (no stdin: the input scripts stop at usage)
    check_render openwrt-vpn-change '{"action": "peer-remove", "interface": "nope", "name": "lap"}' 4
    check_render openwrt-vpn-change '{"action": "peer-add", "interface": "nope", "name": "lap", "public_key": "xTIBA5rboUvnH4ht_djb6e697QjLERt1NAB4mZqp8Dg=", "allowed_ips": "10.99.0.2/32,fd00::2/128", "endpoint": "vpn.example.com:51820", "keepalive": 25, "route": true, "window": 30, "preview": true}' 4
    check_render openwrt-vpn-psk '{"action": "set", "interface": "wg0", "name": "lap", "window": 30, "preview": true}' 2
    check_render openwrt-interface-config '{"interface": "nope", "json": true}' 4
    check_render openwrt-interface-change '{"action": "mtu", "interface": "nope", "mtu": 1450, "window": 30, "preview": true}' 4
    check_render openwrt-interface-change '{"action": "address", "interface": "nope", "static": "192.0.2.10/24", "gateway": "192.0.2.1", "window": 30}' 4
    check_render openwrt-interface-change '{"action": "mac", "interface": "nope", "reset": true, "window": 30}' 4
    check_render openwrt-config-restore '{"window": 30, "preview": true}' 2
    check_render openwrt-package-install '{"file": "nope_1.0_all.ipk", "deps": "feeds", "preview": true}' 4
    check_render openwrt-egress-list '{"json": true}' 0
    check_render openwrt-egress-change '{"action": "remove", "name": "nope", "preview": true}' 4
    check_render openwrt-egress-change '{"action": "add-timed", "name": "upd", "zone": "nope", "host": "203.0.113.7", "minutes": 30, "to_zone": "wan", "proto": "tcp", "port": "443", "preview": true}' 3
    check_render openwrt-traffic '{"action": "clients", "period": "2026-11-01", "limit": 5, "json": true}' 0
    check_render openwrt-traffic '{"action": "periods"}' 0
    check_render openwrt-vrrp '{"json": true}' 0
    check_render openwrt-conntrack-flush '{"address": "192.0.2.20"}' 1
    check_render openwrt-reboot '{"delay": 10, "preview": true}' 10
    expect_eq "port-forward schema window bounds = script bounds" "10 600" "$(python3 -c 'import json,sys; p=json.load(open(sys.argv[1]))["arguments"]["properties"]["window"]; print(p["minimum"], p["maximum"])' "$DIR/openwrt-port-forward-change.sh.schema.json")"
    read_router
    printf '%s\n' 'Server:		127.0.0.1' 'Address:	127.0.0.1:53' '' 'Name:	nas.lan' 'Address: 192.0.2.20' > "$D/nslookup.out"
    printf '%s\n' '3 packets transmitted, 1 packets received, 66% packet loss' > "$D/ping.out"
    echo closed > "$D/nc.mode"
    echo '[    1.000000] x' > "$D/dmesg.out"
    echo 'busybox - 1.36.1-r2' > "$D/opkg.installed"
    check_render openwrt-status '{}' 0
    check_render openwrt-status '{"json": true}' 0
    check_render openwrt-interfaces '{"json": true, "text": true}' 0
    check_render openwrt-routes '{"action": "routes", "table": "main"}' 0
    check_render openwrt-routes '{"action": "neighbours", "json": true}' 0
    check_render openwrt-ipv6 '{}' 0
    check_render openwrt-firewall-show '{"json": true}' 0
    check_render openwrt-dhcp-leases '{"network": "lan"}' 0
    check_render openwrt-dhcp-leases '{"network": "nosuch"}' 4
    check_render openwrt-dns '{"action": "show"}' 0
    check_render openwrt-dns '{"action": "resolve", "name": "nas.lan", "type": "a", "json": true}' 0
    check_render openwrt-reach '{"action": "ping", "host": "192.0.2.10", "count": 1, "from": "lan", "family": "4"}' 0
    check_render openwrt-reach '{"action": "trace", "host": "192.0.2.10", "hops": 1}' 1
    check_render openwrt-reach '{"action": "tcp", "host": "192.0.2.10", "port": 22, "timeout": 1, "json": true}' 0
    check_render openwrt-capture '{"interface": "eth1", "proto": "tcp", "port": 22, "host": "192.0.2.10", "family": "4", "count": 1, "seconds": 1}' 0
    check_render openwrt-conntrack '{"action": "count"}' 0
    check_render openwrt-conntrack '{"action": "host", "address": "192.0.2.10", "limit": 5}' 0
    check_render openwrt-conntrack '{"action": "top", "limit": 5}' 0
    check_render openwrt-kernel-log '{"lines": 5, "grep": "x", "json": true}' 0
    check_render openwrt-vpn '{"interface": "wg0"}' 0
    check_render openwrt-wifi '{}' 0
    check_render openwrt-packages '{"action": "installed"}' 0
    check_render openwrt-packages '{"action": "upgradable", "json": true}' 0
    # the schema's bounds agree with the script's
    bounds() { python3 -c 'import json,sys; p=json.load(open(sys.argv[1]))["arguments"]["properties"][sys.argv[2]]; print(p["minimum"], p["maximum"])' "$DIR/$1.sh.schema.json" "$2"; }
    expect_eq "reach schema count bounds = script bounds" "1 10" "$(bounds openwrt-reach count)"
    expect_eq "reach schema hops bounds = script bounds" "1 30" "$(bounds openwrt-reach hops)"
    expect_eq "reach schema timeout bounds = script bounds" "1 15" "$(bounds openwrt-reach timeout)"
    expect_eq "capture schema count bounds = script bounds" "1 1000" "$(bounds openwrt-capture count)"
    expect_eq "capture schema seconds bounds = script bounds" "1 60" "$(bounds openwrt-capture seconds)"
    expect_eq "kernel-log schema lines bounds = script bounds" "1 1000" "$(bounds openwrt-kernel-log lines)"
    # every script that reports offers json, first among its options
    for s in $SCRIPTS; do
        case "$s" in openwrt-firewall-reload|openwrt-service-restart|openwrt-network-add|openwrt-network-remove|openwrt-network-confirm|*-change|openwrt-reboot|openwrt-vpn-psk|openwrt-config-restore|openwrt-package-install|openwrt-conntrack-flush) continue ;; esac
        expect_eq "$s schema: json is the first property" json "$(python3 -c 'import json,sys; p=json.load(open(sys.argv[1]))["arguments"]["properties"]; k=[x for x in p if x not in ("action","name","host","port","address","interface")]; print(k[0] if k else "-")' "$DIR/$s.sh.schema.json")"
    done 2> /dev/null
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
expect_has "the snippet has the caps line" "$OUT" "  caps = CAP_NET_ADMIN, CAP_NET_RAW, CAP_SYSLOG"
expect_has "the snippet keeps no_new_privileges" "$OUT" "  no_new_privileges = yes"
[ ! -e "$I/opt" ] && pass "dry-run created no script dir" || fail "dry-run created no script dir"
cmp -s "$T/sc.before" "$I/etc/ctrl-exec-agent/scripts.conf" && pass "dry-run left scripts.conf alone" || fail "dry-run left scripts.conf alone"
inst
expect_eq "install exits 0" 0 "$RC"
for s in $SCRIPTS; do
    [ -x "$I/opt/ctrl-exec-scripts/$s.sh" ] && cmp -s "$DIR/$s.sh" "$I/opt/ctrl-exec-scripts/$s.sh" && pass "installed $s.sh" || fail "installed $s.sh"
    sc="$I/opt/ctrl-exec-scripts/$s.sh.schema.json"
    [ -f "$sc" ] && cmp -s "$DIR/$s.sh.schema.json" "$sc" && [ "$(stat -c %a "$sc")" = 644 ] && pass "  its sidecar beside it, 644" || fail "  its sidecar beside it, 644"
done
expect_lacks "no scripts.conf entry for a sidecar" "$(cat "$I/etc/ctrl-exec-agent/scripts.conf")" "schema.json"
expect_has "a sidecar install reported" "$OUT" "changed installed /opt/ctrl-exec-scripts/openwrt-dns.sh.schema.json"
expect_eq "an entry per script appended, each once" "$(wc -w <<< "$SCRIPTS")" "$(grep -cE '^openwrt-.* profile=openwrt( input=raw| output=confidential)?$' "$I/etc/ctrl-exec-agent/scripts.conf")"
expect_eq "the psk script takes confidential input" 1 "$(grep -c '^openwrt-vpn-psk = /opt/ctrl-exec-scripts/openwrt-vpn-psk.sh profile=openwrt input=raw$' "$I/etc/ctrl-exec-agent/scripts.conf")"
expect_eq "the scripts install.sh installs are the ones tested" "$SCRIPTS" "$(sed -n 's/^SCRIPTS="\(.*\)"$/\1/p' "$DIR/install.sh")"
[ -f "$I/opt/ctrl-exec-scripts/openwrt-read.lib" ] && [ ! -x "$I/opt/ctrl-exec-scripts/openwrt-read.lib" ] && cmp -s "$DIR/openwrt-read.lib" "$I/opt/ctrl-exec-scripts/openwrt-read.lib" && pass "openwrt-read.lib installed beside the scripts, not executable" || fail "openwrt-read.lib installed beside the scripts, not executable"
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
expect_has "a current sidecar is left alone" "$OUT" "ok /opt/ctrl-exec-scripts/openwrt-clients.sh.schema.json is current"
echo '{"argv":[]}' > "$I/opt/ctrl-exec-scripts/openwrt-dns.sh.schema.json"
rm -f "$I/opt/ctrl-exec-scripts/openwrt-log.sh.schema.json"
inst
expect_has "a changed sidecar is replaced" "$OUT" "replaced /opt/ctrl-exec-scripts/openwrt-dns.sh.schema.json"
cmp -s "$DIR/openwrt-dns.sh.schema.json" "$I/opt/ctrl-exec-scripts/openwrt-dns.sh.schema.json" && pass "  with the plugin's" || fail "  with the plugin's"
expect_has "a missing sidecar is installed (a host installed without them)" "$OUT" "installed /opt/ctrl-exec-scripts/openwrt-log.sh.schema.json"
expect_has "profile found" "$OUT" "ok [profile openwrt] defined"
expect_has "a profile without caps: warned, all three named" "$OUT" "warn [profile openwrt] lacks CAP_NET_ADMIN CAP_NET_RAW CAP_SYSLOG"
expect_has "  with the line to set" "$OUT" "set the line to: caps = CAP_NET_ADMIN, CAP_NET_RAW, CAP_SYSLOG"
sed -i 's/^\[profile openwrt\]$/[profile openwrt]\ncaps = CAP_NET_ADMIN, CAP_NET_RAW/' "$I/etc/ctrl-exec-agent/agent.conf"
inst
expect_has "a profile with two of the caps (the bench's first fix): the third named" "$OUT" "warn [profile openwrt] lacks CAP_SYSLOG:"
sed -i 's/^caps = .*/caps = CAP_SYSLOG,CAP_NET_RAW,\tCAP_NET_ADMIN/' "$I/etc/ctrl-exec-agent/agent.conf"
printf '\n[profile other]\ncaps = CAP_SYS_ADMIN\n' >> "$I/etc/ctrl-exec-agent/agent.conf"
inst
expect_has "all three caps, any order and spacing: ok" "$OUT" "ok [profile openwrt] has caps = CAP_NET_ADMIN, CAP_NET_RAW, CAP_SYSLOG"
expect_lacks "  no caps warning" "$OUT" "lacks CAP"
sed -i '/^\[profile other\]$/,$d' "$I/etc/ctrl-exec-agent/agent.conf"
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

# --- the 0.3.23 scripts (T-142, T-143) -----------------------------------------------
# A uci simulator for the stub: the stub's uci answers from static export files, so
# "the config after a change" is made by applying the change's own preview (the uci
# commands the script prints) to those files. canon CFG prints a config as
# sim_apply writes it, to compare "before" and "after" exactly.
cat > "$T/uci-sim.awk" <<'EOF'
# usage: awk -v dir=DIR -v ops=FILE -f uci-sim.awk   (ops: "uci set|add_list|delete ..." lines;
# empty ops: the config named by -v only=NAME is printed in canonical form)
function unq(v) { if (substr(v, 1, 1) == "'" && substr(v, length(v), 1) == "'") v = substr(v, 2, length(v) - 2); return v }
function load(c,    f, l, t, n, k, p, i0) {
    f = dir "/uci.export." c; ns = 0; i0 = 0
    while ((getline l < f) > 0) {
        if (l ~ /^config /) {
            split(l, a, " "); ns++; st[ns] = a[2]; sn[ns] = (a[3] == "" ? "" : unq(a[3])); ne[ns] = 0
            sr[ns] = (sn[ns] == "" ? sprintf("cfg%02x%04x", i0, i0) : sn[ns]); i0++
        } else if (l ~ /^[ \t]+(option|list) /) {
            sub(/^[ \t]+/, "", l); k = (substr(l, 1, 4) == "list") ? "L" : "O"; sub(/^(option|list) /, "", l)
            p = index(l, " "); ne[ns]++; ek[ns, ne[ns]] = k; eo[ns, ne[ns]] = substr(l, 1, p - 1); ev[ns, ne[ns]] = unq(substr(l, p + 1))
        }
    }
    close(f)
}
function find(s,    i) { for (i = 1; i <= ns; i++) if (sr[i] == s || sn[i] == s) return i; return 0 }
function drop(i, o,    j, m) {
    m = 0
    for (j = 1; j <= ne[i]; j++) if (eo[i, j] != o) { m++; ek[i, m] = ek[i, j]; eo[i, m] = eo[i, j]; ev[i, m] = ev[i, j] }
    ne[i] = m
}
function opt_set(i, o, v,    j, f) {
    for (j = 1; j <= ne[i]; j++) if (eo[i, j] == o) { f = j; break }
    if (f) { ek[i, f] = "O"; ev[i, f] = v; for (j = ne[i]; j > f; j--) if (eo[i, j] == o) { for (m = j; m < ne[i]; m++) { ek[i, m] = ek[i, m + 1]; eo[i, m] = eo[i, m + 1]; ev[i, m] = ev[i, m + 1] }; ne[i]-- } }
    else { ne[i]++; ek[i, ne[i]] = "O"; eo[i, ne[i]] = o; ev[i, ne[i]] = v }
}
function list_add(i, o, v, key,    j, f) {
    if (!(key in seen)) { seen[key] = 1; for (j = 1; j <= ne[i]; j++) if (eo[i, j] == o) { f = j; break }; drop(i, o) }
    ne[i]++; ek[i, ne[i]] = "L"; eo[i, ne[i]] = o; ev[i, ne[i]] = v
}
function del_sec(i,    j) { for (j = i; j < ns; j++) { st[j] = st[j + 1]; sn[j] = sn[j + 1]; sr[j] = sr[j + 1]; ne[j] = ne[j + 1]; for (m = 1; m <= ne[j]; m++) { ek[j, m] = ek[j + 1, m]; eo[j, m] = eo[j + 1, m]; ev[j, m] = ev[j + 1, m] } }; ns-- }
function store(c,    f, i, j) {
    f = dir "/uci.export." c
    printf "package %s\n", c > f
    for (i = 1; i <= ns; i++) {
        printf "\nconfig %s%s\n", st[i], (sn[i] == "" ? "" : " '" sn[i] "'") > f
        for (j = 1; j <= ne[i]; j++) printf "\t%s %s '%s'\n", (ek[i, j] == "L" ? "list" : "option"), eo[i, j], ev[i, j] > f
    }
    close(f)
}
BEGIN {
    n = 0
    while ((getline l < ops) > 0) {
        sub(/^uci /, "", l); n++
        v = index(l, " "); op[n] = substr(l, 1, v - 1); l = substr(l, v + 1)
        if (op[n] == "delete") { arg[n] = l; val[n] = "" }
        else { e = index(l, "="); arg[n] = substr(l, 1, e - 1); val[n] = unq(substr(l, e + 1)) }
        split(arg[n], pp, "."); cf[pp[1]] = 1
    }
    close(ops)
    if (only != "") cf[only] = 1
    for (c in cf) {
        load(c); delete seen
        for (k = 1; k <= n; k++) {
            split(arg[k], pp, "."); if (pp[1] != c) continue
            s = pp[2]; o = pp[3]
            if (op[k] == "set" && o == "") { i = find(s); if (!i) { ns++; st[ns] = val[k]; sn[ns] = s; sr[ns] = s; ne[ns] = 0 } }
            else if (op[k] == "set") { i = find(s); opt_set(i, o, val[k]) }
            else if (op[k] == "add_list") { i = find(s); list_add(i, o, val[k], c SUBSEP s SUBSEP o) }
            else if (op[k] == "delete") { i = find(s); if (o == "") del_sec(i); else drop(i, o) }
        }
        store(c)
    }
}
EOF
# sim_apply: apply the uci commands in the preview OUT (the lines after the heading,
# up to the first line that is no uci command) to the stub's exports
sim_apply() { printf '%s\n' "$1" | grep '^uci ' > "$T/ops"; awk -v dir="$D" -v ops="$T/ops" -f "$T/uci-sim.awk"; }
canon() { awk -v dir="$D" -v ops=/dev/null -v only="$1" -f "$T/uci-sim.awk"; cat "$D/uci.export.$1"; }
# snap_cfg NAME: the three configs in canonical form, kept as $T/snap.NAME
snap_cfg() { for c in dhcp firewall network; do canon "$c" > /dev/null; cat "$D/uci.export.$c"; done > "$T/snap.$1"; }
same_cfg() { snap_cfg now; if cmp -s "$T/snap.$1" "$T/snap.now"; then pass "$2"; else fail "$2" "$(diff "$T/snap.$1" "$T/snap.now" | head -n 6 | tr '\n' '|')"; fi; }

# dns_router [LINE...]: net_router, with a dhcp config whose first (anonymous)
# dnsmasq section holds the LINEs (each "option x 'y'" or "list x 'y'"), a lan pool, a
# wan pool that is ignored, a pin and a host record; the firewall has zones lan and wan
dns_router() {
    net_router
    rm -f "$D/applied" "$D"/init.*.fail "$R/var/run/openwrt-network.pending"
    {
        printf "package dhcp\n\nconfig dnsmasq\n\toption leasefile '/tmp/dhcp.leases'\n"
        for l in "$@"; do printf '\t%s\n' "$l"; done
        cat <<'EOF'

config dhcp 'lan'
	option interface 'lan'
	option start '100'
	option limit '150'
	option leasetime '12h'

config dhcp 'wan'
	option interface 'wan'
	option ignore '1'

config host
	option name 'nas-01'
	option mac 'AA:BB:CC:00:00:01'
	option ip '192.0.2.20'

config domain 'cedns_nas'
	option name 'nas.site.example.lan'
	option ip '192.0.2.20'
	option ce_managed 'openwrt-dns-host'
EOF
    } > "$D/uci.export.dhcp"
    : > "$STUB_LOG"
}
MAIN=cfg000000

for SH in "${SHELLS[@]}"; do
heading "openwrt-dns-domain-change ($SH)"
dns_router
: > "$STUB_LOG"
for bad in "" "set" "clear --domain site.example.lan" "set --domain Site.example.lan" "set --domain .lab" "set --domain lab..lan" "set --domain -example.lan" "set --domain lab_lan" \
    "set --domain site.example.lan --window 5" "set --domain site.example.lan --window 601" "set --domain site.example.lan --bogus" "set --domain" "show" "clear extra"; do
    # shellcheck disable=SC2086  # the case is split into words on purpose
    run "$SH" openwrt-dns-domain-change $bad
    expect_eq "domain-change '$bad' refused (exit 2)" 2 "$RC"
done
expect_eq "no ubus call for any usage error" 0 "$(calls ubus)"
snap_cfg base
run "$SH" openwrt-dns-domain-change set --domain site.example.lan --preview
expect_eq "set --preview exits 10" 10 "$RC"
expect_eq "set preview: the uci changes" "PREVIEW - nothing changed|uci set dhcp.$MAIN.domain='site.example.lan'|uci set dhcp.$MAIN.local='/site.example.lan/'|uci set dhcp.$MAIN.ce_dns_domain='site.example.lan'" "$(paste -sd '|' <<< "$OUT")"
expect_eq "  no ubus call, nothing staged" "0 0" "$(calls ubus) $(staged)"
PREV="$OUT"
: > "$STUB_LOG"
run "$SH" openwrt-dns-domain-change set --domain site.example.lan --window 30
expect_eq "set exits 0" 0 "$RC"
expect_eq "set heading" "APPLIED - rollback in 30 s unless confirmed: openwrt-network-confirm confirm dns_domain" "$(head -n 1 <<< "$OUT")"
expect_eq "the applied changes are the preview's" "$(tail -n +2 <<< "$PREV")" "$(sed -n '2,4p' <<< "$OUT")"
expect_eq "  then what was set" "domain site.example.lan local /site.example.lan/ ours=yes (dhcp.@dnsmasq[0])" "$(tail -n 1 <<< "$OUT")"
expect_has "applied with rollback and the window" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":true,"timeout":30'
expect_eq "call order: pending probe, session, grant, stage, apply, destroy" "confirm create grant stage apply destroy" "$(order)"
expect_eq "three changes staged" 3 "$(staged)"
expect_has "the state file names the check" "$(pending_state)" "check=dhcp.$MAIN.domain==site.example.lan"
expect_has "  and the confirm token" "$(pending_state)" "name=dns_domain"
sim_apply "$OUT"
run "$SH" openwrt-network-confirm confirm dns_domain
expect_eq "confirm dns_domain" "CONFIRMED dns-domain-set dns_domain: kept" "$(head -n 1 <<< "$OUT")"
snap_cfg set
run "$SH" openwrt-dns-domain-change set --domain site.example.lan
expect_eq "the same again: NO CHANGE, exit 0" "0|NO CHANGE - domain site.example.lan and local /site.example.lan/ are set already" "$RC|$OUT"
run "$SH" openwrt-dns-domain-change set --domain other.example.lan --preview
expect_eq "another domain of ours: preview changes the three options" "10|uci set dhcp.$MAIN.domain='other.example.lan'|uci set dhcp.$MAIN.local='/other.example.lan/'|uci set dhcp.$MAIN.ce_dns_domain='other.example.lan'" "$RC|$(sed -n '2,4p' <<< "$OUT" | paste -sd '|')"
run "$SH" openwrt-dns-domain-change clear --preview
expect_eq "clear preview: the three options go" "10|PREVIEW - nothing changed|uci delete dhcp.$MAIN.domain|uci delete dhcp.$MAIN.local|uci delete dhcp.$MAIN.ce_dns_domain" "$RC|$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns-domain-change clear
expect_eq "clear exits 0" 0 "$RC"
expect_has "  heading" "$(head -n 1 <<< "$OUT")" "confirm dns_domain"
expect_has "  the check: domain unset" "$(pending_state)" "check=dhcp.$MAIN.domain=="
sim_apply "$OUT"
same_cfg base "set then clear: the configs are as they were (exactly)"
# a confirm that finds the change in place or rolled back (rpcd's window passed)
run "$SH" openwrt-network-confirm status
has_status() { expect_has "$1" "$OUT" "$2"; }
has_status "status after clear, rpcd's window not over: pending" "PENDING dns-domain-clear dns_domain"
rm -f "$D/rpcd.pending"
run "$SH" openwrt-network-confirm status
has_status "window over, the configs show the clear: in place" "NONE pending; the last change (dns-domain-clear dns_domain) was not confirmed but is in place"
sim_apply "$PREV"
run "$SH" openwrt-network-confirm status
has_status "window over, the configs show the set again (a rollback put it back): rolled back" "NONE pending; the last change (dns-domain-clear dns_domain) was rolled back"
# the stock pair (OpenWrt's own domain lan, local /lan/): set takes it over, clear puts it back
dns_router "option domain 'lan'" "option local '/lan/'"
snap_cfg stock
: > "$STUB_LOG"
run "$SH" openwrt-dns-domain-change set --domain site.example.lan --preview
expect_eq "stock pair: set preview exits 10" 10 "$RC"
expect_eq "  the changes, the record of the pair, what is replaced" "PREVIEW - nothing changed|uci set dhcp.$MAIN.domain='site.example.lan'|uci set dhcp.$MAIN.local='/site.example.lan/'|uci set dhcp.$MAIN.ce_dns_domain='site.example.lan'|uci set dhcp.$MAIN.ce_dns_prev_domain='lan'|uci set dhcp.$MAIN.ce_dns_prev_local='/lan/'|replaced: domain lan, local /lan/ (OpenWrt's default; clear puts them back)" "$(paste -sd '|' <<< "$OUT")"
expect_eq "  nothing staged, no ubus call" "0 0" "$(calls ubus) $(staged)"
same_cfg stock "  the preview changed nothing (exactly)"
run "$SH" openwrt-dns-domain-change set --domain site.example.lan
expect_eq "stock pair: set applied, exit 0" 0 "$RC"
expect_has "  says what it replaced" "$OUT" "replaced: domain lan, local /lan/ (OpenWrt's default; clear puts them back)"
expect_eq "  five changes staged" 5 "$(staged)"
sim_apply "$OUT"
run "$SH" openwrt-network-confirm confirm dns_domain
expect_eq "  confirmed" "CONFIRMED dns-domain-set dns_domain: kept" "$(head -n 1 <<< "$OUT")"
snap_cfg takeover
run "$SH" openwrt-dns-domain-change set --domain other.example.lan
expect_eq "set another domain while ours: exit 0" 0 "$RC"
expect_eq "  no replaced line (the record stays)" 0 "$(grep -c '^replaced:' <<< "$OUT")"
expect_eq "  the record is not touched" 3 "$(grep -c '^uci set' <<< "$OUT")"
sim_apply "$OUT"
run "$SH" openwrt-network-confirm confirm dns_domain
snap_cfg second
if grep -q "ce_dns_prev_domain 'lan'" "$T/snap.second" && grep -q "ce_dns_prev_local '/lan/'" "$T/snap.second"; then pass "  the original record is kept"; else fail "  the original record is kept" "$(grep -n ce_dns "$T/snap.second" | tr '\n' '|')"; fi
run "$SH" openwrt-dns-domain-change clear --preview
expect_eq "clear preview: the stock pair comes back" "10|PREVIEW - nothing changed|uci set dhcp.$MAIN.domain='lan'|uci set dhcp.$MAIN.local='/lan/'|uci delete dhcp.$MAIN.ce_dns_domain|uci delete dhcp.$MAIN.ce_dns_prev_domain|uci delete dhcp.$MAIN.ce_dns_prev_local" "$RC|$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns-domain-change clear
expect_eq "clear exits 0" 0 "$RC"
expect_eq "  restored line" "restored: domain lan, local /lan/ from dhcp.@dnsmasq[0] (what was there before openwrt-dns-domain-change set other.example.lan)" "$(tail -n 1 <<< "$OUT")"
expect_has "  the check: the stock domain is back" "$(pending_state)" "check=dhcp.$MAIN.domain==lan"
sim_apply "$OUT"
same_cfg stock "set, set again, clear: the stock config is back (exactly)"
# refusals
dns_router "option domain 'example.com'" "option local '/example.com/'"
: > "$STUB_LOG"
chg_refused "set over another domain" "the router has domain example.com and local /example.com/ already, not set by openwrt-dns-domain-change" openwrt-dns-domain-change set --domain site.example.lan
chg_refused "clear of another domain" "domain example.com and local /example.com/ were not set by openwrt-dns-domain-change: not cleared" openwrt-dns-domain-change clear
dns_router "option domain 'lan'"
chg_refused "set when only domain lan is set" "the router has domain lan and local - already" openwrt-dns-domain-change set --domain site.example.lan
dns_router "option local '/lan/'"
chg_refused "set when only local /lan/ is set" "the router has domain - and local /lan/ already" openwrt-dns-domain-change set --domain site.example.lan
dns_router "option domain 'lan'" "option local '/other/'"
chg_refused "set over domain lan with another local" "the router has domain lan and local /other/ already" openwrt-dns-domain-change set --domain site.example.lan
dns_router "option domain 'other'" "option local '/lan/'"
chg_refused "set over local /lan/ with another domain" "the router has domain other and local /lan/ already" openwrt-dns-domain-change set --domain site.example.lan
dns_router "option domain 'lan'" "option local '/lan/'"
run "$SH" openwrt-dns-domain-change set --domain lan
expect_eq "set of the very values the router has: NO CHANGE" "0|NO CHANGE - domain lan and local /lan/ are set already (not by this plugin: clear will refuse them)" "$RC|$OUT"
dns_router
run "$SH" openwrt-dns-domain-change clear
expect_eq "clear with no domain: not found, exit 4" 4 "$RC"
expect_has "  said" "$ERR" "not found: no domain is set"
dns_router "option domain 'changed.lan'" "option local '/site.example.lan/'" "option ce_dns_domain 'site.example.lan'"
chg_refused "set after the domain was changed by hand" "were changed after openwrt-dns-domain-change set site.example.lan: not changed" openwrt-dns-domain-change set --domain x.example.lan
chg_refused "clear after the domain was changed by hand" "were changed after openwrt-dns-domain-change set site.example.lan: not cleared" openwrt-dns-domain-change clear
dns_router "option domain 'site.example.lan'" "option local '/site.example.lan/'" "option ce_dns_domain 'site.example.lan'"
echo 'ffffffffffffffffffffffffffffffff' > "$D/rpcd.pending"
chg_refused "set while an apply with rollback is pending" "another apply with rollback is pending" openwrt-dns-domain-change set --domain x.example.lan
run "$SH" openwrt-dns-domain-change set --domain x.example.lan --preview
expect_eq "  a preview is not blocked" 10 "$RC"
rm -f "$D/rpcd.pending"
printf '\nconfig dnsmasq '"'"'ceserve_wan'"'"'\n\toption ce_managed '"'"'openwrt-dns-serve'"'"'\n\toption ce_zone '"'"'wan'"'"'\n\tlist server '"'"'/site.example.lan/127.0.0.1'"'"'\n' >> "$D/uci.export.dhcp"
chg_refused "clear while a serve instance answers the domain" "the serve instance dhcp.ceserve_wan (zone wan) answers the domain site.example.lan: deny it first" openwrt-dns-domain-change clear
run "$SH" openwrt-dns-domain-change set --domain x.example.lan --preview
expect_eq "set another domain: the serve instance follows" "10|1" "$RC|$(grep -cF "uci add_list dhcp.ceserve_wan.server='/x.example.lan/127.0.0.1'" <<< "$OUT")"
done

DOM="option domain 'site.example.lan'" LOC="option local '/site.example.lan/'" CED="option ce_dns_domain 'site.example.lan'"
for SH in "${SHELLS[@]}"; do
heading "openwrt-dns-address-change ($SH)"
dns_router "$DOM" "$LOC" "$CED" "list address '/hand.site.example.lan/192.0.2.99'"
: > "$STUB_LOG"
for bad in "" "add --name lab.site.example.lan" "add --address 192.0.2.50" "add --name Lab.site.example.lan --address 192.0.2.50" "add --name lab..lan --address 192.0.2.50" \
    "add --name lab.site.example.lan --address 192.0.2.256" "add --name lab.site.example.lan --address 2001:db8::1" "add --name lab.site.example.lan --address 192.0.2.50/24" \
    "remove" "remove --name lab.site.example.lan --address 192.0.2.50" "list --name x" "list --preview" "add --name a.site.example.lan --address 192.0.2.50 --json" "list --window 30" "set" \
    "add --name lab.site.example.lan --address 192.0.2.50 --window 9"; do
    # shellcheck disable=SC2086  # the case is split into words on purpose
    run "$SH" openwrt-dns-address-change $bad
    expect_eq "address-change '$bad' refused (exit 2)" 2 "$RC"
done
expect_eq "no ubus call for any usage error" 0 "$(calls ubus)"
run "$SH" openwrt-dns-address-change list
expect_eq "list: the entry made by hand" "0|address hand.site.example.lan address=192.0.2.99 ours=no|ok: 1 entries" "$RC|$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns-address-change list --json
expect_eq "list --json" '{"domain":"site.example.lan","entries":[{"name":"hand.site.example.lan","address":"192.0.2.99","ours":false}]}' "$OUT"
snap_cfg base
run "$SH" openwrt-dns-address-change add --name lab.site.example.lan --address 192.0.2.50 --preview
expect_eq "add --preview exits 10" 10 "$RC"
expect_eq "add preview: both lists are rewritten whole, the new item last" "PREVIEW - nothing changed|uci add_list dhcp.$MAIN.address='/hand.site.example.lan/192.0.2.99'|uci add_list dhcp.$MAIN.address='/lab.site.example.lan/192.0.2.50'|uci add_list dhcp.$MAIN.ce_dns_address='lab.site.example.lan'" "$(paste -sd '|' <<< "$OUT")"
expect_eq "  no ubus call, nothing staged" "0 0" "$(calls ubus) $(staged)"
PREV="$OUT"
: > "$STUB_LOG"
run "$SH" openwrt-dns-address-change add --name lab.site.example.lan --address 192.0.2.50
expect_eq "add exits 0" 0 "$RC"
expect_eq "add heading" "APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_address" "$(head -n 1 <<< "$OUT")"
expect_eq "the applied changes are the preview's" "$(tail -n +2 <<< "$PREV")" "$(sed -n '2,4p' <<< "$OUT")"
expect_eq "  then the entry" "address /lab.site.example.lan/192.0.2.50 in dhcp.@dnsmasq[0] ours=yes (answers lab.site.example.lan and every name under it)" "$(tail -n 1 <<< "$OUT")"
expect_has "applied with rollback" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":true,"timeout":60'
expect_eq "call order" "confirm create grant stage apply destroy" "$(order)"
expect_eq "two lists staged" 2 "$(staged)"
expect_has "  as whole lists" "$(cat "$D/staged")" '"address":["/hand.site.example.lan/192.0.2.99","/lab.site.example.lan/192.0.2.50"]'
expect_has "the state file names the check" "$(pending_state)" "check=dhcp.$MAIN.address=+/lab.site.example.lan/192.0.2.50"
# never confirmed and the configs not changed: rolled back
rm -f "$D/rpcd.pending"
run "$SH" openwrt-network-confirm status
expect_has "not confirmed, the config as it was: rolled back" "$OUT" "NONE pending; the last change (dns-address-add dns_address) was rolled back"
same_cfg base "  the configs are as they were"
sim_apply "$PREV"
run "$SH" openwrt-network-confirm status
expect_has "the config with the entry: in place" "$OUT" "was not confirmed but is in place"
snap_cfg added
run "$SH" openwrt-dns-address-change list
expect_eq "list: ours now" "address hand.site.example.lan address=192.0.2.99 ours=no|address lab.site.example.lan address=192.0.2.50 ours=yes|ok: 2 entries" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns-address-change add --name lab.site.example.lan --address 192.0.2.50
expect_eq "the same entry again: NO CHANGE, exit 0" "0|NO CHANGE - address /lab.site.example.lan/192.0.2.50 is there already" "$RC|$OUT"
chg_refused "another address for the name (ours)" "an address entry for lab.site.example.lan exists already: /lab.site.example.lan/192.0.2.50 (made by this plugin); remove that first" openwrt-dns-address-change add --name lab.site.example.lan --address 192.0.2.51
chg_refused "an entry by hand, another address" "an address entry for hand.site.example.lan exists already: /hand.site.example.lan/192.0.2.99 (dhcp.@dnsmasq[0], not made by openwrt-dns-address-change)" openwrt-dns-address-change add --name hand.site.example.lan --address 192.0.2.51
chg_refused "an entry by hand, the same address" "not made by openwrt-dns-address-change" openwrt-dns-address-change add --name hand.site.example.lan --address 192.0.2.99
chg_refused "a name outside the domain" "other.example.lan is outside the domain site.example.lan (dnsmasq domain of dhcp.@dnsmasq[0]): names must be site.example.lan or end in .site.example.lan" openwrt-dns-address-change add --name other.example.lan --address 192.0.2.51
chg_refused "a name that only ends in the domain's letters" "is outside the domain" openwrt-dns-address-change add --name xsite.example.lan --address 192.0.2.51
run "$SH" openwrt-dns-address-change add --name site.example.lan --address 192.0.2.51 --preview
expect_eq "the domain itself is inside it" 10 "$RC"
run "$SH" openwrt-dns-address-change add --name a.b.c.site.example.lan --address 192.0.2.51 --preview
expect_eq "a name deep under it is inside" 10 "$RC"
chg_refused "remove an entry by hand" "the address entry /hand.site.example.lan/192.0.2.99 (dhcp.@dnsmasq[0]) was not made by openwrt-dns-address-change: not removed" openwrt-dns-address-change remove --name hand.site.example.lan
run "$SH" openwrt-dns-address-change remove --name nosuch.site.example.lan
expect_eq "remove of a name with no entry: exit 4" 4 "$RC"
expect_has "  said" "$ERR" "not found: no address entry for nosuch.site.example.lan; nothing changed"
run "$SH" openwrt-dns-address-change remove --name lab.site.example.lan --preview
expect_eq "remove preview: the lists as they were" "10|PREVIEW - nothing changed|uci add_list dhcp.$MAIN.address='/hand.site.example.lan/192.0.2.99'|uci delete dhcp.$MAIN.ce_dns_address" "$RC|$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns-address-change remove --name lab.site.example.lan
expect_eq "remove exits 0" 0 "$RC"
expect_eq "  heading" "APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_address" "$(head -n 1 <<< "$OUT")"
expect_eq "  the removed entry" "removed: address /lab.site.example.lan/192.0.2.50 from dhcp.@dnsmasq[0] ours=yes" "$(tail -n 1 <<< "$OUT")"
expect_has "  the check" "$(pending_state)" "check=dhcp.$MAIN.ce_dns_address=-lab.site.example.lan"
sim_apply "$OUT"
same_cfg base "add then remove: the configs are as they were (exactly)"
# a list that was empty: the option goes again
dns_router "$DOM" "$LOC" "$CED"
snap_cfg empty
run "$SH" openwrt-dns-address-change add --name lab.site.example.lan --address 192.0.2.50
sim_apply "$OUT"
rm -f "$D/rpcd.pending"
run "$SH" openwrt-dns-address-change remove --name lab.site.example.lan
expect_eq "remove of the only entry: both options deleted" "uci delete dhcp.$MAIN.address|uci delete dhcp.$MAIN.ce_dns_address" "$(sed -n '2,3p' <<< "$OUT" | paste -sd '|')"
sim_apply "$OUT"
same_cfg empty "add then remove on an empty list: the configs are as they were (exactly)"
# no domain: any name
dns_router
run "$SH" openwrt-dns-address-change add --name anything.example --address 192.0.2.50 --preview
expect_eq "no domain set: any name" 10 "$RC"
# a record of ours whose entry was taken out by hand
dns_router "$DOM" "$LOC" "$CED" "list ce_dns_address 'gone.site.example.lan'"
chg_refused "our record of an entry that is gone: add refused" "our record says gone.site.example.lan has an entry, but dhcp.@dnsmasq[0] has none; remove the record first" openwrt-dns-address-change add --name gone.site.example.lan --address 192.0.2.50
run "$SH" openwrt-dns-address-change remove --name gone.site.example.lan --preview
expect_eq "  remove takes the record out" "10|uci delete dhcp.$MAIN.ce_dns_address" "$RC|$(sed -n 2p <<< "$OUT")"
dns_router "$DOM" "$LOC" "$CED" "list address '/a b/192.0.2.1'"
chg_refused "a list item with a space is never rewritten" "has an item with a space: not rewritten" openwrt-dns-address-change add --name lab.site.example.lan --address 192.0.2.50
dns_router "$DOM" "$LOC" "$CED"
echo 'ffffffffffffffffffffffffffffffff' > "$D/rpcd.pending"
chg_refused "add while an apply with rollback is pending" "another apply with rollback is pending" openwrt-dns-address-change add --name lab.site.example.lan --address 192.0.2.50
run "$SH" openwrt-dns-address-change add --name lab.site.example.lan --address 192.0.2.50 --preview
expect_eq "  a preview is not blocked" 10 "$RC"
run "$SH" openwrt-dns-address-change list
expect_eq "  list is not blocked" 0 "$RC"
rm -f "$D/rpcd.pending"
touch "$D/fail.apply"
run "$SH" openwrt-dns-address-change add --name lab.site.example.lan --address 192.0.2.50
expect_eq "an apply failure: exit 1" 1 "$RC"
expect_has "  nothing changed" "$ERR" "failed, nothing changed: ubus call uci apply failed"
done

fw_add_zone() { printf '\nconfig zone\n\toption name '"'"'%s'"'"'\n' "$1" >> "$D/uci.export.firewall"; shift; for n in "$@"; do printf '\tlist network '"'"'%s'"'"'\n' "$n" >> "$D/uci.export.firewall"; done; }
# the 0.3.23 serve of zone wan, as that version made it: the second instance, the rule, and
# wan in the main instance's notinterface list (recorded in ce_main_notif)
legacy_serve() {
    printf '\nconfig dnsmasq '"'"'ceserve_wan'"'"'\n\toption ce_managed '"'"'openwrt-dns-serve'"'"'\n\toption ce_zone '"'"'wan'"'"'\n\toption ce_src_ip '"'"'10.125.202.0/24'"'"'\n\tlist ce_main_notif '"'"'wan'"'"'\n\tlist interface '"'"'wan'"'"'\n\tlist notinterface '"'"'lo'"'"'\n\toption noresolv '"'"'1'"'"'\n\toption nonwildcard '"'"'1'"'"'\n\toption localservice '"'"'0'"'"'\n\toption localuse '"'"'0'"'"'\n\toption rebind_protection '"'"'0'"'"'\n\toption boguspriv '"'"'0'"'"'\n\toption cachesize '"'"'0'"'"'\n\toption leasefile '"'"'/tmp/dhcp.leases.ceserve_wan'"'"'\n\tlist server '"'"'/site.example.lan/127.0.0.1'"'"'\n' >> "$D/uci.export.dhcp"
    printf '\nconfig rule '"'"'ceserve_wan'"'"'\n\toption name '"'"'ceserve_wan'"'"'\n\toption ce_managed '"'"'openwrt-dns-serve'"'"'\n\toption src '"'"'wan'"'"'\n\tlist src_ip '"'"'10.125.202.0/24'"'"'\n\toption proto '"'"'tcp udp'"'"'\n\toption dest_port '"'"'53'"'"'\n\toption family '"'"'ipv4'"'"'\n\toption target '"'"'ACCEPT'"'"'\n' >> "$D/uci.export.firewall"
}
# serve_in ARGS...: allow, apply what it printed to the configs, confirm (rpcd's pending state off)
serve_do() { run "$SH" openwrt-dns-serve-change "$@"; sim_apply "$OUT"; rm -f "$D/rpcd.pending"; }
# healthy_dns: dnsmasq running steadily under procd (one instance, pid 123), a name answered, listening on 127.0.0.1
healthy_dns() {
    printf '{}\n' > "$D/ubus.service.list"
    echo procd > "$D/proc1.comm"; export CE_PROC1_COMM="$D/proc1.comm"
    echo true > "$D/hd.running"
    echo 123 > "$D/hd.pid"
    printf '%s\n' 'Server:		192.0.2.1' 'Address:	192.0.2.1:53' '' 'Name:	localhost' 'Address: 127.0.0.1' > "$D/nslookup.out"
    rm -f "$D/nslookup.rc"
    printf '%s\n' 'udp        0      0 127.0.0.1:53            0.0.0.0:*' > "$D/netstat.out"
}
for SH in "${SHELLS[@]}"; do
heading "openwrt-dns-serve-change ($SH)"
dns_router "option localservice '1'"
healthy_dns
: > "$STUB_LOG"
for bad in "" "allow" "allow --zone wan" "allow --src-ip 10.125.202.0/24" "allow --zone wan --src-ip 10.125.202.0/33" "allow --zone wan --src-ip 10.125.202.0/0" "allow --zone wan --src-ip 10.125.202.0/" \
    "allow --zone wan --src-ip 300.1.1.1" "allow --zone wan --src-ip lan" "allow --zone 1wan --src-ip 10.0.0.1" "allow --zone averylongzonename --src-ip 10.0.0.1" "allow --zone w-an --src-ip 10.0.0.1" \
    "deny" "deny --zone wan --src-ip 10.0.0.1" "allow --zone wan --src-ip 10.0.0.1 --window 9" "allow --zone wan --src-ip 10.0.0.1 --bogus" "list --zone wan" "allow --zone"; do
    # shellcheck disable=SC2086  # the case is split into words on purpose
    run "$SH" openwrt-dns-serve-change $bad
    expect_eq "serve-change '$bad' refused (exit 2)" 2 "$RC"
done
expect_eq "no ubus call for any usage error" 0 "$(calls ubus)"
# a stock router (localservice on, no interface lists), the zone wan with no static address
snap_cfg base
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24 --preview
expect_eq "allow --preview exits 10" 10 "$RC"
expect_eq "  no ubus call, nothing staged" "0 0" "$(calls ubus) $(staged)"
PREV="$OUT"
expect_eq "preview heading" "PREVIEW - nothing changed" "$(head -n 1 <<< "$PREV")"
expect_has "preview: the serve is recorded on the main instance" "$PREV" "uci set dhcp.$MAIN.ce_serve_src_wan='10.125.202.0/24'"
expect_has "  localservice, as it was" "$PREV" "uci set dhcp.$MAIN.ce_serve_ls_wan='1'"
expect_has "  the serve needs it off" "$PREV" "uci set dhcp.$MAIN.ce_serve_ls0_wan='1'"
expect_has "  localservice off (the source is not on a subnet of the router)" "$PREV" "uci set dhcp.$MAIN.localservice='0'"
expect_lacks "  no second instance" "$PREV" "ceserve_wan=dnsmasq"
expect_lacks "  no instance section at all" "$PREV" "uci set dhcp.ceserve_wan"
expect_lacks "  no notinterface" "$PREV" "notinterface"
expect_lacks "  no server line, no noresolv" "$PREV" "noresolv"
expect_has "the firewall rule: tcp udp 53" "$PREV" "uci set firewall.ceserve_wan.dest_port='53'"
expect_has "  from the named source" "$PREV" "uci add_list firewall.ceserve_wan.src_ip='10.125.202.0/24'"
expect_has "  from the zone" "$PREV" "uci set firewall.ceserve_wan.src='wan'"
expect_has "  to the router" "$PREV" "uci set firewall.ceserve_wan.target='ACCEPT'"
expect_eq "  no dest (so input to the router, not forward)" 0 "$(grep -c "firewall.ceserve_wan.dest=" <<< "$PREV")"
: > "$STUB_LOG"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24 --window 45
expect_eq "allow exits 0" 0 "$RC"
expect_eq "allow heading" "APPLIED - rollback in 45 s unless confirmed: openwrt-network-confirm confirm dns_serve" "$(head -n 1 <<< "$OUT")"
expect_eq "the applied changes are the preview's" "$(sed -n '2,$p' <<< "$PREV")" "$(grep '^uci ' <<< "$OUT")"
expect_eq "then what changed on the main instance, and the rule" "main instance (dhcp.@dnsmasq[0]): localservice 1 -> 0|firewall rule (firewall.ceserve_wan): tcp udp 53 from zone wan src_ip 10.125.202.0/24 ACCEPT" "$(grep -v '^uci \|^APPLIED' <<< "$OUT" | paste -sd '|')"
expect_has "applied with rollback and the window" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":true,"timeout":45'
expect_eq "call order" "confirm create grant stage apply destroy" "$(order)"
expect_eq "reloads right after the apply: dnsmasq, then the firewall (the door opens last)" "init dnsmasq reload|fw4 -q reload" "$(grep -E '^(init|fw4)' "$STUB_LOG" | sed 's/ {.*//' | paste -sd '|')"
expect_has "the state file: the rule and the record checked" "$(pending_state)" "check=firewall.ceserve_wan=present dhcp.$MAIN.ce_serve_src_wan==10.125.202.0/24"
sim_apply "$OUT"
run "$SH" openwrt-network-confirm confirm dns_serve
expect_eq "confirm dns_serve" "CONFIRMED dns-serve-allow dns_serve: kept" "$(head -n 1 <<< "$OUT")"
expect_has "  the health check asked the LAN address for a local name" "$(grep '^nslookup' "$STUB_LOG")" "nslookup localhost 192.0.2.1"
expect_has "  and 127.0.0.1, where dnsmasq listens" "$(grep '^nslookup' "$STUB_LOG")" "nslookup localhost 127.0.0.1"
run "$SH" openwrt-dns show
expect_has "show: the serve, on the main instance" "$OUT" "serve zone=wan src=10.125.202.0/24 main=dhcp.@dnsmasq[0] ours=yes"
run "$SH" openwrt-dns show --json
expect_has "show --json: the serve" "$OUT" '"serve":[{"zone":"wan","src_ip":"10.125.202.0/24","main":"dhcp.@dnsmasq[0]","ours":true}]'
snap_cfg served
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24
expect_eq "the same again: NO CHANGE" "0|NO CHANGE - zone wan is served already: src_ip 10.125.202.0/24 (main instance dhcp.@dnsmasq[0], firewall.ceserve_wan)" "$RC|$OUT"
chg_refused "another source for a served zone" "zone wan is served already with src_ip 10.125.202.0/24" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.203.0/24
chg_refused "another single address for a served zone" "deny it first" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.5
run "$SH" openwrt-dns-serve-change deny --zone wan --preview
expect_eq "deny preview: the rule goes, localservice back, the records go" "10|PREVIEW - nothing changed|uci delete firewall.ceserve_wan|uci set dhcp.$MAIN.localservice='1'|uci delete dhcp.$MAIN.ce_serve_src_wan|uci delete dhcp.$MAIN.ce_serve_ls0_wan|uci delete dhcp.$MAIN.ce_serve_ls_wan" "$RC|$(paste -sd '|' <<< "$OUT")"
rm -f "$D/rpcd.pending"
: > "$STUB_LOG"
run "$SH" openwrt-dns-serve-change deny --zone wan
expect_eq "deny exits 0" 0 "$RC"
expect_eq "deny reloads the firewall first (the door closes before the script returns), then dnsmasq" "fw4 -q reload|init dnsmasq reload" "$(grep -E '^(init|fw4)' "$STUB_LOG" | sed 's/ {.*//' | paste -sd '|')"
expect_has "  the check: the rule and the record gone" "$(pending_state)" "check=firewall.ceserve_wan=absent dhcp.$MAIN.ce_serve_src_wan=="
expect_has "  said what was put back" "$OUT" "main instance (dhcp.@dnsmasq[0]): localservice 0 -> 1"
sim_apply "$OUT"
same_cfg base "allow then deny: dhcp, firewall and network are as they were (exactly)"
rm -f "$D/rpcd.pending"
run "$SH" openwrt-dns-serve-change deny --zone wan
expect_eq "deny of a zone with no serve: exit 4" 4 "$RC"
expect_has "  said" "$ERR" "not found: zone wan has no serve; nothing changed"
# a firewall reload that fails: said, not fatal (the change is committed; procd loads the rule)
touch "$D/fw4.fail"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24
expect_eq "fw4 reload fails: still APPLIED, exit 0" "0|APPLIED" "$RC|$(head -n 1 <<< "$OUT" | cut -c1-7)"
expect_eq "  and the last line says so" "firewall: fw4 reload failed (no CAP_NET_ADMIN?); procd reloads it from the committed config" "$(tail -n 1 <<< "$OUT")"
rm -f "$D/fw4.fail" "$D/rpcd.pending"
# no domain needed: the main instance answers whatever it answers
dns_router "option localservice '1'"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24 --preview
expect_eq "no domain set: allowed (no domain restriction)" 10 "$RC"
# a DHCP pool on the zone's network does not matter (one instance): allowed
sed -i "/config dhcp 'wan'/,/ignore/{/ignore/d}" "$D/uci.export.dhcp"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24 --preview
expect_eq "a DHCP pool serving the zone: allowed (no second instance to inherit it)" 10 "$RC"
# wan in the main instance's notinterface list, with another item
dns_router "option localservice '0'" "list notinterface 'lan'" "list notinterface 'wan'" "list notinterface 'vpn'"
snap_cfg nif
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.7 --preview
expect_has "notinterface: the whole list without wan" "$OUT" "uci add_list dhcp.$MAIN.notinterface='vpn'"
expect_eq "  the items taken out, and the list as it was, recorded" "1|1" "$(grep -c "ce_serve_cut_wan='wan'" <<< "$OUT")|$(grep -c "ce_serve_nif_wan='lan'" <<< "$OUT")"
expect_lacks "  localservice off already: not touched, no record of it" "$OUT" "ce_serve_ls_wan"
serve_do allow --zone wan --src-ip 10.125.202.7
expect_has "  the main instance line" "$OUT" "main instance (dhcp.@dnsmasq[0]): notinterface -wan"
serve_do deny --zone wan
expect_has "  deny: wan back, between lan and vpn" "$OUT" "main instance (dhcp.@dnsmasq[0]): notinterface +wan"
same_cfg nif "notinterface lan wan vpn: allow then deny, the list as it was (exactly)"
# wan the only item: the list goes, and comes back
dns_router "option localservice '0'" "list notinterface 'wan'"
snap_cfg nif1
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.7 --preview
expect_has "notinterface only wan: the option is deleted" "$OUT" "uci delete dhcp.$MAIN.notinterface"
serve_do allow --zone wan --src-ip 10.125.202.7
serve_do deny --zone wan
same_cfg nif1 "notinterface wan alone: allow then deny (exactly)"
# an interface list: the zone's network goes in
dns_router "option localservice '1'" "list interface 'lan'" "list interface 'loopback'"
snap_cfg ifl
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24 --preview
expect_has "interface list: wan added" "$OUT" "uci add_list dhcp.$MAIN.interface='wan'"
expect_has "  recorded" "$OUT" "uci add_list dhcp.$MAIN.ce_serve_add_wan='wan'"
serve_do allow --zone wan --src-ip 10.125.202.0/24
expect_has "  the main instance line" "$OUT" "main instance (dhcp.@dnsmasq[0]): interface +wan; localservice 1 -> 0"
serve_do deny --zone wan
same_cfg ifl "interface list lan loopback: allow then deny (exactly)"
dns_router "option localservice '1'" "list interface 'lan'" "list interface 'loopback'" "list interface 'wan'"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24 --preview
expect_lacks "wan in the interface list already: no change to it" "$OUT" "dhcp.$MAIN.interface"
expect_lacks "  nor a record of one" "$OUT" "ce_serve_add_wan"
# localservice: inside a subnet of the zone's network it stays on, outside it goes
dns_router "option localservice '1'"
fw_add_zone mgz mgmt
snap_cfg ls
run "$SH" openwrt-dns-serve-change allow --zone mgz --src-ip 198.51.100.0/25 --preview
expect_lacks "a source inside the zone's own subnet: localservice not touched" "$OUT" "localservice"
expect_lacks "  no ls0 record either" "$OUT" "ce_serve_ls0_mgz"
run "$SH" openwrt-dns-serve-change allow --zone mgz --src-ip 198.51.100.77 --preview
expect_lacks "a single address inside it: the same" "$OUT" "localservice"
serve_do allow --zone mgz --src-ip 198.51.100.0/24
expect_has "  the line says nothing changed" "$OUT" "main instance (dhcp.@dnsmasq[0]): unchanged (it answers on mgmt already)"
serve_do deny --zone mgz
same_cfg ls "allow then deny with localservice untouched (exactly)"
run "$SH" openwrt-dns-serve-change allow --zone mgz --src-ip 198.51.100.0/23 --preview
expect_has "a /23 wider than the zone's /24: not inside, localservice off" "$OUT" "uci set dhcp.$MAIN.localservice='0'"
run "$SH" openwrt-dns-serve-change allow --zone mgz --src-ip 203.0.113.9 --preview
expect_has "a source on another network: localservice off" "$OUT" "uci set dhcp.$MAIN.localservice='0'"
# localservice already 0 or absent: needed, nothing to change, no record of a change
dns_router
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24 --preview
expect_lacks "localservice absent: not set" "$OUT" "dhcp.$MAIN.localservice"
expect_lacks "  no previous value to record" "$OUT" "ce_serve_ls_wan"
expect_has "  but the serve needs it off" "$OUT" "ce_serve_ls0_wan='1'"
# two zones at once share localservice
dns_router "option localservice '1'"
fw_add_zone dmz lan2 lan3
snap_cfg two
serve_do allow --zone wan --src-ip 10.125.202.0/24
run "$SH" openwrt-dns-serve-change allow --zone dmz --src-ip 203.0.113.9 --preview
expect_lacks "a second zone: localservice is off already, no change to it" "$OUT" "dhcp.$MAIN.localservice"
expect_has "  but it needs it off too" "$OUT" "ce_serve_ls0_dmz='1'"
serve_do allow --zone dmz --src-ip 203.0.113.9
run "$SH" openwrt-dns-serve-change deny --zone wan --preview
expect_has "deny the first while the second needs localservice off: its record is handed on" "$OUT" "uci set dhcp.$MAIN.ce_serve_ls_dmz='1'"
expect_lacks "  localservice is not set back" "$OUT" "uci set dhcp.$MAIN.localservice"
serve_do deny --zone wan
expect_has "  said so" "$OUT" "localservice stays 0 (zone dmz needs it)"
serve_do deny --zone dmz
expect_has "the last deny puts localservice back" "$OUT" "main instance (dhcp.@dnsmasq[0]): localservice 0 -> 1"
same_cfg two "two zones, allow wan, allow dmz, deny wan, deny dmz (exactly)"
dns_router "option localservice '1'"
fw_add_zone dmz lan2 lan3
snap_cfg two2
serve_do allow --zone wan --src-ip 10.125.202.0/24
serve_do allow --zone dmz --src-ip 203.0.113.9
serve_do deny --zone dmz
serve_do deny --zone wan
same_cfg two2 "two zones, the other order of deny (exactly)"
# a zone of two networks, one single-source address, a notinterface list holding both
dns_router "option localservice '1'" "list notinterface 'lan2'" "list notinterface 'lan3'" "list notinterface 'x'"
fw_add_zone dmz lan2 lan3
snap_cfg three
run "$SH" openwrt-dns-serve-change allow --zone dmz --src-ip 203.0.113.9 --preview
expect_has "two networks: both are taken out of notinterface" "$OUT" "uci add_list dhcp.$MAIN.ce_serve_cut_dmz='lan2'"
expect_has "  the second too" "$OUT" "uci add_list dhcp.$MAIN.ce_serve_cut_dmz='lan3'"
expect_has "a single address as the source" "$OUT" "uci add_list firewall.ceserve_dmz.src_ip='203.0.113.9'"
serve_do allow --zone dmz --src-ip 203.0.113.9
serve_do deny --zone dmz
same_cfg three "two networks: allow then deny, exact restoration"
# migration from 0.3.23: a second instance, ce_main_notif, wan in notinterface
dns_router "option localservice '1'"
snap_cfg pre23
dns_router "option localservice '1'" "list notinterface 'wan'"
legacy_serve
snap_cfg legacy
run "$SH" openwrt-dns-serve-change deny --zone wan --preview
expect_eq "0.3.23 serve, deny preview: the instance, the rule, wan out of notinterface" "10|PREVIEW - nothing changed|uci delete dhcp.ceserve_wan|uci delete dhcp.$MAIN.notinterface|uci delete firewall.ceserve_wan" "$RC|$(paste -sd '|' <<< "$OUT")"
serve_do deny --zone wan
expect_has "  said" "$OUT" "removed: serve zone=wan src=10.125.202.0/24 (firewall.ceserve_wan; the 0.3.23 serve instance dhcp.ceserve_wan removed)"
same_cfg pre23 "0.3.23 serve, deny: the configs are as they were before it (exactly)"
dns_router "option localservice '1'" "list notinterface 'wan'"
legacy_serve
cp "$D/uci.export.firewall" "$T/fw.legacy"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24 --preview
PREV="$OUT"
expect_eq "0.3.23 serve, allow converts: the instance and wan in notinterface go" "10|1|1" "$RC|$(grep -c 'uci delete dhcp.ceserve_wan$' <<< "$PREV")|$(grep -c "uci delete dhcp.$MAIN.notinterface$" <<< "$PREV")"
expect_has "  the one-instance records" "$PREV" "uci set dhcp.$MAIN.ce_serve_src_wan='10.125.202.0/24'"
expect_has "  localservice off" "$PREV" "uci set dhcp.$MAIN.localservice='0'"
expect_lacks "  the rule is kept, not made again" "$PREV" "firewall"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24
expect_has "  the line about the instance" "$OUT" "the 0.3.23 serve instance dhcp.ceserve_wan removed; the main instance's notinterface list back as it was before it"
expect_has "  the state file checks the instance gone" "$(pending_state)" "dhcp.ceserve_wan=absent"
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
expect_eq "  converted: no second instance, one serve record" "0|1" "$(grep -c "config dnsmasq 'ceserve_wan'" "$D/uci.export.dhcp")|$(grep -c "ce_serve_src_wan" "$D/uci.export.dhcp")"
expect_eq "  the firewall config is as it was (the rule is kept)" "same" "$(cmp -s "$T/fw.legacy" "$D/uci.export.firewall" && echo same || echo changed)"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24
expect_eq "  the same again: NO CHANGE" "0|NO CHANGE - zone wan is served already: src_ip 10.125.202.0/24 (main instance dhcp.@dnsmasq[0], firewall.ceserve_wan)" "$RC|$OUT"
serve_do deny --zone wan
same_cfg pre23 "  and deny of the converted serve: the configs as before 0.3.23 (exactly)"
dns_router "option localservice '1'" "list notinterface 'wan'"
legacy_serve
chg_refused "0.3.23 serve, allow from another source" "zone wan is served already with src_ip 10.125.202.0/24 (the 0.3.23 serve dhcp.ceserve_wan): deny it first" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.203.0/24
dns_router "option localservice '1'" "list notinterface 'wan'" "list notinterface 'vpn'"
legacy_serve
snap_cfg legacy2
serve_do allow --zone wan --src-ip 10.125.202.0/24
expect_has "0.3.23 serve with another notinterface item: only wan goes" "$(grep notinterface "$D/uci.export.dhcp" | tr '\n' ' ')" "list notinterface 'vpn'"
serve_do deny --zone wan
expect_eq "  deny puts vpn alone back; the 0.3.23 additions are gone" "1" "$(grep -c "list notinterface 'vpn'" "$D/uci.export.dhcp")"
# refusals
dns_router "option localservice '1'"
chg_refused "a zone that does not exist" "zone nosuch does not exist" openwrt-dns-serve-change allow --zone nosuch --src-ip 10.0.0.1
dns_router; fw_add_zone empty
chg_refused "a zone with no network" "zone empty has no network" openwrt-dns-serve-change allow --zone empty --src-ip 10.0.0.1
dns_router; fw_add_zone lo loopback
chg_refused "a zone holding loopback" "zone lo holds the loopback network" openwrt-dns-serve-change allow --zone lo --src-ip 10.0.0.1
dns_router "option disabled '1'"
chg_refused "the main instance disabled" "is disabled" openwrt-dns-serve-change allow --zone wan --src-ip 10.0.0.1
dns_router "option port '0'"
chg_refused "the main instance with port 0" "has port 0" openwrt-dns-serve-change allow --zone wan --src-ip 10.0.0.1
dns_router "list listen_address '192.0.2.1'"
chg_refused "the main instance with a listen_address list" "has a listen_address list" openwrt-dns-serve-change allow --zone wan --src-ip 10.0.0.1
dns_router "list notinterface 'a b'"
chg_refused "a notinterface item with a space" "has an item with a space: not rewritten" openwrt-dns-serve-change allow --zone wan --src-ip 10.0.0.1
dns_router "list interface 'a b'"
chg_refused "an interface item with a space" "interface list of dhcp.@dnsmasq[0] has an item with a space: not rewritten" openwrt-dns-serve-change allow --zone wan --src-ip 10.0.0.1
dns_router
printf '\nconfig dnsmasq '"'"'ceserve_wan'"'"'\n\toption interface '"'"'wan'"'"'\n' >> "$D/uci.export.dhcp"
chg_refused "a dhcp section of that name, not ours: allow" "dhcp.ceserve_wan exists and was not made by openwrt-dns-serve-change" openwrt-dns-serve-change allow --zone wan --src-ip 10.0.0.1
chg_refused "a dhcp section of that name, not ours: deny" "dhcp.ceserve_wan was not made by openwrt-dns-serve-change: not removed" openwrt-dns-serve-change deny --zone wan
dns_router
printf '\nconfig rule '"'"'ceserve_wan'"'"'\n\toption name '"'"'mine'"'"'\n\toption target '"'"'DROP'"'"'\n' >> "$D/uci.export.firewall"
chg_refused "a firewall rule of that name, not ours: allow" "firewall.ceserve_wan exists and was not made by openwrt-dns-serve-change" openwrt-dns-serve-change allow --zone wan --src-ip 10.0.0.1
chg_refused "a firewall rule of that name, not ours: deny" "firewall.ceserve_wan was not made by openwrt-dns-serve-change: not removed" openwrt-dns-serve-change deny --zone wan
dns_router
printf '\nconfig rule '"'"'ceserve_wan'"'"'\n\toption name '"'"'ceserve_wan'"'"'\n\toption ce_managed '"'"'openwrt-dns-serve'"'"'\n\toption src '"'"'wan'"'"'\n' >> "$D/uci.export.firewall"
chg_refused "our rule without its serve record" "exists without a serve record" openwrt-dns-serve-change allow --zone wan --src-ip 10.0.0.1
run "$SH" openwrt-dns-serve-change deny --zone wan --preview
expect_eq "  deny removes the half that is there" "10|uci delete firewall.ceserve_wan" "$RC|$(sed -n 2p <<< "$OUT")"
dns_router "option ce_serve_src_wan '10.0.0.1'"
chg_refused "a serve record without its rule" "has a serve record on dhcp.@dnsmasq[0] (ce_serve_src_wan) but no firewall rule: deny the zone first" openwrt-dns-serve-change allow --zone wan --src-ip 10.0.0.1
run "$SH" openwrt-dns-serve-change deny --zone wan --preview
expect_eq "  deny removes the record" "10|uci delete dhcp.$MAIN.ce_serve_src_wan" "$RC|$(sed -n 2p <<< "$OUT")"
dns_router
echo 'ffffffffffffffffffffffffffffffff' > "$D/rpcd.pending"
chg_refused "allow while an apply with rollback is pending" "another apply with rollback is pending" openwrt-dns-serve-change allow --zone wan --src-ip 10.0.0.1
chg_refused "deny while an apply with rollback is pending" "another apply with rollback is pending" openwrt-dns-serve-change deny --zone wan
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.0.0.1 --preview
expect_eq "  a preview is not blocked" 10 "$RC"
rm -f "$D/rpcd.pending"
# T-158: another dnsmasq instance that binds the zone's network (R-072: dns_lan with interface lan and
# notinterface wan, dns_wan with interface wan: allow made dns_lan bind wan too, "Address in use")
two_inst() { dns_router "option localservice '1'" "list interface 'lan'" "list notinterface 'wan'"; printf '\nconfig dnsmasq '"'"'dns_wan'"'"'\n' >> "$D/uci.export.dhcp"; for l in "$@"; do printf '\t%s\n' "$l" >> "$D/uci.export.dhcp"; done; }
two_inst "list interface 'wan'"
snap_cfg two
chg_refused "a second instance with interface wan: allow refused" "dhcp.dns_wan (another dnsmasq instance) already binds network wan of zone wan: its interface list names wan" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32
expect_has "  says what would happen" "$ERR" "would bind it too, fail to start (Address in use) and nothing would answer"
expect_eq "  nothing staged" "0" "$(staged)"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32 --preview
expect_eq "  a preview is refused too" 3 "$RC"
same_cfg two "  configs untouched"
two_inst "list interface 'eth2'"
chg_refused "a second instance naming the zone's device (eth2): refused" "already binds network wan" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32
two_inst "option disabled '1'" "list interface 'wan'"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32 --preview
expect_eq "a second instance, disabled: allowed" 10 "$RC"
two_inst "list interface 'lan'"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32 --preview
expect_eq "a second instance on lan only: allowed" 10 "$RC"
two_inst "list interface 'wan'" "list notinterface 'wan'"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32 --preview
expect_eq "a second instance whose notinterface excludes wan: allowed" 10 "$RC"
two_inst "option port '0'"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32 --preview
expect_eq "a second instance with port 0: allowed" 10 "$RC"
two_inst "option dhcpleasemax '5'"
chg_refused "a second instance with no interface list (every interface): refused" "no interface list, so every interface" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32
dns_router "option localservice '1'"
printf '\nconfig dnsmasq '"'"'dns_wan'"'"'\n' >> "$D/uci.export.dhcp"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32 --preview
expect_eq "the main instance listens everywhere already (allow changes nothing it binds): not refused" 10 "$RC"
dns_router "option localservice '1'" "list notinterface 'mgmt'"
fw_add_zone mgz mgmt
printf '\nconfig dnsmasq '"'"'dns_mg'"'"'\n\tlist listen_address '"'"'198.51.100.10'"'"'\n' >> "$D/uci.export.dhcp"
chg_refused "a second instance with listen_address = the zone's address: refused" "already binds network mgmt of zone mgz: listen_address 198.51.100.10" openwrt-dns-serve-change allow --zone mgz --src-ip 198.51.100.0/24
two_inst "list interface 'wan'"
run "$SH" openwrt-dns show
expect_has "dns show: the other instance and what it binds" "$OUT" "other-instance dhcp.dns_wan interfaces=wan notinterfaces=- listen_address=- disabled=no port=-"
run "$SH" openwrt-dns show --json
expect_has "dns show --json: other_instances" "$OUT" '"other_instances":[{"instance":"dhcp.dns_wan","interfaces":"wan"'
# T-158: the confirm proves dnsmasq is healthy before it keeps the change; if not, rolls it back
dns_router "option localservice '1'"
healthy_dns
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32
expect_eq "health: allow applied" "APPLIED" "$(head -n 1 <<< "$OUT" | cut -c1-7)"
expect_has "  the state keeps the check" "$(pending_state)" "health=dns"
sim_apply "$OUT"
echo false > "$D/hd.running"
rm -f "$D/rolledback"; : > "$STUB_LOG"
run "$SH" openwrt-network-confirm confirm dns_serve
expect_eq "dnsmasq not running (procd: running false): exit 1" 1 "$RC"
expect_has "  rolled back, and why" "$OUT" "ROLLED BACK dns-serve-allow dns_serve: not kept, the health check failed: dnsmasq is not running steadily after the change"
expect_lacks "  not CONFIRMED" "$OUT" "CONFIRMED"
expect_eq "  rpcd was asked to roll back, not to confirm" "1|0" "$(grep -c 'call uci rollback' "$STUB_LOG")|$(grep -c 'call uci confirm.*0123456789abcdef' "$STUB_LOG")"
expect_eq "  rpcd's rollback ran" "yes" "$([ -f "$D/rolledback" ] && echo yes)"
expect_eq "  the state is gone" "" "$(pending_state)"
# a process that restarts (crash loop: a new pid at each poll) is not steady
dns_router "option localservice '1'"
healthy_dns
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32
sim_apply "$OUT"
mv "$B/jsonfilter" "$B/jsonfilter.ok"
cat > "$B/jsonfilter" <<'EOF'
#!/bin/sh
n=$(cat "$STUB_DATA/hd.n" 2> /dev/null || echo 0)
echo $((n + 1)) > "$STUB_DATA/hd.n"
case "$*" in *.running*) echo true ;; *.pid*) echo "$((100 + n))" ;; esac
EOF
chmod +x "$B/jsonfilter"
rm -f "$D/rolledback" "$D/hd.n"
run "$SH" openwrt-network-confirm confirm dns_serve
expect_eq "a crash loop (running, but a new pid each time): rolled back, exit 1" "1|ROLLED BACK" "$RC|$(head -n 1 <<< "$OUT" | cut -c1-11)"
mv "$B/jsonfilter.ok" "$B/jsonfilter"
# running, but a local name is not answered
dns_router "option localservice '1'"
healthy_dns
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32
sim_apply "$OUT"
: > "$D/nslookup.out"
echo 1 > "$D/nslookup.rc"
rm -f "$D/rolledback"
run "$SH" openwrt-network-confirm confirm dns_serve
expect_eq "dnsmasq running but no answer for a local name: exit 1" 1 "$RC"
expect_has "  rolled back, and why" "$OUT" "ROLLED BACK dns-serve-allow dns_serve: not kept, the health check failed: dnsmasq is running but does not answer a local name (localhost) at 192.0.2.1"
expect_eq "  rolled back by rpcd" "yes" "$([ -f "$D/rolledback" ] && echo yes)"
# answers on the LAN address, listens on 127.0.0.1 but does not answer there
dns_router "option localservice '1'"
healthy_dns
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32
sim_apply "$OUT"
mv "$B/nslookup" "$B/nslookup.ok"
cat > "$B/nslookup" <<'EOF'
#!/bin/sh
echo "nslookup $*" >> "$STUB_LOG"
[ "$2" = 127.0.0.1 ] && exit 1
printf 'Name:\tlocalhost\n'
EOF
chmod +x "$B/nslookup"
run "$SH" openwrt-network-confirm confirm dns_serve
expect_eq "listening on 127.0.0.1 without answering there: rolled back" "1|dnsmasq listens on 127.0.0.1 but does not answer" "$RC|$(grep -o 'dnsmasq listens on 127.0.0.1 but does not answer' <<< "$OUT")"
mv "$B/nslookup.ok" "$B/nslookup"
# not listening on 127.0.0.1 (an interface list without loopback): that address is not asked
dns_router "option localservice '1'"
healthy_dns
: > "$D/netstat.out"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32
sim_apply "$OUT"
: > "$STUB_LOG"
run "$SH" openwrt-network-confirm confirm dns_serve
expect_eq "not listening on 127.0.0.1: confirmed, 127.0.0.1 not asked" "CONFIRMED|0" "$(head -n 1 <<< "$OUT" | cut -c1-9)|$(grep -c 'nslookup localhost 127.0.0.1' "$STUB_LOG")"
# deny has no health check (it only puts things back)
dns_router "option localservice '1'"
healthy_dns
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
run "$SH" openwrt-dns-serve-change deny --zone wan
expect_eq "deny: no health check in the state" "0" "$(pending_state | grep -c '^health=dns')"
rm -f "$D/rpcd.pending"
# procd is not the init (a test container): the check cannot be made, and says so
dns_router "option localservice '1'"
healthy_dns
echo sh > "$D/proc1.comm"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32
sim_apply "$OUT"
run "$SH" openwrt-network-confirm confirm dns_serve
expect_eq "procd not init: confirmed, the check said skipped" "CONFIRMED dns-serve-allow dns_serve: kept|health check skipped: procd is not this system's init, so dnsmasq has no service manager to ask" "$(head -n 2 <<< "$OUT" | paste -sd '|')"
rm -f "$D/rpcd.pending" "$D/rolledback"
# procd is init but the service query fails: fail closed, roll back
dns_router "option localservice '1'"
healthy_dns
rm -f "$D/ubus.service.list"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32
sim_apply "$OUT"
run "$SH" openwrt-network-confirm confirm dns_serve
expect_eq "procd init, service query fails: rolled back" "ROLLED BACK" "$(head -n 1 <<< "$OUT" | cut -c1-11)"
expect_eq "  rpcd's rollback ran" "yes" "$([ -f "$D/rolledback" ] && echo yes)"
rm -f "$D/rpcd.pending" "$D/rolledback"
done

for SH in "${SHELLS[@]}"; do
heading "openwrt-dns-forward-list and -change ($SH)"
dns_router "list server '/hand.lab/192.0.2.7'" "list server '8.8.8.8'" "list rebind_domain 'hand.lab'"
: > "$STUB_LOG"
for bad in "" "show" "list extra" "list --bogus" "list --preview"; do
    # shellcheck disable=SC2086  # the case is split into words on purpose
    run "$SH" openwrt-dns-forward-list $bad
    expect_eq "forward-list '$bad' refused (exit 2)" 2 "$RC"
done
run "$SH" openwrt-dns-forward-list list
expect_eq "forward-list: a forwarder by hand, plain servers not listed" "0|forward hand.lab server=192.0.2.7 rebind_domain=yes ours=no|ok: 1 forwarders, rebind protection on" "$RC|$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns-forward-list list --json
expect_eq "forward-list --json" '{"rebind_protection":true,"forwarders":[{"domain":"hand.lab","server":"192.0.2.7","rebind_domain":true,"ours":false}]}' "$OUT"
for bad in "" "add --domain lab.example" "add --server 192.0.2.9" "add --domain Lab.example --server 192.0.2.9" "add --domain lab..example --server 192.0.2.9" "add --domain lab.example --server lab" \
    "add --domain lab.example --server 192.0.2.300" "add --domain lab.example --server 192.0.2.9/24" "remove" "remove --domain lab.example --server 192.0.2.9" "remove --domain lab.example --allow-private" \
    "add --domain lab.example --server 192.0.2.9 --window 9" "add --domain lab.example --server 192.0.2.9 --bogus" "set"; do
    # shellcheck disable=SC2086  # the case is split into words on purpose
    run "$SH" openwrt-dns-forward-change $bad
    expect_eq "forward-change '$bad' refused (exit 2)" 2 "$RC"
done
expect_eq "no ubus call for any usage error" 0 "$(calls ubus)"
# --- add without --allow-private, rebind protection on (the default)
dns_router
snap_cfg base
run "$SH" openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.13 --preview
expect_eq "add --preview exits 10" 10 "$RC"
expect_eq "add preview: the lists and the warning" "PREVIEW - nothing changed|uci add_list dhcp.$MAIN.server='/site-lan.example.net/10.125.202.13'|uci add_list dhcp.$MAIN.ce_dns_forward='/site-lan.example.net/10.125.202.13'|WARNING: rebind protection is on and site-lan.example.net is not in rebind_domain: private (RFC 1918) answers from 10.125.202.13 will be dropped, so a name that answers a private address gets no answer; use --allow-private to keep them" "$(paste -sd '|' <<< "$OUT")"
expect_eq "  no ubus call, nothing staged" "0 0" "$(calls ubus) $(staged)"
: > "$STUB_LOG"
run "$SH" openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.13
expect_eq "add exits 0" 0 "$RC"
expect_eq "add heading" "APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_forward" "$(head -n 1 <<< "$OUT")"
expect_has "  the warning is in the output" "$OUT" "WARNING: rebind protection is on and site-lan.example.net is not in rebind_domain"
expect_eq "  no rebind_domain written" 0 "$(grep -c "rebind_domain=" <<< "$OUT")"
expect_has "applied with rollback" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":true,"timeout":60'
expect_eq "call order" "confirm create grant stage apply destroy" "$(order)"
expect_has "the state file: the check" "$(pending_state)" "check=dhcp.$MAIN.server=+/site-lan.example.net/10.125.202.13"
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
run "$SH" openwrt-dns-forward-list list
expect_eq "forward-list: ours, private answers dropped" "0|forward site-lan.example.net server=10.125.202.13 rebind_domain=no ours=yes|ok: 1 forwarders, rebind protection on" "$RC|$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.13
expect_eq "the same again: NO CHANGE, exit 0" "0" "$RC"
expect_has "  said, with the warning" "$OUT" "NO CHANGE - forwarder /site-lan.example.net/10.125.202.13 is there already"
expect_has "  and the warning" "$OUT" "WARNING: rebind protection is on"
chg_refused "another server for a domain of ours" "a forwarder for site-lan.example.net exists already: /site-lan.example.net/10.125.202.13 (dhcp.@dnsmasq[0], made by this plugin); remove it first" openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.14
run "$SH" openwrt-dns-forward-change remove --domain site-lan.example.net
expect_eq "remove exits 0" 0 "$RC"
expect_has "  the removed forwarder" "$OUT" "removed: forwarder /site-lan.example.net/10.125.202.13 from dhcp.@dnsmasq[0] ours=yes"
expect_has "  the check" "$(pending_state)" "check=dhcp.$MAIN.server=-/site-lan.example.net/10.125.202.13"
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
same_cfg base "add (no private) then remove: the configs are as they were (exactly)"
run "$SH" openwrt-dns-forward-change remove --domain site-lan.example.net
expect_eq "remove with no forwarder: exit 4" 4 "$RC"
expect_has "  said" "$ERR" "not found: no forwarder for site-lan.example.net; nothing changed"
# --- add with --allow-private
run "$SH" openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.13 --allow-private --preview
expect_eq "add --allow-private preview: the domain goes into rebind_domain" "10|uci add_list dhcp.$MAIN.server='/site-lan.example.net/10.125.202.13'|uci add_list dhcp.$MAIN.ce_dns_forward='/site-lan.example.net/10.125.202.13'|uci add_list dhcp.$MAIN.rebind_domain='site-lan.example.net'|uci add_list dhcp.$MAIN.ce_dns_rebind='site-lan.example.net'|rebind: site-lan.example.net added to rebind_domain: private answers from 10.125.202.13 are kept" "$RC|$(sed -n '2,$p' <<< "$OUT" | paste -sd '|')"
expect_eq "  no warning" 0 "$(grep -c WARNING <<< "$OUT")"
run "$SH" openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.13 --allow-private
expect_has "  the check names both lists" "$(pending_state)" "dhcp.$MAIN.server=+/site-lan.example.net/10.125.202.13 dhcp.$MAIN.rebind_domain=+site-lan.example.net"
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
run "$SH" openwrt-dns-forward-list list
expect_eq "forward-list: private answers kept" "0|forward site-lan.example.net server=10.125.202.13 rebind_domain=yes ours=yes|ok: 1 forwarders, rebind protection on" "$RC|$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.13 --allow-private
expect_eq "the same again: NO CHANGE" "0|NO CHANGE - forwarder /site-lan.example.net/10.125.202.13 is there already" "$RC|$(head -n 1 <<< "$OUT")"
run "$SH" openwrt-dns-forward-change remove --domain site-lan.example.net
expect_has "remove takes the rebind_domain entry too" "$OUT" "rebind: site-lan.example.net taken out of rebind_domain (this plugin added it)"
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
same_cfg base "add --allow-private then remove: the configs are as they were (exactly)"
# --- a forwarder first, --allow-private later (the rebind entry only)
run "$SH" openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.13
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
run "$SH" openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.13 --allow-private --preview
expect_eq "a forwarder of ours, now with --allow-private: only rebind_domain is added" "10|uci add_list dhcp.$MAIN.rebind_domain='site-lan.example.net'|uci add_list dhcp.$MAIN.ce_dns_rebind='site-lan.example.net'" "$RC|$(sed -n '2,3p' <<< "$OUT" | paste -sd '|')"
# --- IPv6 and upper case
dns_router
run "$SH" openwrt-dns-forward-change add --domain lab6.example --server 2001:DB8::53 --preview
expect_has "an IPv6 server, lower case" "$OUT" "server='/lab6.example/2001:db8::53'"
# --- rebind protection off
dns_router "option rebind_protection '0'"
run "$SH" openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.13 --preview
expect_has "rebind protection off: said, no warning" "$OUT" "rebind: rebind protection is off: private answers from 10.125.202.13 are kept"
expect_eq "  no WARNING line" 0 "$(grep -c WARNING <<< "$OUT")"
run "$SH" openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.13 --allow-private --preview
expect_has "rebind protection off with --allow-private: the entry still goes in" "$OUT" "rebind: site-lan.example.net added to rebind_domain; rebind protection is off, so private answers from 10.125.202.13 are kept anyway"
# --- ours only
dns_router "list server '/hand.lab/192.0.2.7'" "list rebind_domain 'hand.lab'"
chg_refused "remove a forwarder by hand" "the forwarder /hand.lab/192.0.2.7 (dhcp.@dnsmasq[0]) was not made by openwrt-dns-forward-change: not removed" openwrt-dns-forward-change remove --domain hand.lab
chg_refused "add over a forwarder by hand, another server" "a forwarder for hand.lab exists already: /hand.lab/192.0.2.7 (dhcp.@dnsmasq[0], not made by openwrt-dns-forward-change); remove it first" openwrt-dns-forward-change add --domain hand.lab --server 192.0.2.8
chg_refused "add over a forwarder by hand, the same server" "the forwarder /hand.lab/192.0.2.7 exists already (dhcp.@dnsmasq[0], not made by openwrt-dns-forward-change)" openwrt-dns-forward-change add --domain hand.lab --server 192.0.2.7
# a rebind_domain entry that was there before stays after remove
dns_router "list rebind_domain 'site-lan.example.net'" "list server '8.8.8.8'"
snap_cfg pre
run "$SH" openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.13 --allow-private
expect_has "a rebind_domain entry there already: not recorded as ours" "$OUT" "rebind: site-lan.example.net is in rebind_domain already (not added by this plugin): private answers from 10.125.202.13 are kept"
expect_eq "  ce_dns_rebind not written" 0 "$(grep -c ce_dns_rebind <<< "$OUT")"
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
run "$SH" openwrt-dns-forward-change remove --domain site-lan.example.net
expect_has "  remove leaves it in" "$OUT" "rebind: site-lan.example.net stays in rebind_domain (not added by this plugin)"
sim_apply "$OUT"
same_cfg pre "  and the configs (the plain server 8.8.8.8 too) are as they were (exactly)"
dns_router "list server '/a b/192.0.2.1'"
chg_refused "a list item with a space is never rewritten" "has an item with a space: not rewritten" openwrt-dns-forward-change add --domain lab.example --server 192.0.2.9
dns_router
echo 'ffffffffffffffffffffffffffffffff' > "$D/rpcd.pending"
chg_refused "add while an apply with rollback is pending" "another apply with rollback is pending" openwrt-dns-forward-change add --domain lab.example --server 192.0.2.9
run "$SH" openwrt-dns-forward-change add --domain lab.example --server 192.0.2.9 --preview
expect_eq "  a preview is not blocked" 10 "$RC"
rm -f "$D/rpcd.pending"
dns_router
touch "$D/fail.apply"
run "$SH" openwrt-dns-forward-change add --domain lab.example --server 192.0.2.9
expect_eq "an apply failure: exit 1" 1 "$RC"
done

add_routes() {
    cat >> "$D/uci.export.network" <<'EOF'

config route 'hand'
	option interface 'mgmt'
	option target '203.0.113.0/24'
	option gateway '198.51.100.1'
	option metric '10'

config route
	option name 'legacy'
	option interface 'old'
	option target '172.16.0.0'
	option netmask '255.255.0.0'
	option gateway '10.200.0.254'

config route6
	option interface 'mgmt'
	option target '2001:db8:1::/48'
	option gateway '2001:db8::1'
EOF
}
for SH in "${SHELLS[@]}"; do
heading "openwrt-route-list and -change ($SH)"
net_router; add_routes
: > "$STUB_LOG"
for bad in "" "show" "list extra" "list --bogus" "list --preview"; do
    # shellcheck disable=SC2086  # the case is split into words on purpose
    run "$SH" openwrt-route-list $bad
    expect_eq "route-list '$bad' refused (exit 2)" 2 "$RC"
done
run "$SH" openwrt-route-list list
expect_eq "route-list: by hand, a netmask form, an IPv6 route" "0|route hand target=203.0.113.0/24 gateway=198.51.100.1 interface=mgmt metric=10 section=hand ours=no|route legacy target=172.16.0.0/16 gateway=10.200.0.254 interface=old section=@route[1] ours=no|route @route6[0] target=2001:db8:1::/48 gateway=2001:db8::1 interface=mgmt section=@route6[0] ours=no|ok: 3 routes" "$RC|$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-route-list list --json
expect_has "route-list --json" "$OUT" '{"name":"hand","section":"hand","family":"ipv4","target":"203.0.113.0/24","gateway":"198.51.100.1","interface":"mgmt","metric":10,"ours":false}'
for bad in "" "add --name tenant" "add --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan" "add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9" \
    "add --name Tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan" "add --name tenant --target 192.168.62.0 --gateway 192.0.2.9 --interface lan" \
    "add --name tenant --target 192.168.62.0/33 --gateway 192.0.2.9 --interface lan" "add --name tenant --target 192.168.62.5/24 --gateway 192.0.2.9 --interface lan" \
    "add --name tenant --target 192.168.62.0/24 --gateway lan --interface lan" "add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface LAN" \
    "remove" "remove --name tenant --target 192.168.62.0/24" "add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan --window 9" \
    "add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan --bogus" "add --name a__b --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan" "set"; do
    # shellcheck disable=SC2086  # the case is split into words on purpose
    run "$SH" openwrt-route-change $bad
    expect_eq "route-change '$bad' refused (exit 2)" 2 "$RC"
done
expect_eq "no ubus call for any usage error" 0 "$(calls ubus)"
snap_cfg base
run "$SH" openwrt-route-change add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan --preview
expect_eq "add --preview exits 10" 10 "$RC"
expect_eq "add preview: the section" "PREVIEW - nothing changed|uci set network.ceroute_tenant=route|uci set network.ceroute_tenant.interface='lan'|uci set network.ceroute_tenant.target='192.168.62.0/24'|uci set network.ceroute_tenant.gateway='192.0.2.9'|uci set network.ceroute_tenant.ce_managed='openwrt-route'" "$(paste -sd '|' <<< "$OUT")"
expect_eq "  no ubus call, nothing staged" "0 0" "$(calls ubus) $(staged)"
PREV="$OUT"
: > "$STUB_LOG"
run "$SH" openwrt-route-change add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan --window 90
expect_eq "add exits 0" 0 "$RC"
expect_eq "add heading" "APPLIED - rollback in 90 s unless confirmed: openwrt-network-confirm confirm tenant" "$(head -n 1 <<< "$OUT")"
expect_eq "the applied changes are the preview's" "$(tail -n +2 <<< "$PREV")" "$(grep '^uci ' <<< "$OUT")"
expect_has "applied with rollback and the window" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":true,"timeout":90'
expect_eq "call order" "confirm create grant stage apply destroy" "$(order)"
expect_has "the state file: the check" "$(pending_state)" "check=network.ceroute_tenant=present"
sim_apply "$OUT"
run "$SH" openwrt-network-confirm confirm tenant
expect_eq "confirm tenant" "CONFIRMED route-add tenant: kept" "$(head -n 1 <<< "$OUT")"
run "$SH" openwrt-route-list list
expect_has "route-list: ours" "$OUT" "route tenant target=192.168.62.0/24 gateway=192.0.2.9 interface=lan section=ceroute_tenant ours=yes"
run "$SH" openwrt-route-change add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan
expect_eq "the same again: NO CHANGE, exit 0" "0|NO CHANGE - route tenant is there already" "$RC|$OUT"
chg_refused "the same name, another gateway" "network.ceroute_tenant exists (a route named tenant, made otherwise or with other values)" openwrt-route-change add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.10 --interface lan
chg_refused "another name for a target ours routes" "the target 192.168.62.0/24 is routed by the static route network.ceroute_tenant already (via 192.0.2.9, interface lan)" openwrt-route-change add --name other --target 192.168.62.0/24 --gateway 192.0.2.10 --interface lan
rm -f "$D/rpcd.pending"
run "$SH" openwrt-route-change remove --name tenant --preview
expect_eq "remove preview" "10|PREVIEW - nothing changed|uci delete network.ceroute_tenant" "$RC|$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-route-change remove --name tenant
expect_eq "remove exits 0" 0 "$RC"
expect_has "  the removed route" "$OUT" "removed: route tenant target=192.168.62.0/24 gateway=192.0.2.9 interface=lan section=ceroute_tenant ours=yes"
expect_has "  the check" "$(pending_state)" "check=network.ceroute_tenant=absent"
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
same_cfg base "add then remove: the configs are as they were (exactly)"
run "$SH" openwrt-route-change remove --name tenant
expect_eq "remove of a name with no route: exit 4" 4 "$RC"
expect_has "  said" "$ERR" "not found: no route named tenant; nothing changed"
# not ours: never removed
chg_refused "remove a route by hand (section name)" "the route hand (network.hand) was not made by openwrt-route-change: not removed" openwrt-route-change remove --name hand
chg_refused "remove a route by hand (option name)" "the route legacy (network.@route[1]) was not made by openwrt-route-change: not removed" openwrt-route-change remove --name legacy
# refusals of add
chg_refused "a target a hand route has" "the target 203.0.113.0/24 is routed by the static route network.hand already (via 198.51.100.1, interface mgmt)" openwrt-route-change add --name t2 --target 203.0.113.0/24 --gateway 198.51.100.2 --interface mgmt
chg_refused "a target a netmask-form route has" "the target 172.16.0.0/16 is routed by the static route" openwrt-route-change add --name t2 --target 172.16.0.0/16 --gateway 10.200.0.5 --interface old
chg_refused "an interface that does not exist" "interface nosuch does not exist" openwrt-route-change add --name t2 --target 192.168.70.0/24 --gateway 192.0.2.9 --interface nosuch
chg_refused "an interface with no static address" "interface wan has no static IPv4 address in the configuration" openwrt-route-change add --name t2 --target 192.168.70.0/24 --gateway 192.0.2.9 --interface wan
chg_refused "a gateway outside the interface's network" "the gateway 192.0.3.9 is outside the network of interface lan (192.0.2.0/24)" openwrt-route-change add --name t2 --target 192.168.70.0/24 --gateway 192.0.3.9 --interface lan
chg_refused "the router's own address as the gateway" "the gateway 192.0.2.1 is the own address of the router on interface lan" openwrt-route-change add --name t2 --target 192.168.70.0/24 --gateway 192.0.2.1 --interface lan
chg_refused "the broadcast address as the gateway" "the gateway 192.0.2.255 is the network or broadcast address of 192.0.2.0/24" openwrt-route-change add --name t2 --target 192.168.70.0/24 --gateway 192.0.2.255 --interface lan
chg_refused "a default route" "is a default route: this plugin does not set one" openwrt-route-change add --name t2 --target 0.0.0.0/0 --gateway 192.0.2.9 --interface lan
net_router; add_routes
echo 'ffffffffffffffffffffffffffffffff' > "$D/rpcd.pending"
chg_refused "add while an apply with rollback is pending" "another apply with rollback is pending" openwrt-route-change add --name t2 --target 192.168.70.0/24 --gateway 192.0.2.9 --interface lan
run "$SH" openwrt-route-change add --name t2 --target 192.168.70.0/24 --gateway 192.0.2.9 --interface lan --preview
expect_eq "  a preview is not blocked" 10 "$RC"
rm -f "$D/rpcd.pending"
touch "$D/fail.apply"
run "$SH" openwrt-route-change add --name t2 --target 192.168.70.0/24 --gateway 192.0.2.9 --interface lan
expect_eq "an apply failure: exit 1" 1 "$RC"
# a route the kernel table shows is not the configuration: openwrt-routes is untouched
net_router
run "$SH" openwrt-route-list list
expect_eq "no static routes: ok 0 routes" "0|ok: 0 routes" "$RC|$OUT"
done

for SH in "${SHELLS[@]}"; do
heading "openwrt-dns show: domain, forwarders, rebind, serve ($SH)"
dns_router
run "$SH" openwrt-dns show
expect_eq "no domain, no forwarder, no serve: none of those lines" "0|0" "$(grep -c '^forwarder \|^serve ' <<< "$OUT")|$(grep -c 'domain=site' <<< "$OUT")"
expect_has "  rebind protection on by default" "$OUT" "rebind protection=on domains=-"
dns_router "option domain 'site.example.lan'" "option local '/site.example.lan/'" "option ce_dns_domain 'site.example.lan'" "list address '/lab.site.example.lan/192.0.2.50'" "list ce_dns_address 'lab.site.example.lan'" "list server '/site-lan.example.net/10.125.202.13'" "list ce_dns_forward '/site-lan.example.net/10.125.202.13'" "list rebind_domain 'site-lan.example.net'" "list server '8.8.8.8'"
run "$SH" openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24
sim_apply "$OUT"
run "$SH" openwrt-dns show
expect_has "show: domain and local" "$OUT" "dnsmasq domain=site.example.lan local=/site.example.lan/"
expect_has "show: the address entry" "$OUT" "record address /lab.site.example.lan/192.0.2.50 from=uci"
expect_has "show: the forwarder, its rebind_domain, ours" "$OUT" "forwarder site-lan.example.net server=10.125.202.13 rebind_domain=yes ours=yes"
expect_has "show: the rebind domains" "$OUT" "rebind protection=on domains=site-lan.example.net"
expect_has "show: the serve, on the main instance" "$OUT" "serve zone=wan src=10.125.202.0/24 main=dhcp.@dnsmasq[0] ours=yes"
expect_eq "show: the domain line is the main instance's, once" 1 "$(grep -c '^dnsmasq domain=site.example.lan' <<< "$OUT")"
run "$SH" openwrt-dns show --json
expect_has "show --json: forwarders" "$OUT" '"forwarders":[{"domain":"site-lan.example.net","server":"10.125.202.13","rebind_domain":true,"ours":true}]'
expect_has "show --json: rebind" "$OUT" '"rebind":{"protection":true,"domains":["site-lan.example.net"]}'
expect_has "show --json: serve" "$OUT" '"serve":[{"zone":"wan","src_ip":"10.125.202.0/24","main":"dhcp.@dnsmasq[0]","ours":true}]'
# a 0.3.23 serve instance is still shown, as the instance it is
dns_router "$DOM" "$LOC" "$CED" "list notinterface 'wan'"
legacy_serve
run "$SH" openwrt-dns show
expect_has "show: a 0.3.23 serve instance" "$OUT" "serve zone=wan src=10.125.202.0/24 instance=dhcp.ceserve_wan interfaces=wan forward=/site.example.lan/127.0.0.1 ours=yes"
run "$SH" openwrt-dns show --json
expect_has "show --json: a 0.3.23 serve instance" "$OUT" '"serve":[{"zone":"wan","src_ip":"10.125.202.0/24","instance":"dhcp.ceserve_wan","interfaces":["wan"],"forward":"/site.example.lan/127.0.0.1","ours":true}]'
done

for SH in "${SHELLS[@]}"; do
heading "openwrt-dns-alias-change ($SH)"
dns_router "$DOM" "$LOC" "$CED" "list address '/hand.site.example.lan/192.0.2.99'"
printf '\nconfig cname\n\toption cname '"'"'byhand.example.internal'"'"'\n\toption target '"'"'nas-01.site.example.lan'"'"'\n' >> "$D/uci.export.dhcp"
: > "$STUB_LOG"
for bad in "" "add --name registry.example.internal" "add --target node1.site.example.lan" "add --name Registry.example.internal --target node1" "add --name registry..internal --target node1" \
    "add --name registry.example.internal --target Node1" "add --name registry.example.internal --target 192.0.2.5" "add --name 192.0.2.5 --target node1" "remove" \
    "remove --name registry.example.internal --target node1" "list --name x" "list --preview" "add --name a.b --target c --json" "list --window 30" "set" \
    "add --name registry.example.internal --target node1 --window 9" "add --name registry.example.internal --target node1 --bogus" "add --name -a.b --target node1"; do
    # shellcheck disable=SC2086  # the case is split into words on purpose
    run "$SH" openwrt-dns-alias-change $bad
    expect_eq "alias-change '$bad' refused (exit 2)" 2 "$RC"
done
expect_eq "no ubus call for any usage error" 0 "$(calls ubus)"
# the wildcard decision: refused, with the reason (dnsmasq 2.90 and 2.93 never answer for cname=*.x,T)
for w in "add --name *.registry.example.internal --target node1" "add --name registry.example.internal --target *.node1" "remove --name *.registry.example.internal"; do
    # shellcheck disable=SC2086,SC2162  # glob off below
    set -f; run "$SH" openwrt-dns-alias-change $w; set +f
    expect_eq "wildcard '$w': refused (exit 3)" 3 "$RC"
    expect_has "  with the reason" "$ERR" "a wildcard alias (*) is not supported: dnsmasq 2.90 (OpenWrt 24.10) and 2.93 (25.12) take cname=*.NAME,TARGET without a complaint and never answer for it"
done
run "$SH" openwrt-dns-alias-change list
expect_eq "list: a cname by hand" "0|alias byhand.example.internal target=nas-01.site.example.lan ours=no|ok: 1 aliases" "$RC|$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns-alias-change list --json
expect_eq "list --json" '{"aliases":[{"name":"byhand.example.internal","target":"nas-01.site.example.lan","ours":false,"section":"dhcp.@cname[0]"}]}' "$OUT"
snap_cfg base
run "$SH" openwrt-dns-alias-change add --name registry.example.internal --target node1.site.example.lan --preview
expect_eq "add --preview exits 10" 10 "$RC"
expect_eq "add preview: a new named section, marked" "PREVIEW - nothing changed|uci set dhcp.cealias_registry_example_internal=cname|uci set dhcp.cealias_registry_example_internal.cname='registry.example.internal'|uci set dhcp.cealias_registry_example_internal.target='node1.site.example.lan'|uci set dhcp.cealias_registry_example_internal.ce_managed='openwrt-dns-alias'" "$(paste -sd '|' <<< "$OUT")"
expect_eq "  no ubus call, nothing staged" "0 0" "$(calls ubus) $(staged)"
same_cfg base "  the configs are untouched (exactly)"
PREV="$OUT"
: > "$STUB_LOG"
run "$SH" openwrt-dns-alias-change add --name registry.example.internal --target node1.site.example.lan
expect_eq "add exits 0" 0 "$RC"
expect_eq "add heading" "APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_alias" "$(head -n 1 <<< "$OUT")"
expect_eq "the applied changes are the preview's" "$(tail -n +2 <<< "$PREV")" "$(sed -n '2,5p' <<< "$OUT")"
expect_eq "  then the alias" "alias registry.example.internal -> node1.site.example.lan in dhcp.cealias_registry_example_internal ours=yes (answers with the address dnsmasq has for node1.site.example.lan)" "$(tail -n 1 <<< "$OUT")"
expect_has "applied with rollback" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":true,"timeout":60'
expect_has "the state file names the check" "$(pending_state)" "check=dhcp.cealias_registry_example_internal=present dhcp.cealias_registry_example_internal.target==node1.site.example.lan"
expect_eq "dnsmasq reloaded right after the apply" 1 "$(calls init)"
expect_has "  it was dnsmasq" "$(grep '^init' "$STUB_LOG")" "init dnsmasq reload"
rm -f "$D/rpcd.pending"
run "$SH" openwrt-network-confirm status
expect_has "not confirmed, the config as it was: rolled back" "$OUT" "NONE pending; the last change (dns-alias-add dns_alias) was rolled back"
same_cfg base "  the configs are as they were"
sim_apply "$PREV"
run "$SH" openwrt-network-confirm status
expect_has "the config with the alias: in place" "$OUT" "was not confirmed but is in place"
snap_cfg added
run "$SH" openwrt-dns-alias-change list
expect_eq "list: ours now" "alias byhand.example.internal target=nas-01.site.example.lan ours=no|alias registry.example.internal target=node1.site.example.lan ours=yes|ok: 2 aliases" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns-alias-change add --name registry.example.internal --target node1.site.example.lan
expect_eq "the same alias again: NO CHANGE, exit 0" "0|NO CHANGE - alias registry.example.internal -> node1.site.example.lan is there already (dhcp.cealias_registry_example_internal)" "$RC|$OUT"
chg_refused "another target for an alias of ours" "an alias registry.example.internal exists already: registry.example.internal -> node1.site.example.lan (dhcp.cealias_registry_example_internal, made by this plugin); remove it first" openwrt-dns-alias-change add --name registry.example.internal --target node2.site.example.lan
chg_refused "a cname by hand, another target" "a cname for byhand.example.internal exists already: byhand.example.internal -> nas-01.site.example.lan (dhcp.@cname[0], not made by openwrt-dns-alias-change)" openwrt-dns-alias-change add --name byhand.example.internal --target node2.site.example.lan
chg_refused "a cname by hand, the same target" "not made by openwrt-dns-alias-change" openwrt-dns-alias-change add --name byhand.example.internal --target nas-01.site.example.lan
chg_refused "an alias that is its target" "is its own target: dnsmasq would stop with a CNAME loop" openwrt-dns-alias-change add --name node1.site.example.lan --target node1.site.example.lan
chg_refused "an alias that closes a loop (ours)" "node1.site.example.lan -> registry.example.internal would be a CNAME loop" openwrt-dns-alias-change add --name node1.site.example.lan --target registry.example.internal
chg_refused "an alias that closes a loop through a cname by hand" "nas-01.site.example.lan -> byhand.example.internal would be a CNAME loop" openwrt-dns-alias-change add --name nas-01.site.example.lan --target byhand.example.internal
chg_refused "a name that is a host record" "nas.site.example.lan is a host record already (dhcp.cedns_nas, 192.0.2.20): an alias would hide it" openwrt-dns-alias-change add --name nas.site.example.lan --target node1.site.example.lan
chg_refused "a name that is a static host (bare)" "nas-01 is the name of a static host already" openwrt-dns-alias-change add --name nas-01 --target node1.site.example.lan
chg_refused "a name that is a static host (with the domain)" "nas-01.site.example.lan is the name of a static host already" openwrt-dns-alias-change add --name nas-01.site.example.lan --target node1.site.example.lan
chg_refused "a name that is an address entry" "hand.site.example.lan has an address entry already (dhcp.@dnsmasq[0], /hand.site.example.lan/192.0.2.99): an alias would hide it" openwrt-dns-alias-change add --name hand.site.example.lan --target node1.site.example.lan
run "$SH" openwrt-dns-alias-change add --name chain.example.internal --target registry.example.internal --preview
expect_eq "an alias of an alias is allowed (dnsmasq follows the chain)" "10|uci set dhcp.cealias_chain_example_internal.target='registry.example.internal'" "$RC|$(sed -n 4p <<< "$OUT")"
run "$SH" openwrt-dns-alias-change add --name other.example --target nolease-yet --preview
expect_eq "a target no lease holds yet is not refused (a single label, as dnsmasq knows lease names)" 10 "$RC"
chg_refused "remove a cname by hand" "the alias byhand.example.internal -> nas-01.site.example.lan (dhcp.@cname[0]) was not made by openwrt-dns-alias-change: not removed" openwrt-dns-alias-change remove --name byhand.example.internal
run "$SH" openwrt-dns-alias-change remove --name nosuch.example.internal
expect_eq "remove of an alias with no section: exit 4" 4 "$RC"
expect_has "  said" "$ERR" "not found: no alias nosuch.example.internal; nothing changed"
run "$SH" openwrt-dns-alias-change remove --name registry.example.internal --preview
expect_eq "remove preview: the section goes" "10|PREVIEW - nothing changed|uci delete dhcp.cealias_registry_example_internal" "$RC|$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns-alias-change remove --name registry.example.internal
expect_eq "remove exits 0" 0 "$RC"
expect_eq "  heading" "APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_alias" "$(head -n 1 <<< "$OUT")"
expect_eq "  the removed alias" "removed: alias registry.example.internal -> node1.site.example.lan (dhcp.cealias_registry_example_internal) ours=yes" "$(tail -n 1 <<< "$OUT")"
expect_has "  the check" "$(pending_state)" "check=dhcp.cealias_registry_example_internal=absent"
sim_apply "$OUT"
same_cfg base "add then remove: the configs are as they were (exactly)"
rm -f "$D/rpcd.pending"
# two names that make the same section name
run "$SH" openwrt-dns-alias-change add --name a-b.example --target node1
expect_eq "  applied" 0 "$RC"
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
run "$SH" openwrt-dns-alias-change add --name a.b-example --target node1 --preview
expect_has "the same section name: _2" "$OUT" "uci set dhcp.cealias_a_b_example_2=cname"
run "$SH" openwrt-dns-alias-change add --name a.b-example --target node1
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
run "$SH" openwrt-dns-alias-change remove --name a-b.example
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
run "$SH" openwrt-dns-alias-change list
expect_eq "remove takes the right one of two" "alias byhand.example.internal target=nas-01.site.example.lan ours=no|alias a.b-example target=node1 ours=yes|ok: 2 aliases" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns show
expect_has "openwrt-dns show: the aliases" "$OUT" "alias a.b-example target=node1 ours=yes"
expect_has "  one made by hand" "$OUT" "alias byhand.example.internal target=nas-01.site.example.lan ours=no"
run "$SH" openwrt-dns show --json
expect_has "openwrt-dns show --json: aliases" "$OUT" '"aliases":[{"name":"byhand.example.internal","target":"nas-01.site.example.lan","ours":false},{"name":"a.b-example","target":"node1","ours":true}]'
run "$SH" openwrt-dns-alias-change remove --name a.b-example
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
dns_router
printf '\nconfig cname\n\toption cname '"'"'byhand.example.internal'"'"'\n\toption target '"'"'nas-01.site.example.lan'"'"'\n' >> "$D/uci.export.dhcp"
snap_cfg byhand
run "$SH" openwrt-dns-alias-change add --name registry.example.internal --target node1
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
run "$SH" openwrt-dns-alias-change remove --name registry.example.internal
sim_apply "$OUT"; rm -f "$D/rpcd.pending"
same_cfg byhand "no domain set, a cname of someone else in place: add then remove, exactly as it was"
echo 'ffffffffffffffffffffffffffffffff' > "$D/rpcd.pending"
chg_refused "add while an apply with rollback is pending" "is still waiting for its confirm" openwrt-dns-alias-change add --name registry.example.internal --target node1
chg_refused "remove while an apply with rollback is pending" "is still waiting for its confirm" openwrt-dns-alias-change remove --name registry.example.internal
run "$SH" openwrt-dns-alias-change add --name registry.example.internal --target node1 --preview
expect_eq "  a preview is not blocked" 10 "$RC"
run "$SH" openwrt-dns-alias-change list
expect_eq "  list is not blocked" 0 "$RC"
rm -f "$D/rpcd.pending"
touch "$D/fail.apply"
run "$SH" openwrt-dns-alias-change add --name registry.example.internal --target node1
expect_eq "an apply failure: exit 1" 1 "$RC"
expect_has "  nothing changed" "$ERR" "failed, nothing changed: ubus call uci apply failed"
done


# T-173: names stored with capitals (LuCI keeps them as typed, DNS ignores case), in the
# alias, address, forward, domain and dhcp-static scripts
rmpend() { rm -f "$D/rpcd.pending" "$R/var/run/openwrt-network.pending"; }
t173_alias_router() {
    dns_router "$@"
    cat >> "$D/uci.export.dhcp" <<'EOF'

config domain
	option name 'Printer.site.example.lan'
	option ip '192.0.2.30'

config host
	option name 'Cam-01'
	option mac 'aa:bb:cc:00:00:09'
	option ip '192.0.2.40'

config cname
	option cname 'ByHand.example.internal'
	option target 'nas-01.site.example.lan'

config cname 'cealias_old_example_internal'
	option cname 'Old.example.internal'
	option target 'Node1.site.example.lan'
	option ce_managed 'openwrt-dns-alias'

config cname
	option cname 'Loop.example.internal'
	option target 'Back.example.internal'
EOF
}
for SH in "${SHELLS[@]}"; do
heading "openwrt-dns-alias-change: names in any case (T-173) ($SH)"
t173_alias_router "$DOM" "$LOC" "$CED" "list address '/Hand.site.example.lan/192.0.2.99'"
A="openwrt-dns-alias-change add --target node1.site.example.lan --preview --name"
# shellcheck disable=SC2086  # $A split into words on purpose
{
chg_refused "add beside a host record stored with capitals" "Printer.site.example.lan is a host record already (dhcp.@domain[1], 192.0.2.30): an alias would hide it" $A printer.site.example.lan
chg_refused "add beside a static host stored with capitals (bare)" "Cam-01 is the name of a static host already (dhcp.@host[1]): an alias would hide it" $A cam-01
chg_refused "add beside a static host stored with capitals (with the domain)" "Cam-01.site.example.lan is the name of a static host already (dhcp.@host[1]): an alias would hide it" $A cam-01.site.example.lan
chg_refused "add beside an address entry stored with capitals" "Hand.site.example.lan has an address entry already (dhcp.@dnsmasq[0], /Hand.site.example.lan/192.0.2.99): an alias would hide it" $A hand.site.example.lan
chg_refused "add beside a cname by hand stored with capitals" "a cname for ByHand.example.internal exists already: ByHand.example.internal -> nas-01.site.example.lan (dhcp.@cname[0], not made by openwrt-dns-alias-change)" $A byhand.example.internal
chg_refused "add beside an alias of ours stored with capitals, another target" "an alias Old.example.internal exists already: Old.example.internal -> Node1.site.example.lan (dhcp.cealias_old_example_internal, made by this plugin); remove it first" openwrt-dns-alias-change add --name old.example.internal --target node2.site.example.lan --preview
chg_refused "add that closes a loop through cnames stored with capitals" "loop.example.internal already leads to back.example.internal through the cnames Loop.example.internal -> Back.example.internal: back.example.internal -> loop.example.internal would be a CNAME loop" openwrt-dns-alias-change add --name back.example.internal --target loop.example.internal --preview
}
run "$SH" openwrt-dns-alias-change add --name old.example.internal --target node1.site.example.lan
expect_eq "add of an alias of ours stored with capitals, the same target: NO CHANGE, as stored" "0|NO CHANGE - alias Old.example.internal -> Node1.site.example.lan is there already (dhcp.cealias_old_example_internal)" "$RC|$OUT"
rmpend
run "$SH" openwrt-dns-alias-change add --name printer2.site.example.lan --target node1.site.example.lan --preview
expect_eq "  a name only like a stored one is not refused" 10 "$RC"
for given in old.example.internal Old.example.internal OLD.EXAMPLE.INTERNAL; do
    run "$SH" openwrt-dns-alias-change remove --name "$given" --preview
    expect_eq "remove --name $given: the alias stored as Old.example.internal" "10|PREVIEW - nothing changed|uci delete dhcp.cealias_old_example_internal" "$RC|$(paste -sd '|' <<< "$OUT")"
done
run "$SH" openwrt-dns-alias-change remove --name old.example.internal
expect_eq "remove applied: the alias named as stored" "0|removed: alias Old.example.internal -> Node1.site.example.lan (dhcp.cealias_old_example_internal) ours=yes" "$RC|$(tail -n 1 <<< "$OUT")"
rmpend
chg_refused "remove of a cname by hand stored with capitals, by its lower-case name" "the alias ByHand.example.internal -> nas-01.site.example.lan (dhcp.@cname[0]) was not made by openwrt-dns-alias-change: not removed" openwrt-dns-alias-change remove --name byhand.example.internal --preview
run "$SH" openwrt-dns-alias-change remove --name Nosuch.example.internal
expect_eq "remove of no such alias: exit 4, the name as given" "4|not found: no alias Nosuch.example.internal; nothing changed" "$RC|$ERR"
run "$SH" openwrt-dns-alias-change remove --name Old
expect_eq "remove, only the start of a stored name: exit 4" 4 "$RC"
for bad in "remove --name Old..internal" "remove --name -Old.x" "remove --name Old-.x" "remove --name O_ld.x" "remove --name Old.x." \
    "remove --name A234567890123456789012345678901234567890123456789012345678901234.x" "remove --name 192.0.2.5" \
    "add --name Old.example.internal --target node1" "add --name old.example.internal --target Node1"; do
    # shellcheck disable=SC2086
    run "$SH" openwrt-dns-alias-change $bad
    expect_eq "alias '$bad' refused (exit 2)" 2 "$RC"
done
run "$SH" openwrt-dns-alias-change remove --name "old
"
expect_eq "remove of a name ending in a newline refused (exit 2)" 2 "$RC"
run "$SH" openwrt-dns-alias-change add --name Old.example.internal --target node1
expect_has "add keeps the lower-case rule, and says so" "$RC $ERR" "2 openwrt-dns-alias-change: --name: a DNS name in lower case (registry.example.internal)"
# the router's domain stored with capitals
t173_alias_router "option domain 'Site.Example.Lan'" "option local '/site.example.lan/'"
# shellcheck disable=SC2086  # $A split into words on purpose
chg_refused "add beside a static host, the domain stored with capitals" "Cam-01.Site.Example.Lan is the name of a static host already (dhcp.@host[1]): an alias would hide it" $A cam-01.site.example.lan

heading "openwrt-dns-address-change: names in any case (T-173) ($SH)"
dns_router "$DOM" "$LOC" "$CED" "list address '/Lab.site.example.lan/192.0.2.50'"
chg_refused "add of a name with an entry by hand stored with capitals" "an address entry for lab.site.example.lan exists already: /Lab.site.example.lan/192.0.2.50 (dhcp.@dnsmasq[0], not made by openwrt-dns-address-change)" openwrt-dns-address-change add --name lab.site.example.lan --address 192.0.2.51 --preview
chg_refused "remove of an entry by hand stored with capitals" "the address entry /Lab.site.example.lan/192.0.2.50 (dhcp.@dnsmasq[0]) was not made by openwrt-dns-address-change: not removed" openwrt-dns-address-change remove --name lab.site.example.lan --preview
# an entry of ours, its name in another case now (edited by hand)
dns_router "$DOM" "$LOC" "$CED" "list address '/Lab.site.example.lan/192.0.2.50'" "list ce_dns_address 'lab.site.example.lan'"
run "$SH" openwrt-dns-address-change add --name lab.site.example.lan --address 192.0.2.50
expect_eq "add of our entry, stored with capitals: NO CHANGE, as stored" "0|NO CHANGE - address /Lab.site.example.lan/192.0.2.50 is there already" "$RC|$OUT"
rmpend
chg_refused "add of our entry, stored with capitals, another address" "an address entry for lab.site.example.lan exists already: /Lab.site.example.lan/192.0.2.50 (made by this plugin); remove that first" openwrt-dns-address-change add --name lab.site.example.lan --address 192.0.2.51 --preview
run "$SH" openwrt-dns-address-change remove --name lab.site.example.lan
expect_eq "remove of our entry, stored with capitals: the entry and the record go" "0|uci delete dhcp.$MAIN.address|uci delete dhcp.$MAIN.ce_dns_address|removed: address /Lab.site.example.lan/192.0.2.50 from dhcp.@dnsmasq[0] ours=yes" "$RC|$(tail -n +2 <<< "$OUT" | paste -sd '|')"
rmpend
# two entries for the name: the one written exactly as asked is ours
dns_router "$DOM" "$LOC" "$CED" "list address '/LAB.site.example.lan/192.0.2.52'" "list address '/lab.site.example.lan/192.0.2.50'" "list ce_dns_address 'lab.site.example.lan'"
run "$SH" openwrt-dns-address-change remove --name lab.site.example.lan --preview
expect_eq "remove with an entry in another case beside ours: only ours goes" "10|PREVIEW - nothing changed|uci add_list dhcp.$MAIN.address='/LAB.site.example.lan/192.0.2.52'|uci delete dhcp.$MAIN.ce_dns_address" "$RC|$(paste -sd '|' <<< "$OUT")"
# the domain stored with capitals
dns_router "option domain 'Site.Example.Lan'" "option local '/site.example.lan/'"
run "$SH" openwrt-dns-address-change add --name x.site.example.lan --address 192.0.2.60 --preview
expect_eq "add under a domain stored with capitals: not outside it" 10 "$RC"
chg_refused "  a name outside it is still refused" "y.example.lan is outside the domain Site.Example.Lan" openwrt-dns-address-change add --name y.example.lan --address 192.0.2.60 --preview
run "$SH" openwrt-dns-address-change add --name Lab.site.example.lan --address 192.0.2.60 --preview
expect_eq "add keeps the lower-case rule" 2 "$RC"

heading "openwrt-dns-forward-change: domains in any case (T-173) ($SH)"
dns_router "list server '/Lab.example/192.0.2.9'"
chg_refused "add of a domain with a forwarder by hand stored with capitals, another server" "a forwarder for lab.example exists already: /Lab.example/192.0.2.9 (dhcp.@dnsmasq[0], not made by openwrt-dns-forward-change); remove it first" openwrt-dns-forward-change add --domain lab.example --server 192.0.2.10 --preview
chg_refused "add of the same forwarder, stored with capitals" "the forwarder /Lab.example/192.0.2.9 exists already (dhcp.@dnsmasq[0], not made by openwrt-dns-forward-change)" openwrt-dns-forward-change add --domain lab.example --server 192.0.2.9 --preview
chg_refused "remove beside a forwarder by hand stored with capitals" "the forwarder /Lab.example/192.0.2.9 (dhcp.@dnsmasq[0]) was not made by openwrt-dns-forward-change: not removed" openwrt-dns-forward-change remove --domain lab.example --preview
dns_router "list rebind_domain 'Lab.example'"
run "$SH" openwrt-dns-forward-change add --domain lab.example --server 192.0.2.9 --allow-private --preview
expect_eq "add --allow-private, rebind_domain holds it with capitals: not added twice" "10|PREVIEW - nothing changed|uci add_list dhcp.$MAIN.server='/lab.example/192.0.2.9'|uci add_list dhcp.$MAIN.ce_dns_forward='/lab.example/192.0.2.9'|rebind: lab.example is in rebind_domain already (not added by this plugin): private answers from 192.0.2.9 are kept" "$RC|$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns-forward-change add --domain lab.example --server 192.0.2.9
expect_has "add without --allow-private: no warning, it is in rebind_domain" "$RC $OUT" "0 APPLIED"
expect_lacks "  no WARNING" "$OUT" "WARNING"
rmpend
dns_router "list server '/lab.example/192.0.2.9'" "list rebind_domain 'Lab.example'"
run "$SH" openwrt-dns-forward-list list
expect_eq "forward-list: rebind_domain stored with capitals counts" "forward lab.example server=192.0.2.9 rebind_domain=yes ours=no|ok: 1 forwarders, rebind protection on" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-dns show
expect_has "openwrt-dns show: the same" "$OUT" "forwarder lab.example server=192.0.2.9 rebind_domain=yes ours=no"
run "$SH" openwrt-dns-forward-change add --domain Lab.example --server 192.0.2.9 --preview
expect_eq "add keeps the lower-case rule" 2 "$RC"

heading "openwrt-dns-domain-change: the domain in any case (T-173) ($SH)"
dns_router "option domain 'Site.example.lan'" "option local '/site.example.lan/'"
run "$SH" openwrt-dns-domain-change set --domain site.example.lan
expect_eq "set of a domain stored with capitals by hand: NO CHANGE, as stored" "0|NO CHANGE - domain Site.example.lan and local /site.example.lan/ are set already (not by this plugin: clear will refuse them)" "$RC|$OUT"
rmpend
chg_refused "  another domain is still refused" "the router has domain Site.example.lan and local /site.example.lan/ already, not set by openwrt-dns-domain-change" openwrt-dns-domain-change set --domain other.example.lan --preview
# ours, the domain edited to capitals by hand
dns_router "option domain 'SITE.example.lan'" "option local '/Site.example.lan/'" "$CED"
run "$SH" openwrt-dns-domain-change set --domain site.example.lan
expect_eq "set of our domain, stored with capitals: NO CHANGE, as stored" "0|NO CHANGE - domain SITE.example.lan and local /Site.example.lan/ are set already" "$RC|$OUT"
rmpend
run "$SH" openwrt-dns-domain-change clear --preview
expect_eq "clear of our domain, stored with capitals: cleared" "10|PREVIEW - nothing changed|uci delete dhcp.$MAIN.domain|uci delete dhcp.$MAIN.local|uci delete dhcp.$MAIN.ce_dns_domain" "$RC|$(paste -sd '|' <<< "$OUT")"
dns_router "option domain 'Lan'" "option local '/lan/'"
chg_refused "the stock pair is lan exactly: Lan is not taken over" "the router has domain Lan and local /lan/ already" openwrt-dns-domain-change set --domain site.example.lan --preview

heading "openwrt-dhcp-static-change: names in any case (T-173) ($SH)"
chg_router
printf '\nconfig host\n\toption name %s\n\toption mac %s\n\toption ip %s\n' "'Cam-01'" "'aa:bb:cc:00:00:09'" "'192.0.2.40'" >> "$D/uci.export.dhcp"
chg_refused "pin of a name stored with capitals" "the name Cam-01 is pinned already (dhcp.@host[2])" openwrt-dhcp-static-change pin --name cam-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50 --preview
run "$SH" openwrt-dhcp-static-change pin --name cam-01 --mac aa:bb:cc:00:00:09 --address 192.0.2.40
expect_eq "the same pin, stored with capitals: NO CHANGE, as stored" "0|NO CHANGE - Cam-01 is pinned already: mac=aa:bb:cc:00:00:09 address=192.0.2.40 (section @host[2])" "$RC|$OUT"
run "$SH" openwrt-dhcp-static-change remove --name cam-01
expect_eq "remove of a pin stored with capitals, by its lower-case name" "0|uci delete dhcp.cfg060006|removed: pin Cam-01 mac=aa:bb:cc:00:00:09 address=192.0.2.40 section=cfg060006 ours=no" "$RC|$(sed -n '2,3p' <<< "$OUT" | paste -sd '|')"
chg_router
printf '\nconfig host\n\toption name %s\n\toption mac %s\n' "'NAS-01'" "'aa:bb:cc:00:00:07'" >> "$D/uci.export.dhcp"
chg_refused "remove: a name two pins have, in different case" "more than one pin matches; nothing removed" openwrt-dhcp-static-change remove --name nas-01
run "$SH" openwrt-dhcp-static-change remove --name Cam-01
expect_eq "remove keeps the lower-case rule" 2 "$RC"
done


# T-159: the dns forward, domain, address and alias scripts keep the dnsmasq health check for the confirm
# T-160: openwrt-dns-host-change goes through the confirm window too (token dns_host)
router159() { case "$1" in dom|fwd|host) dns_router ;; *) dns_router "$DOM" "$LOC" "$CED" ;; esac; }
# health159 KIND TOKEN FAILMODE INVERSE-ARGS -- SCRIPT ARGS...: healthy: confirmed, state has health=dns, the inverse
# action too; FAILMODE stop (dnsmasq not running) or mute (running, no answer): rolled back by rpcd
health159() {
    kind="$1" tok="$2" mode="$3" inv="$4"; shift 5
    router159 "$kind"; healthy_dns
    run "$SH" "$@"
    expect_eq "$tok health: applied" "APPLIED" "$(head -n 1 <<< "$OUT" | cut -c1-7)"
    expect_has "  the state carries health=dns" "$(pending_state)" "health=dns"
    sim_apply "$OUT"
    run "$SH" openwrt-network-confirm confirm "$tok"
    expect_eq "  healthy: confirmed" "0|CONFIRMED" "$RC|$(head -n 1 <<< "$OUT" | cut -c1-9)"
    # shellcheck disable=SC2086  # the inverse action is split into words on purpose
    run "$SH" ${inv%%@*} ${inv#*@}
    expect_eq "  the inverse action carries health=dns too" "APPLIED|1" "$(head -n 1 <<< "$OUT" | cut -c1-7)|$(pending_state | grep -c '^health=dns')"
    router159 "$kind"; healthy_dns
    run "$SH" "$@"; sim_apply "$OUT"
    if [ "$mode" = stop ]; then echo false > "$D/hd.running"; else : > "$D/nslookup.out"; echo 1 > "$D/nslookup.rc"; fi
    rm -f "$D/rolledback"; : > "$STUB_LOG"
    run "$SH" openwrt-network-confirm confirm "$tok"
    expect_eq "  dnsmasq failing ($mode): exit 1, ROLLED BACK" "1|ROLLED BACK" "$RC|$(head -n 1 <<< "$OUT" | cut -c1-11)"
    expect_has "  with the health reason" "$OUT" "not kept, the health check failed: dnsmasq"
    expect_eq "  rpcd's rollback ran, no confirm" "yes|0" "$([ -f "$D/rolledback" ] && echo yes)|$(grep -c 'call uci confirm.*0123456789abcdef' "$STUB_LOG")"
    rm -f "$D/rpcd.pending" "$D/rolledback"
}
for SH in "${SHELLS[@]}"; do
heading "T-159, T-160 health check on the dns change scripts ($SH)"
health159 dom dns_domain stop "openwrt-dns-domain-change@clear" -- openwrt-dns-domain-change set --domain site.example.lan
health159 fwd dns_forward mute "openwrt-dns-forward-change@remove --domain site-lan.example.net" -- openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.13
health159 addr dns_address stop "openwrt-dns-address-change@remove --name lab.site.example.lan" -- openwrt-dns-address-change add --name lab.site.example.lan --address 192.0.2.50
health159 host dns_host stop "openwrt-dns-host-change@remove --name printer.lan" -- openwrt-dns-host-change add --name printer.lan --address 192.0.2.30
health159 host dns_host mute "openwrt-dns-host-change@add --name nas.site.example.lan --address 192.0.2.20" -- openwrt-dns-host-change remove --name nas.site.example.lan
health159 alias dns_alias mute "openwrt-dns-alias-change@remove --name registry.example.internal" -- openwrt-dns-alias-change add --name registry.example.internal --target node1.site.example.lan
done

echo
echo "Results: $PASS passed, $FAIL failed, $SKIP skipped"
[ "$FAIL" -eq 0 ] && echo "VERDICT: PASS" || echo "VERDICT: FAIL"
[ "$FAIL" -eq 0 ]
