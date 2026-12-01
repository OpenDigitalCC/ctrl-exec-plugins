#!/bin/sh
# openwrt-interfaces - the router's interfaces as netifd and the kernel see
# them now. Changes nothing.
#
#   openwrt-interfaces.sh show [--json]
#
# Logical interfaces (`ubus call network.interface dump`, netifd): name, up,
# proto, device, uptime, IPv4 and IPv6 addresses, delegated IPv6 prefixes,
# the prefixes assigned to it, the default gateway, DNS servers and the
# proto's own data (for DHCP the lease: leasetime and what else udhcpc
# gave; netifd keeps no lease expiry, so none is shown).
# Devices (/sys/class/net): operstate, carrier, MAC, MTU, speed and duplex
# (when the driver tells), the bridge it is a port of, and the counters
# rx/tx bytes, packets, errors and dropped.
# At most 256 of each; more are counted and left out ("truncated").
#
# Text (default): "interface ..." and "device ..." lines, "ok: ..." last.
# --json: {"interfaces":[{"name","up","proto","device","uptime_s",
#   "ipv4":[..],"ipv6":[..],"ipv6_prefix":[..],"ipv6_assigned":[..],
#   "gateway","gateway6","dns":[..],"data":{..}}],
#  "devices":[{"name","operstate","carrier","mac","mtu","speed_mbps",
#   "duplex","port_of","rx_bytes",..,"tx_dropped"}],
#  "truncated":{"interfaces":N,"devices":N},"sources":{"netifd":..,"sysfs":..}}
# A source is ok, absent (no ubus) or failed. --text is accepted and changes
# nothing.
#
# Root: none needed under OpenWrt's defaults.
# Exit: 0 ok, 2 usage.
#
# POSIX sh for busybox ash: no bashisms.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-interfaces.sh show [--json]   (text by default; --text accepted)" >&2
    exit 2
}

[ "${1:-}" = show ] || usage
shift
JSON=0
for a in "$@"; do
    case "$a" in
        --json) JSON=1 ;;
        --text) ;;
        *) usage ;;
    esac
done

tmp_init openwrt-interfaces
REC="$TMPD/rec"
: > "$REC"

st_netifd=absent
if command -v ubus > /dev/null 2>&1; then
    if ubus call network.interface dump > "$TMPD/dump" 2> /dev/null; then
        st_netifd=ok
        jflat < "$TMPD/dump" | sed 's/^/I\t/' >> "$REC"
    else
        st_netifd=failed
    fi
fi

st_sysfs=absent
for d in "$ROOT"/sys/class/net/*; do
    [ -d "$d" ] || continue
    st_sysfs=ok
    n="${d##*/}"
    for f in operstate carrier address mtu speed duplex; do
        v="$(cat "$d/$f" 2> /dev/null)"
        [ -n "$v" ] && printf 'D\t%s\t%s\t%s\n' "$n" "$f" "$v" >> "$REC"
    done
    for f in rx_bytes tx_bytes rx_packets tx_packets rx_errors tx_errors rx_dropped tx_dropped; do
        v="$(cat "$d/statistics/$f" 2> /dev/null)"
        [ -n "$v" ] && printf 'D\t%s\t%s\t%s\n' "$n" "$f" "$v" >> "$REC"
    done
    if [ -L "$d/master" ] || [ -e "$d/master" ]; then
        m="$(readlink "$d/master" 2> /dev/null)"
        [ -n "$m" ] && printf 'D\t%s\tport_of\t%s\n' "$n" "${m##*/}" >> "$REC"
    fi
    printf 'D\t%s\t-\t-\n' "$n" >> "$REC"
done

awk -F "$TAB" -v json="$JSON" -v sn="$st_netifd" -v ss="$st_sysfs" "$AWK_LIB"'
function add(arr, k, v) { if (k in arr) arr[k] = arr[k] SUBSEP v; else arr[k] = v }
function jarr(s,    a, n, i, o) {
    if (s == "") return "[]"
    n = split(s, a, SUBSEP); o = ""
    for (i = 1; i <= n; i++) o = o (i > 1 ? "," : "") js(a[i])
    return "[" o "]"
}
function tl(s) { gsub(SUBSEP, ",", s); return dash(s) }
function dur(s,    d, h, m) {
    if (s == "") return "-"
    d = int(s / 86400); h = int((s % 86400) / 3600); m = int((s % 3600) / 60)
    return (d > 0 ? d "d" : "") h "h" m "m"
}
$1 == "I" {
    np = split($2, p, "/")
    if (p[1] != "interface" || np < 3) next
    i = p[2] + 1
    if (i > nif) nif = i
    if (np == 3) { f[i, p[3]] = $3; next }
    sec = p[3]
    if (sec == "ipv4-address" || sec == "ipv6-address" || sec == "ipv6-prefix" || sec == "ipv6-prefix-assignment") {
        if (np == 5 && p[5] == "address") a[i, sec, p[4]] = $3
        if (np == 5 && p[5] == "mask") m[i, sec, p[4]] = $3
        if (p[4] + 1 > na[i, sec]) na[i, sec] = p[4] + 1
        next
    }
    if (sec == "route" && np == 5) { r[i, p[4], p[5]] = $3; if (p[4] + 1 > nr[i]) nr[i] = p[4] + 1; next }
    if (sec == "dns-server" && np == 4) { add(dns, i, $3); next }
    if (sec == "data" && np == 4 && tolower(p[4]) ~ /key|password|passwd|psk|secret/) { add(left, 1, f[i, "interface"] ".data." p[4]); next }
    if (sec == "data" && np == 4) { if (!((i, p[4]) in dseen)) { dseen[i, p[4]] = 1; add(dkeys, i, p[4]) }; dval[i, p[4]] = $3; next }
    next
}
$1 == "D" {
    if (!($2 in dseen2)) { dseen2[$2] = 1; ndev++; dev[ndev] = $2 }
    if ($3 != "-") dv[$2, $3] = $4
    next
}
function addrs(i, sec,    j, s) {
    s = ""
    for (j = 0; j < na[i, sec]; j++) if (a[i, sec, j] != "") s = s (s == "" ? "" : SUBSEP) a[i, sec, j] "/" m[i, sec, j]
    return s
}
function gw(i, fam,    j, t) {
    for (j = 0; j < nr[i]; j++) {
        t = r[i, j, "target"]
        if (r[i, j, "mask"] == "0" && ((fam == 4 && t == "0.0.0.0") || (fam == 6 && t == "::"))) return r[i, j, "nexthop"]
    }
    return ""
}
END {
    MAX = 256
    tif = (nif > MAX) ? nif - MAX : 0; if (nif > MAX) nif = MAX
    tdev = (ndev > MAX) ? ndev - MAX : 0; if (ndev > MAX) ndev = MAX
    nup = 0
    for (i = 1; i <= nif; i++) if (f[i, "up"] == "true") nup++
    if (json != 1) {
        for (i = 1; i <= nif; i++) {
            line = "interface " f[i, "interface"] " up=" (f[i, "up"] == "true" ? "yes" : "no") " proto=" dash(f[i, "proto"]) " device=" dash(f[i, "l3_device"] != "" ? f[i, "l3_device"] : f[i, "device"])
            if (f[i, "up"] == "true") line = line " uptime=" dur(f[i, "uptime"])
            s = addrs(i, "ipv4-address"); if (s != "") line = line " ipv4=" tl(s)
            s = addrs(i, "ipv6-address"); if (s != "") line = line " ipv6=" tl(s)
            s = addrs(i, "ipv6-prefix"); if (s != "") line = line " ipv6_prefix=" tl(s)
            s = addrs(i, "ipv6-prefix-assignment"); if (s != "") line = line " ipv6_assigned=" tl(s)
            s = gw(i, 4); if (s != "") line = line " gateway=" s
            s = gw(i, 6); if (s != "") line = line " gateway6=" s
            if (i in dns) line = line " dns=" tl(dns[i])
            if (i in dkeys) {
                n = split(dkeys[i], dk, SUBSEP)
                for (j = 1; j <= n; j++) line = line " " dk[j] "=" dval[i, dk[j]]
            }
            print line
        }
        for (k = 1; k <= ndev; k++) {
            d = dev[k]
            line = "device " d " operstate=" dash(dv[d, "operstate"]) " carrier=" dash(dv[d, "carrier"]) " mac=" dash(dv[d, "address"]) " mtu=" dash(dv[d, "mtu"])
            if (dv[d, "speed"] != "" && dv[d, "speed"] + 0 > 0) line = line " speed=" dv[d, "speed"] "Mb/s"
            if (dv[d, "duplex"] != "" && dv[d, "duplex"] != "unknown") line = line " duplex=" dv[d, "duplex"]
            if (dv[d, "port_of"] != "") line = line " port_of=" dv[d, "port_of"]
            line = line " rx_bytes=" dash(dv[d, "rx_bytes"]) " tx_bytes=" dash(dv[d, "tx_bytes"]) " rx_errors=" dash(dv[d, "rx_errors"]) " tx_errors=" dash(dv[d, "tx_errors"]) " rx_dropped=" dash(dv[d, "rx_dropped"]) " tx_dropped=" dash(dv[d, "tx_dropped"])
            print line
        }
        if (1 in left) print "left out (secret): " tl(left[1])
        if (sn != "ok") print "netifd: " sn " (ubus call network.interface dump)"
        if (tif + tdev > 0) printf "truncated: %d interfaces, %d devices left out (at most %d of each)\n", tif, tdev, MAX
        printf "ok: %d interfaces (%d up), %d devices\n", nif, nup, ndev
        exit
    }
    printf "{\"interfaces\":["
    for (i = 1; i <= nif; i++) {
        printf "%s{\"name\":%s,\"up\":%s", (i > 1 ? "," : ""), js(f[i, "interface"]), jb(f[i, "up"])
        if (f[i, "proto"] != "") printf ",\"proto\":%s", js(f[i, "proto"])
        s = (f[i, "l3_device"] != "") ? f[i, "l3_device"] : f[i, "device"]
        if (s != "") printf ",\"device\":%s", js(s)
        if (f[i, "uptime"] != "") printf ",\"uptime_s\":%s", jn(f[i, "uptime"])
        printf ",\"ipv4\":%s,\"ipv6\":%s,\"ipv6_prefix\":%s,\"ipv6_assigned\":%s", jarr(addrs(i, "ipv4-address")), jarr(addrs(i, "ipv6-address")), jarr(addrs(i, "ipv6-prefix")), jarr(addrs(i, "ipv6-prefix-assignment"))
        s = gw(i, 4); if (s != "") printf ",\"gateway\":%s", js(s)
        s = gw(i, 6); if (s != "") printf ",\"gateway6\":%s", js(s)
        printf ",\"dns\":%s,\"data\":{", jarr(dns[i])
        if (i in dkeys) {
            n = split(dkeys[i], dk, SUBSEP)
            for (j = 1; j <= n; j++) printf "%s%s:%s", (j > 1 ? "," : ""), js(dk[j]), js(dval[i, dk[j]])
        }
        printf "}}"
    }
    printf "],\"devices\":["
    for (k = 1; k <= ndev; k++) {
        d = dev[k]
        printf "%s{\"name\":%s", (k > 1 ? "," : ""), js(d)
        if (dv[d, "operstate"] != "") printf ",\"operstate\":%s", js(dv[d, "operstate"])
        if (dv[d, "carrier"] != "") printf ",\"carrier\":%s", jb(dv[d, "carrier"])
        if (dv[d, "address"] != "") printf ",\"mac\":%s", js(dv[d, "address"])
        if (dv[d, "mtu"] != "") printf ",\"mtu\":%s", jn(dv[d, "mtu"])
        if (dv[d, "speed"] != "" && dv[d, "speed"] + 0 > 0) printf ",\"speed_mbps\":%s", jn(dv[d, "speed"])
        if (dv[d, "duplex"] != "" && dv[d, "duplex"] != "unknown") printf ",\"duplex\":%s", js(dv[d, "duplex"])
        if (dv[d, "port_of"] != "") printf ",\"port_of\":%s", js(dv[d, "port_of"])
        nc = split("rx_bytes tx_bytes rx_packets tx_packets rx_errors tx_errors rx_dropped tx_dropped", cn, " ")
        for (j = 1; j <= nc; j++) if (dv[d, cn[j]] != "") printf ",\"%s\":%s", cn[j], jn(dv[d, cn[j]])
        printf "}"
    }
    printf "],\"left_out\":%s,\"truncated\":{", jarr(left[1])
    printf "\"interfaces\":%d,\"devices\":%d},\"sources\":{\"netifd\":%s,\"sysfs\":%s}}\n", tif, tdev, js(sn), js(ss)
}' "$REC"
