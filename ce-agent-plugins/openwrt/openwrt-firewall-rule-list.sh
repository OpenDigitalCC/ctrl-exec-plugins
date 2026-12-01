#!/bin/sh
# openwrt-firewall-rule-list - the firewall rules as configured (uci firewall
# rule sections). Changes nothing.
#
#   openwrt-firewall-rule-list.sh list [--json]
#
# Rules: every rule section, made by openwrt-firewall-rule-change,
# openwrt-block-change, LuCI or by hand: section, name, source zone (src),
# destination zone (dest; "router" when there is none: the rule is for
# traffic to the router itself), source and destination addresses, source
# MAC, protocol, ports, family, ICMP types, target, enabled, and "ours" when
# openwrt-firewall-rule-change made it (section cerule_<NAME>) or "block"
# when openwrt-block-change did (section ceblock_<CLIENT>).
# openwrt-firewall-show shows the rules as fw4 loaded them, with counters.
#
# Text (default): one "rule ..." line per section (list values joined by
# ","), "ok: N rules" last.
# --json: {"rules":[{"section","name","ours","block","src","dest","src_ip",
#   "dest_ip","src_mac","proto","src_port","dest_port","family","icmp_type",
#   "target","enabled"}]}   (lists as arrays; dest "router" when none)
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
    echo "usage: openwrt-firewall-rule-list.sh list [--json]   (text by default; --text accepted)" >&2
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

tmp_init openwrt-firewall-rule-list
: > "$TMPD/rows"
command -v uci > /dev/null 2>&1 && uci_rows firewall > "$TMPD/rows"

awk -F "$TAB" -v json="$JSON" "$AWK_LIB"'
BEGIN {
    nk = split("src dest src_ip dest_ip src_mac proto src_port dest_port family icmp_type target enabled", K, " ")
    split("src_ip dest_ip src_mac proto icmp_type", LK, " "); for (q in LK) islist[LK[q]] = 1
}
$1 == "S" { if ($3 == "rule") { n++; sec[n] = $2; idx[$2] = n }; next }
($2 in idx) {
    i = idx[$2]
    v = $4; if (islist[$3]) gsub(/ +/, " ", v)
    if (($1 == "L" || islist[$3]) && (i SUBSEP $3) in o) o[i, $3] = o[i, $3] " " v
    else o[i, $3] = v
}
END {
    for (i = 1; i <= n; i++) {
        s = sec[i]
        ours[i] = (s ~ /^cerule_[a-z][a-z0-9_]*$/)
        blk[i] = (s ~ /^ceblock_[0-9a-z_]+$/)
        if (o[i, "dest"] == "") o[i, "dest"] = "router"
    }
    if (json != 1) {
        for (i = 1; i <= n; i++) {
            line = "rule " dash(o[i, "name"])
            for (q = 1; q <= nk; q++) {
                k = K[q]; v = o[i, k]
                if (v == "" || (k == "enabled" && v != "0")) continue
                if (k == "enabled") v = "no"
                gsub(/ +/, ",", v)
                line = line " " k "=" v
            }
            print line " section=" sec[i] " ours=" (ours[i] ? "yes" : (blk[i] ? "block" : "no"))
        }
        printf "ok: %d rules\n", n
        exit
    }
    printf "{\"rules\":["
    for (i = 1; i <= n; i++) {
        printf "%s{\"section\":%s", (i > 1 ? "," : ""), js(sec[i])
        if (o[i, "name"] != "") printf ",\"name\":%s", js(o[i, "name"])
        printf ",\"ours\":%s,\"block\":%s", (ours[i] ? "true" : "false"), (blk[i] ? "true" : "false")
        for (q = 1; q <= nk; q++) {
            k = K[q]; v = o[i, k]
            if (v == "") continue
            if (!islist[k]) { printf ",%s:%s", js(k), js(v); continue }
            c = split(v, it, " "); a = ""
            for (x = 1; x <= c; x++) a = a (x > 1 ? "," : "") js(it[x])
            printf ",%s:[%s]", js(k), a
        }
        printf "}"
    }
    printf "]}\n"
}' "$TMPD/rows"
