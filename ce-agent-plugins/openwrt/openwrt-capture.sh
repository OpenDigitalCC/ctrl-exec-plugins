#!/bin/sh
# openwrt-capture - a bounded packet capture on one interface, printed as
# text, with a filter from a fixed vocabulary. Changes nothing.
#
#   openwrt-capture.sh capture --interface IFACE [--json] [--host ADDR]
#       [--port N] [--proto tcp|udp|icmp|icmp6|arp] [--family 4|6]
#       [--count N] [--seconds S]
#
# IFACE is a logical interface (wan; its device from netifd) or a network
# device (eth1); exit 4 when it is neither. The filter is built here from
# the checked values and nothing else, never taken from the caller:
#   --family 4|6   ip | ip6
#   --proto P      tcp, udp, icmp, icmp6 or arp
#   --host ADDR    host ADDR (an IPv4 or IPv6 address)
#   --port N       port N (1-65535; with tcp, udp or no --proto)
# joined with "and". --count 1-1000 packets (default 50), --seconds 1-60
# (default 10): the capture stops at whichever comes first.
# `tcpdump -n -l -p -i DEV -c N -s 96 FILTER`: numbers only (no DNS), not
# promiscuous (what reaches the router), 96 bytes per packet, and only the
# one-line header tcpdump prints per packet: payloads are never printed.
# Needs tcpdump (package tcpdump-mini or tcpdump); without it the run
# reports it absent and captures nothing.
#
# Capturing on the interface the agent's own connection uses shows that
# connection's packets too; filter them out with --host or --port.
#
# Text (default): one line per packet as tcpdump prints it, "ok: ..." last.
# --json: {"interface","device","filter","count_max","seconds_max",
#   "packets":[..],"captured":N,"stopped":"count|time|ended"}
# --text is accepted and changes nothing.
#
# Root: tcpdump needs root (raw sockets).
# Exit: 0 done (also when nothing was captured), 1 tcpdump failed, 2 usage,
#       4 no such interface.
#
# POSIX sh for busybox ash: no bashisms.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-capture.sh capture --interface IFACE [--json] [--host ADDR] [--port N] [--proto tcp|udp|icmp|icmp6|arp] [--family 4|6] [--count 1-1000] [--seconds 1-60]   (text by default; --text accepted)" >&2
    exit 2
}

[ "${1:-}" = capture ] || usage
shift
JSON=0
iface=''
host=''
port=''
proto=''
fam=''
count=50
secs=10
while [ $# -gt 0 ]; do
    case "$1" in
        --json) JSON=1; shift; continue ;;
        --text) shift; continue ;;
    esac
    [ $# -ge 2 ] || usage
    case "$1" in
        --interface) ifname_ok "$2" || { echo "openwrt-capture: --interface is an interface or device name" >&2; usage; }; iface="$2" ;;
        --host)
            if ip4_ok "$2"; then hf=4; elif ip6_ok "$2"; then hf=6; else echo "openwrt-capture: --host is an IPv4 or IPv6 address" >&2; usage; fi
            host="$2" ;;
        --port) num_ok "$2" 1 65535 || { echo "openwrt-capture: --port is 1-65535" >&2; usage; }; port="$2" ;;
        --proto)
            case "$2" in tcp|udp|icmp|icmp6|arp) proto="$2" ;; *) echo "openwrt-capture: --proto is tcp, udp, icmp, icmp6 or arp" >&2; usage ;; esac ;;
        --family)
            case "$2" in 4|6) fam="$2" ;; *) echo "openwrt-capture: --family is 4 or 6" >&2; usage ;; esac ;;
        --count) num_ok "$2" 1 1000 || { echo "openwrt-capture: --count is 1-1000" >&2; usage; }; count="$2" ;;
        --seconds) num_ok "$2" 1 60 || { echo "openwrt-capture: --seconds is 1-60" >&2; usage; }; secs="$2" ;;
        *) usage ;;
    esac
    shift 2
done
[ -n "$iface" ] || { echo "openwrt-capture: --interface is required" >&2; usage; }
case "$proto" in
    icmp|icmp6|arp)
        [ -z "$port" ] || { echo "openwrt-capture: --port needs tcp, udp or no --proto" >&2; usage; } ;;
esac
# combinations that can match nothing are a mistake, not a capture
case "$fam:$proto" in
    4:icmp6|6:icmp|6:arp) echo "openwrt-capture: --family $fam does not go with --proto $proto" >&2; usage ;;
esac
if [ -n "$host" ] && [ -n "$fam" ] && [ "$hf" != "$fam" ]; then
    echo "openwrt-capture: --host is an IPv$hf address, --family is $fam" >&2
    usage
fi

filter=''
and() { filter="${filter:+$filter and }$1"; }
case "$fam" in 4) and ip ;; 6) and ip6 ;; esac
[ -n "$proto" ] && and "$proto"
[ -n "$host" ] && and "host $host"
[ -n "$port" ] && and "port $port"

tmp_init openwrt-capture
if ! iface_dev "$iface"; then
    echo "not found: $iface is neither a logical interface nor a network device" >&2
    exit 4
fi
if ! command -v tcpdump > /dev/null 2>&1; then
    if [ "$JSON" = 1 ]; then
        echo '{"absent":{"tool":"tcpdump","package":"tcpdump-mini or tcpdump"}}'
    else
        echo "absent: tcpdump (install package tcpdump-mini or tcpdump); nothing captured"
    fi
    exit 0
fi

# the filter is a few words that the checks above built; tcpdump takes them
# as separate arguments
# shellcheck disable=SC2086  # word splitting of the built filter is intended
bg_start "$TMPD/out" tcpdump -n -l -p -i "$DEV" -c "$count" -s 96 $filter
bg_wait "$secs"
w=$?
case "$w" in
    1) stopped='time' ;;
    *) stopped='ended' ;;
esac
awk -v json="$JSON" -v ifc="$iface" -v dev="$DEV" -v filter="$filter" -v cmax="$count" -v smax="$secs" -v stopped="$stopped" -v rc="$BG_RC" "$AWK_LIB"'
/^(tcpdump|listening on|[0-9]+ packets (captured|received|dropped))/ { meta = meta (meta == "" ? "" : "; ") $0; next }
/^tcpdump: / { err = err $0; next }
NF > 0 { n++; p[n] = $0 }
END {
    if (stopped == "ended" && rc == 0 && n >= cmax) stopped = "count"
    failed = (stopped == "ended" && rc != 0 && rc != 124)
    if (json != 1) {
        for (i = 1; i <= n; i++) print p[i]
        if (failed) printf "failed: tcpdump on %s exited %s: %s\n", dev, rc, meta
        else printf "ok: %d packets on %s (%s), filter: %s; stopped: %s (at most %d packets, %d s)\n", n, ifc, dev, (filter == "" ? "none" : filter), stopped, cmax, smax
    } else {
        printf "{\"interface\":%s,\"device\":%s,\"filter\":%s,\"count_max\":%d,\"seconds_max\":%d,\"packets\":[", js(ifc), js(dev), js(filter), cmax, smax
        for (i = 1; i <= n; i++) printf "%s%s", (i > 1 ? "," : ""), js(p[i])
        printf "],\"captured\":%d,\"stopped\":%s", n, js(stopped)
        if (failed) printf ",\"error\":%s", js(meta)
        printf "}\n"
    }
    if (failed) exit 1
    exit 0
}' "$TMPD/out"
