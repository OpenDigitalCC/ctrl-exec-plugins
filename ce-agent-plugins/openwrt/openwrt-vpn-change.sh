#!/bin/sh
# openwrt-vpn-change - bring one WireGuard interface up or down, add or
# remove a peer of it, clear a peer's pre-shared key.
#
#   openwrt-vpn-change.sh up --interface NAME [--window SECONDS] [--preview]
#   openwrt-vpn-change.sh down --interface NAME [--window SECONDS] [--preview]
#   openwrt-vpn-change.sh peer-add --interface NAME --name PEER --public-key KEY
#       --allowed-ips CIDR[,CIDR..] [--endpoint HOST:PORT] [--keepalive SECONDS]
#       [--route] [--window SECONDS] [--preview]
#   openwrt-vpn-change.sh peer-remove --interface NAME --name PEER [--window SECONDS] [--preview]
#   openwrt-vpn-change.sh psk-clear --interface NAME --name PEER [--window SECONDS] [--preview]
#
# NAME is a uci interface with proto wireguard (exit 4 when there is none of
# that name, 3 when it is not WireGuard).
# up/down   persistent: down sets the interface's option disabled 1 (netifd
#           takes it down and keeps it down across reboots), up deletes it.
#           An interface already so is "NO CHANGE" (exit 0).
# peer-add  makes network.cewg_<PEER> (type wireguard_<NAME>): description
#           PEER, public_key KEY, allowed_ips (at most 16 IPv4/IPv6 CIDRs or
#           addresses), endpoint_host and endpoint_port (HOST:PORT, the last
#           ":" splits: an IPv6 host needs no brackets), persistent_keepalive
#           (1-65535 s), route_allowed_ips 1 with --route. KEY is the peer's
#           public key, 44 characters of base64; the URL-safe form (- and _
#           for + and /) is taken too, for callers whose arguments cannot
#           carry "/", and stored in the standard form. A pre-shared key is
#           never an argument: openwrt-vpn-psk sets it from confidential
#           input. A peer that is there already, identical, is "NO CHANGE".
# peer-remove deletes network.cewg_<PEER> of that interface. Only those: a
#           peer made by LuCI or by hand is never removed.
# psk-clear deletes the pre-shared key of our peer PEER.
#
# PEER: a-z first, then a-z 0-9 _, at most 20, no "__", no "_" at the end.
#
# Refused (exit 3, nothing changed): an interface that is not WireGuard; a
# PEER section that exists with other values or another interface; a KEY
# another peer of the interface has; remove/psk-clear of a peer this
# script did not make; an apply with rollback pending.
# Not found (exit 4): no interface NAME; remove/psk-clear of no peer PEER.
#
# Apply: a change can cut the router off from its dispatcher when the
# dispatcher arrives through this WireGuard interface. The run's context
# says where the dispatcher arrives (its address, the route to it); when it
# arrives through NAME, or that cannot be told (no context: run by hand), the
# change is applied with rpcd's rollback: "APPLIED - rollback in N s unless
# confirmed", and openwrt-network-confirm confirm NAME keeps it. Otherwise
# it is applied at once ("APPLIED"). --window SECONDS (10-600, default 60).
# --preview prints the uci changes under "PREVIEW - nothing changed" and
# exits 10; the checks run first.
#
# Output (stdout): a heading line, then the changes as uci commands.
# Refusals and failures go to stderr.
#
# Needs root (rpcd sessions and uci writes over ubus).
# Exit: 0 applied (pending confirm when so said) or no change; 1 failed,
#       nothing changed; 2 usage; 3 refused; 4 not found; 10 preview.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /var/run; leave it unset.
# shellcheck disable=SC2015  # A && B || bad: bad exits, so it is if-then-else here
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-vpn-change.sh up|down --interface NAME [--window SECONDS] [--preview]" >&2
    echo "       openwrt-vpn-change.sh peer-add --interface NAME --name PEER --public-key KEY --allowed-ips CIDR[,CIDR..]" >&2
    echo "         [--endpoint HOST:PORT] [--keepalive SECONDS] [--route] [--window SECONDS] [--preview]" >&2
    echo "       openwrt-vpn-change.sh peer-remove|psk-clear --interface NAME --name PEER [--window SECONDS] [--preview]" >&2
    exit 2
}
bad() { echo "openwrt-vpn-change: $1" >&2; usage; }

sub="${1:-}"
case "$sub" in
    up|down|peer-add|peer-remove|psk-clear) shift ;;
    *) usage ;;
esac
ctx_read
exec 0< /dev/null
iface='' peer='' key='' allowed='' ep_host='' ep_port='' keepalive='' route=0 window=60 wset=0 preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --route) route=1; shift; continue ;;
        --interface|--name|--public-key|--allowed-ips|--endpoint|--keepalive|--window) [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    v="$2"
    case "$1" in
        --interface) name_ok "$v" || cename_ok "$v" || bad "--interface: a-z first, then a-z 0-9 _, at most 20"; iface="$v" ;;
        --name) cename_ok "$v" || bad "--name: a-z first, then a-z 0-9 _, at most 20, no __ and no _ at the end"; peer="$v" ;;
        --public-key) wg_key_ok "$v" || bad "--public-key: a WireGuard key, 44 characters of base64 ending in ="; key="$(wg_key_std "$v")" ;;
        --allowed-ips)
            rest="$v,"
            k=0
            while [ -n "$rest" ]; do
                a="${rest%%,*}"
                rest="${rest#*,}"
                cidr_any_ok "$a" || bad "--allowed-ips: IPv4 or IPv6 addresses or CIDRs separated by commas"
                case " $allowed " in *" $a "*) bad "--allowed-ips names $a twice" ;; esac
                allowed="${allowed:+$allowed }$a"
                k=$((k + 1))
            done
            [ "$k" -le 16 ] || bad "--allowed-ips: at most 16" ;;
        --endpoint)
            ep_port="${v##*:}"
            ep_host="${v%:*}"
            [ "$ep_host" != "$v" ] && num_ok "$ep_port" 1 65535 && target_ok "$ep_host" || bad "--endpoint: HOST:PORT (an address or host name, a port 1-65535)" ;;
        --keepalive) num_ok "$v" 1 65535 || bad "--keepalive: seconds, 1-65535"; keepalive="$v" ;;
        --window) window_ok "$v" || bad "--window: seconds, 10-600"; window="$v"; wset=1 ;;
    esac
    shift 2
done
[ -n "$iface" ] || bad "--interface is required"
case "$sub" in
    up|down) [ -z "$peer$key$allowed$ep_host$keepalive" ] && [ "$route" = 0 ] || bad "$sub takes --interface only (and --window, --preview)" ;;
    peer-add) [ -n "$peer" ] && [ -n "$key" ] && [ -n "$allowed" ] || bad "peer-add needs --name, --public-key and --allowed-ips" ;;
    *) [ -n "$peer" ] || bad "$sub needs --name"
       [ -z "$key$allowed$ep_host$keepalive" ] && [ "$route" = 0 ] || bad "$sub takes --interface and --name only (and --window, --preview)" ;;
esac

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
tmp_init openwrt-vpn-change
T="$TMPD"
[ "$preview" = 1 ] || refuse_if_pending

uci_rows network > "$T/rows"
: > "$T/why"
: > "$T/have"
awk -F "$TAB" -v sub_="$sub" -v iface="$iface" -v peer="$peer" -v key="$key" -v allowed="$allowed" \
    -v eph="$ep_host" -v epp="$ep_port" -v ka="$keepalive" -v route="$route" -v whyf="$T/why" -v havef="$T/have" '
$1 == "S" { t[$2] = $3; n++; sec[n] = $2; next }
{ if (($2 SUBSEP $3) in o) o[$2, $3] = o[$2, $3] " " $4; else o[$2, $3] = $4
  if (!(($2 SUBSEP $3) in seen)) { seen[$2, $3] = 1; ord[$2] = ord[$2] SUBSEP $3; kind[$2, $3] = $1 } }
function no(m) { print m > whyf; bad = 1 }
END {
    if (t[iface] != "interface") exit 4
    if (o[iface, "proto"] != "wireguard") { no("interface " iface " is not WireGuard (proto " o[iface, "proto"] ")"); exit }
    s = "cewg_" peer
    if (sub_ == "up") { if (o[iface, "disabled"] == "1") printf "delopt\tnetwork\t%s\tdisabled\n", iface; exit }
    if (sub_ == "down") { if (o[iface, "disabled"] != "1") printf "set\tnetwork\t%s\tdisabled\t1\n", iface; exit }
    if (sub_ == "peer-remove" || sub_ == "psk-clear") {
        if ((s in t) && t[s] == "wireguard_" iface) {
            if (sub_ == "peer-remove") printf "del\tnetwork\t%s\n", s
            else if ((s SUBSEP "preshared_key") in o) printf "delopt\tnetwork\t%s\tpreshared_key\n", s
            exit
        }
        if (s in t) { no("network." s " is not a peer of " iface); exit }
        for (i = 1; i <= n; i++) if (t[sec[i]] == "wireguard_" iface && o[sec[i], "description"] == peer) { no("the peer " peer " (network." sec[i] ") was not made by openwrt-vpn-change: not touched"); exit }
        exit 4
    }
    # peer-add: what is there for PEER, in the plan form, to tell a repeat
    if (s in t) {
        printf "add\tnetwork\t%s\t%s\n", t[s], s > havef
        k = split(substr(ord[s], 2), ol, SUBSEP)
        for (j = 1; j <= k; j++) {
            if (ol[j] == "preshared_key") continue
            printf "%s\tnetwork\t%s\t%s\t%s\n", (kind[s, ol[j]] == "L" ? "list" : "set"), s, ol[j], o[s, ol[j]] > havef
        }
    }
    for (i = 1; i <= n; i++) {
        x = sec[i]
        if (x != s && t[x] == "wireguard_" iface && o[x, "public_key"] == key) no("peer network." x " of " iface " has this public key already")
    }
    if (bad) exit
    printf "add\tnetwork\twireguard_%s\t%s\n", iface, s
    printf "set\tnetwork\t%s\tdescription\t%s\n", s, peer
    printf "set\tnetwork\t%s\tpublic_key\t%s\n", s, key
    printf "list\tnetwork\t%s\tallowed_ips\t%s\n", s, allowed
    if (eph != "") { printf "set\tnetwork\t%s\tendpoint_host\t%s\n", s, eph; printf "set\tnetwork\t%s\tendpoint_port\t%s\n", s, epp }
    if (ka != "") printf "set\tnetwork\t%s\tpersistent_keepalive\t%s\n", s, ka
    if (route == 1) printf "set\tnetwork\t%s\troute_allowed_ips\t1\n", s
}' "$T/rows" > "$T/plan"
rc=$?
if [ "$rc" = 4 ]; then
    if [ "$sub" = peer-remove ] || [ "$sub" = psk-clear ]; then
        echo "not found: no peer $peer on $iface; nothing changed" >&2
    else
        echo "not found: no interface $iface; nothing changed" >&2
    fi
    exit 4
fi
if [ "$rc" != 0 ]; then
    echo "failed: the checks could not run (awk exited $rc); nothing changed" >&2
    exit 1
fi
if [ -s "$T/have" ] && [ ! -s "$T/why" ]; then
    if cmp -s "$T/have" "$T/plan"; then
        echo "NO CHANGE - peer $peer of $iface is there already"
        plan_print "$T/have"
        exit 0
    fi
    echo "network.cewg_$peer exists with other values (remove it first)" >> "$T/why"
fi
if [ -s "$T/why" ]; then
    echo "refused, nothing changed:" >&2
    sed 's/^/  /' "$T/why" >&2
    exit 3
fi
if [ ! -s "$T/plan" ]; then
    case "$sub" in
        up) echo "NO CHANGE - $iface is not disabled" ;;
        down) echo "NO CHANGE - $iface is disabled already" ;;
        *) echo "NO CHANGE - peer $peer of $iface has no pre-shared key" ;;
    esac
    exit 0
fi

# rollback when the dispatcher arrives through this interface, or when
# that cannot be told
rollback=1
reason="the run carries no context to tell where the dispatcher arrives"
if disp_detect; then
    if [ "$DISP_IFACE" = "$iface" ]; then
        reason="the dispatcher ($DISP_IP) arrives through $iface"
    elif [ -n "$DISP_DEV" ]; then
        rollback=0
        reason="the dispatcher ($DISP_IP) arrives on $DISP_DEV${DISP_IFACE:+ ($DISP_IFACE)}, not through $iface"
    else
        reason="no route to the dispatcher ($DISP_IP) to tell where it arrives"
    fi
fi

if [ "$preview" = 1 ]; then
    if [ "$rollback" = 1 ]; then
        echo "PREVIEW - nothing changed (would apply with rollback in $window s: $reason)"
    else
        echo "PREVIEW - nothing changed (would apply at once: $reason)"
    fi
    plan_print "$T/plan"
    exit 10
fi

case "$sub" in
    up) check="network.$iface.disabled==" ;;
    down) check="network.$iface.disabled==1" ;;
    peer-add) check="network.cewg_$peer=present" ;;
    peer-remove) check="network.cewg_$peer=absent" ;;
    psk-clear) check="network.cewg_$peer.preshared_key==" ;;
esac
if [ "$rollback" = 1 ]; then
    if ! apply_plan "$T/plan" "vpn-$sub" "$iface" "$window" "$check"; then
        echo "failed, nothing changed: $FAIL_WHY" >&2
        log "vpn $sub $iface failed, nothing changed: $FAIL_WHY"
        exit 1
    fi
    echo "APPLIED - rollback in $window s unless confirmed: openwrt-network-confirm confirm $iface ($reason)"
    case "$sub" in peer-*|psk-*) wg_followup "$iface" ;; esac
else
    [ "$wset" = 1 ] && echo "note: --window not used: $reason, so no rollback" >&2
    if ! apply_now "$T/plan" "vpn-$sub" "$iface"; then
        echo "failed, nothing changed: $FAIL_WHY" >&2
        log "vpn $sub $iface failed, nothing changed: $FAIL_WHY"
        exit 1
    fi
    echo "APPLIED ($reason)"
fi
plan_print "$T/plan"
case "$sub" in
    peer-*|psk-*) wg_apply "$iface"; echo "$WG_NOTE" ;;
esac
exit 0
