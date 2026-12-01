#!/bin/sh
# openwrt-kernel-log - the tail of the kernel log (dmesg): link, driver and
# firewall events the system log may lack. Changes nothing.
#
#   openwrt-kernel-log.sh tail [--json] [--lines N] [--grep TEXT]
#
# Prints the last N lines of `dmesg` (default 100, at most 1000). With
# --grep only lines containing TEXT are kept, before the tail is taken. TEXT
# is a fixed string (grep -F), as in openwrt-log: regular expression
# characters in it match themselves, never a pattern the caller controls.
#
# Text (default): the lines as dmesg prints them. --json:
#   {"lines":[..],"count":N,"lines_max":N,"grep":TEXT}  (grep only when given)
# --text is accepted and changes nothing.
#
# Root: OpenWrt restricts dmesg to root (kernel.dmesg_restrict).
# Exit: 0 ok (also when nothing matches), 1 dmesg failed, 2 usage.
#
# POSIX sh for busybox ash: no bashisms.
exec 0< /dev/null

usage() {
    echo "usage: openwrt-kernel-log.sh tail [--json] [--lines N] [--grep TEXT]   (N 1-1000, default 100; text by default)" >&2
    exit 2
}

[ "${1:-}" = tail ] || usage
shift
lines=100
text=''
have_grep=0
json=0
while [ $# -gt 0 ]; do
    case "$1" in
        --json) json=1; shift ;;
        --text) shift ;;
        --lines)
            [ $# -ge 2 ] || usage
            case "$2" in
                ''|*[!0-9]*|0*) echo "openwrt-kernel-log: --lines must be a whole number 1-1000" >&2; usage ;;
            esac
            if [ "${#2}" -gt 4 ] || [ "$2" -gt 1000 ]; then
                echo "openwrt-kernel-log: --lines must be a whole number 1-1000" >&2
                usage
            fi
            lines="$2"
            shift 2 ;;
        --grep)
            if [ $# -lt 2 ] || [ -z "$2" ]; then
                echo "openwrt-kernel-log: --grep needs a non-empty text" >&2
                usage
            fi
            text="$2"
            have_grep=1
            shift 2 ;;
        *) usage ;;
    esac
done

out="$(dmesg 2>&1)"
rc=$?
if [ "$rc" -ne 0 ]; then
    echo "openwrt-kernel-log: dmesg failed (exit $rc): $out" >&2
    exit 1
fi
if [ -z "$out" ]; then
    sel=''
elif [ "$have_grep" = 1 ]; then
    sel="$(printf '%s\n' "$out" | grep -F -e "$text" | tail -n "$lines")"
else
    sel="$(printf '%s\n' "$out" | tail -n "$lines")"
fi
if [ "$json" = 0 ]; then
    [ -n "$sel" ] && printf '%s\n' "$sel"
    exit 0
fi
# the filter text through the environment: awk -v would expand its backslashes
printf '%s' "$sel" | OWRT_LOG_GREP="$text" awk -v max="$lines" -v hg="$have_grep" '
function esc(s,    out, i, c, n) {
    out = ""; n = length(s)
    for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (c == "\\") out = out "\\\\"
        else if (c == "\"") out = out "\\\""
        else if (c < " ") out = out sprintf("\\u%04x", index(ctl, c))
        else out = out c
    }
    return out
}
BEGIN { ctl = ""; for (i = 1; i < 32; i++) ctl = ctl sprintf("%c", i); printf "{\"lines\":[" }
{ printf "%s\"%s\"", (NR > 1 ? "," : ""), esc($0) }
END {
    printf "],\"count\":%d,\"lines_max\":%d", NR, max
    if (hg == 1) printf ",\"grep\":\"%s\"", esc(ENVIRON["OWRT_LOG_GREP"])
    printf "}\n"
}'
exit 0
