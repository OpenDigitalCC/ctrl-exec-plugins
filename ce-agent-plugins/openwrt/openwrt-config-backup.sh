#!/bin/sh
# openwrt-config-backup - the router's configuration archive (the files
# `sysupgrade -b` saves), returned in the run's output for
# openwrt-config-restore. Changes nothing.
#
#   openwrt-config-backup.sh backup [--json]
#
# Declare it `output=confidential` in scripts.conf (install.sh does): the
# archive holds the router's secrets (/etc/shadow, Wi-Fi and WireGuard
# keys), so the dispatcher hands the output to the caller and never stores
# it. The archive is written only to a private temporary folder on the
# router and removed when the run ends.
#
# What is in it: the files `sysupgrade -l` lists (/etc/config, the files of
# /etc/sysupgrade.conf and /lib/upgrade/keep.d, the changed package config
# files), as a gzip tar archive, but never the ctrl-exec agent's own
# identity and state: /etc/ctrl-exec-agent and /var/lib/ctrl-exec-agent are
# left out, and named so (a router restored from it keeps its own
# pairing). The list of services disabled at boot, which `sysupgrade -b`
# adds as a generated file, is not carried.
#
# Busybox on OpenWrt has no base64: the archive is encoded with hexdump and
# awk; openwrt-config-restore decodes it with awk and the shell's printf.
#
# Text (default):
#   OPENWRT-CONFIG-BACKUP 1
#   target x86/64            (DISTRIB_TARGET)
#   board <board_name>       (/tmp/sysinfo/board_name)
#   release 24.10.4
#   hostname <name>
#   created 2026-12-01T12:00:00Z
#   files N
#   bytes N                  (of the archive)
#   sha256 <hex>             (of the archive)
#   left_out /etc/ctrl-exec-agent /var/lib/ctrl-exec-agent
#   archive
#   <base64, 76 characters a line>
#   end
# --json: {"format":"openwrt-config-backup","version":1,"target","board",
#   "release","hostname","created","files","bytes","sha256","left_out":[..],
#   "archive":"<base64>"}
# openwrt-config-restore takes either as its input. --text is accepted and
# changes nothing.
#
# Root: the configuration files (/etc/shadow) are root's.
# Exit: 0 ok, 1 failed (no sysupgrade, tar or hexdump; a file unreadable),
#       2 usage.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# the files, /etc/openwrt_release and /tmp/sysinfo.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-config-backup.sh backup [--json]   (text by default; --text accepted)" >&2
    exit 2
}

[ "${1:-}" = backup ] || usage
shift
JSON=0
for a in "$@"; do
    case "$a" in
        --json) JSON=1 ;;
        --text) ;;
        *) usage ;;
    esac
done
for c in sysupgrade tar gzip hexdump sha256sum; do
    command -v "$c" > /dev/null 2>&1 || { echo "failed: $c not found" >&2; exit 1; }
done

tmp_init openwrt-config-backup
T="$TMPD"
if ! sysupgrade -l > "$T/all" 2> "$T/err"; then
    echo "failed: sysupgrade -l: $(head -n 1 "$T/err")" >&2
    exit 1
fi
# relative names, the agent's own left out
LEFT="/etc/ctrl-exec-agent /var/lib/ctrl-exec-agent"
awk '
    { sub(/^\/+/, "") }
    $0 == "" || $0 ~ /(^|\/)\.\.(\/|$)/ { next }
    $0 == "etc/ctrl-exec-agent" || index($0, "etc/ctrl-exec-agent/") == 1 { next }
    $0 == "var/lib/ctrl-exec-agent" || index($0, "var/lib/ctrl-exec-agent/") == 1 { next }
    !seen[$0]++' "$T/all" > "$T/list"
files="$(wc -l < "$T/list" | tr -d ' ')"
if ! tar -czf "$T/a.tar.gz" -C "$ROOT/" -T "$T/list" 2> "$T/err"; then
    echo "failed: the archive could not be made: $(head -n 1 "$T/err")" >&2
    exit 1
fi
bytes="$(wc -c < "$T/a.tar.gz" | tr -d ' ')"
sum="$(sha256sum "$T/a.tar.gz" | cut -d ' ' -f 1)"
# base64 from hexdump: 57 bytes a line, 76 characters out
hexdump -v -e '57/1 "%02x" "\n"' "$T/a.tar.gz" | awk '
BEGIN { b = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
        for (i = 0; i < 16; i++) h[substr("0123456789abcdef", i + 1, 1)] = i }
function byte(k) { return h[substr(l, 2 * k - 1, 1)] * 16 + h[substr(l, 2 * k, 1)] }
{
    l = $0; gsub(/[^0-9a-f]/, "", l); n = length(l) / 2; out = ""
    for (i = 1; i <= n; i += 3) {
        v = byte(i) * 65536 + (i + 1 <= n ? byte(i + 1) * 256 : 0) + (i + 2 <= n ? byte(i + 2) : 0)
        out = out substr(b, int(v / 262144) + 1, 1) substr(b, int(v / 4096) % 64 + 1, 1)
        out = out (i + 1 <= n ? substr(b, int(v / 64) % 64 + 1, 1) : "=") (i + 2 <= n ? substr(b, v % 64 + 1, 1) : "=")
    }
    if (out != "") print out
}' > "$T/b64"
if [ ! -s "$T/b64" ]; then
    echo "failed: the archive could not be encoded" >&2
    exit 1
fi

rel_get() { sed -n "s/^$1='\\(.*\\)'\$/\\1/p" "$ROOT/etc/openwrt_release" 2> /dev/null | head -n 1; }
target="$(rel_get DISTRIB_TARGET)"
release="$(rel_get DISTRIB_RELEASE)"
board="$(cat "$ROOT/tmp/sysinfo/board_name" 2> /dev/null)"
[ -n "$board" ] || board="$(ubus call system board 2> /dev/null | jflat | awk -F "$TAB" '$1 == "board_name" { print $2; exit }')"
host="$(uci -q get system.@system[0].hostname 2> /dev/null)"
[ -n "$host" ] || host="$(cat "$ROOT/proc/sys/kernel/hostname" 2> /dev/null)"
created="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"

if [ "$JSON" = 1 ]; then
    awk -v target="$target" -v board="$board" -v release="$release" -v host="$host" -v created="$created" \
        -v files="$files" -v bytes="$bytes" -v sum="$sum" -v left="$LEFT" "$AWK_LIB"'
    BEGIN {
        printf "{\"format\":\"openwrt-config-backup\",\"version\":1,\"target\":%s,\"board\":%s,\"release\":%s", js(target), js(board), js(release)
        printf ",\"hostname\":%s,\"created\":%s,\"files\":%d,\"bytes\":%d,\"sha256\":%s,\"left_out\":[", js(host), js(created), files, bytes, js(sum)
        k = split(left, lo, " "); for (i = 1; i <= k; i++) printf "%s%s", (i > 1 ? "," : ""), js(lo[i])
        printf "],\"archive\":\""
    }
    { printf "%s", $0 }
    END { printf "\"}\n" }' "$T/b64"
    exit 0
fi
printf 'OPENWRT-CONFIG-BACKUP 1\ntarget %s\nboard %s\nrelease %s\nhostname %s\ncreated %s\nfiles %s\nbytes %s\nsha256 %s\nleft_out %s\narchive\n' \
    "$target" "$board" "$release" "$host" "$created" "$files" "$bytes" "$sum" "$LEFT"
cat "$T/b64"
echo end
