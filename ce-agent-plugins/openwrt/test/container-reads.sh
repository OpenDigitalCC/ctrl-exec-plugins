#!/bin/sh
# shellcheck disable=SC2015,SC2034  # A && pass || fail is intended
# Runs INSIDE an OpenWrt rootfs container (busybox ash), from
# test/container-check.sh:  container-reads.sh <script-dir>
# The read scripts (T-114) against the image's own busybox (ash, awk, ip,
# ping, traceroute, nc, nslookup, dmesg), uci, nft, opkg and jsonfilter: the
# shapes busybox prints, real JSON read back with jsonfilter, the time
# limits, and the tools this image lacks (tcpdump, wg, iwinfo) reported
# absent. No netifd or procd here, and no CAP_NET_ADMIN or CAP_SYSLOG:
# netifd's view, nft's ruleset and dmesg are the bench's to prove.
# POSIX sh: this is the router's own shell.
SD="$1"

pass() { echo "  PASS  $1"; }
fail() { echo "  FAIL  $1${2:+ ($2)}"; }
info() { echo "  INFO  $1"; }
check() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "want '$2', got '$3'"; fi; }
has() { case "$2" in *"$3"*) pass "$1" ;; *) fail "$1" "missing '$3'" ;; esac; }
lacks() { case "$2" in *"$3"*) fail "$1" "unexpected '$3'" ;; *) pass "$1" ;; esac; }
# r SCRIPT ARGS...: OUT, ERR, RC
r() {
    s="$1"
    shift
    OUT="$("$SD/$s.sh" "$@" 2> /tmp/err)"
    RC=$?
    ERR="$(cat /tmp/err)"
}
last() { printf '%s\n' "$OUT" | tail -n 1; }
# jf EXPR: jsonfilter on OUT; "PARSE-ERROR" when OUT is not JSON
jf() { jsonfilter -s "$OUT" -e "$1" 2> /dev/null || { jsonfilter -s "$OUT" -e '@' > /dev/null 2>&1 || echo PARSE-ERROR; }; }

# the router's config for these checks: lan on br-lan, zones lan and wan
cat > /etc/config/network <<'EOF'
config interface 'loopback'
	option device 'lo'
	option proto 'static'
	option ipaddr '127.0.0.1'
	option netmask '255.0.0.0'

config interface 'lan'
	option device 'br-lan'
	option proto 'static'
	option ipaddr '192.168.1.1'
	option netmask '255.255.255.0'

config interface 'wan'
	option device 'eth1'
	option proto 'dhcp'
EOF
cat > /etc/config/firewall <<'EOF'
config defaults
	option input 'REJECT'
	option output 'ACCEPT'
	option forward 'REJECT'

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

READS="openwrt-status openwrt-interfaces openwrt-routes openwrt-ipv6 openwrt-firewall-show openwrt-dhcp-leases openwrt-dns openwrt-reach openwrt-capture openwrt-conntrack openwrt-kernel-log openwrt-vpn openwrt-wifi openwrt-packages"
for s in $READS; do
    r "$s"
    check "$s: no args exits 2" 2 "$RC"
    r "$s" bogus
    check "$s: unknown subcommand exits 2" 2 "$RC"
done

# --- status -------------------------------------------------------------------
# this image's release and busybox version, read here, not assumed
# shellcheck source=/dev/null
. /etc/openwrt_release
REL="${DISTRIB_DESCRIPTION% *}"
if command -v opkg > /dev/null 2>&1; then
    MGR=opkg
    BBV="$(awk '/^Package: busybox$/ { p = 1; next } /^Package:/ { p = 0 } p && /^Version:/ { print $2; exit }' /usr/lib/opkg/status)"
else
    MGR=apk
    BBV="$(awk '/^P:busybox$/ { p = 1; next } /^P:/ { p = 0 } p && /^V:/ { print substr($0, 3); exit }' /lib/apk/db/installed)"
fi
info "release $REL, package manager $MGR, busybox $BBV"
r openwrt-status show
check "status exits 0" 0 "$RC"
has "status: release from /etc/openwrt_release" "$OUT" "release $REL"
has "status: storage from busybox df -kP" "$OUT" "storage / filesystem="
has "status: result line" "$(last)" "ok: "
r openwrt-status show --json
check "status --json parses: target" "x86/64" "$(jf '@.release.target')"
check "status --json: uptime is a number" yes "$(case "$(jf '@.uptime_s')" in ''|*[!0-9]*) echo no ;; *) echo yes ;; esac)"
check "status --json: memory total from /proc/meminfo" yes "$([ -n "$(jf '@.memory_kb.total')" ] && echo yes || echo no)"

# --- interfaces, routes, ipv6 ---------------------------------------------------
r openwrt-interfaces show
check "interfaces exits 0 (no netifd here)" 0 "$RC"
has "interfaces: the loopback device from sysfs" "$OUT" "device lo operstate="
r openwrt-interfaces show --json
check "interfaces --json parses: lo" lo "$(jf '@.devices[@.name="lo"].name')"
r openwrt-routes routes
check "routes exits 0 (busybox ip)" 0 "$RC"
has "routes: result line" "$(last)" "table main"
r openwrt-routes routes --table all --json
check "routes --table all --json: the local table" local "$(jf '@.routes[@.dst="127.0.0.1"].type')"
r openwrt-routes neighbours --json
check "neighbours --json parses" 0 "$(jf '@.truncated')"
r openwrt-ipv6 show --json
check "ipv6 exits 0" 0 "$RC"
check "ipv6 --json: real uci read" ok "$(jf '@.sources.uci')"

# --- firewall: the image's own config; nft refused without CAP_NET_ADMIN -------------
r openwrt-firewall-show show
check "firewall-show exits 0" 0 "$RC"
has "firewall-show: the image's lan zone" "$OUT" "name=lan"
has "firewall-show: nft not permitted here: configuration only" "$(last)" "configuration only"
r openwrt-firewall-show show --json
check "firewall-show --json parses: engine" fw4 "$(jf '@.engine')"

# --- DHCP leases, DNS -------------------------------------------------------------
printf '%s\n' "$(( $(date +%s) + 600 )) aa:bb:cc:00:00:01 192.168.1.150 laptop-01 *" > /tmp/dhcp.leases
r openwrt-dhcp-leases list
check "dhcp-leases exits 0" 0 "$RC"
has "dhcp-leases: lan pool from the image's config" "$OUT" "pool lan interface=lan subnet=192.168.1.0/24 range=192.168.1.100-192.168.1.249 leasetime=12h"
has "dhcp-leases: the lease in lan" "$OUT" "lease ipv4 192.168.1.150 mac=aa:bb:cc:00:00:01 hostname=laptop-01 network=lan"
r openwrt-dhcp-leases list --json --network lan
check "dhcp-leases --json: remaining seconds" yes "$(n="$(jf '@.leases[0].remaining_s')"; [ -n "$n" ] && [ "$n" -gt 500 ] && [ "$n" -le 600 ] && echo yes || echo no)"
rm -f /tmp/dhcp.leases
r openwrt-dns show --json
check "dns show exits 0" 0 "$RC"
check "dns show --json: the image's dnsmasq domain" lan "$(jf '@.dnsmasq.domain')"
t0="$(date +%s)"
r openwrt-dns resolve localhost
t1="$(date +%s)"
case "$RC" in 0|1|4) pass "dns resolve: an answer or a failure, no hang (exit $RC, $((t1 - t0)) s)" ;; *) fail "dns resolve exit" "$RC" ;; esac
check "dns resolve: within its 15 s limit" yes "$([ $((t1 - t0)) -le 17 ] && echo yes || echo no)"
r openwrt-dns resolve 'a;b'
check "dns resolve: a bad name refused" 2 "$RC"

# --- reach: busybox ping, traceroute and nc on loopback -------------------------------
r openwrt-reach ping 127.0.0.1 --count 1
check "ping 127.0.0.1 exits 0" 0 "$RC"
has "ping: busybox summary parsed" "$(last)" "ok: 127.0.0.1 replied 1/1, rtt min/avg/max"
r openwrt-reach ping ::1 --count 1 --family 6 --from lo --json
check "ping ::1 from lo --json" "1 lo" "$(jf '@.received') $(jf '@.device')"
r openwrt-reach trace 127.0.0.1 --hops 2
check "trace 127.0.0.1 reaches it" 0 "$RC"
has "trace: result line" "$(last)" "ok: reached 127.0.0.1 (127.0.0.1) in 1 hops"
r openwrt-reach tcp 127.0.0.1 9 --timeout 2
check "tcp to a closed port: refused, exit 1" 1 "$RC"
has "tcp: refused named" "$OUT" "failed: refused: 127.0.0.1 port 9"
if command -v dropbear > /dev/null 2>&1; then
    mkdir -p /etc/dropbear
    dropbear -R -F -p 127.0.0.1:2222 > /tmp/dropbear.log 2>&1 &
    DB=$!
    sleep 2
    t0="$(date +%s)"
    r openwrt-reach tcp 127.0.0.1 2222 --timeout 5 --json
    t1="$(date +%s)"
    check "tcp to a listening server: connected (ESTABLISHED seen in /proc/net/tcp)" '0 connected' "$RC $(jf '@.result')"
    check "tcp: answered before the timeout ran out" yes "$([ $((t1 - t0)) -lt 5 ] && echo yes || echo no)"
    lacks "tcp: the server's banner is not passed on" "$OUT" "SSH-"
    kill "$DB" 2> /dev/null
    wait "$DB" 2> /dev/null
else
    info "no dropbear in this image: the connected case is the bench's"
fi
r openwrt-reach ping 127.0.0.1 --from nosuch0
check "ping --from an unknown interface: exit 4" 4 "$RC"

# --- capture, vpn, wifi: the tools this image lacks ------------------------------------
r openwrt-capture capture --interface lo --proto icmp --count 1 --seconds 1
check "capture without tcpdump: absent, exit 0" "0|absent: tcpdump (install package tcpdump-mini or tcpdump); nothing captured" "$RC|$OUT"
r openwrt-capture capture --interface lo --host 'host 1 or 1'
check "capture: a raw expression refused" 2 "$RC"
r openwrt-vpn status --json
check "vpn without wireguard-tools: config only" absent "$(jf '@.sources.wg')"
r openwrt-wifi status
check "wifi: no netifd, no radios: exit 0" 0 "$RC"
has "wifi: result line" "$(last)" "ok: 0 radios"

# --- conntrack, kernel log, packages -------------------------------------------------
r openwrt-conntrack count
case "$RC:$OUT" in
    0:ok:*|0:absent:*) pass "conntrack count: $OUT" ;;
    *) fail "conntrack count" "exit $RC: $OUT $ERR" ;;
esac
r openwrt-conntrack top --json
case "$RC" in 0|1) pass "conntrack top: exit $RC" ;; *) fail "conntrack top exit" "$RC" ;; esac
r openwrt-kernel-log tail --lines 5
case "$RC" in
    0) pass "kernel-log: dmesg readable here" ;;
    1) has "kernel-log: dmesg refused here (no CAP_SYSLOG): exit 1 with its reason" "$ERR" "dmesg failed" ;;
    *) fail "kernel-log exit" "$RC" ;;
esac
mkdir -p /var/lock
r openwrt-packages installed
check "packages installed exits 0 (real $MGR)" 0 "$RC"
check "packages: busybox listed with its version" "busybox $BBV" "$(printf '%s\n' "$OUT" | grep '^busybox ')"
r openwrt-packages installed --json
check "packages --json: manager $MGR" "$MGR" "$(jf '@.manager')"
check "packages --json: more than 100 packages" yes "$([ "$(jf '@.count')" -gt 100 ] && echo yes || echo no)"
check "packages --json: every package has a version" "" "$(jf '@.packages[@.version=""].name')"
r openwrt-packages upgradable --json
check "packages upgradable without lists: missing, not none" missing "$(jf '@.lists')"
r openwrt-packages upgradable
case "$MGR" in
    opkg) check "  text: unknown" "ok: upgradable unknown: no package lists (opkg update has not run since boot)" "$OUT" ;;
    apk) check "  text: unknown" "ok: upgradable unknown: no package index (apk update has not run)" "$OUT" ;;
esac
