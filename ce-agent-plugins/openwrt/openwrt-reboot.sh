#!/bin/sh
# openwrt-reboot - restart the router, with the result reported before the
# connection drops.
#
#   openwrt-reboot.sh reboot [--delay SECONDS] [--preview]
#
# Starts a detached job (its own session, no open output) that waits DELAY
# seconds (default 5, 3-60) and runs reboot, then prints the result and
# exits at once: the run's answer reaches the caller while the router is
# still up, and the connection drops when the router goes down. The router's
# uptime is printed, so a caller can tell the restart happened (a smaller
# uptime afterwards).
#
# Refused (exit 3, nothing done): an apply with rollback pending (a network,
# port forward or firewall rule change waiting for its confirm, or LuCI's):
# rpcd keeps the pending rollback in memory, so a reboot inside the window
# would keep the change unconfirmed. Confirm or roll it back first.
#
# --preview prints "PREVIEW - nothing changed" and what would happen, and
# exits 10.
#
# Output (stdout), one line:
#   REBOOTING in 5 s (uptime 3725 s); the connection drops then
#   PREVIEW - nothing changed: the router would reboot in 5 s (uptime 3725 s)
# Refusals and failures go to stderr.
#
# Needs root (reboot).
# Exit: 0 reboot started; 1 failed (no reboot started); 2 usage; 3 refused;
#       10 preview.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /proc and /var/run; leave it unset.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"

usage() {
    echo "usage: openwrt-reboot.sh reboot [--delay SECONDS] [--preview]   (SECONDS 3-60, default 5)" >&2
    exit 2
}

[ "${1:-}" = reboot ] || usage
shift
delay=5 preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift ;;
        --delay)
            [ $# -ge 2 ] || usage
            case "$2" in ''|*[!0-9]*|0*) usage ;; esac
            if [ "${#2}" -gt 2 ] || [ "$2" -lt 3 ] || [ "$2" -gt 60 ]; then usage; fi
            delay="$2"; shift 2 ;;
        *) usage ;;
    esac
done

up="$(cut -d . -f 1 "$ROOT/proc/uptime" 2> /dev/null)"
[ -n "$up" ] || up='?'

if command -v ubus > /dev/null 2>&1; then
    if rpcd_pending; then
        if state_read; then
            echo "refused, nothing done: $OP $NAME_S is waiting for its confirm; a reboot now would keep it unconfirmed (openwrt-network-confirm confirm|rollback $NAME_S first)" >&2
        else
            echo "refused, nothing done: an apply with rollback from another tool (LuCI?) is pending; a reboot now would keep it unconfirmed" >&2
        fi
        exit 3
    fi
fi

if [ "$preview" = 1 ]; then
    echo "PREVIEW - nothing changed: the router would reboot in $delay s (uptime $up s)"
    exit 10
fi

command -v reboot > /dev/null 2>&1 || { echo "failed: no reboot command; nothing done" >&2; exit 1; }
# detached: a session of its own (setsid, a busybox applet), nothing of ours
# held open, so the agent returns this run's answer now and nothing waits
# for the job
if command -v setsid > /dev/null 2>&1; then
    setsid sh -c "sleep $delay; exec reboot" < /dev/null > /dev/null 2>&1 &
else
    (trap '' HUP; sleep "$delay"; exec reboot) < /dev/null > /dev/null 2>&1 &
fi
log "reboot requested: in $delay s (uptime $up s)"
echo "REBOOTING in $delay s (uptime $up s); the connection drops then"
exit 0
