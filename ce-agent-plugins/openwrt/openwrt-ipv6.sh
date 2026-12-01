#!/bin/sh
# openwrt-ipv6 - the router's IPv6 state: outer addresses, the delegated
# prefix, what each network was handed, and the RA and DHCPv6 settings.
# Changes nothing.
#
#   openwrt-ipv6.sh show [--json]
#
# Live (`ubus call network.interface dump`): per logical interface its IPv6
# addresses, the prefixes delegated to it (ipv6-prefix, from upstream on
# the outer side) and the prefixes assigned to it (ipv6-prefix-assignment,
# carved from those or from the ULA), with preferred and valid lifetimes in
# seconds as netifd reports them; the IPv6 default routes (`ip -6 route`).
# Config (uci): network.globals.ula_prefix; per interface ip6assign,
# ip6hint, ip6class, ip6ifaceid, reqaddress, reqprefix; per dhcp section
# (odhcpd) ra, dhcpv6, ndp, ra_flags, ra_management, ra_default, ra_slaac;
# odhcpd's maindhcp. Whether IPv6 traffic may come in is the firewall's
# (openwrt-firewall-show), not this.
#
# Text (default): "ula_prefix", "interface", "network", "dhcp" and "route6"
# lines, "ok: ..." last. --json:
#   {"ula_prefix","interfaces":[{"name","up","device","addresses":[{"address",
#    "preferred","valid"}],"delegated":[..],"assigned":[..]}],
#    "networks":[{"name","options":{..}}],"dhcp":[{"name","options":{..}}],
#    "odhcpd":{..},"default_routes":[{"via","dev"}],
#    "sources":{"netifd","uci","ip"}}
# A source is ok, absent or failed. --text is accepted and changes nothing.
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
    echo "usage: openwrt-ipv6.sh show [--json]   (text by default; --text accepted)" >&2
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

tmp_init openwrt-ipv6
REC="$TMPD/rec"
: > "$REC"

st_netifd=absent
if command -v ubus > /dev/null 2>&1; then
    if ubus call network.interface dump > "$TMPD/dump" 2> /dev/null; then
        st_netifd=ok
        jflat < "$TMPD/dump" | sed "s/^/I$TAB/" >> "$REC"
    else
        st_netifd=failed
    fi
fi
st_uci=absent
if command -v uci > /dev/null 2>&1; then
    st_uci=ok
    for c in network dhcp; do
        if uci -q export "$c" > /dev/null 2>&1; then
            uci_rows "$c" | sed "s/^/U$TAB$c$TAB/" >> "$REC"
        else
            st_uci=failed
        fi
    done
fi
st_ip=absent
if command -v ip > /dev/null 2>&1; then
    if ip -6 route show > "$TMPD/r6" 2> /dev/null; then
        st_ip=ok
        awk '$1 == "default" {
            via = ""; dev = ""
            for (i = 2; i < NF; i++) { if ($i == "via") via = $(i + 1); if ($i == "dev") dev = $(i + 1) }
            printf "R\t%s\t%s\n", via, dev
        }' "$TMPD/r6" >> "$REC"
    else
        st_ip=failed
    fi
fi

awk -F "$TAB" -v json="$JSON" -v sn="$st_netifd" -v su="$st_uci" -v si="$st_ip" "$AWK_LIB"'
function add(arr, k, v) { if (k in arr) arr[k] = arr[k] SUBSEP v; else arr[k] = v }
function jlist(s,    a, n, i, o) {
    n = split(s, a, SUBSEP); o = ""
    for (i = 1; i <= n; i++) o = o (i > 1 ? "," : "") js(a[i])
    return "[" o "]"
}
BEGIN {
    netopts = " ip6assign ip6hint ip6class ip6ifaceid reqaddress reqprefix proto "
    dhcpopts = " interface ra dhcpv6 ndp ra_flags ra_management ra_default ra_slaac "
    odopts = " maindhcp leasefile "
}
$1 == "I" {
    np = split($2, p, "/")
    if (p[1] != "interface" || np < 3) next
    i = p[2] + 1
    if (i > nif) nif = i
    if (np == 3) { f[i, p[3]] = $3; next }
    s = p[3]
    if ((s == "ipv6-address" || s == "ipv6-prefix" || s == "ipv6-prefix-assignment") && np == 5) {
        e[i, s, p[4], p[5]] = $3
        if (p[4] + 1 > ne[i, s]) ne[i, s] = p[4] + 1
    }
    next
}
$1 == "U" {
    c = $2
    if ($3 == "S") { k = c SUBSEP $4; ty[k] = $5; if (c == "network" && $5 == "interface") add(nets, 1, $4); if (c == "dhcp" && $5 == "dhcp") add(dh, 1, $4); if (c == "dhcp" && $5 == "odhcpd") od = $4; next }
    k = c SUBSEP $4
    if (c == "network" && $4 == "globals" && $5 == "ula_prefix") { ula = $6; next }
    if (c == "network" && index(netopts, " " $5 " ") > 0) { if (!((k, $5) in ov)) add(on, k, $5); add(ov, k SUBSEP $5, $6); next }
    if (c == "dhcp" && index(dhcpopts " " odopts, " " $5 " ") > 0) { if (!((k, $5) in ov)) add(on, k, $5); add(ov, k SUBSEP $5, $6); next }
    next
}
$1 == "R" { nr++; rvia[nr] = $2; rdev[nr] = $3; next }
function ents(i, s, js_,    j, o, a) {
    o = ""
    for (j = 0; j < ne[i, s]; j++) {
        a = e[i, s, j, "address"]
        if (a == "") continue
        if (js_) {
            o = o (o == "" ? "" : ",") "{\"address\":" js(a "/" e[i, s, j, "mask"])
            if (e[i, s, j, "preferred"] != "") o = o ",\"preferred\":" jn(e[i, s, j, "preferred"])
            if (e[i, s, j, "valid"] != "") o = o ",\"valid\":" jn(e[i, s, j, "valid"])
            o = o "}"
        } else {
            o = o (o == "" ? "" : ",") a "/" e[i, s, j, "mask"]
            if (e[i, s, j, "valid"] != "") o = o "(valid " e[i, s, j, "valid"] "s)"
        }
    }
    return o
}
function has6(i) { return (ne[i, "ipv6-address"] + ne[i, "ipv6-prefix"] + ne[i, "ipv6-prefix-assignment"] > 0) }
function opts(c, name, js_,    k, n, a, j, o, v) {
    k = c SUBSEP name; o = ""
    if (!(k in on)) return ""
    n = split(on[k], a, SUBSEP)
    for (j = 1; j <= n; j++) {
        v = ov[k SUBSEP a[j]]
        if (js_) {
            if (index(v, SUBSEP) > 0 || a[j] == "ra_flags") o = o (o == "" ? "" : ",") js(a[j]) ":" jlist(v)
            else o = o (o == "" ? "" : ",") js(a[j]) ":" js(v)
        } else { gsub(SUBSEP, ",", v); o = o " " a[j] "=" v }
    }
    return o
}
END {
    nn = split(nets[1], nl, SUBSEP); nd = split(dh[1], dl, SUBSEP)
    if (json != 1) {
        if (ula != "") print "ula_prefix " ula
        c6 = 0; deleg = ""
        for (i = 1; i <= nif; i++) {
            if (!has6(i)) continue
            c6++
            line = "interface " f[i, "interface"] " up=" (f[i, "up"] == "true" ? "yes" : "no") " device=" dash(f[i, "l3_device"] != "" ? f[i, "l3_device"] : f[i, "device"])
            s = ents(i, "ipv6-address", 0); if (s != "") line = line " addresses=" s
            s = ents(i, "ipv6-prefix", 0); if (s != "") { line = line " delegated=" s; deleg = deleg (deleg == "" ? "" : ",") s }
            s = ents(i, "ipv6-prefix-assignment", 0); if (s != "") line = line " assigned=" s
            print line
        }
        for (j = 1; j <= nn; j++) { s = opts("network", nl[j], 0); if (s != "") print "network " nl[j] s }
        for (j = 1; j <= nd; j++) print "dhcp " dl[j] opts("dhcp", dl[j], 0)
        if (od != "") print "odhcpd" opts("dhcp", od, 0)
        for (j = 1; j <= nr; j++) print "route6 default via=" dash(rvia[j]) " dev=" dash(rdev[j])
        if (sn != "ok" || su != "ok" || si != "ok") print "sources: netifd=" sn " uci=" su " ip=" si
        printf "ok: %d interfaces with IPv6, delegated %s, %d default routes\n", c6, (deleg == "" ? "none" : deleg), nr
        exit
    }
    printf "{"
    if (ula != "") printf "\"ula_prefix\":%s,", js(ula)
    printf "\"interfaces\":["
    c6 = 0
    for (i = 1; i <= nif; i++) {
        if (!has6(i)) continue
        s = (f[i, "l3_device"] != "") ? f[i, "l3_device"] : f[i, "device"]
        printf "%s{\"name\":%s,\"up\":%s%s", (c6++ > 0 ? "," : ""), js(f[i, "interface"]), jb(f[i, "up"]), (s == "" ? "" : ",\"device\":" js(s))
        printf ",\"addresses\":[%s],\"delegated\":[%s],\"assigned\":[%s]}", ents(i, "ipv6-address", 1), ents(i, "ipv6-prefix", 1), ents(i, "ipv6-prefix-assignment", 1)
    }
    printf "],\"networks\":["
    c = 0
    for (j = 1; j <= nn; j++) { s = opts("network", nl[j], 1); if (s != "") printf "%s{\"name\":%s,\"options\":{%s}}", (c++ > 0 ? "," : ""), js(nl[j]), s }
    printf "],\"dhcp\":["
    for (j = 1; j <= nd; j++) printf "%s{\"name\":%s,\"options\":{%s}}", (j > 1 ? "," : ""), js(dl[j]), opts("dhcp", dl[j], 1)
    printf "],\"odhcpd\":{%s},\"default_routes\":[", (od == "" ? "" : opts("dhcp", od, 1))
    for (j = 1; j <= nr; j++) printf "%s{\"via\":%s,\"dev\":%s}", (j > 1 ? "," : ""), js(rvia[j]), js(rdev[j])
    printf "],\"sources\":{\"netifd\":%s,\"uci\":%s,\"ip\":%s}}\n", js(sn), js(su), js(si)
}' "$REC"
