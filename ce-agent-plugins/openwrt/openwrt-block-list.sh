#!/bin/sh
# openwrt-block-list - the clients openwrt-block-change has blocked from
# reaching an outward zone. Changes nothing.
#
#   openwrt-block-list.sh list [--json]
#
# Blocks: every firewall rule section ceblock_<CLIENT> (what
# openwrt-block-change makes): the client (MAC or address), the zone it may
# not reach, enabled. A block made by hand is a rule like any other: it is
# listed by openwrt-firewall-rule-list, not here.
#
# Text (default): one "block ..." line per block, "ok: N blocks" last.
# --json: {"blocks":[{"section","client","by","zone","enabled"}]}
#   (by: mac or address)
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
    echo "usage: openwrt-block-list.sh list [--json]   (text by default; --text accepted)" >&2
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

tmp_init openwrt-block-list
: > "$TMPD/rows"
command -v uci > /dev/null 2>&1 && uci_rows firewall > "$TMPD/rows"

awk -F "$TAB" -v json="$JSON" "$AWK_LIB"'
$1 == "S" { if ($3 == "rule" && $2 ~ /^ceblock_[0-9a-z_]+$/) { n++; sec[n] = $2; idx[$2] = n }; next }
$1 == "O" && ($2 in idx) { o[idx[$2], $3] = $4 }
END {
    for (i = 1; i <= n; i++) {
        if (o[i, "src_mac"] != "") { cl[i] = o[i, "src_mac"]; by[i] = "mac" } else { cl[i] = o[i, "src_ip"]; by[i] = "address" }
        en[i] = (o[i, "enabled"] != "0")
    }
    if (json != 1) {
        for (i = 1; i <= n; i++) print "block " dash(cl[i]) " by=" by[i] " zone=" dash(o[i, "dest"]) (en[i] ? "" : " enabled=no") " section=" sec[i]
        printf "ok: %d blocks\n", n
        exit
    }
    printf "{\"blocks\":["
    for (i = 1; i <= n; i++) {
        printf "%s{\"section\":%s,\"client\":%s,\"by\":%s", (i > 1 ? "," : ""), js(sec[i]), js(cl[i]), js(by[i])
        if (o[i, "dest"] != "") printf ",\"zone\":%s", js(o[i, "dest"])
        printf ",\"enabled\":%s}", (en[i] ? "true" : "false")
    }
    printf "]}\n"
}' "$TMPD/rows"
