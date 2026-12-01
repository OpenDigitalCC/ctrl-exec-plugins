#!/bin/sh
# openwrt-vpn - WireGuard status: each interface with its listening port,
# public key and addresses, and per peer the allowed addresses, endpoint,
# last handshake and traffic. Private and pre-shared keys are never read
# into the output. Changes nothing.
#
#   openwrt-vpn.sh status [--json] [--interface NAME]
#
# Config (uci network): interfaces with proto wireguard (listen_port,
# addresses) and their peer sections (wireguard_<interface>: public_key,
# description, allowed_ips, endpoint_host, endpoint_port,
# persistent_keepalive, route_allowed_ips).
# Live (`wg show all dump`, package wireguard-tools): listening port,
# public key, per peer endpoint, allowed IPs, latest handshake (epoch and
# seconds ago; 0 = never), rx and tx bytes, keepalive. The dump's private
# key and pre-shared key columns are cut out in the pipe that reads it, and
# the uci options whose name holds key, password, psk or secret (except
# public_key) are dropped as they are read; both are named under "left out".
# A peer in the config and live is shown once (joined by public key); a
# peer only in one of them says so. --interface NAME keeps one interface
# (exit 4 when there is no WireGuard interface of that name). At most 1000
# peers; more are counted ("truncated").
#
# Text (default): "interface ..." and "peer ..." lines, the names left out,
# "ok: ..." last. --json:
#   {"interfaces":[{"name","state","listen_port","public_key","addresses":[..],
#    "peers":[{"public_key","description","endpoint","allowed_ips":[..],
#    "latest_handshake","handshake_age_s","rx_bytes","tx_bytes",
#    "keepalive","configured","live"}]}],"left_out":[..],"truncated":N,
#    "sources":{"uci","wg"}}
# wg is ok, absent (no wireguard-tools: config only) or failed.
# --text is accepted and changes nothing.
#
# Root: wg show needs root.
# Exit: 0 ok, 2 usage, 4 no such WireGuard interface.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /sys.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-vpn.sh status [--json] [--interface NAME]   (text by default; --text accepted)" >&2
    exit 2
}

[ "${1:-}" = status ] || usage
shift
JSON=0
want=''
while [ $# -gt 0 ]; do
    case "$1" in
        --json) JSON=1; shift ;;
        --text) shift ;;
        --interface)
            if [ $# -lt 2 ] || ! ifname_ok "$2"; then
                echo "openwrt-vpn: --interface needs an interface name" >&2
                usage
            fi
            want="$2"
            shift 2 ;;
        *) usage ;;
    esac
done

tmp_init openwrt-vpn
REC="$TMPD/rec"
: > "$REC"

st_uci=absent
if command -v uci > /dev/null 2>&1; then
    if uci -q export network > /dev/null 2>&1; then
        st_uci=ok
        # secrets are replaced by an X row naming them, here in the pipe
        uci_rows network | awk -F "$TAB" -v OFS="$TAB" '
            ($1 == "O" || $1 == "L") && tolower($3) ~ /key|password|passwd|psk|secret/ && tolower($3) != "public_key" { if (!seen[$2, $3]++) print "X", $2, $3; next }
            { print }' | sed "s/^/U$TAB/" >> "$REC"
    else
        st_uci=failed
    fi
fi
st_wg=absent
if command -v wg > /dev/null 2>&1; then
    # interface lines: ifname private-key public-key port fwmark
    # peer lines: ifname public-key preshared-key endpoint allowed-ips
    #             latest-handshake rx tx keepalive
    # The key columns are left behind here: they never reach a file.
    if wg show interfaces > /dev/null 2>&1; then
        st_wg=ok
        wg show all dump 2> /dev/null | awk -F "$TAB" -v OFS="$TAB" '
            NF == 5 { print "WI", $1, $3, $4; next }
            NF == 9 { print "WP", $1, $2, $4, $5, $6, $7, $8, $9 }' >> "$REC"
    else
        st_wg=failed
    fi
fi
for d in "$ROOT"/sys/class/net/*; do
    [ -r "$d/operstate" ] && printf 'S\t%s\t%s\n' "${d##*/}" "$(cat "$d/operstate")" >> "$REC"
done

awk -F "$TAB" -v json="$JSON" -v want="$want" -v now="$(date +%s)" -v su="$st_uci" -v sw="$st_wg" "$AWK_LIB"'
function add(arr, k, v) { if (k in arr) arr[k] = arr[k] SUBSEP v; else arr[k] = v }
function jlist(s,    a, n, i, o) {
    if (s == "") return "[]"
    n = split(s, a, SUBSEP); o = ""
    for (i = 1; i <= n; i++) o = o (i > 1 ? "," : "") js(a[i])
    return "[" o "]"
}
function tl(s) { gsub(SUBSEP, ",", s); return dash(s) }
function newif(n) { if (!(n in isif)) { isif[n] = 1; nif++; ifs[nif] = n } }
function peer(i, pk,    k) {
    k = i SUBSEP pk
    if (!(k in pidx)) { npe[i]++; pidx[k] = npe[i]; pkey[i, npe[i]] = pk; tp++ }
    return pidx[k]
}
BEGIN { MAX = 1000 }
$1 == "U" && $2 == "X" { nx++; xs[nx] = $3; xo[nx] = $4; next }
$1 == "U" && $2 == "S" { sty[$3] = $4; ns++; sec[ns] = $3; next }
# test, then assign: busybox awk creates arr[k] before it evaluates the
# right-hand side of "arr[k] = (k in arr) ? .. : .."
$1 == "U" { add(uo, $3 SUBSEP $4, $5); next }
$1 == "S" { opst[$2] = $3; next }
$1 == "WI" { newif($2); live[$2] = 1; lport[$2] = $4; lpub[$2] = $3; next }
$1 == "WP" {
    newif($2); j = peer($2, $3)
    if (j > MAX) next
    pl[$2, j] = 1; pend[$2, j] = $4; pallow[$2, j] = $5; phs[$2, j] = $6; prx[$2, j] = $7; ptx[$2, j] = $8; pka[$2, j] = $9
    next
}
END {
    # the config: interfaces with proto wireguard, then their peers
    for (s = 1; s <= ns; s++) if (sty[sec[s]] == "interface" && uo[sec[s], "proto"] == "wireguard") { newif(sec[s]); conf[sec[s]] = 1 }
    for (s = 1; s <= ns; s++) {
        k = sec[s]
        if (sty[k] !~ /^wireguard_/) continue
        i = substr(sty[k], 11)
        if (!(i in isif)) continue
        pk = uo[k, "public_key"]
        if (pk == "") pk = "(no public_key in " k ")"
        j = peer(i, pk)
        if (j > MAX) continue
        pc[i, j] = 1; psec[i, j] = k; pdesc[i, j] = uo[k, "description"]
        if (!((i, j) in pend) || pend[i, j] == "(none)") {
            h = uo[k, "endpoint_host"]
            if (h != "") pend[i, j] = h (uo[k, "endpoint_port"] != "" ? ":" uo[k, "endpoint_port"] : "")
        }
        if (pallow[i, j] == "") { a = uo[k, "allowed_ips"]; gsub(SUBSEP, ",", a); pallow[i, j] = a }
        if (pka[i, j] == "" && uo[k, "persistent_keepalive"] != "") pka[i, j] = uo[k, "persistent_keepalive"]
    }
    for (x = 1; x <= nx; x++) if ((xs[x] in conf) || sty[xs[x]] ~ /^wireguard_/) add(left, 1, "network." xs[x] "." xo[x])
    if (sw == "ok") for (i in live) { add(left, 1, i ": private key (wg show)"); add(left, 1, i ": pre-shared keys of its peers (wg show)") }
    if (want != "" && !(want in isif)) { print "not found: no WireGuard interface " want > "/dev/stderr"; exit 4 }
    trunc = (tp > MAX) ? tp - MAX : 0
    npeers = 0; recent = 0
    if (json != 1) {
        for (x = 1; x <= nif; x++) {
            i = ifs[x]
            if (want != "" && i != want) continue
            port = (lport[i] != "") ? lport[i] : uo[i, "listen_port"]
            print "interface " i " state=" dash(opst[i]) " listen_port=" dash(port) " public_key=" dash(lpub[i]) " addresses=" tl(uo[i, "addresses"]) (i in live ? "" : (sw == "ok" ? " live=no" : ""))
            n = (npe[i] > MAX) ? MAX : npe[i]
            for (j = 1; j <= n; j++) {
                npeers++
                hs = phs[i, j]; age = (hs != "" && hs > 0) ? now - hs : ""
                if (age != "" && age <= 180) recent++
                print "peer " i (pdesc[i, j] != "" ? " description=" pdesc[i, j] : "") " public_key=" pkey[i, j] " endpoint=" dash(pend[i, j] == "(none)" ? "" : pend[i, j]) " allowed_ips=" dash(pallow[i, j] == "(none)" ? "" : pallow[i, j]) " handshake=" (hs == "" ? "-" : (hs == 0 ? "never" : age "s-ago")) " rx_bytes=" dash(prx[i, j]) " tx_bytes=" dash(ptx[i, j]) " keepalive=" dash(pka[i, j] == "off" ? "" : pka[i, j]) ((i, j) in pc ? "" : " configured=no") ((i, j) in pl ? "" : (sw == "ok" ? " live=no" : ""))
            }
        }
        if (1 in left) print "left out (secret): " tl(left[1])
        if (sw != "ok") print "wg: " sw (sw == "absent" ? " (package wireguard-tools): configuration only, no live state" : "")
        if (trunc > 0) printf "truncated: %d peers left out (at most %d per interface)\n", trunc, MAX
        printf "ok: %d WireGuard interface%s, %d peers, %d with a handshake in the last 180 s\n", (want == "" ? nif : 1), ((want == "" ? nif : 1) == 1 ? "" : "s"), npeers, recent
        exit 0
    }
    printf "{\"interfaces\":["
    c = 0
    for (x = 1; x <= nif; x++) {
        i = ifs[x]
        if (want != "" && i != want) continue
        port = (lport[i] != "") ? lport[i] : uo[i, "listen_port"]
        printf "%s{\"name\":%s", (c++ > 0 ? "," : ""), js(i)
        if (opst[i] != "") printf ",\"state\":%s", js(opst[i])
        if (port != "") printf ",\"listen_port\":%s", jn(port)
        if (lpub[i] != "") printf ",\"public_key\":%s", js(lpub[i])
        printf ",\"addresses\":%s,\"configured\":%s,\"live\":%s,\"peers\":[", jlist(uo[i, "addresses"]), (i in conf ? "true" : "false"), (i in live ? "true" : "false")
        n = (npe[i] > MAX) ? MAX : npe[i]
        for (j = 1; j <= n; j++) {
            printf "%s{\"public_key\":%s", (j > 1 ? "," : ""), js(pkey[i, j])
            if (pdesc[i, j] != "") printf ",\"description\":%s", js(pdesc[i, j])
            if (pend[i, j] != "" && pend[i, j] != "(none)") printf ",\"endpoint\":%s", js(pend[i, j])
            a = (pallow[i, j] == "(none)") ? "" : pallow[i, j]; gsub(",", SUBSEP, a)
            printf ",\"allowed_ips\":%s", jlist(a)
            hs = phs[i, j]
            if (hs != "") printf ",\"latest_handshake\":%s,\"handshake_age_s\":%s", jn(hs), (hs > 0 ? now - hs : "null")
            if (prx[i, j] != "") printf ",\"rx_bytes\":%s,\"tx_bytes\":%s", jn(prx[i, j]), jn(ptx[i, j])
            if (pka[i, j] != "" && pka[i, j] != "off") printf ",\"keepalive\":%s", jn(pka[i, j])
            printf ",\"configured\":%s,\"live\":%s}", ((i, j) in pc ? "true" : "false"), ((i, j) in pl ? "true" : "false")
        }
        printf "]}"
    }
    printf "],\"left_out\":%s,\"truncated\":%d,\"sources\":{\"uci\":%s,\"wg\":%s}}\n", jlist(left[1]), trunc, js(su), js(sw)
}' "$REC"
