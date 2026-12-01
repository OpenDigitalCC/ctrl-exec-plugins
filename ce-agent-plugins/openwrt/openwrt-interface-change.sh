#!/bin/sh
# openwrt-interface-change - set the MTU, the address or the MAC of one
# logical interface, applied with rollback.
#
#   openwrt-interface-change.sh mtu --interface NAME --mtu N [--window SECONDS] [--preview]
#   openwrt-interface-change.sh address --interface NAME (--static A.B.C.D/P [--gateway A.B.C.D] | --dhcp)
#       [--window SECONDS] [--preview]
#   openwrt-interface-change.sh mac --interface NAME (--mac MAC | --reset) [--window SECONDS] [--preview]
#
# mtu      network.NAME.mtu = N (68-9000).
# address  --static: proto static, ipaddr A.B.C.D, netmask from /P (8-30),
#          gateway (it must lie in the new subnet) or none; --dhcp: proto
#          dhcp, and ipaddr, netmask and gateway deleted. Only an interface
#          whose proto is static or dhcp (never loopback, WireGuard, PPPoE).
#          A static address that overlaps another network of the router is
#          refused.
# mac      the MAC of the interface's device (the wan-mac case: --interface
#          wan): set on the device's own `config device` section when there
#          is one, else on a section this script makes, network.cemac_NAME
#          (type device, name the device). --reset deletes the MAC set
#          (cemac_NAME, the device section's macaddr, the interface's legacy
#          macaddr option) so the device's own MAC is used. A unicast MAC
#          only. Not for a bridge's member port: the interface's device.
# A value that is there already is "NO CHANGE" (exit 0).
#
# Apply: each change can cut the router off from its dispatcher, so each is
# applied with rpcd's rollback: "APPLIED - rollback in N s unless
# confirmed", and openwrt-network-confirm confirm NAME keeps it. The rule
# for the interface the dispatcher arrives on: the run's context names the
# dispatcher's address, and the interface on the device the router reaches
# it by is the dispatcher's. A change to that interface, or to any when it
# cannot be told (no context: run by hand), is refused unless --window is
# given: the caller states the window, and must be able to reach the router
# afterwards to confirm (at the new address, after an address change), or
# the change rolls back. --window SECONDS 10-600 (default 60 elsewhere).
# --preview prints the uci changes under "PREVIEW - nothing changed" and
# exits 10; the checks run first.
#
# Refused (exit 3, nothing changed): the dispatcher's interface (or an
# unknown one) without --window; address of an interface that is not static
# or dhcp; an overlapping or invalid static address; a multicast MAC; an
# apply with rollback pending. Not found (exit 4): no interface NAME, or
# (mac) no device to set it on.
#
# Output (stdout): a heading line, then the changes as uci commands.
# Needs root (rpcd sessions and uci writes over ubus).
# Exit: 0 applied pending confirm (or no change); 1 failed, nothing
#       changed; 2 usage; 3 refused; 4 not found; 10 preview.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /var/run; leave it unset.
# shellcheck disable=SC2015  # A && B || bad: bad exits, so it is if-then-else here
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-interface-change.sh mtu --interface NAME --mtu N [--window SECONDS] [--preview]" >&2
    echo "       openwrt-interface-change.sh address --interface NAME (--static A.B.C.D/P [--gateway A.B.C.D] | --dhcp) [--window SECONDS] [--preview]" >&2
    echo "       openwrt-interface-change.sh mac --interface NAME (--mac MAC | --reset) [--window SECONDS] [--preview]" >&2
    exit 2
}
bad() { echo "openwrt-interface-change: $1" >&2; usage; }

sub="${1:-}"
case "$sub" in
    mtu|address|mac) shift ;;
    *) usage ;;
esac
ctx_read
exec 0< /dev/null
iface='' mtu='' static='' gw='' dhcp=0 mac='' reset=0 window=60 wset=0 preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --dhcp) dhcp=1; shift; continue ;;
        --reset) reset=1; shift; continue ;;
        --interface|--mtu|--static|--gateway|--mac|--window) [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    v="$2"
    case "$1" in
        --interface) name_ok "$v" || cename_ok "$v" || bad "--interface: a-z first, then a-z 0-9 _, at most 20"; iface="$v" ;;
        --mtu) num_ok "$v" 68 9000 || bad "--mtu: 68-9000"; mtu="$v" ;;
        --static)
            case "$v" in */*) ;; *) bad "--static: A.B.C.D/P" ;; esac
            ip4_ok "${v%/*}" && num_ok "${v#*/}" 8 30 || bad "--static: A.B.C.D/P, P 8-30"
            static="$v" ;;
        --gateway) ip4_ok "$v" || bad "--gateway: an IPv4 address"; gw="$v" ;;
        --mac) mac_ok "$v" || bad "--mac: six pairs of hex digits joined by :"; mac="$(echo "$v" | tr 'A-F' 'a-f')" ;;
        --window) window_ok "$v" || bad "--window: seconds, 10-600"; window="$v"; wset=1 ;;
    esac
    shift 2
done
[ -n "$iface" ] || bad "--interface is required"
case "$sub" in
    mtu) [ -n "$mtu" ] && [ -z "$static$gw$mac" ] && [ "$dhcp$reset" = 00 ] || bad "mtu takes --interface and --mtu" ;;
    address)
        [ -z "$mtu$mac" ] && [ "$reset" = 0 ] || bad "address takes --static (and --gateway) or --dhcp"
        if [ "$dhcp" = 1 ]; then [ -z "$static$gw" ] || bad "--dhcp goes with neither --static nor --gateway"
        else [ -n "$static" ] || bad "address needs --static A.B.C.D/P or --dhcp"; fi ;;
    mac)
        [ -z "$mtu$static$gw" ] && [ "$dhcp" = 0 ] || bad "mac takes --mac or --reset"
        if [ "$reset" = 1 ]; then [ -z "$mac" ] || bad "--mac and --reset exclude each other"
        else [ -n "$mac" ] || bad "mac needs --mac MAC or --reset"; fi ;;
esac

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
tmp_init openwrt-interface-change
T="$TMPD"
[ "$preview" = 1 ] || refuse_if_pending

# the dispatcher's interface: refused without --window
reason="the run carries no context to tell where the dispatcher arrives"
mine=1
if disp_detect; then
    if [ "$DISP_IFACE" = "$iface" ]; then
        reason="the dispatcher ($DISP_IP) arrives on $iface"
    elif [ -n "$DISP_DEV" ]; then
        mine=0
    else
        reason="no route to the dispatcher ($DISP_IP) to tell where it arrives"
    fi
fi

uci_rows network | sed "s/^/network$TAB/" > "$T/rows"
: > "$T/why"
awk -F "$TAB" -v sub_="$sub" -v i="$iface" -v mtu="$mtu" -v st="$static" -v gw="$gw" -v dhcp="$dhcp" \
    -v mac="$mac" -v reset="$reset" -v whyf="$T/why" "$NET_AWK"'
{ net_row() }
$2 == "S" { t[$3] = $4; next }
{ if (($3 SUBSEP $4) in o) o[$3, $4] = o[$3, $4] " " $5; else o[$3, $4] = $5 }
function no(m) { print m > whyf; bad = 1 }
END {
    if (!(i in t) || t[i] != "interface") exit 4
    if (i == "loopback" || o[i, "device"] == "lo") { no("the loopback interface is not changed"); exit }
    p = o[i, "proto"]
    if (sub_ == "mtu") { if (o[i, "mtu"] != mtu) printf "set\tnetwork\t%s\tmtu\t%s\n", i, mtu; exit }
    if (sub_ == "address") {
        if (p != "static" && p != "dhcp") { no("interface " i " has proto " (p == "" ? "none" : p) ": only a static or dhcp interface takes an address change"); exit }
        if (dhcp == 1) {
            if (p != "dhcp") printf "set\tnetwork\t%s\tproto\tdhcp\n", i
            if ((i SUBSEP "ipaddr") in o) printf "delopt\tnetwork\t%s\tipaddr\n", i
            if ((i SUBSEP "netmask") in o) printf "delopt\tnetwork\t%s\tnetmask\n", i
            if ((i SUBSEP "gateway") in o) printf "delopt\tnetwork\t%s\tgateway\n", i
            exit
        }
        split(st, a, "/"); plen = a[2]; size = p2(32 - plen); r = ip2n(a[1]); base = r - r % size
        if (r == base || r == base + size - 1) no(a[1] " is the network or broadcast address of " n2ip(base) "/" plen)
        mask = n2ip(p2(32) - size)
        if (gw != "") { g = ip2n(gw); if (g < base || g >= base + size || g == r || g == base || g == base + size - 1) no("gateway " gw " is no other host of " n2ip(base) "/" plen) }
        net_done()
        for (k = 1; k <= NETS; k++) if (nnet[k] != i && base < nbase[k] + nsize[k] && nbase[k] < base + size) no(n2ip(base) "/" plen " overlaps network " nnet[k] " (" n2ip(nbase[k]) "/" nplen[k] ")")
        if (bad) exit
        if (p != "static") printf "set\tnetwork\t%s\tproto\tstatic\n", i
        if (o[i, "ipaddr"] != a[1]) printf "set\tnetwork\t%s\tipaddr\t%s\n", i, a[1]
        if (o[i, "netmask"] != mask) printf "set\tnetwork\t%s\tnetmask\t%s\n", i, mask
        if (gw != "" && o[i, "gateway"] != gw) printf "set\tnetwork\t%s\tgateway\t%s\n", i, gw
        if (gw == "" && ((i SUBSEP "gateway") in o)) printf "delopt\tnetwork\t%s\tgateway\n", i
        exit
    }
    # mac: the device section of the interface device, else cemac_<i>
    d = o[i, "device"]
    if (d == "") { print "no device" > whyf; exit 5 }
    ds = ""
    for (s in t) if (t[s] == "device" && o[s, "name"] == d && s != "cemac_" i) ds = s
    own = ("cemac_" i) in t
    if (reset == 1) {
        if (own) printf "del\tnetwork\tcemac_%s\n", i
        if (ds != "" && o[ds, "macaddr"] != "") printf "delopt\tnetwork\t%s\tmacaddr\n", ds
        if (o[i, "macaddr"] != "") printf "delopt\tnetwork\t%s\tmacaddr\n", i
        exit
    }
    if (substr(mac, 2, 1) ~ /[13579bdf]/) { no(mac " is a multicast MAC"); exit }
    if (ds != "") { if (o[ds, "macaddr"] != mac) printf "set\tnetwork\t%s\tmacaddr\t%s\n", ds, mac; if (own) printf "del\tnetwork\tcemac_%s\n", i }
    else if (own) { if (o["cemac_" i, "macaddr"] != mac) printf "set\tnetwork\tcemac_%s\tmacaddr\t%s\n", i, mac }
    else {
        printf "add\tnetwork\tdevice\tcemac_%s\n", i
        printf "set\tnetwork\tcemac_%s\tname\t%s\n", i, d
        printf "set\tnetwork\tcemac_%s\tmacaddr\t%s\n", i, mac
        printf "set\tnetwork\tcemac_%s\tce_managed\topenwrt-interface\n", i
    }
    if (o[i, "macaddr"] != "") printf "delopt\tnetwork\t%s\tmacaddr\n", i
}' "$T/rows" > "$T/plan"
rc=$?
if [ "$rc" = 4 ]; then
    echo "not found: no interface $iface; nothing changed" >&2
    exit 4
fi
if [ "$rc" = 5 ]; then
    echo "not found: interface $iface names no device to set a MAC on; nothing changed" >&2
    exit 4
fi
if [ "$rc" != 0 ]; then
    echo "failed: the checks could not run (awk exited $rc); nothing changed" >&2
    exit 1
fi
# an anonymous section (the device section of a bridge, say) by its real name
uci_xmap network > "$T/xmap"
awk -F "$TAB" -v OFS="$TAB" -v xf="$T/xmap" '
    BEGIN { while ((getline l < xf) > 0) { split(l, a, "\t"); m[a[1]] = a[2] } }
    ($3 in m) { $3 = m[$3] } { print }' "$T/plan" > "$T/plan.x" && mv -f "$T/plan.x" "$T/plan"
if [ -s "$T/why" ]; then
    echo "refused, nothing changed:" >&2
    sed 's/^/  /' "$T/why" >&2
    exit 3
fi
if [ ! -s "$T/plan" ]; then
    echo "NO CHANGE - the $sub of $iface is so already"
    exit 0
fi
if [ "$mine" = 1 ] && [ "$wset" = 0 ]; then
    echo "refused, nothing changed: $reason; give --window SECONDS to apply it with that rollback window, and confirm from where the router can still be reached" >&2
    exit 3
fi

if [ "$preview" = 1 ]; then
    echo "PREVIEW - nothing changed"
    plan_print "$T/plan"
    exit 10
fi

case "$sub" in
    mtu) check="network.$iface.mtu==$mtu" ;;
    address)
        if [ "$dhcp" = 1 ]; then check="network.$iface.proto==dhcp network.$iface.ipaddr=="
        else check="network.$iface.proto==static network.$iface.ipaddr==${static%/*}"; fi ;;
    mac)
        sec="$(awk -F "$TAB" '$1 == "set" && $4 == "macaddr" { print $3; exit }' "$T/plan")"
        if [ "$reset" = 1 ]; then check="network.$iface.macaddr=="
        else check="network.${sec:-cemac_$iface}.macaddr==$mac"; fi ;;
esac
if ! apply_plan "$T/plan" "interface-$sub" "$iface" "$window" "$check"; then
    echo "failed, nothing changed: $FAIL_WHY" >&2
    log "interface $sub $iface failed, nothing changed: $FAIL_WHY"
    exit 1
fi
echo "APPLIED - rollback in $window s unless confirmed: openwrt-network-confirm confirm $iface"
plan_print "$T/plan"
exit 0
