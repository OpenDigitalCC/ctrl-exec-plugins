#!/bin/sh
# openwrt-dns-alias-change - add, remove or list DNS aliases: names that
# dnsmasq answers as a CNAME of another name it knows, so the alias follows the
# target's address, a DHCP lease's too (uci dhcp section type cname, which the
# init script turns into cname=ALIAS,TARGET). Applied with rollback.
#
#   openwrt-dns-alias-change.sh add --name ALIAS --target NAME [--window SECONDS] [--preview]
#   openwrt-dns-alias-change.sh remove --name ALIAS [--window SECONDS] [--preview]
#   openwrt-dns-alias-change.sh list [--json]
#
# add     adds dhcp.cealias_<ALIAS> (each "." and "-" as "_"; _2, _3 .. when
#         that exists): option cname ALIAS, target TARGET, ce_managed
#         'openwrt-dns-alias'. dnsmasq answers ALIAS with a CNAME to TARGET and
#         TARGET's address, as it has it now: a lease that changes moves the
#         alias with it. The router's dnsmasq is reloaded as soon as the change
#         is applied.
# remove  deletes the section of ALIAS, only when this plugin made it. ALIAS
#         may be given in any case: old.lan and Old.lan both remove an alias
#         of ours stored as Old.lan.
# list    every cname section of the configuration (ours, LuCI's, by hand):
#         alias, target, "ours".
#
# ALIAS and TARGET: a DNS name, labels of a-z 0-9 "-" (not first or last)
# joined by ".", at most 253; add takes both in lower case only, remove takes
# ALIAS in any case. Names are compared without regard to case, as DNS
# compares them (LuCI stores capitals): ALIAS against every cname, host
# record, static host and address entry, and the loop check; the output shows
# a stored name as it is stored. ALIAS may be outside the router's domain
# (registry.example.internal). TARGET must be a name dnsmasq knows itself: a DHCP
# lease (host or host.DOMAIN), a host record, another alias. When it knows none
# by that name the alias answers a CNAME and no address (NODATA, nothing else
# is asked of an upstream server): see the README. A wildcard alias is refused:
# dnsmasq 2.90 and 2.93 take cname=*.x,T without a complaint and never answer
# for it (tested, README).
#
# Refused (exit 3, nothing changed): a wildcard (*) name; add of an ALIAS that
# is its TARGET, or that leads back to itself (dnsmasq would stop with "CNAME
# loop"); add of an ALIAS that has a cname already (ours with another target:
# remove it first; not ours: refused), or that is a host record, an address
# entry or a static host the configuration holds already (a cname would hide
# it); remove of a cname this plugin did not make; an apply with rollback
# pending. An identical alias of ours is "NO CHANGE", exit 0. Not found
# (exit 4): remove of an ALIAS with no cname section.
#
# Apply: staged in an rpcd session and applied with rollback as the other
# network changes are: rpcd restores the dhcp config after WINDOW seconds
# (default 60, 10-600) unless `openwrt-network-confirm.sh confirm dns_alias`
# runs first. --preview prints the uci changes under "PREVIEW - nothing
# changed" and exits 10; the checks run first.
#
# Output (stdout): a heading line, then the changes as uci commands:
#   APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_alias
#   PREVIEW - nothing changed
#   NO CHANGE - alias registry.example.internal -> node1.example.lan is there already
# list: one "alias NAME target=NAME ours=yes|no" line per cname, "ok: N
# aliases" last; --json {"aliases":[{"name","target","ours","section"}]}.
# Refusals and failures go to stderr.
#
# Needs root (rpcd sessions and uci writes over ubus); list needs none.
# Exit: 0 applied pending confirm (or no change, or list); 1 failed, nothing
#       changed; 2 usage; 3 refused, nothing changed; 4 not found; 10 preview.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /var/run and /etc/init.d; leave it unset.
# shellcheck disable=SC2015  # A && B || bad: bad exits, so it is if-then-else here
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-dns-alias-change.sh add --name ALIAS --target NAME [--window SECONDS] [--preview]" >&2
    echo "       openwrt-dns-alias-change.sh remove --name ALIAS [--window SECONDS] [--preview]" >&2
    echo "       openwrt-dns-alias-change.sh list [--json]   (text by default; --text accepted)" >&2
    exit 2
}
bad() { echo "openwrt-dns-alias-change: $1" >&2; usage; }

# dname_ok VALUE: DNS name in any case: labels a-z A-Z 0-9 "-" (not first
# or last), 1-63 each, joined by ".", at most 253
dname_ok() {
    case "$1" in
        ''|.*|*.|*..*|*[!A-Za-z0-9.-]*|-*|*-|*.-*|*-.*) return 1 ;;
    esac
    [ "${#1}" -le 253 ] || return 1
    awk -v n="$1" 'BEGIN { k = split(n, l, "."); for (i = 1; i <= k; i++) if (length(l[i]) > 63) exit 1; exit 0 }'
}

sub="${1:-}"
case "$sub" in
    add|remove|list) shift ;;
    *) usage ;;
esac
name='' target='' window=60 preview=0 JSON=0 wild=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) [ "$sub" != list ] || usage; preview=1; shift; continue ;;
        --json) [ "$sub" = list ] || usage; JSON=1; shift; continue ;;
        --text) [ "$sub" = list ] || usage; shift; continue ;;
        --name|--target|--window) [ "$sub" != list ] || usage; [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    case "$1" in
        --name)
            case "$2" in
                *\**) wild=1; name="$2"; shift 2; continue ;;
            esac
            if [ "$sub" = remove ]; then
                dname_ok "$2" || bad "--name: a DNS name (registry.example.internal, in any case), labels of a-z A-Z 0-9 -"
            else
                case "$2" in *[!a-z0-9.-]*) false ;; *) dname_ok "$2" ;; esac || bad "--name: a DNS name in lower case (registry.example.internal), labels of a-z 0-9 -"
            fi
            ip4_ok "$2" && bad "--name: a name, not an address"
            name="$2" ;;
        --target)
            [ "$sub" = add ] || bad "remove takes --name only (and --window, --preview)"
            case "$2" in
                *\**) wild=1; target="$2"; shift 2; continue ;;
            esac
            case "$2" in *[!a-z0-9.-]*) false ;; *) dname_ok "$2" ;; esac || bad "--target: a DNS name in lower case (node1.example.lan), labels of a-z 0-9 -"
            ip4_ok "$2" && bad "--target: a name dnsmasq knows, not an address"
            target="$2" ;;
        --window) window_ok "$2" || bad "--window: seconds, 10-600"; window="$2" ;;
    esac
    shift 2
done
case "$sub" in
    add) [ -n "$name" ] && [ -n "$target" ] || bad "add needs --name and --target" ;;
    remove) [ -n "$name" ] || bad "remove needs --name" ;;
esac
if [ "$wild" = 1 ]; then
    echo "refused, nothing changed:" >&2
    echo "  a wildcard alias (*) is not supported: dnsmasq 2.90 (OpenWrt 24.10) and 2.93 (25.12) take cname=*.NAME,TARGET without a complaint and never answer for it, a lease or not; name each alias" >&2
    exit 3
fi

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
tmp_init openwrt-dns-alias-change
T="$TMPD"
[ "$sub" = list ] || [ "$preview" = 1 ] || refuse_if_pending

dnsm_rows "$T/rows"
: > "$T/why"
: > "$T/noop"
: > "$T/warn"
: > "$T/info"
awk -F "$TAB" -v sub_="$sub" -v json="$JSON" -v name="$name" -v target="$target" -v whyf="$T/why" -v nof="$T/noop" \
    -v infof="$T/info" "$AWK_LIB$DNSM_AWK"'
function no(m) { print m > whyf; bad = 1 }
# is(x, y): the same DNS name, whatever the case of either
function is(x, y) { return tolower(x) == tolower(y) }
$1 == "X" || $1 == "S" { dm_row($1, $2, $3, ""); next }
{ dm_row($1, $2, $3, $4) }
END {
    dom = ""
    dm_pick()
    if (DM_MAIN != "") dom = dm_o(DM_MAIN, "domain")
    n = 0
    for (i = 1; i <= dm_n; i++) {
        s = dm_sec[i]; secs[s] = 1
        if (dm_type[s] != "cname" || dm_o(s, "cname") == "") continue
        n++; sec[n] = s; al[n] = dm_o(s, "cname"); tg[n] = dm_o(s, "target")
        ou[n] = (dm_o(s, "ce_managed") == "openwrt-dns-alias")
    }
    if (sub_ == "list") {
        if (json != 1) {
            for (i = 1; i <= n; i++) print "alias " dash(al[i]) " target=" dash(tg[i]) " ours=" (ou[i] ? "yes" : "no")
            printf "ok: %d aliases\n", n
            exit
        }
        printf "{\"aliases\":["
        for (i = 1; i <= n; i++) printf "%s{\"name\":%s,\"target\":%s,\"ours\":%s,\"section\":%s}", (i > 1 ? "," : ""), js(al[i]), js(tg[i]), (ou[i] ? "true" : "false"), js("dhcp." sec[i])
        printf "]}\n"
        exit
    }
    found = 0
    for (i = 1; i <= n; i++) if (is(al[i], name)) { found++; fi_[found] = i }
    if (sub_ == "remove") {
        if (!found) exit 4
        for (k = 1; k <= found; k++) { i = fi_[k]; if (!ou[i]) no("the alias " al[i] " -> " dash(tg[i]) " (dhcp." sec[i] ") was not made by openwrt-dns-alias-change: not removed") }
        if (bad) exit
        for (k = 1; k <= found; k++) {
            i = fi_[k]; r = dm_rn(sec[i])
            if (sec[i] ~ /^@/ && !(sec[i] in dm_real)) { no("the real name of " sec[i] " is unknown (uci -X show dhcp)"); exit }
            printf "del\tdhcp\t%s\n", r
            printf "removed: alias %s -> %s (dhcp.%s) ours=yes\n", al[i], dash(tg[i]), r > infof
        }
        exit
    }
    # add
    for (k = 1; k <= found; k++) {
        i = fi_[k]
        if (ou[i] && is(tg[i], target) && found == 1) { print "NO CHANGE - alias " al[i] " -> " tg[i] " is there already (dhcp." sec[i] ")" > nof; continue }
        if (ou[i]) no("an alias " al[i] " exists already: " al[i] " -> " dash(tg[i]) " (dhcp." sec[i] ", made by this plugin); remove it first")
        else no("a cname for " al[i] " exists already: " al[i] " -> " dash(tg[i]) " (dhcp." sec[i] ", not made by openwrt-dns-alias-change)")
    }
    if (is(name, target)) no(name " is its own target: dnsmasq would stop with a CNAME loop")
    else {
        cur = target
        for (st = 0; st < 30; st++) {
            nx = ""
            for (i = 1; i <= n; i++) if (is(al[i], cur)) { nx = tg[i]; ca = al[i]; break }
            if (nx == "") break
            if (is(nx, name)) { no(target " already leads to " name " through the cnames " ca " -> " nx ": " name " -> " target " would be a CNAME loop, and dnsmasq would stop"); break }
            cur = nx
        }
    }
    # a name the configuration answers already: a cname hides it
    for (i = 1; i <= dm_n; i++) {
        s = dm_sec[i]
        if (dm_type[s] == "domain" && is(dm_o(s, "name"), name)) no(dm_o(s, "name") " is a host record already (dhcp." s ", " dash(dm_o(s, "ip")) "): an alias would hide it")
        if (dm_type[s] == "host") {
            hn = dm_o(s, "name")
            if (hn != "" && is(hn, name)) no(hn " is the name of a static host already (dhcp." s "): an alias would hide it")
            else if (hn != "" && dom != "" && is(hn "." dom, name)) no(hn "." dom " is the name of a static host already (dhcp." s "): an alias would hide it")
        }
        if (dm_type[s] == "dnsmasq") {
            m = dm_c(s, "address")
            for (j = 1; j <= m; j++) {
                it = dm_i(s, "address", j)
                if (substr(it, 1, 1) != "/") continue
                it = substr(it, 2); p = index(it, "/")
                if (p > 0 && is(substr(it, 1, p - 1), name)) no(substr(it, 1, p - 1) " has an address entry already (dhcp." s ", /" substr(it, 1, p - 1) "/" substr(it, p + 1) "): an alias would hide it")
            }
        }
    }
    if (bad || found) exit
    base = "cealias_" name
    gsub(/[.-]/, "_", base)
    s = base
    for (k = 2; s in secs; k++) s = base "_" k
    printf "add\tdhcp\tcname\t%s\n", s
    printf "set\tdhcp\t%s\tcname\t%s\n", s, name
    printf "set\tdhcp\t%s\ttarget\t%s\n", s, target
    printf "set\tdhcp\t%s\tce_managed\topenwrt-dns-alias\n", s
    printf "alias %s -> %s in dhcp.%s ours=yes (answers with the address dnsmasq has for %s)\n", name, target, s, target > infof
}' "$T/rows" > "$T/plan"
rc=$?
if [ "$sub" = list ]; then
    [ "$rc" = 0 ] || { echo "failed: the list could not be read (awk exited $rc)" >&2; exit 1; }
    cat "$T/plan"
    exit 0
fi
if [ "$rc" = 4 ]; then
    echo "not found: no alias $name; nothing changed" >&2
    exit 4
fi
[ "$rc" = 0 ] || chg_awk_failed "$rc"

if [ "$sub" = add ]; then
    secn="$(sed -n 's/^add[[:space:]]dhcp[[:space:]]cname[[:space:]]//p' "$T/plan" | head -n 1)"
    chk="dhcp.$secn=present dhcp.$secn.target==$target"
else
    secn="$(sed -n 's/^del[[:space:]]dhcp[[:space:]]//p' "$T/plan" | head -n 1)"
    chk="dhcp.$secn=absent"
fi
CHG_RELOAD=dnsmasq
# every action changes what dnsmasq answers: the confirm keeps it only while dnsmasq runs and answers (T-159)
CHG_HEALTH=dns
chg_finish "$preview" "dns-alias-$sub" dns_alias "$window" "$chk"
