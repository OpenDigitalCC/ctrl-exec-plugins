#!/bin/sh
# shellcheck disable=SC2015,SC2034  # A && pass || fail is intended
# Runs INSIDE an OpenWrt rootfs container (busybox ash), from
# test/container-check.sh:  container-network.sh <script-dir>
# The openwrt-network-* scripts against the image's real uci, ubusd and rpcd
# on a scratch network config: show, preview, refusals, add with rollback
# (let it roll back, confirm, roll back on request), remove, a pending apply
# from another session, rpcd gone. No procd here, so rpcd's config.change
# reaches no service: what is proved is the config side (staging, commit,
# snapshot, restore, confirm); netifd and the firewall reacting is the bench.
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
snap() { for c in network dhcp firewall; do uci -q export "$c"; done > "/tmp/snap.$1"; }
same() { snap now; cmp -s "/tmp/snap.$1" /tmp/snap.now && pass "$2" || fail "$2" "configs differ from $1"; }

# --- a router: lan on br-lan (eth0), mgmt on eth1, wan on eth2 ---------------
cat > /etc/config/network <<'EOF'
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
	option proto 'dhcp'

config interface 'wg0'
	option proto 'wireguard'
	option private_key 'SECRET-wg-private-key-value'
	list addresses '10.99.0.1/24'
EOF
# the devices, under the test-only prefix (this container has only lo)
export OWRT_ROOT=/tmp/fr
for d in lo eth0 eth1 eth2 br-lan; do mkdir -p "$OWRT_ROOT/sys/class/net/$d"; done
ln -s ../br-lan "$OWRT_ROOT/sys/class/net/eth0/master"
mkdir -p /var/run /var/lock "$OWRT_ROOT/var/run"
/sbin/ubusd &
sleep 1
/sbin/rpcd &
RPCD=$!
sleep 1
snap base

# --- show ------------------------------------------------------------------
r openwrt-network-show show --json
check "show exits 0" 0 "$RC"
check "show JSON parses (jsonfilter): lan device" br-lan "$(jsonfilter -s "$OUT" -e '@.config.network[@.name="lan"].options.device')"
check "show: a list stays a list" '10.99.0.1/24' "$(jsonfilter -s "$OUT" -e '@.config.network[@.name="wg0"].options.addresses[0]')"
check "show: anonymous section named as uci counts it" '@device[0]' "$(jsonfilter -s "$OUT" -e '@.config.network[@.type="device"].name')"
check "show: the WireGuard private key is named as left out" network.wg0.private_key "$(jsonfilter -s "$OUT" -e '@.left_out[0]')"
lacks "show: the private key value is not printed" "$OUT" SECRET-wg
check "show: firewall zones read" lan "$(jsonfilter -s "$OUT" -e '@.config.firewall[@.type="zone"].options.name' | head -n 1)"
r openwrt-network-show show
has "show (text by default): uci-like line" "$OUT" "network.lan.device='br-lan'"
has "show --text: secret named" "$OUT" "left out (secret): network.wg0.private_key"
lacks "show --text: no secret value" "$OUT" SECRET-wg

# --- preview and refusals -----------------------------------------------------
ADD="add --name vlan201 --device eth0.201 --address 203.0.113.1/24 --dhcp-start 100 --dhcp-limit 101 --forward wan"
# shellcheck disable=SC2086  # word splitting of $ADD is intended
r openwrt-network-add $ADD --preview
check "add --preview exits 10" 10 "$RC"
check "add --preview heading" "PREVIEW - nothing changed" "$(printf '%s\n' "$OUT" | head -n 1)"
has "add --preview shows the interface" "$OUT" "uci set network.vlan201.device='eth0.201'"
has "add --preview shows the forwarding" "$OUT" "uci set firewall.ce_vlan201_fwd_wan.dest='wan'"
same base "add --preview changed no config"
[ ! -e "$OWRT_ROOT/var/run/openwrt-network.pending" ] && pass "add --preview left no pending state" || fail "add --preview left no pending state"
r openwrt-network-add add --name vlan201 --device eth1 --address 203.0.113.1/24 --no-dhcp
check "add on eth1 (mgmt's device) refused" 3 "$RC"
has "refusal names the user of eth1" "$ERR" "device eth1 is used by network.mgmt"
r openwrt-network-add add --name vlan201 --device eth0 --address 203.0.113.1/24 --no-dhcp
check "add on eth0 (a bridge port) refused" 3 "$RC"
r openwrt-network-add add --name vlan201 --device eth0.201 --address 198.51.100.77/25 --no-dhcp
check "add overlapping mgmt's subnet refused" 3 "$RC"
has "overlap named" "$ERR" "overlaps network.mgmt (198.51.100.10/24)"
r openwrt-network-add add --name vlan201 --device eth0.201 --address 192.0.2.129/25 --no-dhcp
check "add overlapping lan (ipaddr + netmask) refused" 3 "$RC"
r openwrt-network-add add --name lan --device eth0.201 --address 203.0.113.1/24 --no-dhcp --zone vlan201
check "add with an existing name refused" 3 "$RC"
r openwrt-network-add add --name vlan201 --device eth0.201 --address 203.0.113.1/24 --no-dhcp --forward nosuch
check "add forwarding to a missing zone refused" 3 "$RC"
r openwrt-network-add add --name vlan201 --device eth9.201 --address 203.0.113.1/24 --no-dhcp
check "add on a missing NIC refused" 3 "$RC"
same base "no refusal changed a config"

# --- add, no confirm: rpcd rolls back -----------------------------------------
# shellcheck disable=SC2086
r openwrt-network-add $ADD --window 10
check "add exits 0" 0 "$RC"
check "add heading" "APPLIED - rollback in 10 s unless confirmed: openwrt-network-confirm confirm vlan201" "$(printf '%s\n' "$OUT" | head -n 1)"
check "network.vlan201 committed" interface "$(uci -q get network.vlan201)"
check "marker set" openwrt-network "$(uci -q get network.vlan201.ce_managed)"
check "dhcp.vlan201 committed" 100 "$(uci -q get dhcp.vlan201.start)"
check "zone committed" vlan201 "$(uci -q get firewall.ce_vlan201_zone.name)"
check "forwarding to wan committed" wan "$(uci -q get firewall.ce_vlan201_fwd_wan.dest)"
check "no forwarding into the new zone" "" "$(uci show firewall | grep "dest='vlan201'")"
fwc="$(fw4 check 2>&1)"
lacks "fw4 has no warning about our sections" "$fwc" "ce_vlan201"
r openwrt-network-confirm status
has "status: pending" "$OUT" "PENDING add vlan201: rollback in"
r openwrt-network-add add --name vlan202 --device eth0.202 --address 203.0.113.129/25 --no-dhcp
check "a second add while one is pending is refused" 3 "$RC"
has "the refusal names the pending change" "$ERR" "add vlan201 is still waiting for its confirm"
r openwrt-network-confirm confirm vlan202
check "confirm for another name refused" 3 "$RC"
sleep 13
same base "no confirm: after the window the configs are as before (byte for byte)"
r openwrt-network-confirm status
has "status after the window: rolled back" "$OUT" "was rolled back"
r openwrt-network-confirm confirm vlan201
check "a late confirm exits 1" 1 "$RC"
has "a late confirm says rolled back" "$OUT" "ROLLED BACK add vlan201: too late"

# --- add, confirm in time ------------------------------------------------------
# shellcheck disable=SC2086
r openwrt-network-add $ADD --window 10
check "add again exits 0" 0 "$RC"
snap added
r openwrt-network-confirm confirm vlan201
check "confirm exits 0" 0 "$RC"
check "confirm says so" "CONFIRMED add vlan201: kept" "$(printf '%s\n' "$OUT" | head -n 1)"
has "  then the firewall line (fw4 cannot load here)" "$OUT" "firewall: "
sleep 12
same added "confirmed: the change is still there after the window"
r openwrt-network-confirm status
check "status after confirm" "NONE pending" "$OUT"
r openwrt-network-confirm confirm vlan201
check "confirm with nothing pending exits 1" 1 "$RC"

# --- remove ---------------------------------------------------------------
r openwrt-network-remove remove --name vlan201 --preview
check "remove --preview exits 10" 10 "$RC"
has "remove --preview heading" "$OUT" "PREVIEW - nothing changed"
has "remove --preview deletes the forwarding" "$OUT" "uci delete firewall.ce_vlan201_fwd_wan"
same added "remove --preview changed nothing"
r openwrt-network-remove remove --name lan
check "removing a hand-made network refused" 3 "$RC"
has "the refusal says why" "$ERR" "not added by openwrt-network-add"
r openwrt-network-remove remove --name mgmt --preview
check "even a preview of removing mgmt is refused" 3 "$RC"
r openwrt-network-remove remove --name vlan201 --window 30
check "remove exits 0" 0 "$RC"
check "network.vlan201 gone" "" "$(uci -q get network.vlan201)"
r openwrt-network-confirm rollback vlan201
check "rollback on request exits 0" 0 "$RC"
has "rollback says so" "$OUT" "ROLLED BACK remove vlan201"
same added "rollback on request: the network is back as it was"
r openwrt-network-remove remove --name vlan201 --window 10
check "remove again exits 0" 0 "$RC"
r openwrt-network-confirm confirm vlan201
check "confirm the remove" "CONFIRMED remove vlan201: kept" "$(printf '%s\n' "$OUT" | head -n 1)"
sleep 12
same base "add then remove, both confirmed: configs as at the start"

# --- another tool's apply pending (LuCI's way) ---------------------------------
S="$(ubus call session create '{"timeout":120}')"
SID="$(jsonfilter -s "$S" -e '@.ubus_rpc_session')"
ubus call session grant "{\"ubus_rpc_session\":\"$SID\",\"scope\":\"uci\",\"objects\":[[\"network\",\"write\"]]}" > /dev/null
ubus call uci set "{\"ubus_rpc_session\":\"$SID\",\"config\":\"network\",\"section\":\"lan\",\"values\":{\"mtu\":\"1400\"}}" > /dev/null
ubus call uci apply "{\"ubus_rpc_session\":\"$SID\",\"rollback\":true,\"timeout\":60}"
# shellcheck disable=SC2086
r openwrt-network-add $ADD
check "add while another tool's apply is pending is refused" 3 "$RC"
has "the refusal names it" "$ERR" "another apply with rollback is pending"
r openwrt-network-confirm status
has "status: someone else's" "$OUT" "from another tool"
r openwrt-network-confirm confirm vlan201
check "our confirm leaves another tool's apply alone" 3 "$RC"
ubus call uci rollback "{\"ubus_rpc_session\":\"$SID\"}"
same base "the other tool's change rolled back by itself"

# --- rpcd's known gap: a plain apply in the window disarms the rollback ---------
# shellcheck disable=SC2086
r openwrt-network-add $ADD --window 10
S="$(ubus call session create '{"timeout":120}')"
SID="$(jsonfilter -s "$S" -e '@.ubus_rpc_session')"
ubus call uci apply "{\"ubus_rpc_session\":\"$SID\"}" > /dev/null 2>&1
sleep 12
if [ "$(uci -q get network.vlan201)" = interface ]; then
    info "rpcd: an apply without rollback by another session inside the window purged the snapshot: the change stayed (documented in README, Limitations)"
else
    info "rpcd: the rollback survived an apply without rollback in the window"
fi
r openwrt-network-confirm confirm vlan201
has "confirm reports a change rpcd no longer tracks as KEPT or ROLLED BACK" "$OUT$ERR" "vlan201"
r openwrt-network-remove remove --name vlan201 --window 10 > /dev/null
r openwrt-network-confirm confirm vlan201 > /dev/null
same base "cleaned up"

# --- rpcd not running: nothing changes -------------------------------------------
kill "$RPCD"
sleep 1
# shellcheck disable=SC2086
r openwrt-network-add $ADD
check "add without rpcd fails (exit 1)" 1 "$RC"
has "and says nothing changed" "$ERR" "nothing changed"
same base "add without rpcd changed no config"
[ ! -e "$OWRT_ROOT/var/run/openwrt-network.pending" ] && pass "add without rpcd left no pending state" || fail "add without rpcd left no pending state"
