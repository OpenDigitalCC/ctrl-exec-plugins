#!/bin/sh
# openwrt-vpn-psk - set the pre-shared key of a WireGuard peer that
# openwrt-vpn-change made, from confidential input.
#
#   openwrt-vpn-psk.sh set --interface NAME --name PEER [--window SECONDS] [--preview]
#
# The key is read from stdin, never from an argument: declare the script
# `input=raw` in scripts.conf (install.sh does), and the caller sends the
# key as the run's one input field (ced run ... --input-file FILE). One
# line, the 44 characters `wg genpsk` prints (the URL-safe alphabet is taken
# too). The key is never printed, logged or put on a command line on the
# router: ucode reads it on stdin and stages it with rpcd's uci set in the
# rpcd session that applies it (see stage_secret in openwrt-network.lib);
# rpcd deletes the staged copy with the session. The output names it
# "(left out: secret)". openwrt-vpn-change psk-clear removes it.
#
# PEER: a peer openwrt-vpn-change made (network.cewg_PEER, a peer of NAME).
# The same key set already is "NO CHANGE" (exit 0); the two are compared
# on the router, nothing is shown.
#
# Refused (exit 3): NAME not WireGuard; PEER a section of another kind or
# interface, or a peer this plugin did not make; an apply with rollback
# pending. Not found (exit 4): no interface NAME, no peer PEER.
# Usage (exit 2): no key on stdin, or not a key.
#
# Apply: as openwrt-vpn-change: with rpcd's rollback when the dispatcher
# arrives through NAME or that cannot be told (confirm with
# openwrt-network-confirm confirm NAME), else at once. --window 10-600,
# default 60. --preview checks the key and the peer, prints "PREVIEW -
# nothing changed" and the change with the key left out, exits 10.
#
# Needs root (rpcd sessions, uci over ubus) and ucode with its ubus and fs
# modules (in the release images).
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
    echo "usage: openwrt-vpn-psk.sh set --interface NAME --name PEER [--window SECONDS] [--preview]   (the key on stdin)" >&2
    exit 2
}
bad() { echo "openwrt-vpn-psk: $1" >&2; usage; }

[ "${1:-}" = set ] || usage
shift
iface='' peer='' window=60 wset=0 preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --interface|--name|--window) [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    case "$1" in
        --interface) name_ok "$2" || cename_ok "$2" || bad "--interface: a-z first, then a-z 0-9 _, at most 20"; iface="$2" ;;
        --name) cename_ok "$2" || bad "--name: a-z first, then a-z 0-9 _, at most 20, no __ and no _ at the end"; peer="$2" ;;
        --window) window_ok "$2" || bad "--window: seconds, 10-600"; window="$2"; wset=1 ;;
    esac
    shift 2
done
[ -n "$iface" ] && [ -n "$peer" ] || bad "set needs --interface and --name"

# the key: the first line of stdin, at most 128 bytes read
psk="$(head -c 128 2> /dev/null | head -n 1 | tr -d '\r')"
exec 0< /dev/null
[ -n "$psk" ] || bad "no pre-shared key on stdin (send it as the run's input: scripts.conf input=raw)"
wg_key_ok "$psk" || bad "the input is not a WireGuard key (44 characters of base64, as wg genpsk prints)"
psk="$(wg_key_std "$psk")"

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
tmp_init openwrt-vpn-psk
T="$TMPD"
[ "$preview" = 1 ] || refuse_if_pending

s="cewg_$peer"
uci_rows network > "$T/rows"
why="$(awk -F "$TAB" -v iface="$iface" -v s="$s" -v peer="$peer" '
$1 == "S" { t[$2] = $3; next }
{ o[$2, $3] = $4 }
END {
    if (t[iface] != "interface") { print "4"; exit }
    if (o[iface, "proto"] != "wireguard") { print "3 interface " iface " is not WireGuard"; exit }
    if (s in t) {
        if (t[s] == "wireguard_" iface) exit
        print "3 network." s " is not a peer of " iface; exit
    }
    for (x in t) if (t[x] == "wireguard_" iface && o[x, "description"] == peer) { print "3 the peer " peer " (network." x ") was not made by openwrt-vpn-change: not touched"; exit }
    print "4p"
}' "$T/rows")"
case "$why" in
    4) echo "not found: no interface $iface; nothing changed" >&2; exit 4 ;;
    4p) echo "not found: no peer $peer on $iface; nothing changed" >&2; exit 4 ;;
    3*) echo "refused, nothing changed:" >&2; echo "  ${why#3 }" >&2; exit 3 ;;
    '') ;;
    *) echo "failed: the checks could not run; nothing changed" >&2; exit 1 ;;
esac

# compared here, never printed
if [ "$(uci -q get "network.$s.preshared_key")" = "$psk" ]; then
    echo "NO CHANGE - peer $peer of $iface has this pre-shared key already"
    exit 0
fi
: > "$T/plan"
# a plan "set" line beside the plan; printf is the shell's own: the key is
# on no command line
printf 'set\tnetwork\t%s\tpreshared_key\t%s\n' "$s" "$psk" > "$T/secret"
psk=''
PLAN_SECRET="$T/secret"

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
if [ "$rollback" = 1 ]; then
    if ! apply_plan "$T/plan" vpn-psk "$iface" "$window" "network.$s=present"; then
        echo "failed, nothing changed: $FAIL_WHY" >&2
        log "vpn psk $iface $peer failed, nothing changed: $FAIL_WHY"
        exit 1
    fi
    echo "APPLIED - rollback in $window s unless confirmed: openwrt-network-confirm confirm $iface ($reason)"
    wg_followup "$iface"
else
    [ "$wset" = 1 ] && echo "note: --window not used: $reason, so no rollback" >&2
    if ! apply_now "$T/plan" vpn-psk "$iface"; then
        echo "failed, nothing changed: $FAIL_WHY" >&2
        log "vpn psk $iface $peer failed, nothing changed: $FAIL_WHY"
        exit 1
    fi
    echo "APPLIED ($reason)"
fi
plan_print "$T/plan"
wg_apply "$iface"
echo "$WG_NOTE"
exit 0
