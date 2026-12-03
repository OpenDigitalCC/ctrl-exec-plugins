#!/bin/sh
# shellcheck disable=SC2015,SC2034  # A && pass || fail is intended
# Runs INSIDE an OpenWrt rootfs container (busybox ash), from
# test/container-check.sh:  container-0317.sh <script-dir>
# The 0.3.17 scripts against the image's real uci, ubusd, rpcd, fw4,
# sysupgrade, tar, hexdump and opkg, on the container's own /etc (it is
# thrown away): VPN peers and the pre-shared key staged on stdin through
# rpcd, interface changes with rollback and confirm, backup and restore
# (with the restore timer firing), installing a package file offline (an
# .ipk with opkg, an .apk with apk: test packages from /in/apkfix, made by
# test/container.sh; and apk's upgradable read from a signed local index),
# timed egress written by fw4 as a time match, and the reads that report
# a missing package (nlbwmon, keepalived, conntrack).
# POSIX sh: this is the router's own shell.
SD="$1"

pass() { echo "  PASS  $1"; }
# KNOWN, while set, marks a failure as a known one (still a FAIL)
KNOWN=''
fail() { echo "  FAIL  $1${2:+ ($2)}${KNOWN:+ [$KNOWN]}"; }
skip() { echo "  SKIP  $1"; }
info() { echo "  INFO  $1"; }
check() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "want '$2', got '$3'"; fi; }
has() { case "$2" in *"$3"*) pass "$1" ;; *) fail "$1" "missing '$3'" ;; esac; }
lacks() { case "$2" in *"$3"*) fail "$1" "unexpected '$3'" ;; *) pass "$1" ;; esac; }
# r SCRIPT ARGS...: OUT, ERR, RC (stdin /dev/null); ri FILE SCRIPT ARGS...: stdin FILE
r() { s="$1"; shift; OUT="$("$SD/$s.sh" "$@" 2> /tmp/err < /dev/null)"; RC=$?; ERR="$(cat /tmp/err)"; }
ri() { f="$1"; s="$2"; shift 2; OUT="$("$SD/$s.sh" "$@" 2> /tmp/err < "$f")"; RC=$?; ERR="$(cat /tmp/err)"; }

unset OWRT_ROOT CTRL_EXEC_CONTEXT
for c in network dhcp firewall; do cp "/etc/config/$c" "/tmp/image17.$c"; done
cat > /etc/config/network <<'EOF'
config interface 'loopback'
	option device 'lo'
	option proto 'static'
	option ipaddr '127.0.0.1'
	option netmask '255.0.0.0'

config interface 'lan'
	option device 'br-lan'
	option proto 'static'
	option ipaddr '192.0.2.1'
	option netmask '255.255.255.0'

config interface 'wan'
	option device 'eth2'
	option proto 'dhcp'

config interface 'vpn'
	option proto 'wireguard'
	option private_key 'SECRET-wg-private'
	list addresses '10.99.0.1/24'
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

config zone
	option name 'guest'
	option input 'REJECT'
	option output 'ACCEPT'
	option forward 'REJECT'
EOF
mkdir -p /var/run /var/lock /tmp/sysinfo
echo 'qemu-standard-pc-q35-ich9-2009' > /tmp/sysinfo/board_name
ubus list > /dev/null 2>&1 || { /sbin/ubusd & sleep 1; }
/sbin/rpcd &
RPCD=$!
sleep 1

# --- VPN -------------------------------------------------------------------------
KEY='xTIBA5rboUvnH4ht/djb6e697QjLERt1NAB4mZqp8Dg='
PSK='FpCyhws9cxwWoV4xELtfJvjJN+zQVRPISllRWgeopVE='
r openwrt-vpn-change peer-add --interface vpn --name lap --public-key xTIBA5rboUvnH4ht_djb6e697QjLERt1NAB4mZqp8Dg= --allowed-ips 10.99.0.2/32 --keepalive 25 --window 30
check "vpn peer-add (no context: rollback) exits 0" 0 "$RC"
has "  applied with rollback" "$OUT" "APPLIED - rollback in 30 s unless confirmed: openwrt-network-confirm confirm vpn"
r openwrt-network-confirm confirm vpn
has "  confirmed" "$OUT" "CONFIRMED vpn-peer-add vpn"
check "  the key in the standard alphabet, committed" "$KEY" "$(uci -q get network.cewg_lap.public_key)"
check "  its type" "wireguard_vpn" "$(uci -q show network.cewg_lap | sed -n 's/^network.cewg_lap=//p')"
r openwrt-vpn-change peer-add --interface vpn --name lap --public-key "$KEY" --allowed-ips 10.99.0.2/32 --keepalive 25
has "vpn peer-add again: NO CHANGE" "$OUT" "NO CHANGE - peer lap of vpn is there already"
echo "$PSK" > /tmp/psk.in
ri /tmp/psk.in openwrt-vpn-psk set --interface vpn --name lap --window 30
# OpenWrt 25.12 in this container: rpcd's uci apply with rollback has
# answered "No response" here while the other rollback applies passed. A
# known container-only failure until a real 25.12 router settles it (T-130):
# reported as a FAIL with this marker, never passed over.
# shellcheck source=/dev/null
. /etc/openwrt_release
if [ "$RC" != 0 ]; then
    info "psk set exit $RC: $(printf '%s\n' "$ERR" | head -n 3 | tr '\n' ' ')"
    case "$DISTRIB_RELEASE:$ERR" in
        25.12*"No response"*) KNOWN="KNOWN container-only failure on 25.12: rpcd uci apply with rollback gave No response; to settle on a real 25.12 router (T-130)" ;;
    esac
fi
check "psk set exits 0" 0 "$RC"
has "  the key left out of the output" "$OUT" "uci set network.cewg_lap.preshared_key=(left out: secret)"
lacks "  never printed" "$OUT$ERR" "zQVRPISllRWg"
r openwrt-network-confirm confirm vpn
has "  confirmed" "$OUT" "CONFIRMED vpn-psk vpn"
check "  rpcd committed the key staged on stdin" "$PSK" "$(uci -q get network.cewg_lap.preshared_key)"
r openwrt-network-show show
lacks "  network-show leaves it out" "$OUT" "zQVRPISllRWg"
r openwrt-vpn status
lacks "  vpn status leaves it out" "$OUT" "zQVRPISllRWg"
ri /tmp/psk.in openwrt-vpn-psk set --interface vpn --name lap
check "psk set again: NO CHANGE" "NO CHANGE - peer lap of vpn has this pre-shared key already" "$OUT"
KNOWN=''
r openwrt-vpn-change psk-clear --interface vpn --name lap --window 30
r openwrt-network-confirm confirm vpn
check "psk-clear: gone" "" "$(uci -q get network.cewg_lap.preshared_key)"
r openwrt-vpn-change down --interface vpn --window 30
r openwrt-network-confirm rollback vpn
has "down, rolled back on request" "$OUT" "ROLLED BACK vpn-down vpn"
check "  disabled not set" "" "$(uci -q get network.vpn.disabled)"
r openwrt-vpn-change down --interface vpn --window 30
r openwrt-network-confirm confirm vpn
check "down, confirmed: disabled 1" 1 "$(uci -q get network.vpn.disabled)"
r openwrt-vpn-change up --interface vpn --window 30
r openwrt-network-confirm confirm vpn
check "up, confirmed: disabled gone" "" "$(uci -q get network.vpn.disabled)"
r openwrt-vpn-change peer-remove --interface vpn --name lap --window 30
r openwrt-network-confirm confirm vpn
check "peer-remove: the section gone" 1 "$(uci -q get network.cewg_lap > /dev/null; echo $?)"

# --- interface -------------------------------------------------------------------
r openwrt-interface-change mtu --interface wan --mtu 1450
check "mtu without context and --window: refused" 3 "$RC"
r openwrt-interface-change mtu --interface wan --mtu 1450 --window 30
check "mtu with --window exits 0" 0 "$RC"
check "  committed while pending" 1450 "$(uci -q get network.wan.mtu)"
r openwrt-network-confirm rollback wan
has "  rolled back" "$OUT" "ROLLED BACK interface-mtu wan"
check "  the MTU gone again" "" "$(uci -q get network.wan.mtu)"
r openwrt-interface-change mac --interface wan --mac 02:00:00:00:00:10 --window 30
r openwrt-network-confirm confirm wan
check "mac: our device section" "eth2 02:00:00:00:00:10" "$(uci -q get network.cemac_wan.name) $(uci -q get network.cemac_wan.macaddr)"
r openwrt-interface-config show --interface wan
has "  interface-config shows it" "$OUT" "mac configured=02:00:00:00:00:10 section=cemac_wan"
r openwrt-interface-change mac --interface wan --reset --window 30
r openwrt-network-confirm confirm wan
check "mac reset: our section gone" 1 "$(uci -q get network.cemac_wan > /dev/null; echo $?)"
r openwrt-interface-change address --interface wan --static 203.0.113.10/24 --gateway 203.0.113.1 --window 30
r openwrt-network-confirm confirm wan
check "static address committed" "static 203.0.113.10 255.255.255.0 203.0.113.1" "$(uci -q get network.wan.proto) $(uci -q get network.wan.ipaddr) $(uci -q get network.wan.netmask) $(uci -q get network.wan.gateway)"
r openwrt-interface-change address --interface wan --dhcp --window 30
r openwrt-network-confirm confirm wan
check "back to dhcp, the static options deleted" "dhcp" "$(uci -q get network.wan.proto)$(uci -q get network.wan.ipaddr)$(uci -q get network.wan.gateway)"
r openwrt-interface-change address --interface lan --static 10.200.0.1/24 --window 30
r openwrt-interface-change address --interface lan --static 10.201.0.1/24 --window 30
check "a second change while one is pending: refused" 3 "$RC"
r openwrt-network-confirm rollback lan
check "  rolled back: lan as before" 192.0.2.1 "$(uci -q get network.lan.ipaddr)"

# --- backup and restore ------------------------------------------------------------
mkdir -p /etc/ctrl-exec-agent
echo 'SECRET-agent' > /etc/ctrl-exec-agent/agent.conf
echo /etc/ctrl-exec-agent/agent.conf >> /etc/sysupgrade.conf
r openwrt-config-backup backup
check "backup exits 0" 0 "$RC"
printf '%s\n' "$OUT" > /tmp/bk.txt
has "  the target" "$OUT" "target x86/64"
has "  the agent named as left out" "$OUT" "left_out /etc/ctrl-exec-agent /var/lib/ctrl-exec-agent"
r openwrt-config-backup backup --json
printf '%s\n' "$OUT" > /tmp/bk.json
check "  json: the same sha256 field" "$(sed -n 's/^sha256 //p' /tmp/bk.txt)" "$(jsonfilter -i /tmp/bk.json -e '@.sha256')"
ri /tmp/bk.txt openwrt-config-restore restore
has "restore of an identical router: NO CHANGE" "$OUT" "NO CHANGE - every file of the backup is as it is on the router"
cp /etc/config/network /tmp/net.before
uci set network.lan.ipaddr=192.0.2.99
uci commit network
ri /tmp/bk.txt openwrt-config-restore restore --preview
check "restore preview exits 10" 10 "$RC"
has "  lists the network config" "$OUT" "changed /etc/config/network"
ri /tmp/bk.json openwrt-config-restore restore --window 30
check "restore (JSON form) exits 0" 0 "$RC"
check "  the backup's address back" 192.0.2.1 "$(uci -q get network.lan.ipaddr)"
check "  the agent's file untouched" SECRET-agent "$(cat /etc/ctrl-exec-agent/agent.conf)"
r openwrt-vpn-change down --interface vpn --window 30
check "  another change refused while it is pending" 3 "$RC"
r openwrt-network-confirm rollback config
has "  rolled back on request" "$OUT" "ROLLED BACK config-restore config"
check "  the changed address again" 192.0.2.99 "$(uci -q get network.lan.ipaddr)"
ri /tmp/bk.txt openwrt-config-restore restore --window 10
check "restore with a 10 s window exits 0" 0 "$RC"
check "  applied" 192.0.2.1 "$(uci -q get network.lan.ipaddr)"
sleep 13
check "  the timer put the file back when the window closed" 192.0.2.99 "$(uci -q get network.lan.ipaddr)"
r openwrt-network-confirm status
has "  status: nothing pending" "$OUT" "NONE pending"
ri /tmp/bk.txt openwrt-config-restore restore --window 30
r openwrt-network-confirm confirm config
has "restore confirmed" "$OUT" "CONFIRMED config-restore config: kept"
check "  kept" 192.0.2.1 "$(uci -q get network.lan.ipaddr)"
[ ! -e /var/run/openwrt-restore.prev.tar.gz ] && pass "  the copies dropped" || fail "  the copies dropped"
sed 's/^board .*/board another-board/' /tmp/bk.txt > /tmp/bk.other
ri /tmp/bk.other openwrt-config-restore restore
check "another board: refused" 3 "$RC"
sed -i '/ctrl-exec-agent/d' /etc/sysupgrade.conf

# --- package install-file -------------------------------------------------------------
if command -v opkg > /dev/null 2>&1; then
mkdir -p /tmp/pk/c /tmp/pk/d/usr/share/cepkg /tmp/pk/o /tmp/ctrl-exec-incoming
printf 'Package: cepkg-test\nVersion: 1.0-r1\nArchitecture: all\nMaintainer: test\nDescription: a test package\n' > /tmp/pk/c/control
echo hello > /tmp/pk/d/usr/share/cepkg/hello
tar -czf /tmp/pk/o/control.tar.gz -C /tmp/pk/c ./control
tar -czf /tmp/pk/o/data.tar.gz -C /tmp/pk/d ./usr
echo 2.0 > /tmp/pk/o/debian-binary
tar -czf /tmp/ctrl-exec-incoming/cepkg-test_1.0-r1_all.ipk -C /tmp/pk/o ./debian-binary ./control.tar.gz ./data.tar.gz
r openwrt-package-install install --file cepkg-test_1.0-r1_all.ipk --preview
check "package preview" "PREVIEW - nothing changed|install cepkg-test 1.0-r1 (cepkg-test_1.0-r1_all.ipk)" "$(echo "$OUT" | tr '\n' '|' | sed 's/|$//')"
r openwrt-package-install install --file cepkg-test_1.0-r1_all.ipk
check "package install exits 0 (offline)" 0 "$RC"
check "  installed by opkg" hello "$(cat /usr/share/cepkg/hello 2> /dev/null)"
r openwrt-package-install install --file cepkg-test_1.0-r1_all.ipk
check "  again: NO CHANGE" "NO CHANGE - cepkg-test 1.0-r1 is installed" "$OUT"
printf 'Package: cepkg-needy\nVersion: 1.0\nArchitecture: all\nDepends: libc, cepkg-nowhere\n' > /tmp/pk/c/control
tar -czf /tmp/pk/o/control.tar.gz -C /tmp/pk/c ./control
tar -czf /tmp/ctrl-exec-incoming/cepkg-needy_1.0_all.ipk -C /tmp/pk/o ./debian-binary ./control.tar.gz ./data.tar.gz
r openwrt-package-install install --file cepkg-needy_1.0_all.ipk
check "a dependency nowhere: refused" 3 "$RC"
has "  named" "$ERR" "cepkg-nowhere"
opkg remove cepkg-test > /dev/null 2>&1
rm -rf /tmp/pk /tmp/ctrl-exec-incoming
elif [ ! -f /in/apkfix/cepkg-test-1.0-r1.apk ]; then
    skip "package install-file with apk: no test packages in /in/apkfix (see container.sh)"
else
mkdir -p /tmp/ctrl-exec-incoming
cp /in/apkfix/cepkg-test-1.0-r1.apk /in/apkfix/cepkg-needy-1.0-r0.apk /in/apkfix/cepkg-alien-1.0-r0.apk /tmp/ctrl-exec-incoming/
r openwrt-package-install install --file cepkg-test-1.0-r1.ipk
check "an .ipk on apk: usage" 2 "$RC"
r openwrt-package-install install --file cepkg-test-1.0-r1.apk --preview
check "package preview" "PREVIEW - nothing changed|install cepkg-test 1.0-r1 (cepkg-test-1.0-r1.apk)" "$(echo "$OUT" | tr '\n' '|' | sed 's/|$//')"
check "  nothing installed" "" "$(apk info -e cepkg-test 2> /dev/null)"
r openwrt-package-install install --file cepkg-test-1.0-r1.apk
check "package install exits 0 (offline)" 0 "$RC"
check "  heading" "INSTALLED - cepkg-test 1.0-r1" "$(echo "$OUT" | head -n 1)"
has "  apk's own lines" "$OUT" "apk: (1/1) Installing cepkg-test (1.0-r1)"
check "  installed by apk" "cepkg-test 1.0-r1" "$(cat /usr/share/cepkg/cepkg-test 2> /dev/null)"
r openwrt-package-install install --file cepkg-test-1.0-r1.apk
check "  again: NO CHANGE" "NO CHANGE - cepkg-test 1.0-r1 is installed" "$OUT"
r openwrt-package-install install --file cepkg-needy-1.0-r0.apk
check "a dependency nowhere: refused" 3 "$RC"
has "  named" "$ERR" "cepkg-nowhere"
r openwrt-package-install install --file cepkg-alien-1.0-r0.apk
check "another architecture: refused" 3 "$RC"
has "  named, with this router's" "$ERR" "cepkg-alien is for architecture aarch64_cortex-a53, which this router does not take ($(cat /etc/apk/arch))"
echo junk > /tmp/ctrl-exec-incoming/junk-1.0.apk
r openwrt-package-install install --file junk-1.0.apk
check "not an .apk apk can read: refused" "3|yes" "$RC|$(echo "$ERR" | grep -q 'not a package apk can read' && echo yes || echo no)"
# upgradable from a signed local index: cepkg-test 1.1-r1
if [ -f /in/apkfix/repo/packages.adb ] && [ -f /in/apkfix/cetest.pem ]; then
    cp /in/apkfix/cetest.pem /etc/apk/keys/cetest.pem
    echo /in/apkfix/repo/packages.adb > /etc/apk/repositories.d/cetest.list
    r openwrt-packages upgradable
    check "apk upgradable from a held index (offline)" "0|cepkg-test 1.0-r1 -> 1.1-r1|ok: 1 packages upgradable (apk indexes)" "$RC|$(echo "$OUT" | tr '\n' '|' | sed 's/|$//')"
    r openwrt-packages upgradable --json
    check "  --json: lists present" "present 1.1-r1" "$(jsonfilter -s "$OUT" -e '@.lists') $(jsonfilter -s "$OUT" -e '@.packages[@.name="cepkg-test"].available')"
    rm -f /etc/apk/keys/cetest.pem /etc/apk/repositories.d/cetest.list
    r openwrt-packages upgradable --json
    check "  the index gone: missing again" missing "$(jsonfilter -s "$OUT" -e '@.lists')"
else
    skip "apk upgradable from a held index: no signed index in /in/apkfix"
fi
apk del cepkg-test > /dev/null 2>&1
check "  removed" "" "$(apk info -e cepkg-test 2> /dev/null)"
rm -rf /tmp/ctrl-exec-incoming
fi

# --- timed egress ----------------------------------------------------------------------
r openwrt-egress-change add-timed --name upd --zone guest --host 203.0.113.7 --proto tcp --port 443 --minutes 30
check "egress add-timed exits 0" 0 "$RC"
has "  heading" "$OUT" "APPLIED - upd allowed until "
check "  committed" "guest wan 203.0.113.7 openwrt-egress" "$(uci -q get firewall.ceeg_upd.src) $(uci -q get firewall.ceeg_upd.dest) $(uci -q get firewall.ceeg_upd.dest_ip) $(uci -q get firewall.ceeg_upd.ce_managed)"
fw="$(fw4 print 2> /dev/null | grep '203.0.113.7')"
has "  fw4 writes the end as a time match" "$fw" 'meta time <= "'
has "  for the host and port" "$fw" "tcp dport 443"
r openwrt-egress-list list
has "egress list" "$OUT" "entry upd zone=guest to=wan host=203.0.113.7 proto=tcp port=443"
r openwrt-egress-change add-timed --name upd --zone guest --host 203.0.113.7 --proto tcp --port 443 --minutes 60
has "  again: renewed" "$OUT" "RENEWED - upd allowed until "
uci set firewall.ceeg_upd.ce_expires=1000
uci commit firewall
r openwrt-egress-list list --json
check "  an end in the past: expired" true "$(jsonfilter -s "$OUT" -e '@.entries[0].expired')"
r openwrt-egress-change remove --name upd
check "egress remove exits 0" 0 "$RC"
check "  gone" 1 "$(uci -q get firewall.ceeg_upd > /dev/null; echo $?)"

# --- reads of what the image lacks ------------------------------------------------------
r openwrt-traffic clients
check "traffic without nlbwmon: absent, exit 0" "0 ok: nlbwmon absent (package nlbwmon): no traffic per client on this router" "$RC $OUT"
r openwrt-vrrp status --json
check "vrrp without keepalived: absent" absent "$(jsonfilter -s "$OUT" -e '@.sources.keepalived')"
r openwrt-conntrack-flush flush-host 192.0.2.20
check "conntrack-flush without conntrack: failed (1)" 1 "$RC"
has "  names the package" "$ERR" "package conntrack"

# --- end -------------------------------------------------------------------------
kill "$RPCD" 2> /dev/null
for c in network dhcp firewall; do cp "/tmp/image17.$c" "/etc/config/$c"; done
sleep 1
