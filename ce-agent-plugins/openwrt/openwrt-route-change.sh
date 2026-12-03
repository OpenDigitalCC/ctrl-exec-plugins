#!/bin/sh
# openwrt-route-change - add or remove a static IPv4 route (a uci network
# route section), applied with rollback.
#
#   openwrt-route-change.sh add --name NAME --target CIDR --gateway ADDRESS --interface IFACE
#       [--window SECONDS] [--preview]
#   openwrt-route-change.sh remove --name NAME [--window SECONDS] [--preview]
#
# add     makes network.ceroute_NAME (type route): interface IFACE, target
#         CIDR, gateway ADDRESS, ce_managed openwrt-route. netifd installs it
#         when the interface is up. CIDR is A.B.C.D/N, N 1-32, with no host
#         bits set (192.168.62.0/24); IFACE is a logical network interface of
#         the router (hpsext), with a static address.
# remove  deletes network.ceroute_NAME. Only a route this plugin made: a
#         route made by LuCI or by hand is never removed (it may be the one the
#         router reaches the rest of the network by).
#
# NAME: a-z first, then a-z 0-9 _, at most 20, no "__", no "_" at the end. A
# route that is there already, identical, is not made twice: "NO CHANGE",
# exit 0.
#
# Refused (exit 3, nothing changed): an IFACE that is not an interface of the
# router, or has no static address (the gateway cannot be checked against its
# network); a gateway outside the network of IFACE, or the router's own
# address on it; a target that a static route (any, also by hand, any gateway
# or metric) names already; a NAME that exists (any other way); a default
# route (0.0.0.0/0: this plugin does not set one); remove of a route this
# plugin did not make; an apply with rollback pending. Not found (exit 4):
# remove of a NAME with no route at all.
#
# Only the configuration is changed. Whether the route is installed (the
# interface is up, the gateway answers) is for openwrt-routes and
# openwrt-reach; openwrt-route-list shows the configured routes.
#
# Apply: a wrong route can cut the router off from its dispatcher, so it is
# applied as openwrt-network-add is: staged in an rpcd session, applied with
# rollback, and rpcd restores the network config after WINDOW seconds
# (default 60, 10-600) unless `openwrt-network-confirm.sh confirm NAME` runs
# first. --preview prints the uci changes under "PREVIEW - nothing changed"
# and exits 10; the checks run first.
#
# Output (stdout): a heading line, then the changes as uci commands:
#   APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm tenant
#   PREVIEW - nothing changed
#   NO CHANGE - route tenant is there already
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
    echo "usage: openwrt-route-change.sh add --name NAME --target CIDR --gateway ADDRESS --interface IFACE" >&2
    echo "         [--window SECONDS] [--preview]" >&2
    echo "       openwrt-route-change.sh remove --name NAME [--window SECONDS] [--preview]" >&2
    exit 2
}
bad() { echo "openwrt-route-change: $1" >&2; usage; }

# net_bits_ok CIDR: no host bits set (192.168.62.0/24, not 192.168.62.5/24)
net_bits_ok() {
    awk -v a="${1%/*}" -v p="${1#*/}" 'BEGIN { split(a, o, "."); n = ((o[1] * 256 + o[2]) * 256 + o[3]) * 256 + o[4]; s = 1; for (i = 0; i < 32 - p; i++) s *= 2; exit (n % s == 0 ? 0 : 1) }'
}

sub="${1:-}"
case "$sub" in
    add|remove) shift ;;
    *) usage ;;
esac
name='' target='' gw='' ifc='' window=60 preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --name|--target|--gateway|--interface|--window) [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    v="$2"
    case "$1" in
        --name) cename_ok "$v" || bad "--name: a-z first, then a-z 0-9 _, at most 20, no __ and no _ at the end"; name="$v" ;;
        --target)
            case "$v" in
                */*) { ip4_ok "${v%/*}" && { num_ok "${v#*/}" 1 32 || [ "${v#*/}" = 0 ]; }; } || bad "--target: a network A.B.C.D/N, N 0-32"
                    net_bits_ok "$v" || bad "--target: host bits set (${v%/*} is not the network address of /${v#*/})" ;;
                *) bad "--target: a network A.B.C.D/N, N 0-32" ;;
            esac
            target="$v" ;;
        --gateway) ip4_ok "$v" || bad "--gateway: an IPv4 address, A.B.C.D"; gw="$v" ;;
        --interface) name_ok "$v" || bad "--interface: a logical interface name (a-z first, then a-z 0-9 _, at most 12)"; ifc="$v" ;;
        --window) window_ok "$v" || bad "--window: seconds, 10-600"; window="$v" ;;
    esac
    shift 2
done
[ -n "$name" ] || bad "--name is required"
if [ "$sub" = add ]; then
    [ -n "$target" ] && [ -n "$gw" ] && [ -n "$ifc" ] || bad "add needs --target, --gateway and --interface"
else
    [ -z "$target$gw$ifc" ] || bad "remove takes --name only (and --window, --preview)"
fi

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
tmp_init openwrt-route-change
T="$TMPD"
[ "$preview" = 1 ] || refuse_if_pending

uci_rows network | sed "s/^/network$TAB/" > "$T/rows"
: > "$T/why"
: > "$T/noop"
: > "$T/warn"
: > "$T/info"
s="ceroute_$name"
awk -F "$TAB" -v sub_="$sub" -v name="$name" -v sec="$s" -v target="$target" -v gw="$gw" -v ifc="$ifc" \
    -v whyf="$T/why" -v nof="$T/noop" -v infof="$T/info" "$NET_AWK"'
function no(m) { print m > whyf; bad = 1 }
function cidr_of(t, m) {
    if (index(t, "/") == 0 && m != "" && t ~ /^[0-9.]+$/) return t "/" m2p(m)
    return t
}
$1 == "network" {
    net_row()
    if ($2 == "S") { ty[$3] = $4; nsx++; ord[nsx] = $3; next }
    q = $3 SUBSEP $4
    if (q in ov) ov[q] = ov[q] " " $5; else ov[q] = $5
    next
}
END {
    net_done()
    has = (sec in ty)
    for (i = 1; i <= nsx; i++) if (ty[ord[i]] == "route") { r++; rs[r] = ord[i]; rt[r] = cidr_of(ov[ord[i], "target"], ov[ord[i], "netmask"]) }
    if (sub_ == "remove") {
        if (has && ty[sec] == "route" && ov[sec, "ce_managed"] == "openwrt-route") {
            printf "del\tnetwork\t%s\n", sec
            printf "removed: route %s target=%s gateway=%s interface=%s section=%s ours=yes\n", name, ov[sec, "target"], ov[sec, "gateway"], ov[sec, "interface"], sec > infof
            exit
        }
        if (has) { no("network." sec " exists and was not made by openwrt-route-change: not removed"); exit }
        for (i = 1; i <= r; i++) if (ov[rs[i], "name"] == name || rs[i] == name) { no("the route " name " (network." rs[i] ") was not made by openwrt-route-change: not removed"); exit }
        exit 4
    }
    # add: a repeat of ours is no change
    if (has && ty[sec] == "route" && ov[sec, "ce_managed"] == "openwrt-route" && ov[sec, "target"] == target && ov[sec, "gateway"] == gw && ov[sec, "interface"] == ifc && !((sec SUBSEP "metric") in ov)) {
        print "NO CHANGE - route " name " is there already" > nof
        exit
    }
    if (has) no("network." sec " exists (a route named " name ", made otherwise or with other values)")
    for (i = 1; i <= r; i++) if (rt[i] == target) no("the target " target " is routed by the static route network." rs[i] " already (via " (ov[rs[i], "gateway"] == "" ? "-" : ov[rs[i], "gateway"]) ", interface " (ov[rs[i], "interface"] == "" ? "-" : ov[rs[i], "interface"]) ")")
    if (substr(target, length(target) - 1) == "/0") no("the target " target " is a default route: this plugin does not set one")
    # the interface, and where the gateway lies in its network
    if (!(ifc in ty) || ty[ifc] != "interface") no("interface " ifc " does not exist")
    else {
        a = ip2n(gw); k = 0; seen = 0
        for (i = 1; i <= NETS; i++) {
            if (nnet[i] != ifc) continue
            seen++
            if (a >= nbase[i] && a < nbase[i] + nsize[i]) { k = i; break }
        }
        if (seen == 0) no("interface " ifc " has no static IPv4 address in the configuration: the gateway " gw " cannot be checked against its network")
        else if (k == 0) {
            l = ""
            for (i = 1; i <= NETS; i++) if (nnet[i] == ifc) l = l (l == "" ? "" : ", ") n2ip(nbase[i]) "/" nplen[i]
            no("the gateway " gw " is outside the network of interface " ifc " (" l ")")
        } else {
            if (a == nrouter[k]) no("the gateway " gw " is the own address of the router on interface " ifc)
            else if (a == nbase[k] || a == nbase[k] + nsize[k] - 1) no("the gateway " gw " is the network or broadcast address of " n2ip(nbase[k]) "/" nplen[k])
        }
    }
    if (bad) exit
    printf "add\tnetwork\troute\t%s\n", sec
    printf "set\tnetwork\t%s\tinterface\t%s\n", sec, ifc
    printf "set\tnetwork\t%s\ttarget\t%s\n", sec, target
    printf "set\tnetwork\t%s\tgateway\t%s\n", sec, gw
    printf "set\tnetwork\t%s\tce_managed\topenwrt-route\n", sec
    printf "route %s target=%s gateway=%s interface=%s section=%s ours=yes\n", name, target, gw, ifc, sec > infof
}' "$T/rows" > "$T/plan"
rc=$?
if [ "$rc" = 4 ]; then
    echo "not found: no route named $name; nothing changed" >&2
    exit 4
fi
[ "$rc" = 0 ] || chg_awk_failed "$rc"

if [ "$sub" = add ]; then chk="network.$s=present"; else chk="network.$s=absent"; fi
chg_finish "$preview" "route-$sub" "$name" "$window" "$chk"
