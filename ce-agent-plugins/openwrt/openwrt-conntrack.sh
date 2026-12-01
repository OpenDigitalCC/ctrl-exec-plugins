#!/bin/sh
# openwrt-conntrack - the connection tracking table: its size and limit,
# the entries of one address, the busiest clients. Changes nothing.
#
#   openwrt-conntrack.sh count [--json]
#   openwrt-conntrack.sh host ADDR [--json] [--limit N]
#   openwrt-conntrack.sh top [--json] [--limit N]
#
# count  nf_conntrack_count and nf_conntrack_max (/proc/sys/net/netfilter).
# host   the entries in /proc/net/nf_conntrack where ADDR (IPv4 or IPv6) is
#        a source or destination, original or reply side; at most N listed
#        (1-500, default 100), all of them counted. IPv6 addresses are
#        compared in full form, as the kernel prints them.
# top    the original-side source addresses with the most entries, N of
#        them (1-100, default 10).
# Each entry: family, protocol, seconds left, TCP state, original and reply
# src/dst/ports, packets and bytes when accounting is on, flags (ASSURED,
# UNREPLIED). Reading the table is one pass over /proc/net/nf_conntrack.
# Without it (no kmod-nf-conntrack, or a kernel without its proc file) the
# run reports it absent.
#
# Text (default): one line per entry or client, "ok: ..." last. --json:
#   count {"count","max","use_pct"}
#   host  {"address","entries":[{"family","proto","timeout","state",
#          "orig":{"src","dst","sport","dport","packets","bytes"},
#          "reply":{..},"flags":[..]}],"matched":N,"listed":N,"total":N}
#   top   {"clients":[{"address","entries"}],"total":N}
# --text is accepted and changes nothing.
#
# Root: /proc/net/nf_conntrack is readable by root only.
# Exit: 0 ok (also no match), 1 the table cannot be read, 2 usage.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /proc.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-conntrack.sh count [--json] | host ADDR [--json] [--limit 1-500] | top [--json] [--limit 1-100]   (text by default; --text accepted)" >&2
    exit 2
}

what="${1:-}"
addr=''
case "$what" in
    count|top) shift ;;
    host)
        [ $# -ge 2 ] || usage
        if ! ip4_ok "$2" && ! ip6_ok "$2"; then
            echo "openwrt-conntrack: ADDR is an IPv4 or IPv6 address" >&2
            usage
        fi
        addr="$2"
        shift 2 ;;
    *) usage ;;
esac
JSON=0
limit=''
while [ $# -gt 0 ]; do
    case "$1" in
        --json) JSON=1; shift ;;
        --text) shift ;;
        --limit)
            [ $# -ge 2 ] || usage
            case "$what" in
                host) num_ok "$2" 1 500 || { echo "openwrt-conntrack: --limit is 1-500" >&2; usage; } ;;
                top) num_ok "$2" 1 100 || { echo "openwrt-conntrack: --limit is 1-100" >&2; usage; } ;;
                *) usage ;;
            esac
            limit="$2"
            shift 2 ;;
        *) usage ;;
    esac
done
if [ -z "$limit" ]; then
    limit=10
    [ "$what" = host ] && limit=100
fi

P="$ROOT/proc/sys/net/netfilter"
T="$ROOT/proc/net/nf_conntrack"

if [ "$what" = count ]; then
    if [ ! -r "$P/nf_conntrack_count" ]; then
        if [ -e "$P/nf_conntrack_count" ]; then
            echo "failed: cannot read $P/nf_conntrack_count" >&2
            exit 1
        fi
        echo "absent: connection tracking (/proc/sys/net/netfilter/nf_conntrack_count; package kmod-nf-conntrack)"
        exit 0
    fi
    c="$(cat "$P/nf_conntrack_count")"
    m="$(cat "$P/nf_conntrack_max" 2> /dev/null)"
    awk -v json="$JSON" -v c="$c" -v m="$m" "$AWK_LIB"'BEGIN {
        pct = (m + 0 > 0) ? sprintf("%.1f", c * 100 / m) : ""
        if (json == 1) printf "{\"count\":%s,\"max\":%s,\"use_pct\":%s}\n", jn(c), jn(m), jn(pct)
        else printf "ok: %s connections tracked, limit %s (%s%%)\n", c, dash(m), dash(pct)
    }'
    exit 0
fi

if [ ! -e "$T" ]; then
    echo "absent: /proc/net/nf_conntrack (package kmod-nf-conntrack)"
    exit 0
fi
if [ ! -r "$T" ]; then
    echo "failed: cannot read $T (root needed)" >&2
    exit 1
fi

awk -v json="$JSON" -v what="$what" -v want="$addr" -v lim="$limit" "$AWK_LIB"'
# full6: an IPv6 address in the full form the kernel prints (8 groups of 4
# lower-case hex digits); anything else unchanged
function full6(a,    n, g, i, out, miss, h, k, t) {
    if (index(a, ":") == 0) return a
    a = tolower(a)
    if (index(a, ".") > 0) return a
    n = split(a, g, ":")
    miss = 8 - n
    if (a ~ /^::/) miss++
    if (a ~ /::$/) miss++
    out = ""; k = 0
    for (i = 1; i <= n; i++) {
        if (g[i] == "") {
            if ((i == 1 && a ~ /^::/) || (i == n && a ~ /::$/)) continue
            for (t = 0; t <= miss; t++) { out = out (k++ ? ":" : "") "0000" }
            continue
        }
        h = g[i]; while (length(h) < 4) h = "0" h
        out = out (k++ ? ":" : "") h
    }
    if (a == "::") { out = ""; for (t = 0; t < 8; t++) out = out (t ? ":" : "") "0000" }
    return out
}
BEGIN { w = full6(want) }
{
    total++
    nk = 0; delete kv
    src1 = ""
    for (i = 1; i <= NF; i++) {
        if ($i ~ /^(src|dst|sport|dport|packets|bytes)=/) {
            k = substr($i, 1, index($i, "=") - 1); v = substr($i, index($i, "=") + 1)
            if (k == "src") nk++
            kv[nk, k] = v
            if (k == "src" && src1 == "") src1 = v
        }
    }
    if (what == "top") { if (src1 != "") cnt[src1]++; next }
    if (!(full6(kv[1, "src"]) == w || full6(kv[1, "dst"]) == w || full6(kv[2, "src"]) == w || full6(kv[2, "dst"]) == w)) next
    matched++
    if (matched > lim) next
    e = matched
    fam[e] = $1; pr[e] = $3; tmo[e] = $5
    st[e] = ($6 !~ /=/) ? $6 : ""
    for (s = 1; s <= 2; s++) for (q = 1; q <= 6; q++) { split("src dst sport dport packets bytes", kn, " "); ev[e, s, kn[q]] = kv[s, kn[q]] }
    fl[e] = ""
    for (i = 6; i <= NF; i++) if ($i ~ /^\[[A-Z_]+\]$/) fl[e] = fl[e] (fl[e] == "" ? "" : SUBSEP) substr($i, 2, length($i) - 2)
}
function side(e, s, js_,    o) {
    if (js_) {
        o = "{\"src\":" js(ev[e, s, "src"]) ",\"dst\":" js(ev[e, s, "dst"])
        if (ev[e, s, "sport"] != "") o = o ",\"sport\":" jn(ev[e, s, "sport"]) ",\"dport\":" jn(ev[e, s, "dport"])
        if (ev[e, s, "packets"] != "") o = o ",\"packets\":" jn(ev[e, s, "packets"]) ",\"bytes\":" jn(ev[e, s, "bytes"])
        return o "}"
    }
    o = ev[e, s, "src"] (ev[e, s, "sport"] != "" ? " port " ev[e, s, "sport"] : "") " -> " ev[e, s, "dst"] (ev[e, s, "dport"] != "" ? " port " ev[e, s, "dport"] : "")
    if (ev[e, s, "packets"] != "") o = o " (" ev[e, s, "packets"] " pkts, " ev[e, s, "bytes"] " bytes)"
    return o
}
END {
    if (what == "top") {
        # the N largest, by repeated selection (N is at most 100)
        nt = 0
        for (r = 1; r <= lim; r++) {
            best = ""; bc = 0
            for (a in cnt) if (!(a in taken) && (cnt[a] > bc || (cnt[a] == bc && a < best))) { best = a; bc = cnt[a] }
            if (best == "") break
            taken[best] = 1; nt++; ta[nt] = best; tc[nt] = bc
        }
        if (json == 1) {
            printf "{\"clients\":["
            for (i = 1; i <= nt; i++) printf "%s{\"address\":%s,\"entries\":%d}", (i > 1 ? "," : ""), js(ta[i]), tc[i]
            printf "],\"total\":%d}\n", total
        } else {
            for (i = 1; i <= nt; i++) printf "client %s entries=%d\n", ta[i], tc[i]
            printf "ok: %d clients listed, %d entries in the table\n", nt, total
        }
        exit
    }
    listed = (matched > lim) ? lim : matched
    if (json == 1) {
        printf "{\"address\":%s,\"entries\":[", js(want)
        for (e = 1; e <= listed; e++) {
            printf "%s{\"family\":%s,\"proto\":%s,\"timeout\":%s", (e > 1 ? "," : ""), js(fam[e]), js(pr[e]), jn(tmo[e])
            if (st[e] != "") printf ",\"state\":%s", js(st[e])
            printf ",\"orig\":%s,\"reply\":%s,\"flags\":[", side(e, 1, 1), side(e, 2, 1)
            n = split(fl[e], ff, SUBSEP)
            for (i = 1; i <= n; i++) printf "%s%s", (i > 1 ? "," : ""), js(ff[i])
            printf "]}"
        }
        printf "],\"matched\":%d,\"listed\":%d,\"total\":%d}\n", matched, listed, total
        exit
    }
    for (e = 1; e <= listed; e++) {
        f = fl[e]; gsub(SUBSEP, ",", f)
        printf "%s %s%s %ss: %s | reply %s%s\n", fam[e], pr[e], (st[e] != "" ? " " st[e] : ""), tmo[e], side(e, 1, 0), side(e, 2, 0), (f != "" ? " [" f "]" : "")
    }
    if (matched > listed) printf "truncated: %d more entries for %s (at most %d listed)\n", matched - listed, want, lim
    printf "ok: %d entries for %s, %d in the table\n", matched + 0, want, total
}' "$T"
