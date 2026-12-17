#!/bin/sh
# openwrt-dns-host-change - add or remove a local DNS host record (a uci dhcp
# domain section: dnsmasq answers NAME with ADDRESS).
#
#   openwrt-dns-host-change.sh add --name NAME --address ADDRESS [--window SECONDS] [--preview]
#   openwrt-dns-host-change.sh remove --name NAME [--address ADDRESS] [--window SECONDS] [--preview]
#
# add     adds dhcp.cedns_<NAME> (each "." and "-" as "_"; _2, _3 .. when
#         that exists): option name NAME, ip ADDRESS (IPv4 or IPv6),
#         ce_managed 'openwrt-dns-host'.
# remove  deletes the records named NAME (only the one with ADDRESS when it
#         is given): any domain section, ours or made by LuCI or by hand
#         (the request is "remove a host record"). NAME may be given in any
#         case: nas.lan and NAS.lan both remove a record stored as Nas.lan.
#
# NAME: a DNS name, labels of a-z 0-9 "-" (not first or last) joined by
# ".", at most 253; add takes it in lower case only. Names are compared
# without regard to case, as DNS compares them (LuCI stores capitals), and
# the output shows a record's name as it is stored. A record that is there
# already, identical, is not added twice: "NO CHANGE", exit 0.
#
# Refused (exit 3, nothing changed): NAME has a record of the same family
# (IPv4 or IPv6) with another address already (remove that first: dnsmasq
# would answer both); an apply with rollback pending.
# Not found (exit 4): no such record (remove).
#
# Apply: staged in an rpcd session and applied with rollback as the other
# dns changes are: rpcd restores the dhcp config after WINDOW seconds
# (default 60, 10-600) unless `openwrt-network-confirm.sh confirm dns_host`
# runs first, and the confirm keeps the change only while dnsmasq runs and
# answers a local name (CHG_HEALTH=dns). dnsmasq is reloaded right after
# the apply. --preview prints the uci changes under "PREVIEW - nothing
# changed" and exits 10; the checks run first.
#
# Output (stdout): a heading line, the changes as uci commands, the
# resulting (or removed) records, and a line only when the reload failed:
#   APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_host
#   PREVIEW - nothing changed
#   NO CHANGE - nas.lan has address 192.0.2.20 already
# Refusals and failures go to stderr.
#
# Needs root (uci writes over ubus, dnsmasq reload).
# Exit: 0 applied pending confirm (or no change); 1 failed, nothing changed; 2 usage;
#       3 refused, nothing changed; 4 not found; 10 preview, nothing changed.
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
    echo "usage: openwrt-dns-host-change.sh add --name NAME --address ADDRESS [--window SECONDS] [--preview]" >&2
    echo "       openwrt-dns-host-change.sh remove --name NAME [--address ADDRESS] [--window SECONDS] [--preview]" >&2
    exit 2
}
bad() { echo "openwrt-dns-host-change: $1" >&2; usage; }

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
    add|remove) shift ;;
    *) usage ;;
esac
name='' addr='' window=60 preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --name|--address|--window) [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    case "$1" in
        --name)
            if [ "$sub" = remove ]; then
                dname_ok "$2" || bad "--name: a DNS name (nas.lan, in any case), labels of a-z A-Z 0-9 -"
            else
                case "$2" in *[!a-z0-9.-]*) false ;; *) dname_ok "$2" ;; esac || bad "--name: a DNS name in lower case (nas.lan), labels of a-z 0-9 -"
            fi
            name="$2" ;;
        --window) window_ok "$2" || bad "--window: seconds, 10-600"; window="$2" ;;
        --address) ip4_ok "$2" || ip6_ok "$2" || bad "--address: an IPv4 or IPv6 address"; addr="$(echo "$2" | tr 'A-F' 'a-f')" ;;
    esac
    shift 2
done
[ -n "$name" ] || bad "--name is required"
[ "$sub" = remove ] || [ -n "$addr" ] || bad "add needs --address"

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
tmp_init openwrt-dns-host-change
T="$TMPD"
[ "$preview" = 1 ] || refuse_if_pending

uci_rows dhcp > "$T/rows"
uci_xmap dhcp | sed "s/^/X$TAB/" >> "$T/rows"
: > "$T/why"
: > "$T/entry"
base="cedns_$(echo "$name" | tr '.-' '__')"
awk -F "$TAB" -v sub_="$sub" -v name="$name" -v addr="$addr" -v base="$base" -v whyf="$T/why" -v nof="$T/noop" -v entf="$T/entry" '
$1 == "X" { real[$2] = $3; next }
$1 == "S" { secs[$2] = 1; if ($3 == "domain") { n++; sec[n] = $2; idx[$2] = n }; next }
$1 == "O" && ($2 in idx) {
    i = idx[$2]
    if ($3 == "name") nm[i] = $4
    else if ($3 == "ip") ip[i] = tolower($4)
    else if ($3 == "ce_managed") ou[i] = ($4 == "openwrt-dns-host")
}
function fam(a) { return index(a, ":") ? 6 : 4 }
# same(i): record i has the name asked for, whatever the case of either
function same(i) { return tolower(nm[i]) == tolower(name) }
END {
    if (sub_ == "remove") {
        for (i = 1; i <= n; i++) {
            if (!same(i) || (addr != "" && ip[i] != addr)) continue
            s = sec[i]
            if (s ~ /^@/) { if (!(s in real)) { print "the real name of " s " is unknown (uci -X show dhcp)" > whyf; exit }; s = real[s] }
            printf "del\tdhcp\t%s\n", s
            printf "removed: host %s address=%s section=%s ours=%s\n", nm[i], (ip[i] == "" ? "-" : ip[i]), s, (ou[i] ? "yes" : "no") > entf
            h++
        }
        if (h == 0) exit 4
        exit
    }
    for (i = 1; i <= n; i++) if (same(i) && ip[i] == addr) { print "NO CHANGE - " nm[i] " has address " addr " already (section " sec[i] ")" > nof; exit }
    for (i = 1; i <= n; i++) if (same(i) && ip[i] != "" && fam(ip[i]) == fam(addr)) print nm[i] " has IPv" fam(addr) " address " ip[i] " already (dhcp." sec[i] "); remove that first" > whyf
    s = base
    for (k = 2; s in secs; k++) s = base "_" k
    printf "add\tdhcp\tdomain\t%s\n", s
    printf "set\tdhcp\t%s\tname\t%s\n", s, name
    printf "set\tdhcp\t%s\tip\t%s\n", s, addr
    printf "set\tdhcp\t%s\tce_managed\topenwrt-dns-host\n", s
    printf "host %s address=%s section=%s ours=yes\n", name, addr, s > entf
}' "$T/rows" > "$T/plan"
rc=$?
if [ "$rc" = 4 ]; then
    echo "not found: no host record ${name}${addr:+ with address $addr}; nothing changed" >&2
    exit 4
fi
[ "$rc" = 0 ] || chg_awk_failed "$rc"

# the check the confirm reads: an added section is there with its address, removed ones are gone
if [ "$sub" = add ]; then
    secn="$(sed -n 's/^add[[:space:]]dhcp[[:space:]]domain[[:space:]]//p' "$T/plan" | head -n 1)"
    chk="dhcp.$secn=present dhcp.$secn.ip==$addr"
else
    chk="$(sed -n 's/^del[[:space:]]dhcp[[:space:]]\(.*\)$/dhcp.\1=absent/p' "$T/plan" | paste -sd ' ' -)"
fi
cp "$T/entry" "$T/info"
CHG_RELOAD=dnsmasq
# shellcheck disable=SC2034  # read by chg_finish (openwrt-network.lib)
# every action changes what dnsmasq answers: the confirm keeps it only while dnsmasq runs and answers (T-160)
CHG_HEALTH=dns
chg_finish "$preview" "dns-host-$sub" dns_host "$window" "$chk"
