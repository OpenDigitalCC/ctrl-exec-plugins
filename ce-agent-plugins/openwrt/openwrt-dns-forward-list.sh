#!/bin/sh
# openwrt-dns-forward-list - the domains the router's dnsmasq forwards to
# another DNS server (the /domain/address items of dhcp.@dnsmasq[0] option
# server), and whether each domain may be answered with private addresses.
# Changes nothing.
#
#   openwrt-dns-forward-list.sh list [--json]
#
# Forwarders: every item of the form /DOMAIN/ADDRESS of the list `server` of
# the router's own resolver (the first dnsmasq section that is not a serve
# instance of openwrt-dns-serve-change), made by openwrt-dns-forward-change,
# LuCI or by hand. An item naming several domains (/a/b/ADDRESS) is one line
# for each. An item with no address (/DOMAIN/) is a domain answered locally
# only (server=-). Plain upstream servers (no domain) are not listed here:
# openwrt-dns show has them.
# rebind_domain=yes: the domain is in the list rebind_domain (in any case, as
# DNS compares names), so answers with private (RFC 1918) addresses from it
# are kept. "ours" when this plugin made
# the item (and, for rebind_domain, the entry).
# The last line carries the router's rebind protection: when it is on (the
# default) a forwarder whose domain is not in rebind_domain has its private
# answers dropped.
#
# Text (default): one "forward DOMAIN server=ADDRESS rebind_domain=yes|no
# ours=yes|no" line per forwarder, "ok: N forwarders, rebind protection
# on|off" last. --json: {"rebind_protection":true,"forwarders":[{"domain",
# "server","rebind_domain","ours"}]}. --text is accepted and changes nothing.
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
    echo "usage: openwrt-dns-forward-list.sh list [--json]   (text by default; --text accepted)" >&2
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

tmp_init openwrt-dns-forward-list
: > "$TMPD/rows"
command -v uci > /dev/null 2>&1 && dnsm_rows "$TMPD/rows"

awk -F "$TAB" -v json="$JSON" "$AWK_LIB$DNSM_AWK"'
$1 == "X" || $1 == "S" { dm_row($1, $2, $3, ""); next }
{ dm_row($1, $2, $3, $4) }
END {
    dm_pick()
    n = 0
    if (DM_MAIN != "") {
        k = dm_c(DM_MAIN, "server")
        for (i = 1; i <= k; i++) {
            it = dm_i(DM_MAIN, "server", i)
            if (substr(it, 1, 1) != "/") continue
            r = substr(it, 2)
            m = split(r, p, "/")
            srv = p[m]
            for (j = 1; j < m; j++) {
                if (p[j] == "") continue
                n++; fd[n] = p[j]; fs[n] = srv; fo[n] = (m == 2 && dm_has(DM_MAIN, "ce_dns_forward", it))
                # rebind_domain holds the domain in any case (DNS ignores case; LuCI keeps capitals)
                fr[n] = 0
                for (q = 1; q <= dm_c(DM_MAIN, "rebind_domain"); q++) if (tolower(dm_i(DM_MAIN, "rebind_domain", q)) == tolower(p[j])) fr[n] = 1
            }
        }
    }
    rp = tolower(dm_o(DM_MAIN, "rebind_protection"))
    on = !(rp == "0" || rp == "no" || rp == "off" || rp == "false")
    if (json != 1) {
        for (i = 1; i <= n; i++) print "forward " fd[i] " server=" dash(fs[i]) " rebind_domain=" (fr[i] ? "yes" : "no") " ours=" (fo[i] ? "yes" : "no")
        printf "ok: %d forwarders, rebind protection %s\n", n, (on ? "on" : "off")
        exit
    }
    printf "{\"rebind_protection\":%s,\"forwarders\":[", (on ? "true" : "false")
    for (i = 1; i <= n; i++) printf "%s{\"domain\":%s,\"server\":%s,\"rebind_domain\":%s,\"ours\":%s}", (i > 1 ? "," : ""), js(fd[i]), js(fs[i]), (fr[i] ? "true" : "false"), (fo[i] ? "true" : "false")
    printf "]}\n"
}' "$TMPD/rows"
