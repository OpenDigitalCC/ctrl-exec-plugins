#!/bin/sh
# openwrt-traffic - traffic per client over an accounting period, from
# nlbwmon where it is installed. Changes nothing.
#
#   openwrt-traffic.sh clients [--period YYYY-MM-DD] [--limit N] [--json]
#   openwrt-traffic.sh periods [--json]
#
# clients  per client (MAC and address): connections, bytes and packets
#          received and sent, over the current period, or the one that
#          starts on --period (one of `periods`), busiest first, at most N
#          (1-1000, default 100; the rest counted). From `nlbw -c json -g
#          mac,ip` (nlbwmon commits its database at its own interval, so the
#          latest minutes may not be in it yet).
# periods  the periods nlbwmon holds (`nlbw -c list`), newest first.
# Without nlbwmon (package nlbwmon, its client nlbw) the run says so: source
# absent, exit 0, nothing else. nlbw failing (the daemon not running) is
# source failed, exit 1.
#
# Text (default): one "client ..." or "period ..." line each, "ok: ..."
# last. --json:
#   clients {"sources":{"nlbwmon"},"period","clients":[{"mac","ip","conns","rx_bytes",
#            "rx_pkts","tx_bytes","tx_pkts"}],"count","truncated"}
#   periods {"sources":{"nlbwmon"},"periods":[..]}
# --text is accepted and changes nothing.
#
# Root: nlbw talks to nlbwmon's socket (root).
# Exit: 0 ok (also nlbwmon absent), 1 nlbw failed, 2 usage.
#
# POSIX sh for busybox ash: no bashisms.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-traffic.sh clients [--period YYYY-MM-DD] [--limit 1-1000] [--json] | periods [--json]   (text by default; --text accepted)" >&2
    exit 2
}

what="${1:-}"
case "$what" in
    clients|periods) shift ;;
    *) usage ;;
esac
JSON=0 period='' limit=100
while [ $# -gt 0 ]; do
    case "$1" in
        --json) JSON=1; shift ;;
        --text) shift ;;
        --period|--limit)
            if [ "$what" != clients ] || [ $# -lt 2 ]; then usage; fi
            if [ "$1" = --period ]; then
                case "$2" in
                    [12][0-9][0-9][0-9]-[01][0-9]-[0-3][0-9]) period="$2" ;;
                    *) echo "openwrt-traffic: --period: YYYY-MM-DD" >&2; usage ;;
                esac
            else
                num_ok "$2" 1 1000 || { echo "openwrt-traffic: --limit is 1-1000" >&2; usage; }
                limit="$2"
            fi
            shift 2 ;;
        *) usage ;;
    esac
done

if ! command -v nlbw > /dev/null 2>&1; then
    if [ "$JSON" = 1 ]; then
        echo '{"sources":{"nlbwmon":"absent"}}'
    else
        echo "ok: nlbwmon absent (package nlbwmon): no traffic per client on this router"
    fi
    exit 0
fi
tmp_init openwrt-traffic
if [ "$what" = periods ]; then
    if ! nlbw -c list > "$TMPD/out" 2> "$TMPD/err"; then
        echo "failed: nlbw -c list: $(head -n 1 "$TMPD/err") (is nlbwmon running?)" >&2
        exit 1
    fi
    awk -v json="$JSON" "$AWK_LIB"'
    /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ { p[++n] = $0 }
    END {
        # newest first: nlbw lists them oldest first
        if (json != 1) { for (i = n; i >= 1; i--) print "period " p[i]; printf "ok: %d periods\n", n; exit }
        printf "{\"sources\":{\"nlbwmon\":\"ok\"},\"periods\":["
        for (i = n; i >= 1; i--) printf "%s%s", (i < n ? "," : ""), js(p[i])
        printf "]}\n"
    }' "$TMPD/out"
    exit 0
fi
set -- -c json -g mac,ip
[ -z "$period" ] || set -- "$@" -t "$period"
if ! nlbw "$@" > "$TMPD/out" 2> "$TMPD/err"; then
    echo "failed: nlbw: $(head -n 1 "$TMPD/err") (is nlbwmon running? is the period one of openwrt-traffic periods?)" >&2
    exit 1
fi
# {"columns":[names],"data":[[values per column],..]}: by column name
jflat < "$TMPD/out" | awk -F "$TAB" -v json="$JSON" -v limit="$limit" -v period="${period:-current}" "$AWK_LIB"'
{ split($1, p, "/") }
p[1] == "columns" { col[p[2]] = $2; next }
p[1] == "data" { r = p[2] + 1; if (r > nr) nr = r; v[r, col[p[3]]] = ($2 == "null" ? "" : $2) }
END {
    # busiest first: received + sent bytes (a simple selection, n is small)
    for (i = 1; i <= nr; i++) { tot[i] = v[i, "rx_bytes"] + v[i, "tx_bytes"]; ord[i] = i }
    for (i = 1; i <= nr; i++) for (j = i + 1; j <= nr; j++) if (tot[ord[j]] > tot[ord[i]]) { x = ord[i]; ord[i] = ord[j]; ord[j] = x }
    m = (nr < limit) ? nr : limit
    if (json != 1) {
        for (k = 1; k <= m; k++) { i = ord[k]
            print "client " dash(v[i, "mac"]) " ip=" dash(v[i, "ip"]) " conns=" dash(v[i, "conns"]) " rx_bytes=" dash(v[i, "rx_bytes"]) " tx_bytes=" dash(v[i, "tx_bytes"]) " rx_pkts=" dash(v[i, "rx_pkts"]) " tx_pkts=" dash(v[i, "tx_pkts"]) }
        printf "ok: %d clients in period %s%s\n", nr, period, (nr > m ? sprintf(" (%d listed)", m) : "")
        exit
    }
    printf "{\"sources\":{\"nlbwmon\":\"ok\"},\"period\":%s,\"clients\":[", js(period)
    for (k = 1; k <= m; k++) { i = ord[k]
        printf "%s{\"mac\":%s,\"ip\":%s,\"conns\":%s,\"rx_bytes\":%s,\"rx_pkts\":%s,\"tx_bytes\":%s,\"tx_pkts\":%s}", (k > 1 ? "," : ""), js(v[i, "mac"]), js(v[i, "ip"]), jn(v[i, "conns"]), jn(v[i, "rx_bytes"]), jn(v[i, "rx_pkts"]), jn(v[i, "tx_bytes"]), jn(v[i, "tx_pkts"]) }
    printf "],\"count\":%d,\"truncated\":%d}\n", nr, nr - m
}'
