#!/bin/sh
# openwrt-dns-forward-change - add or remove a DNS forwarder for one domain
# (dnsmasq server=/DOMAIN/ADDRESS), and let that domain be answered with
# private addresses (rebind_domain), applied with rollback.
#
#   openwrt-dns-forward-change.sh add --domain DOMAIN --server ADDRESS [--allow-private] [--window SECONDS] [--preview]
#   openwrt-dns-forward-change.sh remove --domain DOMAIN [--window SECONDS] [--preview]
#
# add     adds the item /DOMAIN/ADDRESS to the list dhcp.@dnsmasq[0].server
#         (queries for DOMAIN and every name under it go to ADDRESS), and the
#         item to our list ce_dns_forward (the plugin's record of what it
#         made). The router's own resolver is the first dnsmasq section that
#         is not a serve instance of this plugin.
#         The router's rebind protection (dnsmasq stop-dns-rebind, on unless
#         dhcp.@dnsmasq[0] has option rebind_protection 0) drops an upstream
#         answer holding a private (RFC 1918) address. A forwarder to a lab
#         whose names are private addresses therefore answers nothing, unless
#         its domain is in rebind_domain:
#           --allow-private  adds DOMAIN to the list rebind_domain (and to our
#                            list ce_dns_rebind, unless it was there already:
#                            what was there before is never taken out).
#           without it, with rebind protection on: the output warns that
#                            private answers from ADDRESS will be dropped.
#         The output always says which of these happened.
# remove  takes out the item this plugin added for DOMAIN, and the
#         rebind_domain entry this plugin added, and nothing else; the lists
#         come back as they were before the add (an emptied list is deleted).
#
# DOMAIN: a DNS name in lower case, labels of a-z 0-9 "-" (not first or last)
# joined by ".", at most 253. ADDRESS: an IPv4 or IPv6 address (the default
# DNS port). DOMAIN is compared with the domains of the server list and with
# rebind_domain without regard to case, as DNS compares names (LuCI stores
# capitals): a forwarder /Lab.example/... is a forwarder for lab.example, and
# rebind_domain Lab.example holds it already. The output shows a stored item
# as it is stored.
#
# Refused (exit 3, nothing changed): add of a DOMAIN that has a forwarder
# already, with another address or one this plugin did not make (a forwarder
# that is identical and ours is "NO CHANGE"); remove of a forwarder this
# plugin did not make; a list that holds an item with a space (it cannot be
# rewritten safely); an apply with rollback pending; no dnsmasq section.
# Not found (exit 4): remove of a DOMAIN with no forwarder.
#
# Apply: staged in an rpcd session and applied with rollback as the other
# network changes are (a forwarder of the wrong domain can cut the router's
# own lookups off): rpcd restores the dhcp config after WINDOW seconds
# (default 60, 10-600) unless `openwrt-network-confirm.sh confirm dns_forward`
# runs first. --preview prints the uci changes under "PREVIEW - nothing
# changed" and exits 10; the checks run first.
#
# Output (stdout): a heading line, the changes as uci commands, then a line
# on the rebind handling:
#   APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_forward
#   PREVIEW - nothing changed
#   NO CHANGE - forwarder /lab.example/192.0.2.9 is there already
#   WARNING: rebind protection is on: private answers from 192.0.2.9 for lab.example will be dropped ...
#   rebind: lab.example added to rebind_domain: private answers from 192.0.2.9 are kept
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
    echo "usage: openwrt-dns-forward-change.sh add --domain DOMAIN --server ADDRESS [--allow-private] [--window SECONDS] [--preview]" >&2
    echo "       openwrt-dns-forward-change.sh remove --domain DOMAIN [--window SECONDS] [--preview]" >&2
    exit 2
}
bad() { echo "openwrt-dns-forward-change: $1" >&2; usage; }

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
    add|remove) shift ;;
    *) usage ;;
esac
domain='' server='' priv=0 window=60 preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --allow-private) priv=1; shift; continue ;;
        --domain|--server|--window) [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    case "$1" in
        --domain) dname_ok "$2" || bad "--domain: a DNS name in lower case (lab.example), labels of a-z 0-9 -"; domain="$2" ;;
        --server) ip4_ok "$2" || ip6_ok "$2" || bad "--server: an IPv4 or IPv6 address"; server="$(echo "$2" | tr 'A-F' 'a-f')" ;;
        --window) window_ok "$2" || bad "--window: seconds, 10-600"; window="$2" ;;
    esac
    shift 2
done
[ -n "$domain" ] || bad "--domain is required"
if [ "$sub" = add ]; then
    [ -n "$server" ] || bad "add needs --server"
else
    [ -z "$server" ] && [ "$priv" = 0 ] || bad "remove takes --domain only (and --window, --preview)"
fi

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
tmp_init openwrt-dns-forward-change
T="$TMPD"
[ "$preview" = 1 ] || refuse_if_pending

dnsm_rows "$T/rows"
: > "$T/why"
: > "$T/noop"
: > "$T/warn"
: > "$T/info"
: > "$T/chk"
awk -F "$TAB" -v sub_="$sub" -v dom="$domain" -v srv="$server" -v priv="$priv" -v whyf="$T/why" -v nof="$T/noop" \
    -v warnf="$T/warn" -v infof="$T/info" -v chkf="$T/chk" -v mainf="$T/main" "$DNSM_AWK"'
function no(m) { print m > whyf; bad = 1 }
# does server item it name domain d (/d/ADDR, /a/d/ADDR, /d/), in any case
function names(it, d) { return substr(it, 1, 1) == "/" && index(tolower(it), "/" tolower(d) "/") > 0 }
# has_ci(s, o, v): 1 when list o holds v in any case
function has_ci(s, o, v,    k, i) { k = dm_c(s, o); for (i = 1; i <= k; i++) if (tolower(dm_i(s, o, i)) == tolower(v)) return 1; return 0 }
$1 == "X" || $1 == "S" { dm_row($1, $2, $3, ""); next }
{ dm_row($1, $2, $3, $4) }
END {
    dm_pick()
    if (DM_MAIN == "") { no("there is no dnsmasq section in /etc/config/dhcp"); exit }
    if (DM_MAINR == "") { no("the real name of " DM_MAIN " is unknown (uci -X show dhcp)"); exit }
    print DM_MAINR > mainf
    M = DM_MAIN
    rp = tolower(dm_o(M, "rebind_protection"))
    on = !(rp == "0" || rp == "no" || rp == "off" || rp == "false")
    dm_nl_load(M, "server"); sp = dm_nl_spaced(); SN = NLN; for (i = 1; i <= SN; i++) S[i] = NL[i]
    dm_nl_load(M, "ce_dns_forward"); sp = sp || dm_nl_spaced()
    dm_nl_load(M, "rebind_domain"); sp = sp || dm_nl_spaced()
    dm_nl_load(M, "ce_dns_rebind"); sp = sp || dm_nl_spaced()
    if (sp) { no("one of the lists server, ce_dns_forward, rebind_domain or ce_dns_rebind of dhcp." M " has an item with a space: not rewritten"); exit }
    # the forwarders that name the domain, and which of them are ours
    nf = 0; nours = 0
    for (i = 1; i <= SN; i++) if (names(S[i], dom)) {
        nf++; F[nf] = S[i]
        if (dm_has(M, "ce_dns_forward", S[i])) { nours++; O[nours] = S[i] }
    }
    ours_r = dm_has(M, "ce_dns_rebind", dom)
    in_r = has_ci(M, "rebind_domain", dom)
    if (sub_ == "remove") {
        if (nf > nours) for (i = 1; i <= nf; i++) if (!dm_has(M, "ce_dns_forward", F[i])) no("the forwarder " F[i] " (dhcp." M ") was not made by openwrt-dns-forward-change: not removed")
        if (bad) exit
        if (nours == 0 && !ours_r) exit 4
        dm_nl_load(M, "server")
        for (i = 1; i <= nours; i++) dm_nl_del(O[i])
        if (nours > 0) dm_nl_emit(M, "server")
        dm_nl_load(M, "ce_dns_forward")
        for (i = 1; i <= nours; i++) dm_nl_del(O[i])
        if (nours > 0) dm_nl_emit(M, "ce_dns_forward")
        for (i = 1; i <= nours; i++) { printf "removed: forwarder %s from dhcp.%s ours=yes\n", O[i], M > infof; printf "dhcp.%s.server=-%s\n", DM_MAINR, O[i] > chkf }
        if (ours_r) {
            dm_nl_load(M, "rebind_domain"); dm_nl_del(dom); dm_nl_emit(M, "rebind_domain")
            dm_nl_load(M, "ce_dns_rebind"); dm_nl_del(dom); dm_nl_emit(M, "ce_dns_rebind")
            printf "rebind: %s taken out of rebind_domain (this plugin added it): private answers from it are dropped again when rebind protection is on\n", dom > infof
            printf "dhcp.%s.rebind_domain=-%s\n", DM_MAINR, dom > chkf
        } else if (in_r) printf "rebind: %s stays in rebind_domain (not added by this plugin)\n", dom > infof
        exit
    }
    # add
    item = "/" dom "/" srv
    have = 0
    for (i = 1; i <= nf; i++) {
        if (F[i] == item && dm_has(M, "ce_dns_forward", item)) have = 1
        else if (tolower(F[i]) == tolower(item)) no("the forwarder " F[i] " exists already (dhcp." M ", not made by openwrt-dns-forward-change)")
        else no("a forwarder for " dom " exists already: " F[i] " (dhcp." M (dm_has(M, "ce_dns_forward", F[i]) ? ", made by this plugin" : ", not made by openwrt-dns-forward-change") "); remove it first")
    }
    if (bad) exit
    add_f = !have
    add_r = (priv == 1 && !in_r)
    if (add_f) {
        dm_nl_load(M, "server"); dm_nl_add(item); dm_nl_emit(M, "server")
        dm_nl_load(M, "ce_dns_forward"); if (!dm_nl_has(item)) dm_nl_add(item); dm_nl_emit(M, "ce_dns_forward")
    }
    if (add_r) {
        dm_nl_load(M, "rebind_domain"); dm_nl_add(dom); dm_nl_emit(M, "rebind_domain")
        dm_nl_load(M, "ce_dns_rebind"); if (!dm_nl_has(dom)) dm_nl_add(dom); dm_nl_emit(M, "ce_dns_rebind")
    }
    printf "dhcp.%s.server=+%s\n", DM_MAINR, item > chkf
    if (priv == 1) printf "dhcp.%s.rebind_domain=+%s\n", DM_MAINR, dom > chkf
    # what the operator must know of the rebind handling
    if (priv == 1) {
        if (in_r && !ours_r) r = "rebind: " dom " is in rebind_domain already (not added by this plugin): private answers from " srv " are kept"
        else if (in_r) r = "rebind: " dom " is in rebind_domain already (added by this plugin): private answers from " srv " are kept"
        else if (!on) r = "rebind: " dom " added to rebind_domain; rebind protection is off, so private answers from " srv " are kept anyway (the entry matters if it is turned on)"
        else r = "rebind: " dom " added to rebind_domain: private answers from " srv " are kept"
    } else if (on && !in_r) r = "WARNING: rebind protection is on and " dom " is not in rebind_domain: private (RFC 1918) answers from " srv " will be dropped, so a name that answers a private address gets no answer; use --allow-private to keep them"
    else if (on) r = "rebind: " dom " is in rebind_domain (not added by this plugin): private answers from " srv " are kept"
    else r = "rebind: rebind protection is off: private answers from " srv " are kept"
    if (add_f || add_r) print r > warnf
    else { print "NO CHANGE - forwarder " item " is there already" > nof; print r > nof }
    if (add_f) printf "forwarder %s in dhcp.%s ours=yes\n", item, M > infof
}' "$T/rows" > "$T/plan"
rc=$?
if [ "$rc" = 4 ]; then
    echo "not found: no forwarder for $domain; nothing changed" >&2
    exit 4
fi
[ "$rc" = 0 ] || chg_awk_failed "$rc"

chk="$(tr '\n' ' ' < "$T/chk" | sed 's/ $//')"
# shellcheck disable=SC2034  # read by chg_finish (openwrt-network.lib)
# every action changes what dnsmasq answers: the confirm keeps it only while dnsmasq runs and answers (T-159)
CHG_HEALTH=dns
chg_finish "$preview" "dns-forward-$sub" dns_forward "$window" "$chk"
