#!/bin/sh
# openwrt-network-show - the router's network configuration and live state,
# as text (default) or JSON. Changes nothing.
#
#   openwrt-network-show.sh show [--json]
#
# Text is the default since plugins 0.3.15 (JSON was before): --json gives
# the JSON object; --text is still accepted and changes nothing.
#
# Configuration: network, dhcp and firewall as uci holds them (`uci export`),
# every section in order, anonymous ones named @type[n] as uci counts them.
# Live state: each network device with its state, MTU, MAC, addresses, the
# bridge it is a port of or the ports it has, and VLAN id and parent; the
# default routes (IPv4 and IPv6); and, with fw4, the firewall chains its
# reload left behind for zones no longer configured ("stale chains": empty,
# unreferenced; fw4 restart, or openwrt-network-confirm after one of our
# changes, deletes them).
#
# Secrets are left out and named: any option whose name contains key,
# password, passwd, psk or secret (a WireGuard private_key or preshared_key,
# a PPPoE password, a Wi-Fi key) is not printed; its config.section.option is
# listed under "left_out". A WireGuard public_key is not a secret and is shown.
#
# --json: {"config":{"network":[{"name","type","anonymous","options":{..}}],
#        "dhcp":[..],"firewall":[..]},"left_out":[..],
#        "live":{"devices":[{"name","state","mtu","mac","addresses":[..],
#        "bridge_ports":[..],"port_of","vlan_id","vlan_parent"}],
#        "default_routes":[{"family","via","dev"}],"stale_chains":[..]},
#        "sources":{"uci":..,"ip":..,"nft":..}}
# A list option is an array, any other option a string; fields nobody knows
# are left out. Text: uci-show-like lines, then "device ..." and "route ..."
# lines, a "stale chains:" line when there are any, then the names left out.
# nft is ok, absent (no fw4 or nft: fw3), notloaded (no fw4 table) or failed
# (it needs CAP_NET_ADMIN in the profile).
#
# Root: uci configs are readable by any user under OpenWrt's defaults; a
# config that cannot be read is reported "failed" in sources.
# Exit: 0 ok, 2 usage.
#
# POSIX sh for busybox ash: no bashisms.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"

usage() {
    echo "usage: openwrt-network-show.sh show [--json]   (text by default; --text accepted)" >&2
    exit 2
}

[ "${1:-}" = show ] || usage
text=1
shift
for a in "$@"; do
    case "$a" in
        --json) text=0 ;;
        --text) ;;
        *) usage ;;
    esac
done

REC="${TMPDIR:-/tmp}/openwrt-network-show.$$"
trap 'rm -f "$REC" "$REC.nft" "$REC.err"' EXIT
trap 'exit 130' INT TERM
: > "$REC" || exit 1

# --- configuration -------------------------------------------------------
st_uci=ok
if command -v uci > /dev/null 2>&1; then
    for c in network dhcp firewall; do
        if uci -q export "$c" > /dev/null 2>&1; then
            uci_rows "$c" | sed "s/^/$c$TAB/" >> "$REC"
        else
            st_uci=failed
        fi
    done
else
    st_uci=absent
fi

# --- live state ----------------------------------------------------------
st_ip=absent
if command -v ip > /dev/null 2>&1; then
    if addrs="$(ip addr show 2> /dev/null)"; then
        st_ip=ok
        # devices and addresses: "N: dev[@parent]: <...> mtu M ... state S"
        printf '%s\n' "$addrs" | awk '
        /^[0-9]+: / {
            dev = $2; sub(/:$/, "", dev); sub(/@.*/, "", dev)
            mtu = ""; st = ""
            for (i = 3; i < NF; i++) { if ($i == "mtu") mtu = $(i + 1); if ($i == "state") st = $(i + 1) }
            printf "live\tD\t%s\t%s\t%s\n", dev, st, mtu
            next
        }
        $1 == "link/ether" { printf "live\tM\t%s\t%s\n", dev, $2; next }
        $1 == "inet" || $1 == "inet6" { printf "live\tA\t%s\t%s\n", dev, $2 }' >> "$REC"
        for r in 4 6; do
            ip -"$r" route show 2> /dev/null | awk -v fam="$r" '
            $1 == "default" {
                via = ""; dev = ""
                for (i = 2; i < NF; i++) { if ($i == "via") via = $(i + 1); if ($i == "dev") dev = $(i + 1) }
                printf "live\tR\tipv%s\t%s\t%s\n", fam, via, dev
            }' >> "$REC"
        done
    else
        st_ip=failed
    fi
fi
# bridge ports and VLANs from sysfs and /proc (busybox ip has no -d)
for d in "$ROOT"/sys/class/net/*; do
    [ -e "$d" ] || continue
    n="${d##*/}"
    if [ -L "$d/master" ] || [ -d "$d/master" ]; then
        m="$(readlink "$d/master" 2> /dev/null)"
        [ -n "$m" ] && printf 'live\tP\t%s\t%s\n' "$n" "${m##*/}" >> "$REC"
    fi
done
if [ -r "$ROOT/proc/net/vlan/config" ]; then
    awk -F '|' 'NF == 3 {
        d = $1; v = $2; p = $3
        gsub(/[ \t]/, "", d); gsub(/[ \t]/, "", v); gsub(/[ \t]/, "", p)
        if (v ~ /^[0-9]+$/) printf "live\tV\t%s\t%s\t%s\n", d, v, p
    }' "$ROOT/proc/net/vlan/config" >> "$REC"
fi
# chains fw4 left behind (needs nft, which needs CAP_NET_ADMIN)
st_nft=absent
if command -v fw4 > /dev/null 2>&1 && command -v nft > /dev/null 2>&1; then
    if nft list table inet fw4 > "$REC.nft" 2> "$REC.err"; then
        st_nft=ok
        fw_stale_chains "$REC.nft" "$(fw_zone_names)" | sed "s/^/live${TAB}F${TAB}/" >> "$REC"
    elif grep -q 'No such file or directory' "$REC.err"; then
        st_nft=notloaded
    else
        st_nft=failed
    fi
    rm -f "$REC.nft" "$REC.err"
fi

awk -F "$TAB" -v text="$text" -v su="$st_uci" -v si="$st_ip" -v sn="$st_nft" '
function esc(s,    out, i, c, n) {
    out = ""; n = length(s)
    for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (c == "\\") out = out "\\\\"
        else if (c == "\"") out = out "\\\""
        else if (c < " ") out = out sprintf("\\u%04x", index(ctl, c))
        else out = out c
    }
    return out
}
function secret(o,    l) { l = tolower(o); return (l ~ /key|password|passwd|psk|secret/ && l != "public_key") }
# test, then assign: busybox awk creates arr[k] before it evaluates the
# right-hand side of "arr[k] = (k in arr) ? .. : .."
function addto(arr, k, v) { if (k in arr) arr[k] = arr[k] SUBSEP v; else arr[k] = v }
BEGIN { ctl = ""; for (i = 1; i < 32; i++) ctl = ctl sprintf("%c", i) }
$1 != "live" {
    c = $1
    if ($2 == "S") { k = c SUBSEP $3; nsec[c]++; sec[c, nsec[c]] = $3; stype[k] = $4; sanon[k] = $5; next }
    k = c SUBSEP $3
    if (secret($4)) {
        lo = c "." $3 "." $4
        if (!(lo in seenlo)) { seenlo[lo] = 1; left[++nleft] = lo }
        next
    }
    if (!((k, $4) in isopt)) { isopt[k, $4] = 1; nopt[k]++; opt[k, nopt[k]] = $4 }
    islist[k, $4] = ($2 == "L")
    addto(val, k SUBSEP $4, $5)
    next
}
$2 == "D" { if (!($3 in dseen)) { dseen[$3] = 1; dev[++ndev] = $3 }; dst[$3] = $4; dmtu[$3] = $5; next }
$2 == "M" { dmac[$3] = $4; next }
$2 == "A" { addto(daddr, $3, $4); next }
$2 == "P" { dport[$3] = $4; addto(dports, $4, $3); next }
$2 == "V" { dvid[$3] = $4; dpar[$3] = $5; next }
$2 == "R" { nr++; rfam[nr] = $3; rvia[nr] = $4; rdev[nr] = $5; next }
$2 == "F" { stale[++nst] = $3; next }
function jarr(s,    a, n, i, o) {
    n = split(s, a, SUBSEP); o = ""
    for (i = 1; i <= n; i++) o = o (i > 1 ? "," : "") "\"" esc(a[i]) "\""
    return "[" o "]"
}
function field(name, v) { return (v == "") ? "" : sprintf(",\"%s\":\"%s\"", name, esc(v)) }
function tval(s,    a, n, i, o) {
    n = split(s, a, SUBSEP); o = ""
    for (i = 1; i <= n; i++) o = o (i > 1 ? " " : "") "\047" a[i] "\047"
    return o
}
END {
    nc = split("network dhcp firewall", cf, " ")
    if (text == 1) {
        for (ci = 1; ci <= nc; ci++) {
            c = cf[ci]
            for (s = 1; s <= nsec[c]; s++) {
                k = c SUBSEP sec[c, s]
                printf "%s.%s=%s\n", c, sec[c, s], stype[k]
                for (o = 1; o <= nopt[k]; o++) printf "%s.%s.%s=%s\n", c, sec[c, s], opt[k, o], tval(val[k, opt[k, o]])
            }
        }
        for (i = 1; i <= ndev; i++) {
            d = dev[i]
            line = "device " d " state=" (dst[d] == "" ? "-" : dst[d]) " mtu=" (dmtu[d] == "" ? "-" : dmtu[d])
            if (dmac[d] != "") line = line " mac=" dmac[d]
            if (d in dports) { t = dports[d]; gsub(SUBSEP, ",", t); line = line " bridge_ports=" t }
            if (d in dport) line = line " port_of=" dport[d]
            if (d in dvid) line = line " vlan=" dvid[d] " on=" dpar[d]
            if (d in daddr) { t = daddr[d]; gsub(SUBSEP, ",", t); line = line " addresses=" t }
            print line
        }
        for (i = 1; i <= nr; i++) printf "route default %s via=%s dev=%s\n", rfam[i], (rvia[i] == "" ? "-" : rvia[i]), (rdev[i] == "" ? "-" : rdev[i])
        if (nst > 0) { t = stale[1]; for (i = 2; i <= nst; i++) t = t "," stale[i]; print "stale chains: " t " (zones no longer configured: empty, left by fw4 reload until a firewall restart)" }
        for (i = 1; i <= nleft; i++) printf "left out (secret): %s\n", left[i]
        printf "sources: uci=%s ip=%s nft=%s\n", su, si, sn
        exit
    }
    printf "{\"config\":{"
    for (ci = 1; ci <= nc; ci++) {
        c = cf[ci]
        printf "%s\"%s\":[", (ci > 1 ? "," : ""), c
        for (s = 1; s <= nsec[c]; s++) {
            k = c SUBSEP sec[c, s]
            printf "%s{\"name\":\"%s\",\"type\":\"%s\",\"anonymous\":%s,\"options\":{", (s > 1 ? "," : ""), esc(sec[c, s]), esc(stype[k]), (sanon[k] == 1 ? "true" : "false")
            for (o = 1; o <= nopt[k]; o++) {
                on = opt[k, o]; v = val[k, on]
                if (islist[k, on]) printf "%s\"%s\":%s", (o > 1 ? "," : ""), esc(on), jarr(v)
                else printf "%s\"%s\":\"%s\"", (o > 1 ? "," : ""), esc(on), esc(v)
            }
            printf "}}"
        }
        printf "]"
    }
    printf "},\"left_out\":["
    for (i = 1; i <= nleft; i++) printf "%s\"%s\"", (i > 1 ? "," : ""), esc(left[i])
    printf "],\"live\":{\"devices\":["
    for (i = 1; i <= ndev; i++) {
        d = dev[i]
        printf "%s{\"name\":\"%s\"%s%s%s", (i > 1 ? "," : ""), esc(d), field("state", dst[d]), field("mtu", dmtu[d]), field("mac", dmac[d])
        printf ",\"addresses\":%s", ((d in daddr) ? jarr(daddr[d]) : "[]")
        if (d in dports) printf ",\"bridge_ports\":%s", jarr(dports[d])
        printf "%s%s%s}", field("port_of", dport[d]), field("vlan_id", dvid[d]), field("vlan_parent", dpar[d])
    }
    printf "],\"default_routes\":["
    for (i = 1; i <= nr; i++) printf "%s{\"family\":\"%s\"%s%s}", (i > 1 ? "," : ""), rfam[i], field("via", rvia[i]), field("dev", rdev[i])
    printf "],\"stale_chains\":["
    for (i = 1; i <= nst; i++) printf "%s\"%s\"", (i > 1 ? "," : ""), esc(stale[i])
    printf "]},\"sources\":{\"uci\":\"%s\",\"ip\":\"%s\",\"nft\":\"%s\"}}\n", su, si, sn
}' "$REC"
