#!/bin/sh
# openwrt-reach - prove a path from the router's side: ping, traceroute and
# a TCP connect test, each bounded. Changes nothing.
#
#   openwrt-reach.sh ping HOST [--json] [--count N] [--from IFACE] [--family 4|6]
#   openwrt-reach.sh trace HOST [--json] [--hops N] [--from IFACE] [--family 4|6]
#   openwrt-reach.sh tcp HOST PORT [--json] [--timeout S]
#
# HOST is an IPv4 or IPv6 address or a host name (letters, digits, . - _).
# IFACE is a logical interface (lan, wan; its device from netifd) or a
# network device (eth1, br-lan); exit 4 when it is neither.
#
# ping   busybox `ping -c N -W 2 -w N+3 [-I DEV] [-4|-6]`: N 1-10 (default
#        3), so at most 13 s. Sent, received, loss, rtt min/avg/max.
# trace  busybox `traceroute -n -q 1 -w 2 -m N [-i DEV] [-4|-6]`: N 1-30
#        (default 20), stopped after 2*N+5 s. One line per hop: address
#        and time, or "*".
# tcp    busybox `nc HOST PORT` with nothing to send, watched for up to S s
#        (1-15, default 5): connected (the socket reached ESTABLISHED, seen
#        in /proc/net/tcp and tcp6, or nc ended cleanly), refused or
#        unreachable (nc ended with an error), or no answer (still trying
#        when S ran out). busybox nc has no source option, so tcp has no
#        --from: the routing table picks the way out.
#
# Text (default): the tool's own lines, "ok: ..." or "failed: ..." last.
# --json:
#   ping  {"host","sent","received","loss_pct","rtt_ms":{"min","avg","max"},
#          "device","lines":[..],"result"}
#   trace {"host","address","hops":[{"hop","address","rtt_ms"}],"reached",
#          "device","result"}
#   tcp   {"host","port","result":"connected|refused|unreachable|timeout|failed",
#          "detail"}
# --text is accepted and changes nothing.
#
# Root: ping and traceroute need raw sockets (root under OpenWrt).
# Exit: 0 reached (a reply; the trace reached HOST; connected), 1 not
#       reached or failed, 2 usage, 4 no such interface.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /sys and /proc/net.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-reach.sh ping HOST [--json] [--count 1-10] [--from IFACE] [--family 4|6]" >&2
    echo "       openwrt-reach.sh trace HOST [--json] [--hops 1-30] [--from IFACE] [--family 4|6]" >&2
    echo "       openwrt-reach.sh tcp HOST PORT [--json] [--timeout 1-15]   (text by default; --text accepted)" >&2
    exit 2
}

what="${1:-}"
case "$what" in
    ping|trace|tcp) ;;
    *) usage ;;
esac
[ $# -ge 2 ] || usage
host="$2"
if ! target_ok "$host"; then
    echo "openwrt-reach: HOST is an IPv4 or IPv6 address or a host name" >&2
    usage
fi
shift 2
port=''
if [ "$what" = tcp ]; then
    [ $# -ge 1 ] || usage
    if ! num_ok "$1" 1 65535; then
        echo "openwrt-reach: PORT is 1-65535" >&2
        usage
    fi
    port="$1"
    shift
fi
JSON=0
count=3
hops=20
tmo=5
from=''
fam=''
while [ $# -gt 0 ]; do
    case "$1" in
        --json) JSON=1; shift ;;
        --text) shift ;;
        --count|--hops|--timeout|--from|--family)
            [ $# -ge 2 ] || usage
            case "$what:$1" in
                ping:--count) num_ok "$2" 1 10 || { echo "openwrt-reach: --count is 1-10" >&2; usage; }; count="$2" ;;
                trace:--hops) num_ok "$2" 1 30 || { echo "openwrt-reach: --hops is 1-30" >&2; usage; }; hops="$2" ;;
                tcp:--timeout) num_ok "$2" 1 15 || { echo "openwrt-reach: --timeout is 1-15" >&2; usage; }; tmo="$2" ;;
                ping:--from|trace:--from) ifname_ok "$2" || { echo "openwrt-reach: --from is an interface or device name" >&2; usage; }; from="$2" ;;
                ping:--family|trace:--family)
                    case "$2" in 4|6) fam="$2" ;; *) echo "openwrt-reach: --family is 4 or 6" >&2; usage ;; esac ;;
                *) usage ;;
            esac
            shift 2 ;;
        *) usage ;;
    esac
done

tmp_init openwrt-reach
DEV=''
if [ -n "$from" ]; then
    if ! iface_dev "$from"; then
        echo "not found: $from is neither a logical interface nor a network device" >&2
        exit 4
    fi
fi

if [ "$what" = ping ]; then
    command -v ping > /dev/null 2>&1 || { echo "absent: ping (busybox)"; exit 0; }
    set -- -c "$count" -W 2 -w "$((count + 3))"
    [ -n "$DEV" ] && set -- "$@" -I "$DEV"
    [ -n "$fam" ] && set -- "$@" "-$fam"
    bg_start "$TMPD/out" ping "$@" "$host"
    bg_wait "$((count + 8))"
    awk -v json="$JSON" -v host="$host" -v dev="$DEV" "$AWK_LIB"'
    { nl++; line[nl] = $0 }
    / packets transmitted/ { tx = $1; rx = $4; loss = $7; sub(/%/, "", loss) }
    /min\/avg\/max/ { split($0, q, "= "); split(q[2], r, "/"); mn = r[1]; av = r[2]; mx = r[3]; sub(/ .*/, "", mx) }
    END {
        rcv = rx + 0
        if (json != 1) {
            for (i = 1; i <= nl; i++) if (line[i] != "") print line[i]
            if (tx == "") printf "failed: ping gave no summary for %s\n", host
            else if (rcv > 0) printf "ok: %s replied %d/%d, rtt min/avg/max %s/%s/%s ms%s\n", host, rcv, tx, mn, av, mx, (dev == "" ? "" : " (from " dev ")")
            else printf "failed: no reply from %s, 0/%d%s\n", host, tx, (dev == "" ? "" : " (from " dev ")")
        } else {
            printf "{\"host\":%s", js(host)
            if (dev != "") printf ",\"device\":%s", js(dev)
            printf ",\"sent\":%s,\"received\":%s,\"loss_pct\":%s", jn(tx), jn(rx), jn(loss)
            if (mn != "") printf ",\"rtt_ms\":{\"min\":%s,\"avg\":%s,\"max\":%s}", jn(mn), jn(av), jn(mx)
            printf ",\"lines\":["
            c = 0
            for (i = 1; i <= nl; i++) if (line[i] != "") printf "%s%s", (c++ > 0 ? "," : ""), js(line[i])
            printf "],\"result\":%s}\n", js(rcv > 0 ? "reached" : (tx == "" ? "failed" : "no-reply"))
        }
        if (rcv > 0) exit 0
        exit 1
    }' "$TMPD/out"
    exit $?
fi

if [ "$what" = trace ]; then
    command -v traceroute > /dev/null 2>&1 || { echo "absent: traceroute (busybox)"; exit 0; }
    set -- -n -q 1 -w 2 -m "$hops"
    [ -n "$DEV" ] && set -- "$@" -i "$DEV"
    [ -n "$fam" ] && set -- "$@" "-$fam"
    bg_start "$TMPD/out" traceroute "$@" "$host"
    bg_wait "$((hops * 2 + 5))"
    awk -v json="$JSON" -v host="$host" -v dev="$DEV" -v stopped="$BG_RC" "$AWK_LIB"'
    /^traceroute/ { head = $0; if (match($0, /\([^)]*\)/)) target = substr($0, RSTART + 1, RLENGTH - 2); next }
    $1 ~ /^[0-9]+$/ {
        n++; hop[n] = $1; ad[n] = ""; rt[n] = ""
        if ($2 != "*") { ad[n] = $2; rt[n] = $3 }
        if (ad[n] != "" && ad[n] == target) reached = 1
        next
    }
    { other = other (other == "" ? "" : "; ") $0 }
    END {
        if (json != 1) {
            if (head != "") print head
            for (i = 1; i <= n; i++) print " " hop[i] "  " (ad[i] == "" ? "*" : ad[i] "  " rt[i] " ms")
            if (reached) printf "ok: reached %s (%s) in %d hops%s\n", host, target, n, (dev == "" ? "" : " (from " dev ")")
            else if (stopped == 124) printf "failed: stopped after the time limit at hop %d, %s not reached\n", n, host
            else if (n == 0) printf "failed: traceroute gave no hops for %s%s\n", host, (other == "" ? "" : ": " other)
            else printf "failed: %s not reached in %d hops\n", host, n
        } else {
            printf "{\"host\":%s", js(host)
            if (target != "") printf ",\"address\":%s", js(target)
            if (dev != "") printf ",\"device\":%s", js(dev)
            printf ",\"hops\":["
            for (i = 1; i <= n; i++) printf "%s{\"hop\":%d,\"address\":%s,\"rtt_ms\":%s}", (i > 1 ? "," : ""), hop[i], (ad[i] == "" ? "null" : js(ad[i])), jn(rt[i])
            printf "],\"reached\":%s,\"result\":%s}\n", (reached ? "true" : "false"), js(reached ? "reached" : (stopped == 124 ? "timeout" : "not-reached"))
        }
        if (reached) exit 0
        exit 1
    }' "$TMPD/out"
    exit $?
fi

# --- tcp -------------------------------------------------------------------------
command -v nc > /dev/null 2>&1 || { echo "absent: nc (busybox, or package netcat)"; exit 0; }

# established: 0 when the socket nc holds is ESTABLISHED (state 01 in
# /proc/net/tcp or tcp6, found by the socket inode in /proc/PID/fd)
established() {
    _p="$(bg_pid)"
    [ -n "$_p" ] || return 1
    for _fd in /proc/"$_p"/fd/*; do
        _l="$(readlink "$_fd" 2> /dev/null)"
        case "$_l" in
            socket:\[*\]) _i="${_l#socket:[}"; _i="${_i%]}" ;;
            *) continue ;;
        esac
        if awk -v i="$_i" '$10 == i && $4 == "01" { f = 1 } END { exit !f }' "$ROOT/proc/net/tcp" "$ROOT/proc/net/tcp6" 2> /dev/null; then
            return 0
        fi
    done
    return 1
}

bg_start "$TMPD/out" nc "$host" "$port"
bg_wait "$tmo" established
w=$?
bg_stop
detail="$(head -n 3 "$TMPD/out" | tr '\n' ' ' | sed 's/ *$//')"
case "$w" in
    2) result=connected ;;
    1) result=timeout ;;
    *)
        if [ "$BG_RC" = 0 ]; then
            result=connected
        else
            case "$detail" in
                *[Rr]efused*) result=refused ;;
                *[Uu]nreachable*|*"No route"*) result=unreachable ;;
                *) result=failed ;;
            esac
        fi ;;
esac
case "$result" in
    connected) line="ok: connected to $host port $port"; detail='' ;;
    timeout) line="failed: no answer from $host port $port within $tmo s" ;;
    *) line="failed: $result: $host port $port${detail:+ ($detail)}" ;;
esac
if [ "$JSON" = 1 ]; then
    printf '%s\n' "$detail" | awk -v host="$host" -v port="$port" -v r="$result" "$AWK_LIB"'
    { d = $0 }
    END { printf "{\"host\":%s,\"port\":%s,\"result\":%s%s}\n", js(host), port, js(r), (d == "" ? "" : ",\"detail\":" js(d)) }'
else
    echo "$line"
fi
[ "$result" = connected ]
