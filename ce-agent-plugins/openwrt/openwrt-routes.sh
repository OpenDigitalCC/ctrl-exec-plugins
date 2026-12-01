#!/bin/sh
# openwrt-routes - the routing tables and the neighbour (ARP/NDP) table.
# Changes nothing.
#
#   openwrt-routes.sh routes [--json] [--table main|all|NAME]
#   openwrt-routes.sh neighbours [--json]
#
# routes      `ip -4 route show table T` and `ip -6 route show table T` (T
#             default main; all adds the local table and any policy table):
#             family, type (unicast unless ip says local, broadcast,
#             unreachable, ...), destination, via, dev, proto, scope, src,
#             metric, table; default routes are marked.
# neighbours  `ip -4 neigh show` and `ip -6 neigh show`: family, address,
#             dev, MAC, router flag, state (REACHABLE, STALE, FAILED, ...);
#             entries without a MAC (INCOMPLETE, FAILED) are kept.
# At most 2000 entries; more are counted and left out ("truncated").
# Works with busybox ip and ip-full.
#
# Text (default): one line per route or neighbour, "ok: ..." last. --json:
#   {"routes":[{"family","type","dst","via","dev","proto","scope","src",
#    "metric","table","default"}],"truncated":N}
#   {"neighbours":[{"family","address","dev","mac","router","state"}],
#    "truncated":N}
# Fields ip does not print are left out. --text is accepted and changes
# nothing.
#
# Root: none needed.
# Exit: 0 ok, 1 ip failed or is missing, 2 usage.
#
# POSIX sh for busybox ash: no bashisms.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-routes.sh routes [--json] [--table main|all|NAME] | neighbours [--json]   (text by default; --text accepted)" >&2
    exit 2
}

what="${1:-}"
case "$what" in
    routes|neighbours) ;;
    *) usage ;;
esac
shift
JSON=0
table=main
while [ $# -gt 0 ]; do
    case "$1" in
        --json) JSON=1; shift ;;
        --text) shift ;;
        --table)
            if [ "$what" != routes ] || [ $# -lt 2 ]; then usage; fi
            case "$2" in
                ''|*[!a-z0-9_]*) echo "openwrt-routes: --table is main, all or a table name (a-z 0-9 _)" >&2; usage ;;
            esac
            [ "${#2}" -le 32 ] || usage
            table="$2"
            shift 2 ;;
        *) usage ;;
    esac
done

if ! command -v ip > /dev/null 2>&1; then
    echo "failed: no ip command (busybox ip or package ip-full)" >&2
    exit 1
fi
tmp_init openwrt-routes
REC="$TMPD/rec"
: > "$REC"
for f in 4 6; do
    if [ "$what" = routes ]; then
        if ! ip -"$f" route show table "$table" > "$TMPD/out" 2> "$TMPD/err"; then
            echo "failed: ip -$f route show table $table: $(head -n 1 "$TMPD/err")" >&2
            exit 1
        fi
    else
        if ! ip -"$f" neigh show > "$TMPD/out" 2> "$TMPD/err"; then
            echo "failed: ip -$f neigh show: $(head -n 1 "$TMPD/err")" >&2
            exit 1
        fi
    fi
    sed "s/^/$f$TAB/" "$TMPD/out" >> "$REC"
done

awk -F "$TAB" -v json="$JSON" -v what="$what" -v tbl="$table" "$AWK_LIB"'
BEGIN { MAX = 2000; types = " unicast local broadcast multicast throw unreachable prohibit blackhole nat anycast " }
{
    n++
    if (n > MAX) { trunc++; next }
    fam[n] = "ipv" $1
    nw = split($2, w, " ")
    if (what == "routes") {
        j = 1
        if (index(types, " " w[1] " ") > 0) { ty[n] = w[1]; j = 2 } else ty[n] = "unicast"
        dst[n] = w[j]
        for (k = j + 1; k < nw; k++) {
            if (w[k] == "via") via[n] = w[k + 1]
            else if (w[k] == "dev") dv[n] = w[k + 1]
            else if (w[k] == "proto") pr[n] = w[k + 1]
            else if (w[k] == "scope") sc[n] = w[k + 1]
            else if (w[k] == "src") sr[n] = w[k + 1]
            else if (w[k] == "metric") me[n] = w[k + 1]
            else if (w[k] == "table") tb[n] = w[k + 1]
        }
        if (tb[n] == "" && tbl != "all") tb[n] = tbl
        if (dst[n] == "default") ndef++
    } else {
        addr[n] = w[1]; st[n] = (nw > 1 && w[nw] ~ /^[A-Z_]+$/) ? w[nw] : ""
        for (k = 2; k <= nw; k++) {
            if (w[k] == "dev") dv[n] = w[k + 1]
            if (w[k] == "lladdr") mac[n] = w[k + 1]
            if (w[k] == "router") rt[n] = 1
        }
    }
}
function f(name, v) { return (v == "") ? "" : ",\"" name "\":" js(v) }
function tf(name, v) { return (v == "") ? "" : " " name "=" v }
END {
    if (n > MAX) n = MAX
    if (json != 1) {
        for (i = 1; i <= n; i++) {
            if (what == "routes") print "route " fam[i] " " (ty[i] == "unicast" ? "" : ty[i] " ") dst[i] tf("via", via[i]) tf("dev", dv[i]) tf("proto", pr[i]) tf("scope", sc[i]) tf("src", sr[i]) tf("metric", me[i]) tf("table", tb[i])
            else print "neighbour " fam[i] " " addr[i] tf("dev", dv[i]) tf("mac", mac[i]) (rt[i] ? " router" : "") " state=" dash(st[i])
        }
        if (trunc > 0) printf "truncated: %d left out (at most %d)\n", trunc, MAX
        if (what == "routes") printf "ok: %d routes (%d default), table %s\n", n, ndef, tbl
        else printf "ok: %d neighbours\n", n
        exit
    }
    printf "{\"%s\":[", what
    for (i = 1; i <= n; i++) {
        printf "%s{\"family\":%s", (i > 1 ? "," : ""), js(fam[i])
        if (what == "routes") {
            printf ",\"type\":%s,\"dst\":%s%s%s%s%s%s", js(ty[i]), js(dst[i]), f("via", via[i]), f("dev", dv[i]), f("proto", pr[i]), f("scope", sc[i]), f("src", sr[i])
            if (me[i] != "") printf ",\"metric\":%s", jn(me[i])
            printf "%s,\"default\":%s}", f("table", tb[i]), (dst[i] == "default" ? "true" : "false")
        } else {
            printf ",\"address\":%s%s%s,\"router\":%s%s}", js(addr[i]), f("dev", dv[i]), f("mac", mac[i]), (rt[i] ? "true" : "false"), f("state", st[i])
        }
    }
    printf "],\"truncated\":%d}\n", trunc
}' "$REC"
