#!/bin/sh
# openwrt-service-restart - restart, reload, start or stop an OpenWrt service.
#
#   openwrt-service-restart.sh <name> [restart|reload|start|stop]
#
# Runs /etc/init.d/<name> <action> (default restart) and reports the outcome
# in one plain line.
#
# SCOPE IS DELIBERATELY BROAD: any service with an executable script in
# /etc/init.d can be acted on, including network, firewall, dropbear and the
# ctrl-exec agent itself. Who may call this, on which routers, is decided by
# ctrl-exec (the allowlist, the auth hook, the profile), not here. The only
# checks below stop an argument being misread: the name is a plain file name
# ([A-Za-z0-9._-], not starting with '-' or '.'), the action is one of four,
# and the init script exists and is executable.
#
# Stopping or restarting "network" or the agent cuts the connection the run
# came in on: the result may then never reach the caller.
#
# Needs root: init scripts talk to procd and change system state.
# Exit: 0 done, 1 the init script failed or does not exist, 2 usage.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /etc/init.d; leave it unset.
exec 0< /dev/null
ROOT="${OWRT_ROOT:-}"

usage() {
    echo "usage: openwrt-service-restart.sh <name> [restart|reload|start|stop]" >&2
    exit 2
}

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
    usage
fi
name="$1"
action=restart
[ $# -eq 2 ] && action="$2"

case "$name" in
    ''|-*|.*|*[!A-Za-z0-9._-]*)
        echo "openwrt-service-restart: invalid service name" >&2
        usage ;;
esac
case "$action" in
    restart|reload|start|stop) ;;
    *)
        echo "openwrt-service-restart: action must be restart, reload, start or stop" >&2
        usage ;;
esac

INIT="$ROOT/etc/init.d/$name"
if [ ! -f "$INIT" ] || [ ! -x "$INIT" ]; then
    echo "service $name: no executable /etc/init.d/$name" >&2
    exit 1
fi

err="$("$INIT" "$action" 2>&1)"
rc=$?
if [ "$rc" -eq 0 ]; then
    echo "service $name: $action ok"
    exit 0
fi
echo "service $name: $action failed (exit $rc)"
[ -n "$err" ] && printf '%s\n' "$err" >&2
exit 1
