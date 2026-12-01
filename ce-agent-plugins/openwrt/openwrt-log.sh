#!/bin/sh
# openwrt-log - the tail of the OpenWrt system log (logread).
#
#   openwrt-log.sh tail [--lines N] [--grep TEXT]
#
# Prints the last N lines of `logread` (default 100, at most 1000). With
# --grep only lines containing TEXT are kept, before the tail is taken. TEXT
# is a fixed string (grep -F): regular expression characters in it match
# themselves, never a pattern the caller controls.
#
# Needs root under OpenWrt's default ubus ACLs: logread reads the log through
# ubus, which refuses non-root users that no /usr/share/acl.d file grants.
# Exit: 0 ok (also when nothing matches), 1 logread failed, 2 usage.
#
# POSIX sh for busybox ash: no bashisms.
exec 0< /dev/null

usage() {
    echo "usage: openwrt-log.sh tail [--lines N] [--grep TEXT]   (N 1-1000, default 100)" >&2
    exit 2
}

[ "${1:-}" = tail ] || usage
shift
lines=100
text=''
have_grep=0
while [ $# -gt 0 ]; do
    case "$1" in
        --lines)
            [ $# -ge 2 ] || usage
            case "$2" in
                ''|*[!0-9]*|0*) echo "openwrt-log: --lines must be a whole number 1-1000" >&2; usage ;;
            esac
            if [ "${#2}" -gt 4 ] || [ "$2" -gt 1000 ]; then
                echo "openwrt-log: --lines must be a whole number 1-1000" >&2
                usage
            fi
            lines="$2"
            shift 2 ;;
        --grep)
            if [ $# -lt 2 ] || [ -z "$2" ]; then
                echo "openwrt-log: --grep needs a non-empty text" >&2
                usage
            fi
            text="$2"
            have_grep=1
            shift 2 ;;
        *) usage ;;
    esac
done

out="$(logread 2>&1)"
rc=$?
if [ "$rc" -ne 0 ]; then
    echo "openwrt-log: logread failed (exit $rc): $out" >&2
    exit 1
fi
[ -n "$out" ] || exit 0
if [ "$have_grep" = 1 ]; then
    printf '%s\n' "$out" | grep -F -e "$text" | tail -n "$lines"
else
    printf '%s\n' "$out" | tail -n "$lines"
fi
exit 0
