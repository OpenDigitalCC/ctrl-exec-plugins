#!/bin/sh
# openwrt-dns-address-change - add, remove or list dnsmasq address entries
# (address=/NAME/IPV4: NAME and every name under it answer IPV4), applied
# with rollback.
#
#   openwrt-dns-address-change.sh add --name NAME --address IPV4 [--window SECONDS] [--preview]
#   openwrt-dns-address-change.sh remove --name NAME [--window SECONDS] [--preview]
#   openwrt-dns-address-change.sh list [--json]
#
# add     adds the item /NAME/IPV4 to the list dhcp.@dnsmasq[0].address, and
#         NAME to our list ce_dns_address (the plugin's record of what it
#         made: only those entries are ever removed). The router's own
#         resolver is the first dnsmasq section that is not a serve instance
#         of this plugin. A wildcard: x.NAME, y.x.NAME and NAME all answer
#         IPV4 (IPv4 only: the entry has no AAAA answer, an AAAA query for
#         the name is answered with no data).
# remove  takes the entry and our record of it out, leaving the lists as they
#         were before the add (an emptied list is deleted).
# list    every address entry of the section (ours, LuCI's, by hand): name,
#         address, "ours".
#
# NAME: a DNS name in lower case, labels of a-z 0-9 "-" (not first or last)
# joined by ".", at most 253. IPV4: a dotted address. Names are compared
# without regard to case, as DNS compares them (LuCI stores capitals): an
# entry /Lab.example.lan/... is an entry for lab.example.lan, and a domain
# stored as Example.lan holds lab.example.lan. Of two entries for NAME in
# different case, the one written exactly as NAME is taken; the output shows
# an entry as it is stored.
#
# Refused (exit 3, nothing changed): add of a NAME outside the configured
# domain (dnsmasq domain, see openwrt-dns-domain-change: NAME must be the
# domain or end in .DOMAIN; with no domain set any name goes); add of a NAME
# that has an entry already with another address, or one this plugin did not
# make; remove of an entry this plugin did not make; a list that holds an
# item with a space (it cannot be rewritten safely); an apply with rollback
# pending; no dnsmasq section. An identical entry of ours is "NO CHANGE",
# exit 0. Not found (exit 4): remove of a NAME with no entry.
#
# Apply: staged in an rpcd session and applied with rollback as the other
# network changes are: rpcd restores the dhcp config after WINDOW seconds
# (default 60, 10-600) unless `openwrt-network-confirm.sh confirm dns_address`
# runs first. --preview prints the uci changes under "PREVIEW - nothing
# changed" and exits 10; the checks run first.
#
# Output (stdout): a heading line, then the changes as uci commands:
#   APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_address
#   PREVIEW - nothing changed
#   NO CHANGE - address /lab.example.lan/192.0.2.50 is there already
# list: one "address NAME address=IP ours=yes|no" line per entry, "ok: N
# entries" last; --json {"domain","entries":[{"name","address","ours"}]}.
# Refusals and failures go to stderr.
#
# Needs root (rpcd sessions and uci writes over ubus); list needs none.
# Exit: 0 applied pending confirm (or no change, or list); 1 failed, nothing
#       changed; 2 usage; 3 refused, nothing changed; 4 not found; 10 preview.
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
    echo "usage: openwrt-dns-address-change.sh add --name NAME --address IPV4 [--window SECONDS] [--preview]" >&2
    echo "       openwrt-dns-address-change.sh remove --name NAME [--window SECONDS] [--preview]" >&2
    echo "       openwrt-dns-address-change.sh list [--json]   (text by default; --text accepted)" >&2
    exit 2
}
bad() { echo "openwrt-dns-address-change: $1" >&2; usage; }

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
    add|remove|list) shift ;;
    *) usage ;;
esac
name='' addr='' window=60 preview=0 JSON=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) [ "$sub" != list ] || usage; preview=1; shift; continue ;;
        --json) [ "$sub" = list ] || usage; JSON=1; shift; continue ;;
        --text) [ "$sub" = list ] || usage; shift; continue ;;
        --name|--address|--window) [ "$sub" != list ] || usage; [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    case "$1" in
        --name) dname_ok "$2" || bad "--name: a DNS name in lower case (lab.example.lan), labels of a-z 0-9 -"; name="$2" ;;
        --address) ip4_ok "$2" || bad "--address: an IPv4 address, A.B.C.D"; addr="$2" ;;
        --window) window_ok "$2" || bad "--window: seconds, 10-600"; window="$2" ;;
    esac
    shift 2
done
case "$sub" in
    add) [ -n "$name" ] && [ -n "$addr" ] || bad "add needs --name and --address" ;;
    remove) [ -n "$name" ] || bad "remove needs --name"; [ -z "$addr" ] || bad "remove takes --name only (and --window, --preview)" ;;
esac

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
tmp_init openwrt-dns-address-change
T="$TMPD"
[ "$sub" = list ] || [ "$preview" = 1 ] || refuse_if_pending

dnsm_rows "$T/rows"
: > "$T/why"
: > "$T/noop"
: > "$T/warn"
: > "$T/info"
awk -F "$TAB" -v sub_="$sub" -v json="$JSON" -v name="$name" -v addr="$addr" -v whyf="$T/why" -v nof="$T/noop" \
    -v infof="$T/info" -v mainf="$T/main" -v recf="$T/rec" "$AWK_LIB$DNSM_AWK"'
function no(m) { print m > whyf; bad = 1 }
# has_ci(s, o, v): the item of list o that is v in any case (the exact one
# first), or ""
function has_ci(s, o, v,    k, i, r) {
    if (dm_has(s, o, v)) return v
    k = dm_c(s, o); r = ""
    for (i = 1; i <= k; i++) if (r == "" && tolower(dm_i(s, o, i)) == tolower(v)) r = dm_i(s, o, i)
    return r
}
# entry i: its name and address, split from the item /NAME/ADDRESS
function split_item(it,    p) {
    en = ""; ea = ""
    if (substr(it, 1, 1) != "/") return
    it = substr(it, 2)
    p = index(it, "/")
    if (p == 0) return
    en = substr(it, 1, p - 1); ea = substr(it, p + 1)
}
$1 == "X" { dm_row("X", $2, $3, ""); next }
$1 == "S" { dm_row("S", $2, $3, ""); next }
{ dm_row($1, $2, $3, $4) }
END {
    dm_pick()
    if (DM_MAIN == "") { if (sub_ == "list") { if (json == 1) print "{\"entries\":[]}"; else print "ok: 0 entries"; exit }; no("there is no dnsmasq section in /etc/config/dhcp"); exit }
    dom = dm_o(DM_MAIN, "domain")
    n = dm_c(DM_MAIN, "address")
    if (sub_ == "list") {
        for (i = 1; i <= n; i++) {
            split_item(dm_i(DM_MAIN, "address", i))
            nm[i] = (en == "" ? dm_i(DM_MAIN, "address", i) : en); ad[i] = ea
            ou[i] = (en != "" && dm_has(DM_MAIN, "ce_dns_address", en))
        }
        if (json != 1) {
            for (i = 1; i <= n; i++) print "address " dash(nm[i]) " address=" dash(ad[i]) " ours=" (ou[i] ? "yes" : "no")
            printf "ok: %d entries\n", n
            exit
        }
        printf "{"
        if (dom != "") printf "\"domain\":%s,", js(dom)
        printf "\"entries\":["
        for (i = 1; i <= n; i++) printf "%s{\"name\":%s,\"address\":%s,\"ours\":%s}", (i > 1 ? "," : ""), js(nm[i]), js(ad[i]), (ou[i] ? "true" : "false")
        printf "]}\n"
        exit
    }
    if (DM_MAINR == "") { no("the real name of " DM_MAIN " is unknown (uci -X show dhcp)"); exit }
    print DM_MAINR > mainf
    dm_nl_load(DM_MAIN, "address"); AL = NLN
    for (i = 1; i <= NLN; i++) A[i] = NL[i]
    if (dm_nl_spaced()) { no("the address list of dhcp." DM_MAIN " has an item with a space: not rewritten"); exit }
    # the entries for name: the one written exactly so (as this plugin writes
    # it), else one in another case (LuCI keeps capitals; DNS ignores case)
    found = 0; fci = 0
    for (i = 1; i <= AL; i++) {
        split_item(A[i])
        if (en == name) { found = i; fa = ea }
        else if (tolower(en) == tolower(name) && !fci) { fci = i; fca = ea }
    }
    if (!found && fci) { found = fci; fa = fca }
    rec = has_ci(DM_MAIN, "ce_dns_address", name)
    ours = (rec != "")
    if (sub_ == "remove") {
        if (!found && !ours) exit 4
        if (found && !ours) { no("the address entry " A[found] " (dhcp." DM_MAIN ") was not made by openwrt-dns-address-change: not removed"); exit }
        dm_nl_load(DM_MAIN, "address")
        if (found) dm_nl_del(A[found])
        dm_nl_emit(DM_MAIN, "address")
        dm_nl_load(DM_MAIN, "ce_dns_address"); dm_nl_del(rec); dm_nl_emit(DM_MAIN, "ce_dns_address")
        print rec > recf
        if (found) printf "removed: address %s from dhcp.%s ours=yes\n", A[found], DM_MAIN > infof
        else printf "removed: our record of %s (its entry was gone already)\n", rec > infof
        exit
    }
    # add
    ld = tolower(dom)
    if (dom != "" && name != ld && !(length(name) > length(ld) + 1 && substr(name, length(name) - length(ld)) == "." ld))
        no(name " is outside the domain " dom " (dnsmasq domain of dhcp." DM_MAIN "): names must be " dom " or end in ." dom)
    if (found) {
        if (ours && fa == addr && !bad) { print "NO CHANGE - address " A[found] " is there already" > nof; exit }
        if (ours) no("an address entry for " name " exists already: " A[found] " (made by this plugin); remove that first")
        else no("an address entry for " name " exists already: " A[found] " (dhcp." DM_MAIN ", not made by openwrt-dns-address-change)")
    } else if (ours) no("our record says " name " has an entry, but dhcp." DM_MAIN " has none; remove the record first")
    if (bad) exit
    dm_nl_load(DM_MAIN, "address"); dm_nl_add("/" name "/" addr); dm_nl_emit(DM_MAIN, "address")
    dm_nl_load(DM_MAIN, "ce_dns_address"); dm_nl_add(name); dm_nl_emit(DM_MAIN, "ce_dns_address")
    printf "address /%s/%s in dhcp.%s ours=yes (answers %s and every name under it)\n", name, addr, DM_MAIN, name > infof
}' "$T/rows" > "$T/plan"
rc=$?
if [ "$sub" = list ]; then
    [ "$rc" = 0 ] || { echo "failed: the list could not be read (awk exited $rc)" >&2; exit 1; }
    cat "$T/plan"
    exit 0
fi
if [ "$rc" = 4 ]; then
    echo "not found: no address entry for $name; nothing changed" >&2
    exit 4
fi
[ "$rc" = 0 ] || chg_awk_failed "$rc"

mainr="$(cat "$T/main" 2> /dev/null)"
if [ "$sub" = add ]; then chk="dhcp.$mainr.address=+/$name/$addr"; else chk="dhcp.$mainr.ce_dns_address=-$(cat "$T/rec" 2> /dev/null)"; fi
# shellcheck disable=SC2034  # read by chg_finish (openwrt-network.lib)
# every action changes what dnsmasq answers: the confirm keeps it only while dnsmasq runs and answers (T-159)
CHG_HEALTH=dns
chg_finish "$preview" "dns-address-$sub" dns_address "$window" "$chk"
