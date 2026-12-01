#!/bin/sh
# openwrt-firewall-reload - reload the OpenWrt firewall (fw4 or fw3).
#
#   openwrt-firewall-reload.sh reload
#
# Runs /etc/init.d/firewall reload, which applies /etc/config/firewall with
# whichever firewall the router has (fw4/nftables on 22.03 and later, fw3/
# iptables before). Reports the outcome in one plain line; the firewall's own
# messages follow on stderr when it fails.
#
# Needs root: the init script loads nftables/iptables rules (profile without
# run_as under the executor; see README).
# Exit: 0 reloaded, 1 the reload failed or the firewall is missing, 2 usage.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /etc/init.d; leave it unset.
exec 0< /dev/null
ROOT="${OWRT_ROOT:-}"

usage() {
    echo "usage: openwrt-firewall-reload.sh reload" >&2
    exit 2
}

[ $# -eq 1 ] || usage
[ "$1" = reload ] || usage

INIT="$ROOT/etc/init.d/firewall"
if [ ! -x "$INIT" ]; then
    echo "firewall reload failed: $INIT not found or not executable" >&2
    exit 1
fi

kind=fw3
command -v fw4 > /dev/null 2>&1 && kind=fw4

err="$("$INIT" reload 2>&1)"
rc=$?
if [ "$rc" -eq 0 ]; then
    echo "firewall reloaded ($kind)"
    exit 0
fi
echo "firewall reload failed ($kind, exit $rc)"
[ -n "$err" ] && printf '%s\n' "$err" >&2
exit 1
