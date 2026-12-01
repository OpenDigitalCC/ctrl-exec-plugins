#!/bin/sh
# openwrt-dhcp-static-list - the static DHCP leases (pins) the router holds,
# and whether a device holds each one now. Changes nothing.
#
#   openwrt-dhcp-static-list.sh list [--json]
#
# Pins: every uci dhcp section of type host (made by
# openwrt-dhcp-static-change, LuCI or by hand): its section, name, MACs,
# address, and "ours" when it carries option ce_managed
# 'openwrt-dhcp-static'. Held: dnsmasq's lease file (uci
# dhcp.@dnsmasq[0].leasefile, default /tmp/dhcp.leases) has a lease for one
# of the pin's MACs on the pin's address. A lease for the MAC on another
# address (the device has not renewed since the pin) is shown as
# lease_address.
#
# Text (default): one "pin ..." line per pin, "ok: N pins" last. --json:
#   {"pins":[{"section","name","mac":[..],"address","ours","held",
#     "lease_address"}],"leases":"ok|absent|failed"}
# --text is accepted and changes nothing.
#
# Root: none needed under OpenWrt's defaults.
# Exit: 0 ok, 2 usage.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# the lease file; leave it unset.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-dhcp-static-list.sh list [--json]   (text by default; --text accepted)" >&2
    exit 2
}

[ "${1:-}" = list ] || usage
shift
JSON=0
while [ $# -gt 0 ]; do
    case "$1" in
        --json) JSON=1; shift ;;
        --text) shift ;;
        *) usage ;;
    esac
done

tmp_init openwrt-dhcp-static-list
REC="$TMPD/rec"
: > "$REC"
lf=/tmp/dhcp.leases
if command -v uci > /dev/null 2>&1; then
    uci_rows dhcp | sed "s/^/U$TAB/" >> "$REC"
    l="$(uci -q get 'dhcp.@dnsmasq[0].leasefile' 2> /dev/null)"
    [ -n "$l" ] && lf="$l"
fi
st=absent
if [ -f "$ROOT$lf" ]; then
    if [ -r "$ROOT$lf" ]; then
        st=ok
        awk 'NF >= 3 { printf "L\t%s\t%s\n", tolower($2), $3 }' "$ROOT$lf" >> "$REC"
    else
        st=failed
    fi
fi

awk -F "$TAB" -v json="$JSON" -v st="$st" "$AWK_LIB"'
$1 == "U" && $2 == "S" { if ($4 == "host") { n++; sec[n] = $3; idx[$3] = n }; next }
$1 == "U" && ($3 in idx) {
    i = idx[$3]
    if ($4 == "mac") { m = tolower($5); gsub(/[ \t]+/, " ", m); mac[i] = (mac[i] == "" ? "" : mac[i] " ") m }
    else if ($4 == "name") name[i] = $5
    else if ($4 == "ip") ip[i] = $5
    else if ($4 == "ce_managed") ours[i] = ($5 == "openwrt-dhcp-static")
    next
}
# test, then assign (busybox awk makes the element before the right-hand side)
$1 == "L" { if ($2 in lease) lease[$2] = lease[$2] " " $3; else lease[$2] = $3; next }
END {
    for (i = 1; i <= n; i++) {
        held[i] = 0; other[i] = ""
        k = split(mac[i], ms, " ")
        for (j = 1; j <= k; j++) {
            if (!(ms[j] in lease)) continue
            q = split(lease[ms[j]], la, " ")
            for (x = 1; x <= q; x++) { if (la[x] == ip[i]) held[i] = 1; else if (other[i] == "") other[i] = la[x] }
        }
    }
    if (json != 1) {
        for (i = 1; i <= n; i++) {
            m = mac[i]; gsub(/ /, ",", m)
            line = "pin " dash(name[i]) " mac=" dash(m) " address=" dash(ip[i]) " held=" (held[i] ? "yes" : "no")
            if (!held[i] && other[i] != "") line = line " lease_address=" other[i]
            print line " section=" sec[i] " ours=" (ours[i] ? "yes" : "no")
        }
        if (st != "ok") print "leases: " st " (held cannot be known)"
        printf "ok: %d pins\n", n
        exit
    }
    printf "{\"pins\":["
    for (i = 1; i <= n; i++) {
        printf "%s{\"section\":%s", (i > 1 ? "," : ""), js(sec[i])
        if (name[i] != "") printf ",\"name\":%s", js(name[i])
        k = split(mac[i], ms, " "); o = ""
        for (j = 1; j <= k; j++) o = o (j > 1 ? "," : "") js(ms[j])
        printf ",\"mac\":[%s]", o
        if (ip[i] != "") printf ",\"address\":%s", js(ip[i])
        printf ",\"ours\":%s,\"held\":%s", (ours[i] ? "true" : "false"), (held[i] ? "true" : "false")
        if (!held[i] && other[i] != "") printf ",\"lease_address\":%s", js(other[i])
        printf "}"
    }
    printf "],\"leases\":%s}\n", js(st)
}' "$REC"
