#!/bin/sh
# openwrt-network-add - add a network (interface, DHCP pool, firewall zone and
# forwardings) as one unit, applied with rollback.
#
#   openwrt-network-add.sh add --name NAME --device DEV --address A.B.C.D/P
#       ( --dhcp-start N --dhcp-limit N [--dhcp-leasetime T] | --no-dhcp )
#       [--zone ZONE] [--input reject|drop|accept] [--forward ZONE[,ZONE..]]
#       [--window SECONDS] [--preview]
#
# What it adds (NAME vlan201, ZONE defaults to NAME):
#   network.vlan201            interface: proto static, device DEV, ipaddr
#                              A.B.C.D/P, ce_managed 'openwrt-network'
#   dhcp.vlan201               dhcp: interface, start, limit, leasetime (or
#                              ignore 1 with --no-dhcp), ce_managed
#   firewall.ce_vlan201_zone   zone: name ZONE, network vlan201, input
#                              REJECT (default) / DROP / ACCEPT, output
#                              ACCEPT, forward REJECT
#   firewall.ce_vlan201_fwd_<Z> forwarding ZONE -> Z, one per zone in --forward
#   firewall.ce_vlan201_dns    rule: DNS (53) to the router, and
#   firewall.ce_vlan201_dhcp   rule: DHCP (udp 67), both only when input is
#                              not accept (the second only with DHCP)
# No forwarding into the new zone is made: it reaches only the zones named
# with --forward, and no other zone reaches it.
#
# DEV is a NIC (eth2) or a VLAN of one (eth0.201: the 802.1q device is made
# by netifd from the name; no device section is added). The NIC must exist.
#
# Refused (exit 3, nothing changed): a NAME, zone or section that exists; a
# DEV already used by an interface or a device section, a bridge port, or a
# VLAN that exists; an address whose subnet overlaps any configured or live
# IPv4 subnet; a DHCP range outside the subnet or holding the router
# address; a --forward zone that does not exist; another apply with rollback
# still pending.
#
# Apply: the changes are staged in an rpcd session and applied with OpenWrt's
# own apply-with-rollback (see openwrt-network.lib): the run returns at once,
# and unless `openwrt-network-confirm.sh confirm NAME` is run within WINDOW
# seconds (default 60, 10-600) rpcd restores the three configs as they were
# and reloads them. A failure before the apply leaves the router as it was.
#
# --preview prints the uci changes under "PREVIEW - nothing changed" and
# exits 10; nothing is staged or applied. The checks run first, so a preview
# of a change that would be refused is refused too.
#
# Output (stdout): a heading line, then the changes as uci commands:
#   APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm vlan201
#   PREVIEW - nothing changed
# Refusals and failures go to stderr.
#
# Needs root (rpcd sessions and uci writes over ubus).
# Exit: 0 applied, pending confirm; 1 failed, nothing changed; 2 usage;
#       3 refused, nothing changed; 10 preview, nothing changed.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /sys, /proc and /var/run; leave it unset.
# shellcheck disable=SC2015  # A && B || bad: bad exits, so it is if-then-else here
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"

usage() {
    echo "usage: openwrt-network-add.sh add --name NAME --device DEV --address A.B.C.D/P" >&2
    echo "         ( --dhcp-start N --dhcp-limit N [--dhcp-leasetime T] | --no-dhcp )" >&2
    echo "         [--zone ZONE] [--input reject|drop|accept] [--forward ZONE[,ZONE..]]" >&2
    echo "         [--window SECONDS] [--preview]" >&2
    exit 2
}
bad() { echo "openwrt-network-add: $1" >&2; usage; }

# ipv4_ok A.B.C.D: four decimal octets 0-255, no leading zeros
ipv4_ok() {
    case "$1" in
        *[!0-9.]*|.*|*.|*..*) return 1 ;;
    esac
    old="$IFS"
    IFS=.
    # shellcheck disable=SC2086  # split on the dots on purpose
    set -- $1
    IFS="$old"
    [ $# -eq 4 ] || return 1
    for o in "$@"; do
        case "$o" in
            ''|0?*) return 1 ;;
        esac
        [ "${#o}" -le 3 ] && [ "$o" -le 255 ] || return 1
    done
    return 0
}
num_ok() {
    case "$1" in
        ''|*[!0-9]*|0*) return 1 ;;
    esac
    [ "${#1}" -le "$2" ]
}

[ "${1:-}" = add ] || usage
shift
name='' device='' address='' dstart='' dlimit='' dlease='' nodhcp=0 zone=''
input=REJECT window=60 preview=0 forwards=''
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --no-dhcp) nodhcp=1; shift; continue ;;
        --name|--device|--address|--dhcp-start|--dhcp-limit|--dhcp-leasetime|--zone|--input|--forward|--window)
            [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    v="$2"
    case "$1" in
        --name) name_ok "$v" || bad "--name: a-z first, then a-z 0-9 _, at most 12"; name="$v" ;;
        --device)
            case "$v" in
                ''|[!A-Za-z]*|*[!A-Za-z0-9_.-]*|*.*.*|*.) bad "--device: a NIC (eth2) or NIC.VID (eth0.201)" ;;
            esac
            [ "${#v}" -le 15 ] || bad "--device: at most 15 characters"
            case "$v" in
                *.*) num_ok "${v#*.}" 4 && [ "${v#*.}" -le 4094 ] || bad "--device: VLAN id 1-4094" ;;
            esac
            device="$v" ;;
        --address)
            a="${v%/*}" p="${v#*/}"
            [ "$a" != "$v" ] && ipv4_ok "$a" && num_ok "$p" 2 && [ "$p" -ge 8 ] && [ "$p" -le 30 ] ||
                bad "--address: A.B.C.D/P with P 8-30"
            address="$v" ;;
        --dhcp-start) num_ok "$v" 8 || bad "--dhcp-start: a whole number from 1"; dstart="$v" ;;
        --dhcp-limit) num_ok "$v" 8 || bad "--dhcp-limit: a whole number from 1"; dlimit="$v" ;;
        --dhcp-leasetime)
            case "$v" in
                infinite) ;;
                [1-9]*[mhd])
                    case "${v%?}" in *[!0-9]*) bad "--dhcp-leasetime: N followed by m, h or d (12h), or infinite" ;; esac
                    [ "${#v}" -le 6 ] || bad "--dhcp-leasetime: too long" ;;
                *) bad "--dhcp-leasetime: N followed by m, h or d (12h), or infinite" ;;
            esac
            dlease="$v" ;;
        --zone)
            case "$v" in ''|[!a-z]*|*[!a-z0-9_]*) bad "--zone: a-z first, then a-z 0-9 _, at most 11" ;; esac
            [ "${#v}" -le 11 ] || bad "--zone: at most 11 characters"
            zone="$v" ;;
        --input)
            case "$v" in
                reject) input=REJECT ;; drop) input=DROP ;; accept) input=ACCEPT ;;
                *) bad "--input: reject, drop or accept" ;;
            esac ;;
        --forward)
            [ -z "$forwards" ] || bad "--forward given twice (list the zones with commas)"
            rest="$v,"
            while [ -n "$rest" ]; do
                z="${rest%%,*}"
                rest="${rest#*,}"
                case "$z" in ''|[!A-Za-z]*|*[!A-Za-z0-9_]*) bad "--forward: zone names separated by commas" ;; esac
                [ "${#z}" -le 11 ] || bad "--forward: a zone name has at most 11 characters"
                case " $forwards " in *" $z "*) bad "--forward names $z twice" ;; esac
                forwards="${forwards:+$forwards }$z"
            done ;;
        --window) window_ok "$v" || bad "--window: seconds, 10-600"; window="$v" ;;
    esac
    shift 2
done
[ -n "$name" ] || bad "--name is required"
[ -n "$device" ] || bad "--device is required"
[ -n "$address" ] || bad "--address is required"
if [ "$nodhcp" = 1 ]; then
    [ -z "$dstart$dlimit$dlease" ] || bad "--no-dhcp and --dhcp-* exclude each other"
else
    [ -n "$dstart" ] && [ -n "$dlimit" ] || bad "give --dhcp-start and --dhcp-limit, or --no-dhcp"
    [ -n "$dlease" ] || dlease=12h
fi
if [ -z "$zone" ]; then
    [ "${#name}" -le 11 ] || bad "--zone is required when --name is longer than 11 characters"
    zone="$name"
fi
case " $forwards " in *" $zone "*) bad "--forward cannot name the new zone itself" ;; esac

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }

T="${TMPDIR:-/tmp}/openwrt-network-add.$$"
trap 'rm -rf "$T"' EXIT
trap 'exit 130' INT TERM
mkdir -p "$T" || exit 1

# a pending apply first: its change is already in the configs read below
[ "$preview" = 1 ] || refuse_if_pending

# --- checks against what the router has -----------------------------------
for c in network dhcp firewall; do
    uci_rows "$c" | sed "s/^/$c$TAB/" >> "$T/rows"
done
ip -4 addr show 2> /dev/null | awk '$1 == "inet" { print "live" "\t" $2 }' >> "$T/rows"

base="${device%%.*}"
vid=''
[ "$base" != "$device" ] && vid="${device#*.}"
# the firewall sections this add would create
ours="ce_${name}_zone ce_${name}_dns ce_${name}_dhcp"
for f in $forwards; do ours="$ours ce_${name}_fwd_$f"; done
: > "$T/why"
[ -e "$ROOT/sys/class/net/$base" ] || echo "device $base does not exist on this router" >> "$T/why"
if [ -n "$vid" ]; then
    [ -e "$ROOT/sys/class/net/$device" ] && echo "device $device exists already" >> "$T/why"
else
    { [ -L "$ROOT/sys/class/net/$device/master" ] || [ -e "$ROOT/sys/class/net/$device/master" ]; } && echo "device $device is a bridge port (of $(readlink "$ROOT/sys/class/net/$device/master" | sed 's|.*/||'))" >> "$T/why"
fi

awk -F "$TAB" -v name="$name" -v zone="$zone" -v dev="$device" -v base="$base" -v vid="$vid" \
    -v addr="$address" -v nodhcp="$nodhcp" -v dstart="$dstart" -v dlimit="$dlimit" -v fwds="$forwards" \
    -v ours="$ours" '
function ip2n(s,    a) { split(s, a, "."); return ((a[1] * 256 + a[2]) * 256 + a[3]) * 256 + a[4] }
function n2ip(n,    a, i) { for (i = 4; i >= 1; i--) { a[i] = n % 256; n = (n - a[i]) / 256 }; return a[1] "." a[2] "." a[3] "." a[4] }
# 2 to the power E by multiplying: a busybox awk built without its math
# library has no "^"
function p2(e,    r) { r = 1; while (e-- > 0) r *= 2; return r }
function m2p(m,    n, p, b) { n = ip2n(m); p = 0; for (b = 31; b >= 0; b--) { if (n >= p2(b)) { n -= p2(b); p++ } else break }; return p }
# note SUBNET (a.b.c.d/p) seen at WHERE
function subnet(s, where,    a, p, n) {
    if (split(s, a, "/") == 2) p = a[2]; else p = 32
    if (a[1] !~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ || p !~ /^[0-9]+$/) return
    n = ip2n(a[1]); ns++
    sz[ns] = p2(32 - p); sb[ns] = n - n % sz[ns]; sw[ns] = where " (" s ")"
}
$1 == "live" { subnet($2, "live address"); next }
$1 == "network" && $2 == "S" { ntype[$3] = $4; nsec[$3] = 1; next }
$1 == "network" {
    o = $4; v = $5
    if (o == "device" || o == "ifname" || o == "ports" || (o == "name" && ntype[$3] == "device")) {
        if (v == dev) why[++nw] = "device " dev " is used by network." $3 " (" o ")"
    }
    if (ntype[$3] == "device" && o == "type") dtype[$3] = v
    if (ntype[$3] == "device" && o == "ifname") difn[$3] = v
    if (ntype[$3] == "device" && o == "vid") dvid[$3] = v
    if (ntype[$3] == "interface" && o == "ipaddr") { if (v ~ /\//) subnet(v, "network." $3); else ip4[$3] = ip4[$3] SUBSEP v }
    if (ntype[$3] == "interface" && o == "netmask") mask[$3] = v
    if (ntype[$3] == "interface" && o == "interface" && v == name) why[++nw] = "network." $3 " refers to interface " name
    next
}
$1 == "dhcp" && $2 == "S" { if ($3 == name) why[++nw] = "dhcp." name " exists"; next }
$1 == "dhcp" && $4 == "interface" && $5 == name { why[++nw] = "dhcp." $3 " is for interface " name; next }
$1 == "firewall" && $2 == "S" {
    ftype[$3] = $4
    if (index(" " ours " ", " " $3 " ")) why[++nw] = "firewall." $3 " exists"
    next
}
$1 == "firewall" && ftype[$3] == "zone" && $4 == "name" { zones[$5] = 1; if ($5 == zone) why[++nw] = "firewall zone " zone " exists (firewall." $3 ")"; next }
$1 == "firewall" && ftype[$3] == "zone" && $4 == "network" && $5 == name { why[++nw] = "firewall." $3 " already lists network " name; next }
END {
    if (name in nsec) why[++nw] = "network." name " exists"
    for (s in ip4) {
        n = split(substr(ip4[s], 2), l, SUBSEP)
        for (i = 1; i <= n; i++) subnet(l[i] "/" ((s in mask) ? m2p(mask[s]) : 32), "network." s)
    }
    if (vid != "") for (s in dtype) if (dtype[s] ~ /8021/ && difn[s] == base && dvid[s] == vid) why[++nw] = "VLAN " vid " on " base " is defined as network." s
    k = split(fwds, f, " ")
    for (i = 1; i <= k; i++) if (!(f[i] in zones)) why[++nw] = "--forward " f[i] ": no such firewall zone"
    split(addr, a, "/"); p = a[2]; r = ip2n(a[1]); size = p2(32 - p); b = r - r % size
    if (r == b || r == b + size - 1) why[++nw] = addr ": the router address is the network or broadcast address"
    for (i = 1; i <= ns; i++) if (b < sb[i] + sz[i] && sb[i] < b + size) why[++nw] = addr " overlaps " sw[i]
    if (nodhcp != 1) {
        lo = b + dstart; hi = b + dstart + dlimit - 1
        if (hi > b + size - 2) why[++nw] = "DHCP range " n2ip(lo) "-" n2ip(hi) " does not fit in " n2ip(b) "/" p
        else if (r >= lo && r <= hi) why[++nw] = "DHCP range " n2ip(lo) "-" n2ip(hi) " holds the router address " a[1]
    }
    for (i = 1; i <= nw; i++) print why[i]
}' "$T/rows" >> "$T/why" || {
    # a check that cannot run is no check: stop, never apply unchecked
    echo "failed: the checks could not run (awk exited $?); nothing changed" >&2
    exit 1
}

if [ -s "$T/why" ]; then
    echo "refused, nothing changed:" >&2
    sed 's/^/  /' "$T/why" >&2
    exit 3
fi

# --- the plan --------------------------------------------------------------
P="$T/plan"
fz="ce_${name}_zone"
{
    printf 'add\tnetwork\tinterface\t%s\n' "$name"
    printf 'set\tnetwork\t%s\tproto\tstatic\n' "$name"
    printf 'set\tnetwork\t%s\tdevice\t%s\n' "$name" "$device"
    printf 'set\tnetwork\t%s\tipaddr\t%s\n' "$name" "$address"
    printf 'set\tnetwork\t%s\tce_managed\t%s\n' "$name" "$MARK"
    printf 'add\tdhcp\tdhcp\t%s\n' "$name"
    printf 'set\tdhcp\t%s\tinterface\t%s\n' "$name" "$name"
    if [ "$nodhcp" = 1 ]; then
        printf 'set\tdhcp\t%s\tignore\t1\n' "$name"
    else
        printf 'set\tdhcp\t%s\tstart\t%s\n' "$name" "$dstart"
        printf 'set\tdhcp\t%s\tlimit\t%s\n' "$name" "$dlimit"
        printf 'set\tdhcp\t%s\tleasetime\t%s\n' "$name" "$dlease"
    fi
    printf 'set\tdhcp\t%s\tce_managed\t%s\n' "$name" "$MARK"
    printf 'add\tfirewall\tzone\t%s\n' "$fz"
    printf 'set\tfirewall\t%s\tname\t%s\n' "$fz" "$zone"
    printf 'list\tfirewall\t%s\tnetwork\t%s\n' "$fz" "$name"
    printf 'set\tfirewall\t%s\tinput\t%s\n' "$fz" "$input"
    printf 'set\tfirewall\t%s\toutput\tACCEPT\n' "$fz"
    printf 'set\tfirewall\t%s\tforward\tREJECT\n' "$fz"
    for f in $forwards; do
        s="ce_${name}_fwd_$f"
        printf 'add\tfirewall\tforwarding\t%s\n' "$s"
        printf 'set\tfirewall\t%s\tsrc\t%s\n' "$s" "$zone"
        printf 'set\tfirewall\t%s\tdest\t%s\n' "$s" "$f"
    done
    if [ "$input" != ACCEPT ]; then
        s="ce_${name}_dns"
        printf 'add\tfirewall\trule\t%s\n' "$s"
        printf 'set\tfirewall\t%s\tname\tAllow-DNS-%s\n' "$s" "$name"
        printf 'set\tfirewall\t%s\tsrc\t%s\n' "$s" "$zone"
        printf 'set\tfirewall\t%s\tproto\ttcp udp\n' "$s"
        printf 'set\tfirewall\t%s\tdest_port\t53\n' "$s"
        printf 'set\tfirewall\t%s\ttarget\tACCEPT\n' "$s"
        if [ "$nodhcp" != 1 ]; then
            s="ce_${name}_dhcp"
            printf 'add\tfirewall\trule\t%s\n' "$s"
            printf 'set\tfirewall\t%s\tname\tAllow-DHCP-%s\n' "$s" "$name"
            printf 'set\tfirewall\t%s\tsrc\t%s\n' "$s" "$zone"
            printf 'set\tfirewall\t%s\tproto\tudp\n' "$s"
            printf 'set\tfirewall\t%s\tdest_port\t67\n' "$s"
            printf 'set\tfirewall\t%s\tfamily\tipv4\n' "$s"
            printf 'set\tfirewall\t%s\ttarget\tACCEPT\n' "$s"
        fi
    fi
} > "$P"

if [ "$preview" = 1 ]; then
    echo "PREVIEW - nothing changed"
    plan_print "$P"
    exit 10
fi

if ! apply_plan "$P" add "$name" "$window"; then
    echo "failed, nothing changed: $FAIL_WHY" >&2
    log "add $name failed, nothing changed: $FAIL_WHY"
    exit 1
fi
echo "APPLIED - rollback in $window s unless confirmed: openwrt-network-confirm confirm $name"
plan_print "$P"
exit 0
