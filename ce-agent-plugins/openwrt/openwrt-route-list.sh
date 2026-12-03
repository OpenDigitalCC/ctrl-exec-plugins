#!/bin/sh
# openwrt-route-list - the static routes in the router's configuration (uci
# network route and route6 sections): the routes netifd is told to install,
# not the routing table the kernel holds now (that is openwrt-routes). Changes
# nothing.
#
#   openwrt-route-list.sh list [--json]
#
# Routes: every uci network section of type route (IPv4) or route6 (IPv6),
# made by openwrt-route-change, LuCI or by hand: name (our sections are named
# ceroute_NAME and carry ce_managed openwrt-route: NAME; any other has its
# option name, or its section name), target (a "target" with a "netmask" is
# shown as A.B.C.D/N; the target "default" or 0.0.0.0/0 as given), gateway,
# interface, metric, section, and "ours" when this plugin made it. A route
# whose interface is down, or whose gateway is unreachable, is listed all the
# same: it is configuration, openwrt-routes shows what is installed.
#
# Text (default): one "route NAME target=T gateway=G interface=I [metric=M]
# section=S ours=yes|no" line per route, "ok: N routes" last. --json:
#   {"routes":[{"name","section","family","target","gateway","interface",
#    "metric","ours"}]}
# Fields the section does not set are left out of the JSON and shown as "-".
# --text is accepted and changes nothing.
#
# Root: none needed under OpenWrt's defaults.
# Exit: 0 ok, 2 usage.
#
# POSIX sh for busybox ash: no bashisms.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-route-list.sh list [--json]   (text by default; --text accepted)" >&2
    exit 2
}

[ "${1:-}" = list ] || usage
shift
JSON=0
while [ $# -gt 0 ]; do
    case "$1" in
        --json) JSON=1; shift ;;
        --text) shift ;;
        *) usage ;;
    esac
done

tmp_init openwrt-route-list
: > "$TMPD/rows"
command -v uci > /dev/null 2>&1 && uci_rows network > "$TMPD/rows"

awk -F "$TAB" -v json="$JSON" "$AWK_LIB$NET_AWK"'
$1 == "S" { if ($3 == "route" || $3 == "route6") { n++; sec[n] = $2; fam[n] = ($3 == "route" ? "ipv4" : "ipv6"); idx[$2] = n }; next }
($2 in idx) {
    i = idx[$2]
    if ($3 == "target") tg[i] = $4
    else if ($3 == "netmask") nm[i] = $4
    else if ($3 == "gateway") gw[i] = $4
    else if ($3 == "interface") ifc[i] = $4
    else if ($3 == "metric") me[i] = $4
    else if ($3 == "name") on[i] = $4
    else if ($3 == "ce_managed") ou[i] = ($4 == "openwrt-route")
}
END {
    for (i = 1; i <= n; i++) {
        t[i] = tg[i]
        if (fam[i] == "ipv4" && index(t[i], "/") == 0 && nm[i] != "" && t[i] ~ /^[0-9.]+$/) t[i] = t[i] "/" m2p(nm[i])
        nmn[i] = sec[i]
        if (ou[i] && substr(sec[i], 1, 8) == "ceroute_") nmn[i] = substr(sec[i], 9)
        else if (on[i] != "") nmn[i] = on[i]
    }
    if (json != 1) {
        for (i = 1; i <= n; i++) print "route " nmn[i] " target=" dash(t[i]) " gateway=" dash(gw[i]) " interface=" dash(ifc[i]) (me[i] != "" ? " metric=" me[i] : "") " section=" sec[i] " ours=" (ou[i] ? "yes" : "no")
        printf "ok: %d routes\n", n
        exit
    }
    printf "{\"routes\":["
    for (i = 1; i <= n; i++) {
        printf "%s{\"name\":%s,\"section\":%s,\"family\":%s", (i > 1 ? "," : ""), js(nmn[i]), js(sec[i]), js(fam[i])
        if (t[i] != "") printf ",\"target\":%s", js(t[i])
        if (gw[i] != "") printf ",\"gateway\":%s", js(gw[i])
        if (ifc[i] != "") printf ",\"interface\":%s", js(ifc[i])
        if (me[i] != "") printf ",\"metric\":%s", jn(me[i])
        printf ",\"ours\":%s}", (ou[i] ? "true" : "false")
    }
    printf "]}\n"
}' "$TMPD/rows"
