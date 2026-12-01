#!/bin/sh
# openwrt-dns-host-list - the local DNS host records the router's dnsmasq
# answers for (uci dhcp domain sections). Changes nothing.
#
#   openwrt-dns-host-list.sh list [--json]
#
# Records: every uci dhcp section of type domain (made by
# openwrt-dns-host-change, LuCI's "Hostnames" or by hand): its section, name,
# address, and "ours" when it carries option ce_managed 'openwrt-dns-host'.
# A DHCP pin's name answers only while its device holds the lease (dnsmasq
# names leased hosts; a pin made by this plugin has no "dns" option): for a
# name that always answers, add a record here.
#
# Text (default): one "host ..." line per record, "ok: N records" last.
# --json: {"records":[{"section","name","address","family","ours"}]}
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
    echo "usage: openwrt-dns-host-list.sh list [--json]   (text by default; --text accepted)" >&2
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

tmp_init openwrt-dns-host-list
: > "$TMPD/rows"
command -v uci > /dev/null 2>&1 && uci_rows dhcp > "$TMPD/rows"

awk -F "$TAB" -v json="$JSON" "$AWK_LIB"'
$1 == "S" { if ($3 == "domain") { n++; sec[n] = $2; idx[$2] = n }; next }
$1 == "O" && ($2 in idx) {
    i = idx[$2]
    if ($3 == "name") name[i] = $4
    else if ($3 == "ip") ip[i] = $4
    else if ($3 == "ce_managed") ours[i] = ($4 == "openwrt-dns-host")
}
END {
    for (i = 1; i <= n; i++) fam[i] = (index(ip[i], ":") ? "ipv6" : (ip[i] == "" ? "" : "ipv4"))
    if (json != 1) {
        for (i = 1; i <= n; i++) print "host " dash(name[i]) " address=" dash(ip[i]) " section=" sec[i] " ours=" (ours[i] ? "yes" : "no")
        printf "ok: %d records\n", n
        exit
    }
    printf "{\"records\":["
    for (i = 1; i <= n; i++) {
        printf "%s{\"section\":%s", (i > 1 ? "," : ""), js(sec[i])
        if (name[i] != "") printf ",\"name\":%s", js(name[i])
        if (ip[i] != "") printf ",\"address\":%s,\"family\":%s", js(ip[i]), js(fam[i])
        printf ",\"ours\":%s}", (ours[i] ? "true" : "false")
    }
    printf "]}\n"
}' "$TMPD/rows"
