#!/bin/sh
# openwrt-port-forward-list - the port forwards the router has (uci firewall
# redirect sections with target DNAT). Changes nothing.
#
#   openwrt-port-forward-list.sh list [--json]
#
# Forwards: every redirect section whose target is DNAT (or unset, fw4's
# default), made by openwrt-port-forward-change, LuCI or by hand: section,
# name, outer zone (src), protocol, outer port (src_dport), allowed source
# (src_ip), inner zone (dest), address (dest_ip) and port (dest_port),
# family, enabled, and "ours" when the section is one the change script
# made (named cepf_<NAME>, or cepf_<NAME>__<N> for its further sources).
#
# Text (default): one "forward ..." line per section (a list value joined by
# ","), "ok: N forwards" last.
# --json: {"forwards":[{"section","name","ours","src","proto","src_dport",
#   "src_ip","dest","dest_ip","dest_port","family","enabled"}]}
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
    echo "usage: openwrt-port-forward-list.sh list [--json]   (text by default; --text accepted)" >&2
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

tmp_init openwrt-port-forward-list
: > "$TMPD/rows"
command -v uci > /dev/null 2>&1 && uci_rows firewall > "$TMPD/rows"

awk -F "$TAB" -v json="$JSON" "$AWK_LIB"'
BEGIN { nk = split("src proto src_dport src_ip dest dest_ip dest_port family enabled", K, " ") }
$1 == "S" { if ($3 == "redirect") { n++; sec[n] = $2; idx[$2] = n }; next }
($2 in idx) {
    i = idx[$2]
    if ($1 == "L" && (i SUBSEP $3) in o) o[i, $3] = o[i, $3] " " $4
    else o[i, $3] = $4
}
END {
    m = 0
    for (i = 1; i <= n; i++) {
        t = o[i, "target"]
        if (t != "" && t != "DNAT") continue
        m++; keep[m] = i
        s = sec[i]
        ours[i] = (s ~ /^cepf_[a-z][a-z0-9_]*$/)
        nm[i] = o[i, "name"]
        if (ours[i]) { x = s; sub(/^cepf_/, "", x); sub(/__[0-9]+$/, "", x); nm[i] = x }
    }
    if (json != 1) {
        for (j = 1; j <= m; j++) {
            i = keep[j]
            pr = o[i, "proto"]; gsub(/ +/, ",", pr)
            line = "forward " dash(nm[i]) " src=" dash(o[i, "src"]) " proto=" dash(pr) " port=" dash(o[i, "src_dport"])
            line = line " to=" dash(o[i, "dest_ip"]) ":" dash(o[i, "dest_port"] != "" ? o[i, "dest_port"] : o[i, "src_dport"])
            if (o[i, "dest"] != "") line = line " dest=" o[i, "dest"]
            if (o[i, "src_ip"] != "") { f = o[i, "src_ip"]; gsub(/ +/, ",", f); line = line " from=" f }
            if (o[i, "family"] != "") line = line " family=" o[i, "family"]
            if (o[i, "enabled"] == "0") line = line " enabled=no"
            print line " section=" sec[i] " ours=" (ours[i] ? "yes" : "no")
        }
        printf "ok: %d forwards\n", m
        exit
    }
    printf "{\"forwards\":["
    for (j = 1; j <= m; j++) {
        i = keep[j]
        printf "%s{\"section\":%s", (j > 1 ? "," : ""), js(sec[i])
        if (nm[i] != "") printf ",\"name\":%s", js(nm[i])
        printf ",\"ours\":%s", (ours[i] ? "true" : "false")
        for (q = 1; q <= nk; q++) if (o[i, K[q]] != "") printf ",%s:%s", js(K[q]), js(o[i, K[q]])
        printf "}"
    }
    printf "]}\n"
}' "$TMPD/rows"
