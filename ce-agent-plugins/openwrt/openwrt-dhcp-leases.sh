#!/bin/sh
# openwrt-dhcp-leases - the current DHCP leases per network, and each
# network's pool. Changes nothing.
#
#   openwrt-dhcp-leases.sh list [--json] [--network NAME]
#
# Pools: each uci dhcp section of type dhcp (its interface, start, limit,
# leasetime, ignore, dhcpv4, dhcpv6, ra) with the subnet of its interface
# (uci network ipaddr/netmask or CIDR) and the address range the start and
# limit give (as dnsmasq counts: start is an offset in the subnet).
# IPv4 leases: dnsmasq's lease file (uci dhcp.@dnsmasq[0].leasefile,
# default /tmp/dhcp.leases): address, MAC, host name, expiry (epoch, and
# seconds left; 0 = never) and the network whose subnet holds the address.
# IPv6 leases: odhcpd over ubus (`ubus call dhcp ipv6leases`): device,
# addresses, DUID, IAID, host name, seconds valid; the network found by its
# device. --network NAME keeps one network's pool and leases (exit 4 when
# there is no such dhcp section). At most 2000 leases; more are counted
# ("truncated").
#
# Text (default): "pool ..." then "lease ..." lines, "ok: ..." last. --json:
#   {"pools":[{"network","interface","subnet","start","limit","first",
#     "last","leasetime","ignore","dhcpv4","dhcpv6","ra"}],
#    "leases":[{"family","network","address","mac","hostname","expires",
#     "remaining_s"}, {"family":"ipv6","network","device","addresses":[..],
#     "duid","iaid","hostname","valid_s"}],
#    "truncated":N,"sources":{"dnsmasq","odhcpd"}}
# A source is ok, absent or failed. --text is accepted and changes nothing.
#
# Root: none needed under OpenWrt's defaults (odhcpd's ubus object may need
# it; it is then reported failed).
# Exit: 0 ok, 2 usage, 4 no such network.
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
    echo "usage: openwrt-dhcp-leases.sh list [--json] [--network NAME]   (text by default; --text accepted)" >&2
    exit 2
}

[ "${1:-}" = list ] || usage
shift
JSON=0
net=''
while [ $# -gt 0 ]; do
    case "$1" in
        --json) JSON=1; shift ;;
        --text) shift ;;
        --network)
            if [ $# -lt 2 ] || ! ifname_ok "$2"; then
                echo "openwrt-dhcp-leases: --network needs a network name" >&2
                usage
            fi
            net="$2"
            shift 2 ;;
        *) usage ;;
    esac
done

tmp_init openwrt-dhcp-leases
REC="$TMPD/rec"
: > "$REC"

lf=/tmp/dhcp.leases
if command -v uci > /dev/null 2>&1; then
    for c in network dhcp; do
        uci_rows "$c" | sed "s/^/U$TAB$c$TAB/" >> "$REC"
    done
    l="$(uci -q get 'dhcp.@dnsmasq[0].leasefile' 2> /dev/null)"
    [ -n "$l" ] && lf="$l"
fi
if [ -n "$net" ] && ! grep -q "^U${TAB}dhcp${TAB}S${TAB}${net}${TAB}dhcp${TAB}" "$REC"; then
    echo "not found: no dhcp section $net" >&2
    exit 4
fi

st_dnsmasq=absent
if [ -f "$ROOT$lf" ]; then
    if [ -r "$ROOT$lf" ]; then
        st_dnsmasq=ok
        awk 'NF >= 3 { printf "L\t%s\t%s\t%s\t%s\n", $1, $2, $3, ($4 == "*" ? "" : $4) }' "$ROOT$lf" >> "$REC"
    else
        st_dnsmasq=failed
    fi
fi
st_odhcpd=absent
if command -v ubus > /dev/null 2>&1; then
    if ubus call dhcp ipv6leases > "$TMPD/v6" 2> /dev/null; then
        st_odhcpd=ok
        jflat < "$TMPD/v6" | sed "s/^/V$TAB/" >> "$REC"
    elif ubus list dhcp > /dev/null 2>&1; then
        st_odhcpd=failed
    fi
    ubus call network.interface dump 2> /dev/null | jflat | sed "s/^/I$TAB/" >> "$REC"
fi

awk -F "$TAB" -v json="$JSON" -v want="$net" -v now="$(date +%s)" -v sd="$st_dnsmasq" -v so="$st_odhcpd" "$AWK_LIB"'
function ip2n(a,    p) { if (split(a, p, ".") != 4) return -1; return ((p[1] * 256 + p[2]) * 256 + p[3]) * 256 + p[4] }
function n2ip(n) { return int(n / 16777216) "." int(n / 65536) % 256 "." int(n / 256) % 256 "." n % 256 }
function m2len(m,    n, b, l) { n = ip2n(m); l = 0; for (b = 2147483648; b >= 1; b /= 2) { if (n >= b) { n -= b; l++ } else break }; return l }
function p2(l,    r) { r = 1; while (l-- > 0) r *= 2; return r }
BEGIN { MAX = 2000 }
$1 == "U" {
    if ($3 == "S") { if ($2 == "dhcp" && $5 == "dhcp") { np++; pool[np] = $4 }; next }
    if ($2 == "network" && $5 == "ipaddr" && !(($4) in nip)) nip[$4] = $6
    if ($2 == "network" && $5 == "netmask") nmask[$4] = $6
    if ($2 == "dhcp") po[$4, $5] = $6
    next
}
$1 == "L" { nl++; if (nl > MAX) { trunc++; next }; lexp[nl] = $2; lmac[nl] = tolower($3); lip[nl] = $4; lhost[nl] = $5; next }
$1 == "I" {
    n = split($2, p, "/")
    if (p[1] == "interface" && n == 3 && (p[3] == "interface" || p[3] == "l3_device")) ifd[p[2], p[3]] = $3
    next
}
$1 == "V" {
    n = split($2, p, "/")
    # device/<dev>/leases/<n>/<key>[/<m>/<key>]
    if (p[1] != "device" || p[3] != "leases" || n < 5) next
    k = p[2] SUBSEP p[4]
    if (!(k in vseen)) { vseen[k] = 1; nv++; if (nv > MAX) { trunc++; next }; vkey[nv] = k; vdev[nv] = p[2] }
    if (n == 5) vf[k, p[5]] = $3
    if (n == 7 && p[5] == "ipv6-addr" && p[7] == "address") vaddr[k] = vaddr[k] (vaddr[k] == "" ? "" : SUBSEP) $3
    if (n == 7 && p[5] == "ipv6-addr" && p[7] == "mask") vmask[k, p[6]] = $3
    next
}
END {
    if (nl > MAX) nl = MAX
    if (nv > MAX) nv = MAX
    # each pool: the subnet of its interface, the range
    for (i = 1; i <= np; i++) {
        s = pool[i]; itf = po[s, "interface"]; if (itf == "") itf = s
        pif[i] = itf
        a = nip[itf]; m = nmask[itf]; l = -1
        if (index(a, "/")) { l = substr(a, index(a, "/") + 1) + 0; a = substr(a, 1, index(a, "/") - 1) }
        else if (m != "") l = m2len(m)
        if (a == "" || ip2n(a) < 0 || l < 0 || l > 30) continue
        size = p2(32 - l)
        base = ip2n(a) - ip2n(a) % size
        psub[i] = n2ip(base) "/" l; pbase[i] = base; psize[i] = size
        st = (po[s, "start"] == "") ? 100 : po[s, "start"] + 0
        li = (po[s, "limit"] == "") ? 150 : po[s, "limit"] + 0
        f = base + st; la = f + li - 1
        if (la > base + size - 2) la = base + size - 2
        if (f <= base + size - 2) { pfirst[i] = n2ip(f); plast[i] = n2ip(la) }
        for (d in ifd) { split(d, dd, SUBSEP); if (dd[2] == "interface" && ifd[d] == itf) pdev[i] = ifd[dd[1], "l3_device"] }
    }
    # the network of each lease
    for (j = 1; j <= nl; j++) {
        x = ip2n(lip[j]); lnet[j] = ""
        lfam[j] = (index(lip[j], ":") ? "ipv6" : "ipv4")
        if (x >= 0) for (i = 1; i <= np; i++) if (psize[i] && x >= pbase[i] && x < pbase[i] + psize[i]) { lnet[j] = pool[i]; break }
    }
    for (j = 1; j <= nv; j++) { vnet[j] = ""; for (i = 1; i <= np; i++) if (pdev[i] != "" && pdev[i] == vdev[j]) { vnet[j] = pool[i]; break } }
    shown = 0
    if (json != 1) {
        for (i = 1; i <= np; i++) {
            s = pool[i]
            if (want != "" && s != want) continue
            line = "pool " s " interface=" pif[i] " subnet=" dash(psub[i])
            if (po[s, "ignore"] == "1") line = line " ignore=1 (no DHCPv4)"
            else line = line " range=" dash(pfirst[i]) "-" dash(plast[i]) " leasetime=" dash(po[s, "leasetime"] == "" ? "12h" : po[s, "leasetime"])
            if (po[s, "dhcpv4"] != "") line = line " dhcpv4=" po[s, "dhcpv4"]
            if (po[s, "dhcpv6"] != "") line = line " dhcpv6=" po[s, "dhcpv6"]
            if (po[s, "ra"] != "") line = line " ra=" po[s, "ra"]
            print line
        }
        for (j = 1; j <= nl; j++) {
            if (want != "" && lnet[j] != want) continue
            shown++
            r = (lexp[j] == 0) ? "never" : ((lexp[j] - now > 0) ? (lexp[j] - now) "s" : "expired")
            print "lease " lfam[j] " " lip[j] " mac=" lmac[j] " hostname=" dash(lhost[j]) " network=" dash(lnet[j]) " expires_in=" r
        }
        for (j = 1; j <= nv; j++) {
            if (want != "" && vnet[j] != want) continue
            shown++
            k = vkey[j]; ad = vaddr[k]; gsub(SUBSEP, ",", ad)
            print "lease ipv6 " dash(ad) " duid=" dash(vf[k, "duid"]) " iaid=" dash(vf[k, "iaid"]) " hostname=" dash(vf[k, "hostname"]) " device=" vdev[j] " network=" dash(vnet[j]) " valid=" dash(vf[k, "valid"]) "s"
        }
        if (trunc > 0) printf "truncated: %d leases left out (at most %d per family)\n", trunc, MAX
        if (sd != "ok" || so != "ok") print "sources: dnsmasq=" sd " odhcpd=" so
        printf "ok: %d leases%s\n", shown, (want == "" ? "" : " on " want)
        exit
    }
    printf "{\"pools\":["
    c = 0
    for (i = 1; i <= np; i++) {
        s = pool[i]
        if (want != "" && s != want) continue
        printf "%s{\"network\":%s,\"interface\":%s", (c++ > 0 ? "," : ""), js(s), js(pif[i])
        if (psub[i] != "") printf ",\"subnet\":%s", js(psub[i])
        if (pfirst[i] != "") printf ",\"first\":%s,\"last\":%s", js(pfirst[i]), js(plast[i])
        nk = split("start limit leasetime ignore dhcpv4 dhcpv6 ra", ks, " ")
        for (q = 1; q <= nk; q++) if (po[s, ks[q]] != "") printf ",%s:%s", js(ks[q]), js(po[s, ks[q]])
        printf "}"
    }
    printf "],\"leases\":["
    c = 0
    for (j = 1; j <= nl; j++) {
        if (want != "" && lnet[j] != want) continue
        printf "%s{\"family\":%s,\"address\":%s,\"mac\":%s", (c++ > 0 ? "," : ""), js(lfam[j]), js(lip[j]), js(lmac[j])
        if (lnet[j] != "") printf ",\"network\":%s", js(lnet[j])
        if (lhost[j] != "") printf ",\"hostname\":%s", js(lhost[j])
        printf ",\"expires\":%s", jn(lexp[j])
        if (lexp[j] != 0) printf ",\"remaining_s\":%d", (lexp[j] - now > 0 ? lexp[j] - now : 0)
        printf "}"
    }
    for (j = 1; j <= nv; j++) {
        if (want != "" && vnet[j] != want) continue
        k = vkey[j]; ad = vaddr[k]
        n = split(ad, aa, SUBSEP); o = ""
        for (q = 1; q <= n; q++) o = o (q > 1 ? "," : "") js(aa[q])
        printf "%s{\"family\":\"ipv6\",\"device\":%s", (c++ > 0 ? "," : ""), js(vdev[j])
        if (vnet[j] != "") printf ",\"network\":%s", js(vnet[j])
        printf ",\"addresses\":[%s]", o
        if (vf[k, "duid"] != "") printf ",\"duid\":%s", js(vf[k, "duid"])
        if (vf[k, "iaid"] != "") printf ",\"iaid\":%s", jn(vf[k, "iaid"])
        if (vf[k, "hostname"] != "") printf ",\"hostname\":%s", js(vf[k, "hostname"])
        if (vf[k, "valid"] != "") printf ",\"valid_s\":%s", jn(vf[k, "valid"])
        printf "}"
    }
    printf "],\"truncated\":%d,\"sources\":{\"dnsmasq\":%s,\"odhcpd\":%s}}\n", trunc, js(sd), js(so)
}' "$REC"
