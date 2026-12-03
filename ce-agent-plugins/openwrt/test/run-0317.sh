# shellcheck shell=bash disable=SC2015,SC2016,SC2154  # sourced by run.sh: its helpers, stubs and variables
# The 0.3.17 scripts (T-122), sourced by test/run.sh after the 0.3.16
# change scripts: the same stubs (uci, ubus like rpcd, ip ...), helpers
# (run, expect_*, order, chg_refused) and fixtures (net_router).

# run_in SHELL INPUTFILE SCRIPT ARGS...: as run, stdin from INPUTFILE
run_in() {
    local sh="$1" in="$2" s="$3"
    shift 3
    local p="$PATH"
    [ "$sh" = "busybox ash" ] && [ -n "$BBAWK" ] && p="$BBAWK:$PATH"
    # shellcheck disable=SC2086  # "busybox ash" is two words on purpose
    OUT="$(PATH="$p" $sh "$DIR/$s.sh" "$@" 2> "$T/err" < "$in")"
    RC=$?
    ERR="$(cat "$T/err")"
}
# disp_at DEV IFACE IP: the run's context names the dispatcher at IP, which
# the router reaches on DEV, the device of logical interface IFACE
disp_at() {
    export CTRL_EXEC_CONTEXT="{\"script\":\"x\",\"peer_ip\":\"$3\",\"reqid\":\"r1\"}"
    echo "$3 dev $1 src 198.51.100.10 uid 0" > "$D/ip.args.route_get_$3"
    printf '{"interface":[{"interface":"%s","l3_device":"%s","device":"%s"}]}\n' "$2" "$1" "$1" > "$D/ubus.network.interface.dump"
}
no_disp() { unset CTRL_EXEC_CONTEXT; rm -f "$D"/ip.args.route_get_* "$D/ubus.network.interface.dump"; }

# sysupgrade -l lists data/sysupgrade.list; reload_config logs
cat > "$B/sysupgrade" <<'STUB'
#!/bin/sh
echo "sysupgrade $*" >> "$STUB_LOG"
[ "$1" = -l ] || exit 1
cat "$STUB_DATA/sysupgrade.list"
STUB
printf '#!/bin/sh\necho "reload_config $*" >> "$STUB_LOG"\n' > "$B/reload_config"
printf '#!/bin/sh\necho "ifup $*" >> "$STUB_LOG"\n' > "$B/ifup"
chmod 755 "$B/sysupgrade" "$B/reload_config" "$B/ifup"

KEY1='xTIBA5rboUvnH4ht/djb6e697QjLERt1NAB4mZqp8Dg='
KEY1U='xTIBA5rboUvnH4ht_djb6e697QjLERt1NAB4mZqp8Dg='
KEY2='HIgo9xNzJMWLKASShiTqIybxZ0U3wGLiUeJ1PKf8ykw='
PSK1='FpCyhws9cxwWoV4xELtfJvjJN+zQVRPISllRWgeopVE='
PSK1U='FpCyhws9cxwWoV4xELtfJvjJN-zQVRPISllRWgeopVE='

for SH in "${SHELLS[@]}"; do
heading "openwrt-vpn-change: arguments ($SH)"
net_router
no_disp
run "$SH" openwrt-vpn-change up
expect_eq "up without --interface: usage" 2 "$RC"
run "$SH" openwrt-vpn-change peer-add --interface wg0 --name lap --public-key "$KEY1"
expect_eq "peer-add without --allowed-ips: usage" 2 "$RC"
run "$SH" openwrt-vpn-change peer-add --interface wg0 --name lap --public-key 'notakey=' --allowed-ips 10.99.0.3/32
expect_eq "a public key that is not one: usage" 2 "$RC"
run "$SH" openwrt-vpn-change peer-add --interface wg0 --name lap --public-key "${KEY1%?}A" --allowed-ips 10.99.0.3/32
expect_eq "a key without its = : usage" 2 "$RC"
run "$SH" openwrt-vpn-change peer-add --interface wg0 --name lap --public-key "$KEY1" --allowed-ips '10.99.0.3/33'
expect_eq "a CIDR out of range: usage" 2 "$RC"
run "$SH" openwrt-vpn-change peer-add --interface wg0 --name lap --public-key "$KEY1" --allowed-ips '10.99.0.3/32' --psk x
expect_eq "no --psk argument exists: usage" 2 "$RC"
run "$SH" openwrt-vpn-change peer-add --interface wg0 --name lap --public-key "$KEY1" --allowed-ips '10.99.0.3/32' --endpoint 'vpn.example.com'
expect_eq "an endpoint without a port: usage" 2 "$RC"
run "$SH" openwrt-vpn-change up --interface wg0 --name lap
expect_eq "up takes no peer: usage" 2 "$RC"
run "$SH" openwrt-vpn-change peer-remove --interface 'wg0;x' --name lap
expect_eq "an interface that is no token: usage" 2 "$RC"

heading "openwrt-vpn-change: preview, refusals, not found ($SH)"
net_router
no_disp
: > "$STUB_LOG"
run "$SH" openwrt-vpn-change peer-add --interface wg0 --name lap --public-key "$KEY1U" --allowed-ips 10.99.0.3/32,fd00:99::3/128 --endpoint 2001:db8::7:51820 --keepalive 25 --route --preview
expect_eq "preview exits 10" 10 "$RC"
expect_eq "preview heading says rollback and why" "PREVIEW - nothing changed (would apply with rollback in 60 s: the run carries no context to tell where the dispatcher arrives)" "$(head -n 1 <<< "$OUT")"
expect_has "  the peer section" "$OUT" "uci set network.cewg_lap=wireguard_wg0"
expect_has "  the key in the standard alphabet" "$OUT" "uci set network.cewg_lap.public_key='$KEY1'"
expect_has "  both allowed IPs" "$OUT" "uci add_list network.cewg_lap.allowed_ips='fd00:99::3/128'"
expect_has "  an IPv6 endpoint split at its last colon" "$OUT" "uci set network.cewg_lap.endpoint_host='2001:db8::7'"
expect_has "  the port" "$OUT" "uci set network.cewg_lap.endpoint_port='51820'"
expect_has "  route" "$OUT" "uci set network.cewg_lap.route_allowed_ips='1'"
expect_eq "preview stages nothing" 0 "$(staged)"
run "$SH" openwrt-vpn-change up --interface nope
expect_eq "no such interface: 4" 4 "$RC"
chg_refused "not WireGuard" "interface lan is not WireGuard" openwrt-vpn-change down --interface lan
printf '\nconfig wireguard_wg0\n\toption public_key '\''%s'\''\n' "$KEY2" >> "$D/uci.export.network"
chg_refused "a key another peer has" "has this public key already" openwrt-vpn-change peer-add --interface wg0 --name lap --public-key "$KEY2" --allowed-ips 10.99.0.3/32
run "$SH" openwrt-vpn-change peer-remove --interface wg0 --name lap
expect_eq "remove of no such peer: 4" 4 "$RC"
run "$SH" openwrt-vpn-change up --interface wg0
expect_eq "up of an interface not disabled: 0" 0 "$RC"
expect_eq "  NO CHANGE" "NO CHANGE - wg0 is not disabled" "$OUT"

heading "openwrt-vpn-change: apply with and without rollback ($SH)"
net_router
no_disp
: > "$STUB_LOG"
run "$SH" openwrt-vpn-change down --interface wg0 --window 30
expect_eq "down without context: applied with rollback" "APPLIED - rollback in 30 s unless confirmed: openwrt-network-confirm confirm wg0 (the run carries no context to tell where the dispatcher arrives)" "$(head -n 1 <<< "$OUT")"
expect_eq "  call order" "confirm create grant stage apply destroy" "$(order)"
expect_eq "  state: kind, name, check" "op=vpn-down|name=wg0|check=network.wg0.disabled==1" "$(grep -E '^(op|name|check)=' "$R/var/run/openwrt-network.pending" | paste -sd '|')"
printf "network.wg0.disabled\n" > /dev/null
echo 1 > "$D/uci.network.wg0.disabled"
run "$SH" openwrt-network-confirm confirm wg0
expect_has "confirm keeps it" "$OUT" "CONFIRMED vpn-down wg0: kept"
rm -f "$D/uci.network.wg0.disabled"
net_router
disp_at eth1 mgmt 198.51.100.2
: > "$STUB_LOG"
run "$SH" openwrt-vpn-change down --interface wg0
expect_eq "the dispatcher on mgmt: applied at once" "APPLIED (the dispatcher (198.51.100.2) arrives on eth1 (mgmt), not through wg0)" "$(head -n 1 <<< "$OUT")"
expect_has "  without rollback" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":false'
[ ! -f "$R/var/run/openwrt-network.pending" ] && pass "  nothing pending" || fail "  nothing pending"
net_router
disp_at wg0 wg0 10.99.0.2
run "$SH" openwrt-vpn-change down --interface wg0
expect_has "the dispatcher through wg0: rollback" "$(head -n 1 <<< "$OUT")" "APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm wg0 (the dispatcher (10.99.0.2) arrives through wg0)"
rm -f "$D/rpcd.pending"
no_disp
net_router
printf '\nconfig wireguard_wg0 '\''cewg_lap'\''\n\toption description '\''lap'\''\n\toption public_key '\''%s'\''\n\tlist allowed_ips '\''10.99.0.3/32'\''\n\toption preshared_key '\''SECRET-psk-2'\''\n' "$KEY1" >> "$D/uci.export.network"
run "$SH" openwrt-vpn-change peer-add --interface wg0 --name lap --public-key "$KEY1" --allowed-ips 10.99.0.3/32
expect_eq "the same peer again: 0" 0 "$RC"
expect_eq "  NO CHANGE" "NO CHANGE - peer lap of wg0 is there already" "$(head -n 1 <<< "$OUT")"
expect_lacks "  its pre-shared key not shown" "$OUT" "SECRET-psk-2"
chg_refused "the peer name with other values" "exists with other values" openwrt-vpn-change peer-add --interface wg0 --name lap --public-key "$KEY2" --allowed-ips 10.99.0.3/32
disp_at eth1 mgmt 198.51.100.2
: > "$STUB_LOG"
run "$SH" openwrt-vpn-change peer-add --interface wg0 --name tab --public-key "$KEY2" --allowed-ips 10.99.0.4/32
expect_has "a peer added at once: the interface set up again" "$OUT" "wireguard: wg0 set up again"
expect_eq "  by ifup" 1 "$(calls 'ifup wg0')"
no_disp
run "$SH" openwrt-vpn-change psk-clear --interface wg0 --name lap --preview
expect_eq "psk-clear preview" "PREVIEW - nothing changed (would apply with rollback in 60 s: the run carries no context to tell where the dispatcher arrives)|uci delete network.cewg_lap.preshared_key" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-vpn-change peer-remove --interface wg0 --name lap --preview
expect_has "peer-remove preview deletes the section" "$OUT" "uci delete network.cewg_lap"
printf '\nconfig wireguard_wg0 '\''byhand'\''\n\toption description '\''tab'\''\n\toption public_key '\''%s'\''\n' "$KEY2" >> "$D/uci.export.network"
chg_refused "remove of a peer made by hand" "was not made by openwrt-vpn-change" openwrt-vpn-change peer-remove --interface wg0 --name tab

heading "openwrt-vpn-psk ($SH)"
net_router
no_disp
printf '\nconfig wireguard_wg0 '\''cewg_lap'\''\n\toption description '\''lap'\''\n\toption public_key '\''%s'\''\n\tlist allowed_ips '\''10.99.0.3/32'\''\n' "$KEY1" >> "$D/uci.export.network"
run "$SH" openwrt-vpn-psk set --interface wg0 --name lap
expect_eq "no key on stdin: usage" 2 "$RC"
expect_has "  says where the key comes from" "$ERR" "input=raw"
echo 'not-a-key' > "$T/psk.in"
run_in "$SH" "$T/psk.in" openwrt-vpn-psk set --interface wg0 --name lap
expect_eq "not a key: usage" 2 "$RC"
expect_lacks "  the input not echoed" "$ERR" "not-a-key"
echo "$PSK1U" > "$T/psk.in"
: > "$STUB_LOG"
run_in "$SH" "$T/psk.in" openwrt-vpn-psk set --interface wg0 --name lap --preview
expect_eq "preview exits 10" 10 "$RC"
expect_has "  the key left out" "$OUT" "uci set network.cewg_lap.preshared_key=(left out: secret)"
expect_lacks "  the key not shown" "$OUT$ERR" "zQVRPISllRWg"
rm -f "$D/secret.staged"
run_in "$SH" "$T/psk.in" openwrt-vpn-psk set --interface wg0 --name lap --window 20
expect_eq "set exits 0" 0 "$RC"
expect_has "  applied with rollback (no context)" "$OUT" "APPLIED - rollback in 20 s unless confirmed: openwrt-network-confirm confirm wg0"
expect_lacks "  the key not in the output" "$OUT$ERR" "zQVRPISllRWg"
expect_lacks "  the key on no command line" "$(cat "$STUB_LOG")" "zQVRPISllRWg"
expect_eq "  staged by ucode from stdin, standard alphabet" "$(printf 'set\tnetwork\tcewg_lap\tpreshared_key\t%s' "$PSK1")" "$(cat "$D/secret.staged" 2> /dev/null)"
expect_eq "  with rpcd's uci set in the run's own session" "0123456789abcdef0123456789abcdef" "$(cat "$D/ucode.sid" 2> /dev/null)"
expect_eq "  call order (the key staged between grant and apply)" "confirm create grant ucode apply destroy" "$(grep -E '^(ubus call|ucode)' "$STUB_LOG" | awk '$1 == "ucode" { print "ucode"; next } { print $4 }' | uniq | paste -sd ' ')"
expect_eq "  no uci -t (rpcd 2026.10.04 reads no change folder written by another)" 0 "$(grep -c '^uci .*-t' "$STUB_LOG")"
expect_eq "  no change folder made under /var/run/rpcd" "" "$(ls -A "$R/var/run/rpcd" 2> /dev/null)"
expect_has "  the interface set up again for its peers" "$OUT" "wireguard: wg0 set up again, its peers are the configured ones"
expect_eq "  by ifup" 1 "$(calls 'ifup wg0')"
rm -f "$D/rpcd.pending" "$D/secret.staged" "$R/var/run/openwrt-network.pending"
# staging the key fails: the session (and what rpcd staged in it) dropped,
# nothing applied, the key in no output and no file left
touch "$D/fail.ucode"
: > "$STUB_LOG"
run_in "$SH" "$T/psk.in" openwrt-vpn-psk set --interface wg0 --name lap --window 20
expect_eq "staging the key fails: exit 1" 1 "$RC"
expect_has "  the reason, the key not named" "$ERR" "failed, nothing changed: staging the secret in the session failed: uci set network.cewg_lap.preshared_key: Permission denied"
expect_lacks "  the key not in the output" "$OUT$ERR" "zQVRPISllRWg"
expect_eq "  the session destroyed, nothing applied" "confirm create grant destroy" "$(order)"
[ ! -f "$R/var/run/openwrt-network.pending" ] && pass "  nothing pending" || fail "  nothing pending"
expect_eq "  no change folder left under /var/run/rpcd" "" "$(ls -A "$R/var/run/rpcd" 2> /dev/null)"
rm -f "$D/fail.ucode"
# without rollback (the dispatcher elsewhere) the same staging, then apply_now
disp_at eth1 mgmt 198.51.100.2
: > "$STUB_LOG"
run_in "$SH" "$T/psk.in" openwrt-vpn-psk set --interface wg0 --name lap
expect_eq "the dispatcher on mgmt: applied at once" "0|APPLIED (the dispatcher (198.51.100.2) arrives on eth1 (mgmt), not through wg0)" "$RC|$(head -n 1 <<< "$OUT")"
expect_has "  without rollback" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":false'
expect_eq "  the key staged by ucode first" "confirm dump create grant ucode apply destroy" "$(grep -E '^(ubus call|ucode)' "$STUB_LOG" | awk '$1 == "ucode" { print "ucode"; next } { print $4 }' | uniq | paste -sd ' ')"
expect_eq "  the key staged once" 1 "$(grep -c . "$D/secret.staged" 2> /dev/null)"
rm -f "$D/secret.staged"
no_disp
# no ucode on the router: refused before anything is applied
mv "$B/ucode" "$B/ucode.off"
: > "$STUB_LOG"
run_in "$SH" "$T/psk.in" openwrt-vpn-psk set --interface wg0 --name lap --window 20
mv "$B/ucode.off" "$B/ucode"
expect_eq "no ucode: exit 1" 1 "$RC"
expect_has "  names the packages" "$ERR" "ucode not found (packages ucode, ucode-mod-ubus, ucode-mod-fs)"
expect_eq "  the session destroyed, nothing applied" "confirm create grant destroy" "$(order)"
echo "$PSK1" > "$D/uci.network.cewg_lap.preshared_key"
run_in "$SH" "$T/psk.in" openwrt-vpn-psk set --interface wg0 --name lap
expect_eq "the same key again: NO CHANGE" "NO CHANGE - peer lap of wg0 has this pre-shared key already" "$OUT"
rm -f "$D/uci.network.cewg_lap.preshared_key"
run_in "$SH" "$T/psk.in" openwrt-vpn-psk set --interface wg0 --name nope
expect_eq "no such peer: 4" 4 "$RC"
run_in "$SH" "$T/psk.in" openwrt-vpn-psk set --interface lan --name lap
expect_eq "not WireGuard: 3" 3 "$RC"
done
no_disp

for SH in "${SHELLS[@]}"; do
heading "openwrt-interface-config ($SH)"
net_router
no_disp
echo 1500 > "$R/sys/class/net/eth2/mtu" 2> /dev/null || { mkdir -p "$R/sys/class/net/eth2"; echo 1500 > "$R/sys/class/net/eth2/mtu"; }
echo 'aa:bb:cc:00:00:99' > "$R/sys/class/net/eth2/address"
run "$SH" openwrt-interface-config show --interface wan
expect_eq "show exits 0" 0 "$RC"
expect_has "  proto and device" "$OUT" "interface wan proto=pppoe device=eth2 l3_device=eth2"
expect_has "  live MTU" "$OUT" "mtu configured=- live=1500"
expect_has "  live MAC" "$OUT" "live=aa:bb:cc:00:00:99"
expect_has "  dispatcher unknown without context" "$OUT" "dispatcher_arrives unknown"
disp_at eth1 mgmt 198.51.100.2
run "$SH" openwrt-interface-config show --interface mgmt --json
expect_has "json: the dispatcher arrives on mgmt" "$OUT" '"dispatcher_arrives":"yes"'
if command -v python3 > /dev/null 2>&1; then
    python3 -c 'import json,sys; json.loads(sys.argv[1])' "$OUT" && pass "  valid JSON" || fail "  valid JSON"
fi
no_disp
run "$SH" openwrt-interface-config show --interface nope
expect_eq "no such interface: 4" 4 "$RC"

heading "openwrt-interface-change ($SH)"
net_router
no_disp
run "$SH" openwrt-interface-change mtu --interface wan --mtu 67
expect_eq "MTU below 68: usage" 2 "$RC"
run "$SH" openwrt-interface-change address --interface wan --static 192.0.2.5
expect_eq "static without prefix: usage" 2 "$RC"
run "$SH" openwrt-interface-change address --interface wan --dhcp --gateway 192.0.2.1
expect_eq "dhcp with gateway: usage" 2 "$RC"
run "$SH" openwrt-interface-change mac --interface wan --mac aa:bb:cc:00:00:01 --reset
expect_eq "mac and reset: usage" 2 "$RC"
run "$SH" openwrt-interface-change mtu --interface wan --mtu 1450
expect_eq "no context and no --window: refused" 3 "$RC"
expect_has "  the rule stated" "$ERR" "give --window SECONDS"
disp_at eth1 mgmt 198.51.100.2
run "$SH" openwrt-interface-change mtu --interface mgmt --mtu 1450
expect_eq "the dispatcher's interface without --window: refused" 3 "$RC"
expect_has "  naming it" "$ERR" "the dispatcher (198.51.100.2) arrives on mgmt"
: > "$STUB_LOG"
run "$SH" openwrt-interface-change mtu --interface wan --mtu 1450
expect_eq "another interface: applied with rollback" "APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm wan" "$(head -n 1 <<< "$OUT")"
expect_has "  the MTU" "$OUT" "uci set network.wan.mtu='1450'"
expect_eq "  state check" "check=network.wan.mtu==1450" "$(grep '^check=' "$R/var/run/openwrt-network.pending")"
echo 1450 > "$D/uci.network.wan.mtu"
rm -f "$D/rpcd.pending"
run "$SH" openwrt-network-confirm confirm wan
expect_has "too late but in place: KEPT" "$OUT" "KEPT interface-mtu wan"
rm -f "$D/uci.network.wan.mtu"
run "$SH" openwrt-interface-change mtu --interface mgmt --mtu 1450 --window 30
expect_eq "the dispatcher's interface with --window: applied" 0 "$RC"
expect_has "  with that window" "$OUT" "APPLIED - rollback in 30 s"
rm -f "$D/rpcd.pending" "$R/var/run/openwrt-network.pending"
chg_refused "address of a PPPoE interface" "only a static or dhcp interface" openwrt-interface-change address --interface wan --dhcp
chg_refused "an overlapping static address" "overlaps network lan" openwrt-interface-change address --interface old --static 192.0.2.200/24
chg_refused "a gateway outside the subnet" "is no other host of" openwrt-interface-change address --interface old --static 10.201.0.1/24 --gateway 10.202.0.1
run "$SH" openwrt-interface-change address --interface old --static 10.201.0.1/24 --gateway 10.201.0.254 --preview
expect_eq "static preview" "PREVIEW - nothing changed|uci set network.old.ipaddr='10.201.0.1'|uci set network.old.netmask='255.255.255.0'|uci set network.old.gateway='10.201.0.254'" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-interface-change address --interface old --dhcp --preview
expect_eq "dhcp preview" "PREVIEW - nothing changed|uci set network.old.proto='dhcp'|uci delete network.old.ipaddr" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-interface-change address --interface lan --static 192.0.2.1/24
expect_eq "the same address: NO CHANGE" "NO CHANGE - the address of lan is so already" "$OUT"
chg_refused "a multicast MAC" "is a multicast MAC" openwrt-interface-change mac --interface wan --mac 01:00:5e:00:00:01
run "$SH" openwrt-interface-change mac --interface wan --mac AA:BB:CC:00:00:10 --preview
expect_eq "mac on a device without a section: one of ours" "PREVIEW - nothing changed|uci set network.cemac_wan=device|uci set network.cemac_wan.name='eth2'|uci set network.cemac_wan.macaddr='aa:bb:cc:00:00:10'|uci set network.cemac_wan.ce_managed='openwrt-interface'" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-interface-change mac --interface lan --mac aa:bb:cc:00:00:11 --preview
expect_has "mac on the bridge's own device section, by its real name" "$OUT" "uci set network.cfg010001.macaddr='aa:bb:cc:00:00:11'"
sed '/^config device$/,/^$/d' "$D/uci.export.network" > "$T/net.noanon"
cp "$T/net.noanon" "$D/uci.export.network"
run "$SH" openwrt-interface-change mtu --interface old --mtu 1400 --window 30 --preview
expect_eq "a config without anonymous sections: the plan stays whole" "PREVIEW - nothing changed|uci set network.old.mtu='1400'" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-interface-change mac --interface wan --reset
expect_eq "reset with nothing set: NO CHANGE" "NO CHANGE - the mac of wan is so already" "$OUT"
printf '\nconfig device '\''cemac_wan'\''\n\toption name '\''eth2'\''\n\toption macaddr '\''aa:bb:cc:00:00:10'\''\n' >> "$D/uci.export.network"
run "$SH" openwrt-interface-change mac --interface wan --mac aa:bb:cc:00:00:10
expect_eq "the same MAC again: NO CHANGE" "NO CHANGE - the mac of wan is so already" "$OUT"
run "$SH" openwrt-interface-change mac --interface wan --reset --preview
expect_eq "reset deletes our section" "PREVIEW - nothing changed|uci delete network.cemac_wan" "$(paste -sd '|' <<< "$OUT")"
done
no_disp

# bk_router: config files, the agent's own, the release and the board
bk_router() {
    net_router
    no_disp
    rm -rf "$R/etc/config" "$R/etc/ctrl-exec-agent" "$R/etc/shadow" "$R/tmp/sysinfo" "$R/var/run/openwrt-restore."*
    mkdir -p "$R/etc/config" "$R/etc/ctrl-exec-agent" "$R/tmp/sysinfo" "$R/var/run"
    printf 'config interface lan\n\toption ipaddr 192.0.2.1\n' > "$R/etc/config/network"
    printf 'config dnsmasq\n' > "$R/etc/config/dhcp"
    printf 'root:SECRET-hash:20000:0:99999:7:::\n' > "$R/etc/shadow"
    printf '[agent]\nSECRET-agent-key\n' > "$R/etc/ctrl-exec-agent/agent.conf"
    printf "DISTRIB_RELEASE='24.10.4'\nDISTRIB_TARGET='x86/64'\n" > "$R/etc/openwrt_release"
    echo 'qemu-standard-pc-q35-ich9-2009' > "$R/tmp/sysinfo/board_name"
    printf '%s\n' /etc/config/network /etc/config/dhcp /etc/shadow /etc/ctrl-exec-agent/agent.conf > "$D/sysupgrade.list"
}
# b64_of FILE: the archive in a backup's text form, decoded
b64_of() { sed -n '/^archive$/,/^end$/p' "$1" | sed '1d;$d' | base64 -d; }

for SH in "${SHELLS[@]}"; do
heading "openwrt-config-backup ($SH)"
bk_router
run "$SH" openwrt-config-backup backup
expect_eq "backup exits 0" 0 "$RC"
printf '%s\n' "$OUT" > "$T/bk.txt"
expect_eq "first line" "OPENWRT-CONFIG-BACKUP 1" "$(head -n 1 "$T/bk.txt")"
expect_has "  target" "$OUT" "target x86/64"
expect_has "  board" "$OUT" "board qemu-standard-pc-q35-ich9-2009"
expect_has "  the agent's own named as left out" "$OUT" "left_out /etc/ctrl-exec-agent /var/lib/ctrl-exec-agent"
expect_has "  three files" "$OUT" "files 3"
b64_of "$T/bk.txt" > "$T/bk.tgz"
expect_eq "  the archive matches its sha256" "$(sed -n 's/^sha256 //p' "$T/bk.txt")" "$(sha256sum "$T/bk.tgz" | cut -d ' ' -f 1)"
expect_eq "  the base64 decodes to the archive's size" "$(sed -n 's/^bytes //p' "$T/bk.txt")" "$(wc -c < "$T/bk.tgz" | tr -d ' ')"
expect_eq "  the archive holds the config, not the agent's" "etc/config/dhcp etc/config/network etc/shadow" "$(tar -tzf "$T/bk.tgz" | sort | paste -sd ' ')"
expect_eq "  76 characters a line" 76 "$(sed -n '/^archive$/{n;p;q}' "$T/bk.txt" | tr -d '\n' | wc -c | tr -d ' ')"
expect_lacks "  no agent secret in it" "$(tar -xzOf "$T/bk.tgz")" "SECRET-agent-key"
run "$SH" openwrt-config-backup backup --json
printf '%s\n' "$OUT" > "$T/bk.json"
if command -v python3 > /dev/null 2>&1; then
    expect_eq "json: the same archive" "$(sha256sum "$T/bk.tgz" | cut -d ' ' -f 1)" "$(python3 -c 'import json,sys,base64,hashlib; d=json.load(open(sys.argv[1])); print(hashlib.sha256(base64.b64decode(d["archive"])).hexdigest())' "$T/bk.json")"
    expect_eq "json: left_out" '["/etc/ctrl-exec-agent", "/var/lib/ctrl-exec-agent"]' "$(python3 -c 'import json,sys; print(json.dumps(json.load(open(sys.argv[1]))["left_out"]))' "$T/bk.json")"
fi
rm -f "$B/hexdump.off"

heading "openwrt-config-restore ($SH)"
run "$SH" openwrt-config-restore restore
expect_eq "no backup on stdin: usage" 2 "$RC"
echo 'hello' > "$T/junk.in"
run_in "$SH" "$T/junk.in" openwrt-config-restore restore
expect_eq "not a backup: refused" 3 "$RC"
run_in "$SH" "$T/bk.txt" openwrt-config-restore restore
expect_eq "identical to the router: NO CHANGE" "NO CHANGE - every file of the backup is as it is on the router (3 files)" "$OUT"
printf 'config interface lan\n\toption ipaddr 192.0.2.99\n' > "$R/etc/config/network"
rm -f "$R/etc/config/dhcp"
run_in "$SH" "$T/bk.txt" openwrt-config-restore restore --preview
expect_eq "preview" "PREVIEW - nothing changed (would apply with rollback in 120 s)|changed /etc/config/network|new /etc/config/dhcp|unchanged: 1 files" "$(paste -sd '|' <<< "$OUT")"
expect_has "  nothing written" "$(cat "$R/etc/config/network")" "192.0.2.99"
sed 's/^board .*/board another-board/' "$T/bk.txt" > "$T/bk.other"
run_in "$SH" "$T/bk.other" openwrt-config-restore restore
expect_eq "another board: refused" 3 "$RC"
expect_has "  naming both" "$ERR" "the backup is of board 'another-board', this router is 'qemu-standard-pc-q35-ich9-2009'"
sed 's/^target .*/target ramips\/mt7621/' "$T/bk.txt" > "$T/bk.other"
run_in "$SH" "$T/bk.other" openwrt-config-restore restore
expect_has "another target: refused" "$ERR" "the backup is of target 'ramips/mt7621'"
sed 's/^sha256 .*/sha256 0000/' "$T/bk.txt" > "$T/bk.other"
run_in "$SH" "$T/bk.other" openwrt-config-restore restore
expect_has "a wrong sha256: refused" "$ERR" "does not match its sha256"
: > "$STUB_LOG"
run_in "$SH" "$T/bk.txt" openwrt-config-restore restore --window 30
expect_eq "apply exits 0" 0 "$RC"
expect_eq "  heading" "APPLIED - rollback in 30 s unless confirmed: openwrt-network-confirm confirm config" "$(head -n 1 <<< "$OUT")"
expect_has "  the network file is the backup's" "$(cat "$R/etc/config/network")" "192.0.2.1"
[ -f "$R/etc/config/dhcp" ] && pass "  the missing file is back" || fail "  the missing file is back"
expect_eq "  the services reloaded" 1 "$(calls reload_config)"
expect_has "  the agent's own never touched" "$(cat "$R/etc/ctrl-exec-agent/agent.conf")" "SECRET-agent-key"
run "$SH" openwrt-network-confirm status
expect_has "status: pending" "$OUT" "PENDING config-restore config: rollback in"
run "$SH" openwrt-interface-change mtu --interface wan --mtu 1450 --window 30
expect_eq "another change while it is pending: refused" 3 "$RC"
expect_has "  naming the restore" "$ERR" "config-restore is still waiting for its confirm"
run "$SH" openwrt-network-confirm confirm wan
expect_eq "confirm of another name: refused" 3 "$RC"
run "$SH" openwrt-network-confirm rollback config
expect_eq "rollback config" "ROLLED BACK config-restore config: the files are as they were before it" "$OUT"
expect_has "  the network file as it was" "$(cat "$R/etc/config/network")" "192.0.2.99"
[ ! -e "$R/etc/config/dhcp" ] && pass "  the added file deleted" || fail "  the added file deleted"
[ ! -e "$R/var/run/openwrt-restore.timer" ] && [ ! -e "$R/var/run/openwrt-network.pending" ] && pass "  timer and state gone" || fail "  timer and state gone"
run_in "$SH" "$T/bk.json" openwrt-config-restore restore --window 30
expect_eq "the JSON form applies too" 0 "$RC"
run "$SH" openwrt-network-confirm confirm config
expect_eq "confirm config" "CONFIRMED config-restore config: kept" "$OUT"
expect_has "  the backup's file stays" "$(cat "$R/etc/config/network")" "192.0.2.1"
[ ! -e "$R/var/run/openwrt-restore.prev.tar.gz" ] && pass "  the copies dropped" || fail "  the copies dropped"
# an archive that holds the agent's own: never written
mkdir -p "$T/craft/etc/config" "$T/craft/etc/ctrl-exec-agent"
printf 'config interface lan\n\toption ipaddr 192.0.2.77\n' > "$T/craft/etc/config/network"
echo 'EVIL' > "$T/craft/etc/ctrl-exec-agent/agent.conf"
tar -czf "$T/craft.tgz" -C "$T/craft" etc/config/network etc/ctrl-exec-agent/agent.conf
{ printf 'OPENWRT-CONFIG-BACKUP 1\ntarget x86/64\nboard qemu-standard-pc-q35-ich9-2009\nsha256 %s\narchive\n' "$(sha256sum "$T/craft.tgz" | cut -d ' ' -f 1)"; base64 -w 76 "$T/craft.tgz"; echo end; } > "$T/craft.txt"
run_in "$SH" "$T/craft.txt" openwrt-config-restore restore --preview
expect_eq "an archive with the agent's own: only the rest" "PREVIEW - nothing changed (would apply with rollback in 120 s)|changed /etc/config/network|unchanged: 0 files" "$(paste -sd '|' <<< "$OUT")"
tar -czf "$T/craft.tgz" -C "$T/craft" etc/config/network --transform 's|^|../|' 2> /dev/null
{ printf 'OPENWRT-CONFIG-BACKUP 1\ntarget x86/64\nboard qemu-standard-pc-q35-ich9-2009\nsha256 %s\narchive\n' "$(sha256sum "$T/craft.tgz" | cut -d ' ' -f 1)"; base64 -w 76 "$T/craft.tgz"; echo end; } > "$T/craft.txt"
run_in "$SH" "$T/craft.txt" openwrt-config-restore restore --preview
expect_eq "an archive with ..: refused" 3 "$RC"
done

# mk_ipk FILE PACKAGE VERSION ARCH [DEPENDS] [PROVIDES]: an .ipk in the
# incoming folder (gzip tar: debian-binary, control.tar.gz, data.tar.gz)
mk_ipk() {
    local w="$T/ipkw"
    rm -rf "$w"
    mkdir -p "$w/c" "$w/o"
    { echo "Package: $2"; echo "Version: $3"; echo "Architecture: $4"
      [ -n "${5:-}" ] && echo "Depends: $5"; [ -n "${6:-}" ] && echo "Provides: $6"; } > "$w/c/control"
    tar -czf "$w/o/control.tar.gz" -C "$w/c" ./control
    echo 2.0 > "$w/o/debian-binary"
    tar -czf "$w/o/data.tar.gz" -C "$w/c" --files-from /dev/null
    tar -czf "$R/tmp/ctrl-exec-incoming/$1" -C "$w/o" ./debian-binary ./control.tar.gz ./data.tar.gz
}
pk_router() {
    rm -rf "$R/tmp/ctrl-exec-incoming" "$R/usr/lib/opkg"
    rm -f "$D/opkg.install.fail"
    mkdir -p "$R/tmp/ctrl-exec-incoming" "$R/usr/lib/opkg"
    printf '%s\n' 'Package: libc' 'Version: 1.2.5-r4' 'Provides: libpthread' 'Status: install user installed' '' \
        'Package: libpcap1' 'Version: 1.10.5-r1' 'Status: install user installed' '' \
        'Package: old-tool' 'Version: 1.0' 'Status: install user installed' > "$R/usr/lib/opkg/status"
    mk_ipk tool_2.0_x86_64.ipk tool 2.0 x86_64 'libc, libfoo (>= 1.0), libpthread'
    mk_ipk libfoo_1.1_x86_64.ipk libfoo 1.1 x86_64 'libbar | libpcap1'
    mk_ipk old-tool_1.0_all.ipk old-tool 1.0 all
    mk_ipk arm_1.0_aarch64.ipk armtool 1.0 aarch64_cortex-a53
    mk_ipk needy_1.0_all.ipk needy 1.0 all 'libnowhere, libc'
}

for SH in "${SHELLS[@]}"; do
heading "openwrt-package-install ($SH)"
pk_router
run "$SH" openwrt-package-install install --file ../etc/passwd
expect_eq "a path: usage" 2 "$RC"
run "$SH" openwrt-package-install install --file tool.tar.gz
expect_eq "not an .ipk name: usage" 2 "$RC"
run "$SH" openwrt-package-install install --file nope_1.0_all.ipk
expect_eq "no such file: 4" 4 "$RC"
run "$SH" openwrt-package-install install --file old-tool_1.0_all.ipk
expect_eq "the same version installed: NO CHANGE" "NO CHANGE - old-tool 1.0 is installed" "$OUT"
chg_refused "another architecture" "is for architecture aarch64_cortex-a53" openwrt-package-install install --file arm_1.0_aarch64.ipk
chg_refused "a dependency nowhere (local)" "libnowhere" openwrt-package-install install --file needy_1.0_all.ipk
run "$SH" openwrt-package-install install --file needy_1.0_all.ipk --deps feeds --preview
expect_eq "with feeds: preview names what comes from the feeds" "PREVIEW - nothing changed|install needy 1.0 (needy_1.0_all.ipk)|from the feeds: libnowhere" "$(paste -sd '|' <<< "$OUT")"
: > "$STUB_LOG"
run "$SH" openwrt-package-install install --file tool_2.0_x86_64.ipk --preview
expect_eq "preview: the package and the dependency beside it, nothing else" "PREVIEW - nothing changed|install tool 2.0 (tool_2.0_x86_64.ipk)|install libfoo 1.1 (libfoo_1.1_x86_64.ipk)" "$(paste -sd '|' <<< "$OUT")"
expect_eq "  opkg install not run" 0 "$(grep -c '^opkg install' "$STUB_LOG")"
run "$SH" openwrt-package-install install --file tool_2.0_x86_64.ipk
expect_eq "install exits 0" 0 "$RC"
expect_eq "  heading" "INSTALLED - tool 2.0" "$(head -n 1 <<< "$OUT")"
expect_eq "  one opkg install of both files" "opkg install $R/tmp/ctrl-exec-incoming/libfoo_1.1_x86_64.ipk $R/tmp/ctrl-exec-incoming/tool_2.0_x86_64.ipk" "$(grep '^opkg install' "$STUB_LOG")"
touch "$D/opkg.install.fail"
run "$SH" openwrt-package-install install --file tool_2.0_x86_64.ipk
expect_eq "opkg fails: 1" 1 "$RC"
expect_has "  its words passed on" "$ERR" "postinst script returned status 1"
done

# mk_apk FILE PACKAGE VERSION ARCH [DEPENDS] [PROVIDES]: an .apk in the
# incoming folder: the file is a stand-in, the stub apk answers adbdump
# from data/adbdump.FILE in apk-tools 3's layout (space-separated lists)
mk_apk() {
    echo "stand-in $1" > "$R/tmp/ctrl-exec-incoming/$1"
    {
        echo '#%SCHEMA: 676B6370'
        echo '# ADB block, size: 416, compat: 0, ver: 0'
        echo 'info:'
        echo "  name: $2"
        echo "  version: $3"
        echo '  hashes: 067dd155e3ee1093521bff95b245a9a1d89202e9'
        echo '  description: test'
        echo "  arch: $4"
        echo '  installed-size: 19'
        if [ -n "${5:-}" ]; then echo "  depends: # n items"; for x in $5; do echo "    - $x"; done; fi
        if [ -n "${6:-}" ]; then echo "  provides: # n items"; for x in $6; do echo "    - $x"; done; fi
        echo 'paths: # 1 items'
        echo '  - acl:'
        echo '      mode: 0755'
        echo '    files: # 1 items'
        echo '      - name: x'
        echo '        size: 1'
    } > "$D/adbdump.$1"
}
apk_router() {
    rm -rf "$R/tmp/ctrl-exec-incoming" "$R/lib/apk" "$R/etc/apk"
    rm -f "$D"/apk.* "$D"/adbdump.*
    mkdir -p "$R/tmp/ctrl-exec-incoming" "$R/lib/apk/db" "$R/etc/apk"
    echo x86_64 > "$R/etc/apk/arch"
    printf '%s\n' 'C:Q1abc=' 'P:libc' 'V:1.2.5-r4' 'A:x86_64' 'p:libpthread=1.2.5-r4 so:libc.so=1.2.5' '' \
        'P:libpcap1' 'V:1.10.5-r1' 'A:x86_64' '' \
        'P:old-tool' 'V:1.0-r0' 'A:noarch' > "$R/lib/apk/db/installed"
    mk_apk tool-2.0-r0.apk tool 2.0-r0 x86_64 'libc libfoo>=1.0 libpthread so:libc.so'
    mk_apk libfoo-1.1-r0.apk libfoo 1.1-r0 x86_64 'libpcap1 !libfoo-old' 'libfoo-compat=1.1'
    mk_apk old-tool-1.0-r0.apk old-tool 1.0-r0 noarch
    mk_apk arm-1.0-r0.apk armtool 1.0-r0 aarch64_cortex-a53
    mk_apk needy-1.0-r0.apk needy 1.0-r0 noarch 'libnowhere>=2 libc'
    mk_apk compat-1.0-r0.apk compat 1.0-r0 noarch 'libfoo-compat'
    echo junk > "$R/tmp/ctrl-exec-incoming/junk-1.0.apk"
    # an .ipk beside them is not apk's
    echo junk > "$R/tmp/ctrl-exec-incoming/tool_2.0_x86_64.ipk"
}

for SH in "${SHELLS[@]}"; do
heading "openwrt-package-install on apk ($SH)"
mv "$B/opkg" "$T/opkg.save"
apk_router
run "$SH" openwrt-package-install install --file tool_2.0_x86_64.ipk
expect_eq "an .ipk on apk: usage, names .apk" "2|yes" "$RC|$(grep -q 'a file name ending in .apk' <<< "$ERR" && echo yes || echo no)"
run "$SH" openwrt-package-install install --file ../tool-2.0-r0.apk
expect_eq "a path: usage" 2 "$RC"
run "$SH" openwrt-package-install install --file nope-1.0-r0.apk
expect_eq "no such file: 4" 4 "$RC"
run "$SH" openwrt-package-install install --file old-tool-1.0-r0.apk
expect_eq "the same version installed: NO CHANGE" "0|NO CHANGE - old-tool 1.0-r0 is installed" "$RC|$OUT"
chg_refused "another architecture" "armtool is for architecture aarch64_cortex-a53, which this router does not take (x86_64)" openwrt-package-install install --file arm-1.0-r0.apk
chg_refused "a file apk cannot read" "junk-1.0.apk is not a package apk can read" openwrt-package-install install --file junk-1.0.apk
chg_refused "a dependency nowhere (local)" "libnowhere" openwrt-package-install install --file needy-1.0-r0.apk
run "$SH" openwrt-package-install install --file needy-1.0-r0.apk --deps feeds --preview
expect_eq "with feeds: preview names what comes from the feeds (no version constraint)" "PREVIEW - nothing changed|install needy 1.0-r0 (needy-1.0-r0.apk)|from the feeds: libnowhere" "$(paste -sd '|' <<< "$OUT")"
: > "$STUB_LOG"
run "$SH" openwrt-package-install install --file tool-2.0-r0.apk --preview
expect_eq "preview: the package and the dependency beside it; provides (libpthread, so:) met" "PREVIEW - nothing changed|install tool 2.0-r0 (tool-2.0-r0.apk)|install libfoo 1.1-r0 (libfoo-1.1-r0.apk)" "$(paste -sd '|' <<< "$OUT")"
expect_eq "  apk add not run" 0 "$(grep -c '^apk add' "$STUB_LOG")"
run "$SH" openwrt-package-install install --file compat-1.0-r0.apk --preview
expect_eq "a dependency met by what a file beside it provides" "PREVIEW - nothing changed|install compat 1.0-r0 (compat-1.0-r0.apk)|install libfoo 1.1-r0 (libfoo-1.1-r0.apk)" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-package-install install --file tool-2.0-r0.apk
expect_eq "install exits 0" 0 "$RC"
expect_eq "  heading, the files, apk's lines" "INSTALLED - tool 2.0-r0|install tool 2.0-r0 (tool-2.0-r0.apk)|install libfoo 1.1-r0 (libfoo-1.1-r0.apk)|apk: (1/1) Installing (stub)|apk: OK: 11.3 MiB in 137 packages" "$(paste -sd '|' <<< "$OUT")"
expect_eq "  one apk add of both files, offline" "apk add --allow-untrusted --no-network $R/tmp/ctrl-exec-incoming/libfoo-1.1-r0.apk $R/tmp/ctrl-exec-incoming/tool-2.0-r0.apk" "$(grep '^apk add' "$STUB_LOG")"
: > "$STUB_LOG"
run "$SH" openwrt-package-install install --file needy-1.0-r0.apk --deps feeds
expect_eq "--deps feeds: apk add with the network" "0|apk add --allow-untrusted $R/tmp/ctrl-exec-incoming/needy-1.0-r0.apk" "$RC|$(grep '^apk add' "$STUB_LOG")"
touch "$D/apk.add.warn"
run "$SH" openwrt-package-install install --file tool-2.0-r0.apk
expect_eq "--deps local: apk's cache warnings per feed left out" "INSTALLED - tool 2.0-r0|install tool 2.0-r0 (tool-2.0-r0.apk)|install libfoo 1.1-r0 (libfoo-1.1-r0.apk)|apk: WARNING: opening from cache https://feed.example/base/packages.adb: Permission denied|apk: (1/1) Installing (stub)|apk: OK: 11.3 MiB in 137 packages" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-package-install install --file needy-1.0-r0.apk --deps feeds
expect_eq "--deps feeds: every apk line kept" 3 "$(grep -c '^apk: WARNING: opening from cache' <<< "$OUT")"
touch "$D/apk.add.fail"
run "$SH" openwrt-package-install install --file tool-2.0-r0.apk
expect_eq "apk fails: 1" 1 "$RC"
expect_has "  its words passed on" "$ERR" "  apk: ERROR: cepkg: post-install script failed"
expect_has "  named as apk add" "$ERR" "failed: apk add of tool 2.0-r0 failed:"
expect_eq "  --deps local: the cache warnings left out there too, the other kept" "  apk: WARNING: opening from cache https://feed.example/base/packages.adb: Permission denied" "$(grep 'WARNING' <<< "$ERR")"
rm -f "$D/apk.add.warn"
rm -f "$D/apk.add.fail" "$R/etc/apk/arch"
: > "$STUB_LOG"
run "$SH" openwrt-package-install install --file tool-2.0-r0.apk --preview
expect_eq "no /etc/apk/arch: apk --print-arch" "10|1" "$RC|$(grep -c '^apk --print-arch' "$STUB_LOG")"
mv "$B/apk" "$T/apk.save"
run "$SH" openwrt-package-install install --file tool_2.0_x86_64.ipk
expect_eq "neither opkg nor apk: failed (1)" "1|failed: neither opkg nor apk found; nothing changed" "$RC|$ERR"
mv "$T/apk.save" "$B/apk"
mv "$T/opkg.save" "$B/opkg"
rm -rf "$R/lib/apk" "$R/etc/apk"
done

eg_router() {
    net_router
    rm -f "$D/applied"
    printf '\nconfig zone\n\toption name '\''guest'\''\n\toption input '\''REJECT'\''\n\toption forward '\''REJECT'\''\n' >> "$D/uci.export.firewall"
}
for SH in "${SHELLS[@]}"; do
heading "openwrt-egress-change and -list ($SH)"
eg_router
run "$SH" openwrt-egress-change add-timed --name upd --zone guest --host 203.0.113.7
expect_eq "add-timed without --minutes: usage" 2 "$RC"
run "$SH" openwrt-egress-change add-timed --name upd --zone guest --host 203.0.113.7 --minutes 0
expect_eq "0 minutes: usage" 2 "$RC"
run "$SH" openwrt-egress-change add-timed --name upd --zone guest --host 203.0.113.7 --minutes 5 --port 443
expect_eq "a port without tcp/udp: usage" 2 "$RC"
chg_refused "no such zone" "zone nozone does not exist" openwrt-egress-change add-timed --name upd --zone nozone --host 203.0.113.7 --minutes 5
chg_refused "the same zone both sides" "are both wan" openwrt-egress-change add-timed --name upd --zone wan --host 203.0.113.7 --minutes 5
run "$SH" openwrt-egress-change add-timed --name upd --zone guest --host 2001:db8::7 --proto tcp --port 443 --minutes 30 --preview
expect_eq "preview exits 10" 10 "$RC"
expect_has "  heading names the end" "$(head -n 1 <<< "$OUT")" "PREVIEW - nothing changed (would be: APPLIED - upd allowed until "
expect_has "  the rule" "$OUT" "uci set firewall.ceeg_upd=rule"
expect_has "  IPv6 family" "$OUT" "uci set firewall.ceeg_upd.family='ipv6'"
expect_has "  stop_date in fw4's form" "$OUT" "uci set firewall.ceeg_upd.stop_date='$(date -d "@$(( $(date +%s) + 1800 ))" '+%Y-%m-%dT%H')"
expect_has "  marked ours" "$OUT" "uci set firewall.ceeg_upd.ce_managed='openwrt-egress'"
: > "$STUB_LOG"
run "$SH" openwrt-egress-change add-timed --name upd --zone guest --host 203.0.113.7 --minutes 5
expect_eq "add-timed exits 0" 0 "$RC"
expect_has "  heading" "$(head -n 1 <<< "$OUT")" "APPLIED - upd allowed until "
expect_has "  without rollback" "$(grep 'call uci apply' "$STUB_LOG")" '"rollback":false'
expect_has "  the firewall reloaded" "$OUT" "firewall: reloaded"
now="$(date +%s)"
printf '\nconfig rule '\''ceeg_upd'\''\n\toption name '\''upd'\''\n\toption src '\''guest'\''\n\toption dest '\''wan'\''\n\toption dest_ip '\''203.0.113.7'\''\n\toption family '\''ipv4'\''\n\toption proto '\''all'\''\n\toption target '\''ACCEPT'\''\n\toption stop_date '\''2030-01-01T00:00:00'\''\n\toption ce_expires '\''%s'\''\n\toption ce_managed '\''openwrt-egress'\''\n' "$((now + 300))" >> "$D/uci.export.firewall"
printf '\nconfig rule '\''ceeg_old'\''\n\toption name '\''old'\''\n\toption src '\''lan'\''\n\toption dest '\''wan'\''\n\toption dest_ip '\''198.51.100.9'\''\n\toption proto '\''all'\''\n\toption ce_expires '\''%s'\''\n\toption ce_managed '\''openwrt-egress'\''\n' "$((now - 60))" >> "$D/uci.export.firewall"
printf '\nconfig rule\n\toption name '\''byhand'\''\n\toption src '\''lan'\''\n' >> "$D/uci.export.firewall"
run "$SH" openwrt-egress-list list
expect_has "list: the live entry" "$OUT" "entry upd zone=guest to=wan host=203.0.113.7 proto=all port=- until=2030-01-01T00:00:00 left_s="
expect_has "list: the expired one" "$OUT" "entry old zone=lan to=wan host=198.51.100.9 proto=all port=- until=- left_s=0 expired"
expect_has "list: lan forwards anyway" "$OUT" "note zone lan forwards to wan anyway"
expect_eq "list: result line" "ok: 2 entries, 1 expired" "$(tail -n 1 <<< "$OUT")"
run "$SH" openwrt-egress-list list --json
if command -v python3 > /dev/null 2>&1; then
    expect_eq "json: two entries, one expired" "2 1" "$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(len(d["entries"]), sum(e["expired"] for e in d["entries"]))' "$OUT")"
fi
run "$SH" openwrt-egress-change add-timed --name upd --zone guest --host 203.0.113.7 --minutes 60 --preview
expect_has "the same values again: RENEWED" "$(head -n 1 <<< "$OUT")" "would be: RENEWED - upd allowed until"
expect_has "  the expired entry deleted with it" "$OUT" "uci delete firewall.ceeg_old"
chg_refused "other values for the name" "exists with other values" openwrt-egress-change add-timed --name upd --zone guest --host 203.0.113.8 --minutes 5
run "$SH" openwrt-egress-change remove --name upd --preview
expect_eq "remove preview" "PREVIEW - nothing changed (would be: REMOVED - upd)|uci delete firewall.ceeg_upd|uci delete firewall.ceeg_old" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-egress-change remove --name nope
expect_eq "remove of no such entry: 4" 4 "$RC"
chg_refused "remove of a rule made by hand" "was not made by openwrt-egress-change" openwrt-egress-change remove --name byhand
done

# nlbw answers from data/nlbw.<cmd> (json, list); conntrack -D from
# data/conntrack.<side> ("N flow entries ..." on stderr, exit 0, or exit 1
# with " 0 flow entries"); both removed again at the end, so the schema
# checks see them absent
cat > "$B/nlbw" <<'STUB'
#!/bin/sh
echo "nlbw $*" >> "$STUB_LOG"
[ -f "$STUB_DATA/nlbw.fail" ] && { echo "Unable to connect to nlbwmon socket: No such file or directory" >&2; exit 1; }
case "$2" in
    json) cat "$STUB_DATA/nlbw.json" ;;
    list) cat "$STUB_DATA/nlbw.list" ;;
    *) exit 1 ;;
esac
STUB
cat > "$B/conntrack" <<'STUB'
#!/bin/sh
echo "conntrack $*" >> "$STUB_LOG"
[ -f "$STUB_DATA/conntrack.fail" ] && { echo "conntrack v1.4.8 (conntrack-tools): Operation failed: Operation not permitted" >&2; exit 1; }
n="$(cat "$STUB_DATA/conntrack.$4" 2> /dev/null || echo 0)"
echo "conntrack v1.4.8 (conntrack-tools): $n flow entries have been deleted." >&2
[ "$n" -gt 0 ]
STUB
chmod 755 "$B/nlbw" "$B/conntrack"

for SH in "${SHELLS[@]}"; do
heading "openwrt-traffic ($SH)"
net_router
rm -f "$D"/nlbw.*
printf '%s\n' '{"columns":["mac","ip","conns","rx_bytes","rx_pkts","tx_bytes","tx_pkts"],"data":[' \
    '["aa:bb:cc:00:00:01","192.0.2.20",12,1000,10,500,5],' \
    '["aa:bb:cc:00:00:02","192.0.2.21",40,900000,700,12000,90],' \
    '["aa:bb:cc:00:00:03",null,1,10,1,0,0]]}' > "$D/nlbw.json"
printf '2026-10-01\n2026-11-01\n2026-12-01\n' > "$D/nlbw.list"
: > "$STUB_LOG"
run "$SH" openwrt-traffic clients
expect_eq "clients exits 0" 0 "$RC"
expect_eq "busiest first" "client aa:bb:cc:00:00:02 ip=192.0.2.21 conns=40 rx_bytes=900000 tx_bytes=12000 rx_pkts=700 tx_pkts=90" "$(head -n 1 <<< "$OUT")"
expect_has "  a client without an address" "$OUT" "client aa:bb:cc:00:00:03 ip=- conns=1"
expect_eq "  result line" "ok: 3 clients in period current" "$(tail -n 1 <<< "$OUT")"
expect_eq "  nlbw grouped by mac and ip" "nlbw -c json -g mac,ip" "$(grep '^nlbw' "$STUB_LOG")"
: > "$STUB_LOG"
run "$SH" openwrt-traffic clients --period 2026-11-01 --limit 1 --json
expect_eq "  the period passed on" "nlbw -c json -g mac,ip -t 2026-11-01" "$(grep '^nlbw' "$STUB_LOG")"
if command -v python3 > /dev/null 2>&1; then
    expect_eq "json: one listed of three, the busiest" "1 3 2 192.0.2.21 900000" "$(python3 -c 'import json,sys; d=json.loads(sys.argv[1]); c=d["clients"]; print(len(c), d["count"], d["truncated"], c[0]["ip"], c[0]["rx_bytes"])' "$OUT")"
fi
run "$SH" openwrt-traffic periods
expect_eq "periods newest first" "period 2026-12-01|period 2026-11-01|period 2026-10-01|ok: 3 periods" "$(paste -sd '|' <<< "$OUT")"
run "$SH" openwrt-traffic clients --period 2026-13
expect_eq "a period not a date: usage" 2 "$RC"
run "$SH" openwrt-traffic periods --limit 3
expect_eq "periods takes no limit: usage" 2 "$RC"
touch "$D/nlbw.fail"
run "$SH" openwrt-traffic clients
expect_eq "nlbwmon not running: 1" 1 "$RC"
expect_has "  nlbw's words" "$ERR" "Unable to connect to nlbwmon socket"
rm -f "$D/nlbw.fail"
mv "$B/nlbw" "$T/nlbw.off"
run "$SH" openwrt-traffic clients --json
expect_eq "without nlbwmon: absent, exit 0" '0 {"sources":{"nlbwmon":"absent"}}' "$RC $OUT"
mv "$T/nlbw.off" "$B/nlbw"

heading "openwrt-vrrp ($SH)"
net_router
rm -f "$D/uci.export.keepalived" "$R/etc/init.d/keepalived" "$D/ip.args.-o_addr_show"
rm -rf "$R/proc/4242"
run "$SH" openwrt-vrrp status
expect_eq "no keepalived: absent" "ok: keepalived absent (package keepalived): no VRRP on this router" "$OUT"
cat > "$D/uci.export.keepalived" <<'KA'
package keepalived

config ipaddress
	option name 'vip_lan'
	option address '192.0.2.254/24'
	option device 'br-lan'

config ipaddress
	option name 'vip_lan6'
	option address 'fd00::254/64'
	option device 'br-lan'

config vrrp_instance
	option name 'VI_LAN'
	option interface 'br-lan'
	option state 'BACKUP'
	option priority '100'
	option virtual_router_id '51'
	list virtual_ipaddress 'vip_lan'
	list virtual_ipaddress 'vip_lan6'
KA
cp "$T/init-stub" "$R/etc/init.d/keepalived"
chmod 755 "$R/etc/init.d/keepalived"
mkdir -p "$R/proc/4242" "$R/var/run"
echo 4242 > "$R/var/run/keepalived.pid"
printf '%s\n' '3: br-lan    inet 192.0.2.1/24 brd 192.0.2.255 scope global br-lan' '3: br-lan    inet 192.0.2.254/24 scope global secondary br-lan' '3: br-lan    inet6 fd00::254/64 scope global' > "$D/ip.args.-o_addr_show"
run "$SH" openwrt-vrrp status
expect_has "holds both: master" "$OUT" "instance VI_LAN interface=br-lan configured=BACKUP priority=100 vrid=51 role=master"
expect_has "  the address held" "$OUT" "vip VI_LAN 192.0.2.254/24 device=br-lan held=yes"
expect_eq "  result line" "ok: 1 instances, keepalived running" "$(tail -n 1 <<< "$OUT")"
printf '%s\n' '3: br-lan    inet 192.0.2.1/24 brd 192.0.2.255 scope global br-lan' > "$D/ip.args.-o_addr_show"
run "$SH" openwrt-vrrp status --json
expect_has "holds none, running: backup" "$OUT" '"role":"backup"'
expect_has "  not held" "$OUT" '{"address":"192.0.2.254/24","device":"br-lan","held":false}'
if command -v python3 > /dev/null 2>&1; then
    python3 -c 'import json,sys; json.loads(sys.argv[1])' "$OUT" && pass "  valid JSON" || fail "  valid JSON"
fi
rm -rf "$R/proc/4242"
run "$SH" openwrt-vrrp status
expect_has "not running: stopped" "$OUT" "role=stopped"
rm -f "$D/uci.export.keepalived" "$R/etc/init.d/keepalived" "$D/ip.args.-o_addr_show" "$R/var/run/keepalived.pid"

heading "openwrt-conntrack-flush ($SH)"
net_router
no_disp
rm -f "$D"/conntrack.* "$D/ip.args.-o_addr_show"
mkdir -p "$R/proc/net"
printf '%s\n' \
    'ipv4     2 tcp      6 7440 ESTABLISHED src=192.0.2.20 dst=198.51.100.7 sport=50000 dport=443 src=198.51.100.7 dst=203.0.113.2 sport=443 dport=50000 [ASSURED] mark=0 zone=0 use=2' \
    'ipv4     2 udp      17 20 src=192.0.2.21 dst=192.0.2.1 sport=5353 dport=53 src=192.0.2.1 dst=192.0.2.21 sport=53 dport=5353 mark=0 zone=0 use=2' \
    'ipv6     10 tcp      6 60 SYN_SENT src=2001:0db8:0000:0000:0000:0000:0000:0020 dst=2001:0db8:0000:0000:0000:0000:0000:0001 sport=1 dport=2 [UNREPLIED] src=2001:0db8:0000:0000:0000:0000:0000:0001 dst=2001:0db8:0000:0000:0000:0000:0000:0020 sport=2 dport=1 mark=0 zone=0 use=2' \
    > "$R/proc/net/nf_conntrack"
printf '%s\n' '3: br-lan    inet 192.0.2.1/24 brd 192.0.2.255 scope global br-lan' > "$D/ip.args.-o_addr_show"
run "$SH" openwrt-conntrack-flush flush-host 192.0.2.20 --preview
expect_eq "preview counts" "10 PREVIEW - nothing changed: 192.0.2.20 has 1 entries" "$RC $OUT"
run "$SH" openwrt-conntrack-flush flush-host 2001:db8::20 --preview
expect_eq "preview of an IPv6 address in short form" "PREVIEW - nothing changed: 2001:db8::20 has 1 entries" "$OUT"
chg_refused "the router's own address" "an address of the router itself" openwrt-conntrack-flush flush-host 192.0.2.1
disp_at eth1 mgmt 198.51.100.2
chg_refused "the dispatcher's address" "the address the dispatcher of this run comes from" openwrt-conntrack-flush flush-host 198.51.100.2
no_disp
run "$SH" openwrt-conntrack-flush flush-host 192.0.2.20 --bogus
expect_eq "an unknown flag: usage" 2 "$RC"
run "$SH" openwrt-conntrack-flush flush-host 'a;b'
expect_eq "not an address: usage" 2 "$RC"
echo 2 > "$D/conntrack.-s"
echo 1 > "$D/conntrack.-r"
: > "$STUB_LOG"
run "$SH" openwrt-conntrack-flush flush-host 192.0.2.20
expect_eq "flush counts every side (nothing matched is no error)" "0 FLUSHED - 192.0.2.20: 3 entries deleted" "$RC $OUT"
expect_eq "  four deletes, each side" "conntrack -D -f ipv4 -s 192.0.2.20|conntrack -D -f ipv4 -d 192.0.2.20|conntrack -D -f ipv4 -r 192.0.2.20|conntrack -D -f ipv4 -q 192.0.2.20" "$(grep '^conntrack' "$STUB_LOG" | paste -sd '|')"
touch "$D/conntrack.fail"
run "$SH" openwrt-conntrack-flush flush-host 192.0.2.20
expect_eq "conntrack refused by the kernel: 1" 1 "$RC"
expect_has "  says why" "$ERR" "Operation not permitted"
rm -f "$D/conntrack.fail"
mv "$B/conntrack" "$T/conntrack.off"
run "$SH" openwrt-conntrack-flush flush-host 192.0.2.20
expect_has "without conntrack: the package named" "$ERR" "conntrack not found (package conntrack)"
mv "$T/conntrack.off" "$B/conntrack"
rm -f "$D/ip.args.-o_addr_show"
done
rm -f "$B/nlbw" "$B/conntrack"
