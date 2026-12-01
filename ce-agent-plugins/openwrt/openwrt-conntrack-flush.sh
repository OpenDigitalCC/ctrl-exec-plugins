#!/bin/sh
# openwrt-conntrack-flush - delete the connection tracking entries of one
# address, so its connections are tracked afresh (after a firewall or NAT
# change, or a failover).
#
#   openwrt-conntrack-flush.sh flush-host ADDR [--preview]
#
# Deletes every entry where ADDR (IPv4 or IPv6) is the source or the
# destination, on the original or the reply side: `conntrack -D` with -s,
# -d, -r and -q in turn (package conntrack; the kernel has no other way to
# delete one host's entries). Without it: failed, exit 1, naming the
# package. --preview counts the entries in /proc/net/nf_conntrack and
# deletes nothing ("PREVIEW - nothing changed", exit 10).
#
# Refused (exit 3, nothing changed): an address of the router itself (its
# entries include the dispatcher's own connection to the agent) and the
# address the dispatcher of this run comes from (from the run's context).
# No rollback: deleting tracking entries changes no configuration, and the
# dispatcher's own connection is refused above.
#
# Output (stdout): "FLUSHED - ADDR: N entries deleted" (0 is not an
# error), or the preview line "PREVIEW - nothing changed: ADDR has N
# entries".
#
# Needs root and CAP_NET_ADMIN (conntrack talks netlink).
# Exit: 0 done; 1 failed (no conntrack, or it failed); 2 usage; 3 refused;
#       10 preview.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /proc.
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-conntrack-flush.sh flush-host ADDR [--preview]" >&2
    exit 2
}

[ "${1:-}" = flush-host ] || usage
[ $# -ge 2 ] || usage
addr="$2"
if ! ip4_ok "$addr" && ! ip6_ok "$addr"; then
    echo "openwrt-conntrack-flush: ADDR is an IPv4 or IPv6 address" >&2
    usage
fi
shift 2
preview=0
case "${1:-}" in
    '') ;;
    --preview) [ $# -eq 1 ] || usage; preview=1 ;;
    *) usage ;;
esac
ctx_read
exec 0< /dev/null
fam=ipv4
case "$addr" in *:*) fam=ipv6 ;; esac

tmp_init openwrt-conntrack-flush
# the kernel's form: IPv6 in full, as /proc/net/nf_conntrack prints it
full="$(awk -v a="$addr" '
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
BEGIN { print full6(a) }')"
# refused: the router's own addresses, the dispatcher's
ip -o addr show 2> /dev/null | awk '{ for (k = 1; k < NF; k++) if ($k == "inet" || $k == "inet6") { a = $(k + 1); sub(/\/.*/, "", a); print a } }' > "$TMPD/own"
if grep -qxiF -- "$addr" "$TMPD/own"; then
    echo "refused, nothing changed: $addr is an address of the router itself; its entries include the dispatcher's connection" >&2
    exit 3
fi
if disp_detect && [ "$DISP_IP" = "$addr" ]; then
    echo "refused, nothing changed: $addr is the address the dispatcher of this run comes from" >&2
    exit 3
fi

if [ "$preview" = 1 ]; then
    if [ ! -r "$ROOT/proc/net/nf_conntrack" ]; then
        echo "failed: /proc/net/nf_conntrack cannot be read (kmod-nf-conntrack, root)" >&2
        exit 1
    fi
    n="$(awk -v a="$full" '{ for (k = 1; k <= NF; k++) if ($k == "src=" a || $k == "dst=" a) { c++; break } } END { print c + 0 }' "$ROOT/proc/net/nf_conntrack")"
    echo "PREVIEW - nothing changed: $addr has $n entries"
    exit 10
fi
if ! command -v conntrack > /dev/null 2>&1; then
    echo "failed: conntrack not found (package conntrack); nothing changed" >&2
    exit 1
fi
total=0
for side in -s -d -r -q; do
    conntrack -D -f "$fam" "$side" "$addr" > /dev/null 2> "$TMPD/err"
    rc=$?
    k="$(sed -n 's/.* \([0-9][0-9]*\) flow entries have been deleted.*/\1/p' "$TMPD/err" | head -n 1)"
    case "$k" in ''|*[!0-9]*) k=0 ;; esac
    # conntrack exits 1 when nothing matched; anything else without a count failed
    if [ "$rc" != 0 ] && [ "$k" = 0 ] && ! grep -q ' 0 flow entries' "$TMPD/err"; then
        echo "failed: conntrack -D $side $addr: $(head -n 1 "$TMPD/err") (CAP_NET_ADMIN?)" >&2
        [ "$total" = 0 ] || echo "  $total entries were deleted before it" >&2
        exit 1
    fi
    total=$((total + k))
done
log "conntrack flush-host $addr: $total entries deleted"
echo "FLUSHED - $addr: $total entries deleted"
exit 0
