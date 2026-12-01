#!/bin/sh
# openwrt-egress-list - the timed egress entries openwrt-egress-change made
# (firewall rules ceeg_<NAME>): which host the inner side may reach, until
# when. Changes nothing.
#
#   openwrt-egress-list.sh list [--json]
#
# Each entry: name, inner zone (src), outer zone (dest), host (dest_ip),
# family, protocol, port, the end (stop_date, the router's local time, and
# ce_expires, the epoch), the seconds left, and expired when the end has
# passed (the rule matches nothing then; the next add-timed or remove
# deletes it). Also, per inner zone, whether it forwards to the outer zone
# anyway (a forwarding section): then the entries open nothing more.
#
# Text (default): one "entry ..." line each, a "note ..." line per zone
# that forwards anyway, "ok: N entries, M expired" last.
# --json: {"entries":[{"name","section","zone","to_zone","host","family",
#   "proto","port","until","expires","left_s","expired"}],
#   "forwarding_open":[{"zone","to_zone"}],"now"}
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
    echo "usage: openwrt-egress-list.sh list [--json]   (text by default; --text accepted)" >&2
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

tmp_init openwrt-egress-list
: > "$TMPD/rows"
command -v uci > /dev/null 2>&1 && uci_rows firewall > "$TMPD/rows"
awk -F "$TAB" -v json="$JSON" -v now="$(date +%s)" "$AWK_LIB"'
$1 == "S" { t[$2] = $3; n++; sec[n] = $2; next }
{ if (($2 SUBSEP $3) in o) o[$2, $3] = o[$2, $3] " " $4; else o[$2, $3] = $4 }
END {
    for (i = 1; i <= n; i++) {
        s = sec[i]
        if (t[s] == "forwarding" && o[s, "enabled"] != "0") fwd[o[s, "src"], o[s, "dest"]] = 1
        if (s !~ /^ceeg_/ || t[s] != "rule" || o[s, "ce_managed"] != "openwrt-egress") continue
        m++; e[m] = s
        left[m] = o[s, "ce_expires"] - now; if (o[s, "ce_expires"] == "") left[m] = ""
        dead[m] = (left[m] != "" && left[m] + 0 <= 0)
        if (dead[m]) { xp++; left[m] = 0 }
        if (fwd[o[s, "src"], o[s, "dest"]]) open[o[s, "src"] SUBSEP o[s, "dest"]] = 1
    }
    if (json != 1) {
        for (j = 1; j <= m; j++) {
            s = e[j]; pr = o[s, "proto"]; gsub(/ +/, ",", pr)
            print "entry " o[s, "name"] " zone=" dash(o[s, "src"]) " to=" dash(o[s, "dest"]) " host=" dash(o[s, "dest_ip"]) " proto=" dash(pr) " port=" dash(o[s, "dest_port"]) " until=" dash(o[s, "stop_date"]) " left_s=" dash(left[j]) (dead[j] ? " expired" : "")
        }
        for (k in open) { split(k, z, SUBSEP); print "note zone " z[1] " forwards to " z[2] " anyway: its entries open nothing more" }
        printf "ok: %d entries, %d expired\n", m, xp
        exit
    }
    printf "{\"entries\":["
    for (j = 1; j <= m; j++) {
        s = e[j]
        printf "%s{\"name\":%s,\"section\":%s,\"zone\":%s,\"to_zone\":%s,\"host\":%s,\"family\":%s", (j > 1 ? "," : ""), js(o[s, "name"]), js(s), js(o[s, "src"]), js(o[s, "dest"]), js(o[s, "dest_ip"]), js(o[s, "family"])
        printf ",\"proto\":%s,\"port\":%s,\"until\":%s,\"expires\":%s,\"left_s\":%s,\"expired\":%s}", js(o[s, "proto"]), js(o[s, "dest_port"]), js(o[s, "stop_date"]), jn(o[s, "ce_expires"]), jn(left[j]), (dead[j] ? "true" : "false")
    }
    printf "],\"forwarding_open\":["
    c = 0
    for (k in open) { split(k, z, SUBSEP); printf "%s{\"zone\":%s,\"to_zone\":%s}", (c++ ? "," : ""), js(z[1]), js(z[2]) }
    printf "],\"now\":%d}\n", now
}' "$TMPD/rows"
