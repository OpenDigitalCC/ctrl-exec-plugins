#!/bin/sh
# openwrt-interface-config - the MTU, the address and the MAC of one logical
# interface, as configured and as live: what openwrt-interface-change sets.
# Changes nothing.
#
#   openwrt-interface-config.sh show --interface NAME [--json]
#
# Configured (uci network): proto, device, mtu (the interface's option, else
# its device section's), ipaddr/netmask/gateway (static), macaddr (the
# device section of its device, made by openwrt-interface-change as
# cemac_<NAME> or by hand, else the interface's own legacy option).
# Live: the network device (netifd's l3 device), its MTU and MAC
# (/sys/class/net), its IPv4 addresses (ip -4 addr). And whether the
# dispatcher of this run arrives on it (from the run's context: yes, no or
# unknown when run by hand) - a change to that interface needs --window.
#
# Text (default): "key value" lines, "ok: ..." last. --json:
#   {"interface","proto","device","l3_device","mtu":{"configured","live"},
#    "address":{"proto","ipaddr","netmask","gateway","live":[..]},
#    "mac":{"configured","section","live"},"dispatcher_arrives"}
# --text is accepted and changes nothing.
#
# Root: none needed under OpenWrt's defaults.
# Exit: 0 ok, 2 usage, 4 no such interface.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /sys.
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-interface-config.sh show --interface NAME [--json]   (text by default; --text accepted)" >&2
    exit 2
}

[ "${1:-}" = show ] || usage
shift
ctx_read
exec 0< /dev/null
JSON=0
iface=''
while [ $# -gt 0 ]; do
    case "$1" in
        --json) JSON=1; shift ;;
        --text) shift ;;
        --interface)
            [ $# -ge 2 ] || usage
            ifname_ok "$2" || { echo "openwrt-interface-config: --interface: a logical interface name" >&2; usage; }
            iface="$2"; shift 2 ;;
        *) usage ;;
    esac
done
[ -n "$iface" ] || usage

tmp_init openwrt-interface-config
: > "$TMPD/rows"
command -v uci > /dev/null 2>&1 && uci_rows network > "$TMPD/rows"
if ! awk -F "$TAB" -v i="$iface" '$1 == "S" && $2 == i && $3 == "interface" { f = 1 } END { exit !f }' "$TMPD/rows"; then
    echo "not found: no interface $iface" >&2
    exit 4
fi
dev=''
iface_dev "$iface" && dev="$DEV"
live_mtu='' live_mac='' live_addr=''
if [ -n "$dev" ]; then
    live_mtu="$(cat "$ROOT/sys/class/net/$dev/mtu" 2> /dev/null)"
    live_mac="$(cat "$ROOT/sys/class/net/$dev/address" 2> /dev/null)"
    live_addr="$(ip -4 -o addr show dev "$dev" 2> /dev/null | awk '{ for (k = 1; k < NF; k++) if ($k == "inet") printf "%s ", $(k + 1) }')"
fi
arr=unknown
if disp_detect; then
    arr=no
    [ "$DISP_IFACE" = "$iface" ] && arr=yes
fi

awk -F "$TAB" -v json="$JSON" -v i="$iface" -v l3="$dev" -v lmtu="$live_mtu" -v lmac="$live_mac" \
    -v laddr="$live_addr" -v arr="$arr" "$AWK_LIB"'
$1 == "S" { t[$2] = $3; next }
{ if (($2 SUBSEP $3) in o) o[$2, $3] = o[$2, $3] " " $4; else o[$2, $3] = $4 }
END {
    d = o[i, "device"]
    ds = ""
    for (s in t) if (t[s] == "device" && o[s, "name"] == d && d != "") { if (ds == "" || s ~ /^cemac_/) ds = s }
    mtu = o[i, "mtu"]; if (mtu == "" && ds != "") mtu = o[ds, "mtu"]
    mac = ""; msec = ""
    if (ds != "" && o[ds, "macaddr"] != "") { mac = o[ds, "macaddr"]; msec = ds }
    else if (o[i, "macaddr"] != "") { mac = o[i, "macaddr"]; msec = i }
    n = split(laddr, la, " ")
    if (json != 1) {
        print "interface " i " proto=" dash(o[i, "proto"]) " device=" dash(d) " l3_device=" dash(l3)
        print "mtu configured=" dash(mtu) " live=" dash(lmtu)
        print "address proto=" dash(o[i, "proto"]) " ipaddr=" dash(o[i, "ipaddr"]) " netmask=" dash(o[i, "netmask"]) " gateway=" dash(o[i, "gateway"]) " live=" dash(laddr == "" ? "" : substr(laddr, 1, length(laddr) - 1))
        print "mac configured=" dash(mac) (msec != "" ? " section=" msec : "") " live=" dash(lmac)
        print "dispatcher_arrives " arr
        print "ok: interface " i
        exit
    }
    printf "{\"interface\":%s,\"proto\":%s,\"device\":%s,\"l3_device\":%s", js(i), js(o[i, "proto"]), js(d), js(l3)
    printf ",\"mtu\":{\"configured\":%s,\"live\":%s}", jn(mtu), jn(lmtu)
    printf ",\"address\":{\"proto\":%s,\"ipaddr\":%s,\"netmask\":%s,\"gateway\":%s,\"live\":[", js(o[i, "proto"]), js(o[i, "ipaddr"]), js(o[i, "netmask"]), js(o[i, "gateway"])
    for (k = 1; k <= n; k++) printf "%s%s", (k > 1 ? "," : ""), js(la[k])
    printf "]},\"mac\":{\"configured\":%s,\"section\":%s,\"live\":%s}", js(mac), js(msec), js(lmac)
    printf ",\"dispatcher_arrives\":%s}\n", js(arr)
}' "$TMPD/rows"
