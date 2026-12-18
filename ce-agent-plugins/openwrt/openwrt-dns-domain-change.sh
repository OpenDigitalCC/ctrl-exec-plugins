#!/bin/sh
# openwrt-dns-domain-change - set or clear the domain the router's dnsmasq
# serves (uci dhcp dnsmasq options domain and local), applied with rollback.
#
#   openwrt-dns-domain-change.sh set --domain DOMAIN [--window SECONDS] [--preview]
#   openwrt-dns-domain-change.sh clear [--window SECONDS] [--preview]
#
# set     sets dhcp.@dnsmasq[0] option domain DOMAIN (a lease is answered as
#         <host>.DOMAIN) and option local '/DOMAIN/' (dnsmasq answers the
#         domain itself and never forwards it upstream), and our marker
#         ce_dns_domain DOMAIN. The router's own resolver is the first
#         dnsmasq section that is not a serve instance of this plugin.
#         Nothing else of the section is touched (expandhosts, rebind and the
#         rest stay as they are). A domain this plugin set before is changed
#         to DOMAIN, and the serve instances (openwrt-dns-serve-change) follow
#         it.
#         The one exception to "not set by this plugin": OpenWrt's stock pair,
#         domain exactly lan AND local exactly /lan/ (both present), is taken
#         over. What it replaced is recorded in ce_dns_prev_domain lan and
#         ce_dns_prev_local /lan/ on the same section, and the output says so
#         ("replaced: domain lan, local /lan/ ..."). A later set to another
#         domain, while ours, keeps that record.
# clear   removes the marker and, only when they are the ones set, restores
#         the recorded pair (domain lan, local /lan/ again) and removes the
#         record; with no record it removes domain and local as well. A domain
#         set by LuCI or by hand is never cleared.
#
# DOMAIN: a DNS name in lower case, labels of a-z 0-9 "-" (not first or last)
# joined by ".", at most 253 (site.example.lan). The domain and local options are
# compared with DOMAIN and with our marker without regard to case, as DNS
# compares names (LuCI stores capitals): domain Site.example.lan with local
# /site.example.lan/ is set already for site.example.lan. The stock pair is lan
# and /lan/ exactly. The output shows the options as they are stored.
#
# Refused (exit 3, nothing changed): set when the router has a domain or a
# local setting that this plugin did not make and that is not the stock pair
# (another domain, only one of the two, lan with another local, ...; the same
# values again are "NO CHANGE"); set or
# clear when the domain was changed by hand after this plugin set it; clear
# while a serve instance exists (deny it first); an apply with rollback
# pending; no dnsmasq section. Not found (exit 4): clear with no domain set.
#
# Apply: staged in an rpcd session and applied with rollback as the other
# network changes are: rpcd restores the dhcp config after WINDOW seconds
# (default 60, 10-600) unless `openwrt-network-confirm.sh confirm dns_domain`
# runs first. --preview prints the uci changes under "PREVIEW - nothing
# changed" and exits 10; the checks run first.
#
# Output (stdout): a heading line, then the changes as uci commands:
#   APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_domain
#   PREVIEW - nothing changed
#   NO CHANGE - domain site.example.lan and local /site.example.lan/ are set already
# and, when set took over the stock pair (also in the preview):
#   replaced: domain lan, local /lan/ (OpenWrt's default; clear puts them back)
# and, after a clear that put the stock pair back:
#   restored: domain lan, local /lan/ from dhcp.@dnsmasq[0] (what was there before ...)
# Refusals and failures go to stderr.
#
# Needs root (rpcd sessions and uci writes over ubus).
# Exit: 0 applied pending confirm (or no change); 1 failed, nothing changed;
#       2 usage; 3 refused, nothing changed; 4 not found; 10 preview.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /var/run; leave it unset.
# shellcheck disable=SC2015  # A && B || bad: bad exits, so it is if-then-else here
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-dns-domain-change.sh set --domain DOMAIN [--window SECONDS] [--preview]" >&2
    echo "       openwrt-dns-domain-change.sh clear [--window SECONDS] [--preview]" >&2
    exit 2
}
bad() { echo "openwrt-dns-domain-change: $1" >&2; usage; }

# dname_ok VALUE: lower-case DNS name: labels a-z 0-9 "-" (not first or
# last), 1-63 each, joined by ".", at most 253
dname_ok() {
    case "$1" in
        ''|.*|*.|*..*|*[!a-z0-9.-]*|-*|*-|*.-*|*-.*) return 1 ;;
    esac
    [ "${#1}" -le 253 ] || return 1
    awk -v n="$1" 'BEGIN { k = split(n, l, "."); for (i = 1; i <= k; i++) if (length(l[i]) > 63) exit 1; exit 0 }'
}

sub="${1:-}"
case "$sub" in
    set|clear) shift ;;
    *) usage ;;
esac
domain='' window=60 preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --domain|--window) [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    case "$1" in
        --domain) dname_ok "$2" || bad "--domain: a DNS name in lower case (site.example.lan), labels of a-z 0-9 -"; domain="$2" ;;
        --window) window_ok "$2" || bad "--window: seconds, 10-600"; window="$2" ;;
    esac
    shift 2
done
if [ "$sub" = set ]; then
    [ -n "$domain" ] || bad "set needs --domain"
else
    [ -z "$domain" ] || bad "clear takes no --domain"
fi

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
tmp_init openwrt-dns-domain-change
T="$TMPD"
[ "$preview" = 1 ] || refuse_if_pending

dnsm_rows "$T/rows"
: > "$T/why"
: > "$T/noop"
: > "$T/warn"
: > "$T/info"
awk -F "$TAB" -v sub_="$sub" -v dom="$domain" -v whyf="$T/why" -v nof="$T/noop" -v infof="$T/info" -v mainf="$T/main" -v warnf="$T/warn" -v chkf="$T/chk" "$DNSM_AWK"'
function no(m) { print m > whyf; bad = 1 }
# is(x, y): the same DNS name (or /name/), whatever the case of either
function is(x, y) { return tolower(x) == tolower(y) }
$1 == "X" { dm_row("X", $2, $3, ""); next }
$1 == "S" { dm_row("S", $2, $3, ""); next }
{ dm_row($1, $2, $3, $4) }
END {
    dm_pick()
    if (DM_MAIN == "") { no("there is no dnsmasq section in /etc/config/dhcp"); exit }
    if (DM_MAINR == "") { no("the real name of " DM_MAIN " is unknown (uci -X show dhcp)"); exit }
    print DM_MAINR > mainf
    cd = dm_o(DM_MAIN, "domain"); cl = dm_o(DM_MAIN, "local"); mk = dm_o(DM_MAIN, "ce_dns_domain")
    if (sub_ == "clear") {
        if (mk == "") {
            if (cd == "" && cl == "") exit 4
            no("domain " (cd == "" ? "-" : cd) " and local " (cl == "" ? "-" : cl) " were not set by openwrt-dns-domain-change: not cleared")
            exit
        }
        if (!is(cd, mk) || !is(cl, "/" mk "/")) { no("domain " (cd == "" ? "-" : cd) " and local " (cl == "" ? "-" : cl) " were changed after openwrt-dns-domain-change set " mk ": not cleared"); exit }
        for (i = 1; i <= DM_NSERVE; i++) no("the serve instance dhcp." DM_SERVE[i] " (zone " dm_o(DM_SERVE[i], "ce_zone") ") answers the domain " mk ": deny it first (openwrt-dns-serve-change)")
        if (bad) exit
        pd = dm_o(DM_MAIN, "ce_dns_prev_domain"); pl = dm_o(DM_MAIN, "ce_dns_prev_local")
        if (pd != "" && pl != "") {
            printf "set\tdhcp\t%s\tdomain\t%s\n", DM_MAINR, pd
            printf "set\tdhcp\t%s\tlocal\t%s\n", DM_MAINR, pl
            printf "dhcp.%s.domain==%s\n", DM_MAINR, pd > chkf
        } else {
            printf "delopt\tdhcp\t%s\tdomain\n", DM_MAINR
            printf "delopt\tdhcp\t%s\tlocal\n", DM_MAINR
            printf "dhcp.%s.domain==\n", DM_MAINR > chkf
        }
        printf "delopt\tdhcp\t%s\tce_dns_domain\n", DM_MAINR
        if (pd != "") printf "delopt\tdhcp\t%s\tce_dns_prev_domain\n", DM_MAINR
        if (pl != "") printf "delopt\tdhcp\t%s\tce_dns_prev_local\n", DM_MAINR
        if (pd != "" && pl != "") printf "restored: domain %s, local %s from dhcp.%s (what was there before openwrt-dns-domain-change set %s)\n", pd, pl, DM_MAIN, mk > infof
        else printf "removed: domain %s local /%s/ from dhcp.%s\n", mk, mk, DM_MAIN > infof
        exit
    }
    want = "/" dom "/"
    if (mk == "") {
        if (is(cd, dom) && is(cl, want)) { print "NO CHANGE - domain " cd " and local " cl " are set already (not by this plugin: clear will refuse them)" > nof; exit }
        if (cd == "lan" && cl == "/lan/" && dm_o(DM_MAIN, "ce_dns_prev_domain") == "" && dm_o(DM_MAIN, "ce_dns_prev_local") == "") {
            # OpenWrt'"'"'s stock pair: taken over, and recorded for clear
            takeover = 1
            print "replaced: domain lan, local /lan/ (OpenWrt'"'"'s default; clear puts them back)" > warnf
        } else if (cd != "" || cl != "") { no("the router has domain " (cd == "" ? "-" : cd) " and local " (cl == "" ? "-" : cl) " already, not set by openwrt-dns-domain-change: not changed (clear them in LuCI or by hand first)"); exit }
    } else {
        if (!is(cd, mk) || !is(cl, "/" mk "/")) { no("domain " (cd == "" ? "-" : cd) " and local " (cl == "" ? "-" : cl) " were changed after openwrt-dns-domain-change set " mk ": not changed"); exit }
        if (is(cd, dom)) { print "NO CHANGE - domain " cd " and local " cl " are set already" > nof; exit }
    }
    printf "set\tdhcp\t%s\tdomain\t%s\n", DM_MAINR, dom
    printf "set\tdhcp\t%s\tlocal\t%s\n", DM_MAINR, want
    printf "set\tdhcp\t%s\tce_dns_domain\t%s\n", DM_MAINR, dom
    if (takeover) {
        printf "set\tdhcp\t%s\tce_dns_prev_domain\tlan\n", DM_MAINR
        printf "set\tdhcp\t%s\tce_dns_prev_local\t/lan/\n", DM_MAINR
    }
    # the serve instances forward the domain to this resolver: they follow it
    for (i = 1; i <= DM_NSERVE; i++) {
        s = DM_SERVE[i]
        if (dm_c(s, "server") != 1 || substr(dm_i(s, "server", 1), 1, length(mk) + 2) != "/" mk "/") { no("the serve instance dhcp." s " has a server entry this plugin did not make: not followed"); continue }
        printf "list\tdhcp\t%s\tserver\t/%s/%s\n", dm_rn(s), dom, substr(dm_i(s, "server", 1), length(mk) + 3)
    }
    printf "domain %s local %s ours=yes (dhcp.%s)\n", dom, want, DM_MAIN > infof
}' "$T/rows" > "$T/plan"
rc=$?
if [ "$rc" = 4 ]; then
    echo "not found: no domain is set; nothing changed" >&2
    exit 4
fi
[ "$rc" = 0 ] || chg_awk_failed "$rc"

mainr="$(cat "$T/main" 2> /dev/null)"
if [ "$sub" = set ]; then chk="dhcp.$mainr.domain==$domain"; else chk="$(cat "$T/chk" 2> /dev/null)"; fi
# shellcheck disable=SC2034  # read by chg_finish (openwrt-network.lib)
# every action changes what dnsmasq answers: the confirm keeps it only while dnsmasq runs and answers (T-159)
CHG_HEALTH=dns
chg_finish "$preview" "dns-domain-$sub" dns_domain "$window" "$chk"
