#!/bin/sh
# openwrt-dns-host-change - add or remove a local DNS host record (a uci dhcp
# domain section: dnsmasq answers NAME with ADDRESS).
#
#   openwrt-dns-host-change.sh add --name NAME --address ADDRESS [--preview]
#   openwrt-dns-host-change.sh remove --name NAME [--address ADDRESS] [--preview]
#
# add     adds dhcp.cedns_<NAME> (each "." and "-" as "_"; _2, _3 .. when
#         that exists): option name NAME, ip ADDRESS (IPv4 or IPv6),
#         ce_managed 'openwrt-dns-host'.
# remove  deletes the records named NAME (only the one with ADDRESS when it
#         is given): any domain section, ours or made by LuCI or by hand
#         (the request is "remove a host record").
#
# NAME: a DNS name in lower case, labels of a-z 0-9 "-" (not first or last)
# joined by ".", at most 253. A record that is there already, identical, is
# not added twice: "NO CHANGE", exit 0.
#
# Refused (exit 3, nothing changed): NAME has a record of the same family
# (IPv4 or IPv6) with another address already (remove that first: dnsmasq
# would answer both); an apply with rollback pending.
# Not found (exit 4): no such record (remove).
#
# Apply: staged in an rpcd session of our own and applied without rollback
# (a host record cannot cut the router off from its dispatcher, which
# reaches it by address), then dnsmasq is reloaded.
# --preview prints the uci changes under "PREVIEW - nothing changed" and exits
# 10; the checks run first.
#
# Output (stdout): a heading line, the changes as uci commands, the
# resulting (or removed) records, and "dnsmasq: reloaded" (or why not):
#   APPLIED - dns-host add nas.lan
#   PREVIEW - nothing changed
#   NO CHANGE - nas.lan has address 192.0.2.20 already
# Refusals and failures go to stderr.
#
# Needs root (uci writes over ubus, dnsmasq reload).
# Exit: 0 applied (or no change); 1 failed, nothing changed; 2 usage;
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
    echo "usage: openwrt-dns-host-change.sh add --name NAME --address ADDRESS [--preview]" >&2
    echo "       openwrt-dns-host-change.sh remove --name NAME [--address ADDRESS] [--preview]" >&2
    exit 2
}
bad() { echo "openwrt-dns-host-change: $1" >&2; usage; }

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
name='' addr='' preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --name|--address) [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    case "$1" in
        --name) dname_ok "$2" || bad "--name: a DNS name in lower case (nas.lan), labels of a-z 0-9 -"; name="$2" ;;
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
END {
    if (sub_ == "remove") {
        for (i = 1; i <= n; i++) {
            if (nm[i] != name || (addr != "" && ip[i] != addr)) continue
            s = sec[i]
            if (s ~ /^@/) { if (!(s in real)) { print "the real name of " s " is unknown (uci -X show dhcp)" > whyf; exit }; s = real[s] }
            printf "del\tdhcp\t%s\n", s
            printf "removed: host %s address=%s section=%s ours=%s\n", nm[i], (ip[i] == "" ? "-" : ip[i]), s, (ou[i] ? "yes" : "no") > entf
            h++
        }
        if (h == 0) exit 4
        exit
    }
    for (i = 1; i <= n; i++) if (nm[i] == name && ip[i] == addr) { print "NO CHANGE - " name " has address " addr " already (section " sec[i] ")" > nof; exit }
    for (i = 1; i <= n; i++) if (nm[i] == name && ip[i] != "" && fam(ip[i]) == fam(addr)) print name " has IPv" fam(addr) " address " ip[i] " already (dhcp." sec[i] "); remove that first" > whyf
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
if [ "$rc" != 0 ]; then
    # a plan made by a failing awk may be part of one: never apply it
    echo "failed: the checks could not run (awk exited $rc); nothing changed" >&2
    exit 1
fi
if [ -s "$T/noop" ]; then
    cat "$T/noop"
    exit 0
fi
if [ -s "$T/why" ]; then
    echo "refused, nothing changed:" >&2
    sed 's/^/  /' "$T/why" >&2
    exit 3
fi

if [ "$preview" = 1 ]; then
    echo "PREVIEW - nothing changed"
    plan_print "$T/plan"
    exit 10
fi

if ! apply_now "$T/plan" dns-host "$sub $name"; then
    echo "failed, nothing changed: $FAIL_WHY" >&2
    log "dns-host $sub $name failed, nothing changed: $FAIL_WHY"
    exit 1
fi
echo "APPLIED - dns-host $sub $name"
plan_print "$T/plan"
cat "$T/entry"
service_reload dnsmasq
echo "$RELOAD_NOTE"
exit 0
