#!/bin/sh
# openwrt-dhcp-static-change - pin a device to an IPv4 address (a static
# DHCP lease: a uci dhcp host section), or remove a pin.
#
#   openwrt-dhcp-static-change.sh pin --name NAME --mac MAC --address A.B.C.D [--preview]
#   openwrt-dhcp-static-change.sh pin-current (--mac MAC | --address A.B.C.D) [--name NAME] [--preview]
#   openwrt-dhcp-static-change.sh remove (--name NAME | --mac MAC) [--preview]
#
# pin          adds dhcp.cepin_<NAME> (NAME with "-" as "_"): option name
#              NAME, mac MAC (lower case), ip A.B.C.D, ce_managed
#              'openwrt-dhcp-static'.
# pin-current  pins the device to the address it holds now: the lease in
#              dnsmasq's lease file for MAC, or for the address. NAME
#              defaults to the lease's host name.
# remove       deletes the pin (any host section, ours or made by LuCI or by
#              hand: the request is "remove a pin") whose name is NAME, or
#              that lists MAC.
#
# NAME: a host name, a-z 0-9 and "-", a letter or digit first and last, at
# most 32. A pin that is there already, identical (name, MAC and address), is
# not made twice: "NO CHANGE", exit 0. Names are compared with the stored
# ones without regard to case (LuCI stores capitals; DNS and DHCP host names
# ignore case): a host section named Cam-01 has the name cam-01. The output
# shows a stored name as it is stored.
#
# Refused (exit 3, nothing changed): a pin whose name, MAC or address another
# host section has; an address outside every IPv4 network of the router (its
# interfaces' configured subnets, loopback not counted), or the network
# address, broadcast address or the router's own address of one; a lease
# without a usable host name and no --name (pin-current); a NAME or MAC more
# than one host section matches (remove); an apply with rollback pending.
# Not found (exit 4): no lease for the MAC or address (pin-current); no pin
# with that name or MAC (remove).
#
# Apply: staged in an rpcd session of our own and applied without rollback
# (a pin cannot cut the router off from its dispatcher), then dnsmasq is
# reloaded. One unit: nothing is committed if a step fails.
# --preview prints the uci changes under "PREVIEW - nothing changed" and exits
# 10; the checks run first, so a preview of a refused change is refused too.
#
# Output (stdout): a heading line, the changes as uci commands, the resulting
# pin (or the removed one), and "dnsmasq: reloaded" (or why not):
#   APPLIED - dhcp-static pin sw-01
#   PREVIEW - nothing changed
#   NO CHANGE - sw-01 is pinned already
# Refusals and failures go to stderr.
#
# Needs root (uci writes over ubus, dnsmasq reload).
# Exit: 0 applied (or no change); 1 failed, nothing changed; 2 usage;
#       3 refused, nothing changed; 4 not found; 10 preview, nothing changed.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /var/run, /etc/init.d and the lease file; leave it unset.
# shellcheck disable=SC2015  # A && B || bad: bad exits, so it is if-then-else here
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-dhcp-static-change.sh pin --name NAME --mac MAC --address A.B.C.D [--preview]" >&2
    echo "       openwrt-dhcp-static-change.sh pin-current (--mac MAC | --address A.B.C.D) [--name NAME] [--preview]" >&2
    echo "       openwrt-dhcp-static-change.sh remove (--name NAME | --mac MAC) [--preview]" >&2
    exit 2
}
bad() { echo "openwrt-dhcp-static-change: $1" >&2; usage; }

# hname_ok VALUE: a-z 0-9 "-", a letter or digit first and last, 1-32
hname_ok() {
    case "$1" in
        ''|[!a-z0-9]*|*[!a-z0-9-]*|*-) return 1 ;;
    esac
    [ "${#1}" -le 32 ]
}

sub="${1:-}"
case "$sub" in
    pin|pin-current|remove) shift ;;
    *) usage ;;
esac
name='' mac='' addr='' preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --name|--mac|--address) [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    case "$1" in
        --name) hname_ok "$2" || bad "--name: a-z 0-9 and -, a letter or digit first and last, at most 32"; name="$2" ;;
        --mac) mac_ok "$2" || bad "--mac: six pairs of hex digits joined by : (aa:bb:cc:00:00:01)"; mac="$(echo "$2" | tr 'A-F' 'a-f')" ;;
        --address) ip4_ok "$2" || bad "--address: an IPv4 address, A.B.C.D"; addr="$2" ;;
    esac
    shift 2
done
case "$sub" in
    pin) [ -n "$name" ] && [ -n "$mac" ] && [ -n "$addr" ] || bad "pin needs --name, --mac and --address" ;;
    pin-current)
        [ -n "$mac$addr" ] || bad "pin-current needs --mac or --address"
        [ -z "$mac" ] || [ -z "$addr" ] || bad "pin-current takes --mac or --address, not both" ;;
    remove)
        [ -z "$addr" ] || bad "remove takes --name or --mac"
        [ -n "$name$mac" ] || bad "remove needs --name or --mac"
        [ -z "$name" ] || [ -z "$mac" ] || bad "remove takes --name or --mac, not both" ;;
esac

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
tmp_init openwrt-dhcp-static-change
T="$TMPD"

# a pending apply first: its change is already in the configs read below
[ "$preview" = 1 ] || refuse_if_pending

uci_rows dhcp | sed "s/^/dhcp$TAB/" > "$T/rows"
uci_rows network | sed "s/^/network$TAB/" >> "$T/rows"
uci_xmap dhcp | sed "s/^/X$TAB/" >> "$T/rows"

# --- pin-current: the lease gives what pin needs ---------------------------------
if [ "$sub" = pin-current ]; then
    lf="$(uci -q get 'dhcp.@dnsmasq[0].leasefile' 2> /dev/null)"
    [ -n "$lf" ] || lf=/tmp/dhcp.leases
    if [ ! -r "$ROOT$lf" ]; then
        echo "not found: no lease file ($lf); nothing changed" >&2
        exit 4
    fi
    hit="$(awk -v mac="$mac" -v addr="$addr" '
        NF >= 3 && ((mac != "" && tolower($2) == mac) || (addr != "" && $3 == addr)) { print tolower($2) "\t" $3 "\t" $4; exit }' "$ROOT$lf")"
    if [ -z "$hit" ]; then
        echo "not found: no current lease for ${mac:-$addr}; nothing changed" >&2
        exit 4
    fi
    mac="$(printf '%s\n' "$hit" | cut -f 1)"
    addr="$(printf '%s\n' "$hit" | cut -f 2)"
    lh="$(printf '%s\n' "$hit" | cut -f 3 | tr '[:upper:]' '[:lower:]')"
    if [ -z "$name" ]; then
        if hname_ok "$lh"; then
            name="$lh"
        else
            echo "refused, nothing changed:" >&2
            echo "  the lease of $mac ($addr) has no usable host name (${lh:-none}); give --name" >&2
            exit 3
        fi
    fi
    mac_ok "$mac" && ip4_ok "$addr" || {
        echo "failed: the lease of ${mac:-?} is not a MAC and an IPv4 address; nothing changed" >&2
        exit 1
    }
fi

: > "$T/why"
: > "$T/entry"

if [ "$sub" = remove ]; then
    awk -F "$TAB" -v name="$name" -v mac="$mac" -v whyf="$T/why" -v entf="$T/entry" '
    $1 == "X" { real[$2] = $3; next }
    $1 == "dhcp" && $2 == "S" { if ($4 == "host") { n++; sec[n] = $3; idx[$3] = n }; next }
    $1 == "dhcp" && ($3 in idx) {
        i = idx[$3]
        if ($4 == "name") nm[i] = $5
        else if ($4 == "mac") { m = tolower($5); gsub(/[ \t]+/, " ", m); ms[i] = ms[i] " " m " " }
        else if ($4 == "ip") ip[i] = $5
        else if ($4 == "ce_managed") ou[i] = ($5 == "openwrt-dhcp-static")
        next
    }
    END {
        for (i = 1; i <= n; i++) if ((name != "" && tolower(nm[i]) == name) || (mac != "" && index(ms[i], " " mac " "))) hit[++h] = i
        if (h == 0) exit 4
        if (h > 1) {
            for (j = 1; j <= h; j++) print "host section " sec[hit[j]] " (name " nm[hit[j]] ") matches" > whyf
            print "more than one pin matches; nothing removed" > whyf
            exit
        }
        i = hit[1]; s = sec[i]
        if (s ~ /^@/) { if (!(s in real)) { print "the real name of " s " is unknown (uci -X show dhcp)" > whyf; exit }; s = real[s] }
        m = ms[i]; gsub(/^ +| +$/, "", m); gsub(/ +/, ",", m)
        printf "removed: pin %s mac=%s address=%s section=%s ours=%s\n", (nm[i] == "" ? "-" : nm[i]), (m == "" ? "-" : m), (ip[i] == "" ? "-" : ip[i]), s, (ou[i] ? "yes" : "no") > entf
        printf "del\tdhcp\t%s\n", s
    }' "$T/rows" > "$T/plan"
    rc=$?
    if [ "$rc" = 4 ]; then
        echo "not found: no pin with ${name:+name $name}${mac:+MAC $mac}; nothing changed" >&2
        exit 4
    fi
else
    sec="cepin_$(echo "$name" | tr '-' '_')"
    awk -F "$TAB" -v name="$name" -v mac="$mac" -v addr="$addr" -v sec="$sec" -v whyf="$T/why" -v nof="$T/noop" "$NET_AWK"'
    $1 == "network" { net_row(); next }
    $1 == "dhcp" && $2 == "S" { if ($3 == sec) secthere = 1; if ($4 == "host") { n++; hs[n] = $3; idx[$3] = n }; next }
    $1 == "dhcp" && ($3 in idx) {
        i = idx[$3]
        if ($4 == "name") nm[i] = $5
        else if ($4 == "mac") { m = tolower($5); gsub(/[ \t]+/, " ", m); ms[i] = ms[i] " " m " " }
        else if ($4 == "ip") ip[i] = $5
        next
    }
    function no(msg) { print msg > whyf; bad = 1 }
    END {
        for (i = 1; i <= n; i++) if (tolower(nm[i]) == name && ip[i] == addr && ms[i] == " " mac " ") { print "NO CHANGE - " nm[i] " is pinned already: mac=" mac " address=" addr " (section " hs[i] ")" > nof; exit }
        for (i = 1; i <= n; i++) {
            if (tolower(nm[i]) == name) no("the name " nm[i] " is pinned already (dhcp." hs[i] ")")
            if (index(ms[i], " " mac " ")) no("MAC " mac " is pinned already (dhcp." hs[i] ", " (ip[i] == "" ? "no address" : ip[i]) ")")
            if (ip[i] == addr) no("address " addr " is pinned already (dhcp." hs[i] ", " (nm[i] == "" ? "no name" : nm[i]) ")")
        }
        if (secthere) no("dhcp." sec " exists")
        net_done()
        a = ip2n(addr); k = net_of(a)
        if (k == 0) no("address " addr " lies outside every network of the router")
        else if (a == nbase[k] || a == nbase[k] + nsize[k] - 1) no("address " addr " is the network or broadcast address of network " nnet[k] " (" n2ip(nbase[k]) "/" nplen[k] ")")
        else if (a == nrouter[k]) no("address " addr " is the router address of network " nnet[k])
        if (bad) exit
        printf "add\tdhcp\thost\t%s\n", sec
        printf "set\tdhcp\t%s\tname\t%s\n", sec, name
        printf "set\tdhcp\t%s\tmac\t%s\n", sec, mac
        printf "set\tdhcp\t%s\tip\t%s\n", sec, addr
        printf "set\tdhcp\t%s\tce_managed\topenwrt-dhcp-static\n", sec
    }' "$T/rows" > "$T/plan"
    rc=$?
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

what="$sub ${name:-$mac}"
if ! apply_now "$T/plan" dhcp-static "$what"; then
    echo "failed, nothing changed: $FAIL_WHY" >&2
    log "dhcp-static $what failed, nothing changed: $FAIL_WHY"
    exit 1
fi
echo "APPLIED - dhcp-static $what"
plan_print "$T/plan"
if [ "$sub" = remove ]; then
    cat "$T/entry"
else
    echo "pin $name mac=$mac address=$addr section=$sec"
fi
service_reload dnsmasq
echo "$RELOAD_NOTE"
exit 0
