#!/bin/sh
# openwrt-packages - the installed packages, and the ones with an update
# when the package lists are present. Changes nothing: it never runs
# `opkg update` or reaches a feed.
#
#   openwrt-packages.sh installed [--json]
#   openwrt-packages.sh upgradable [--json]
#
# installed   `opkg list-installed` (OpenWrt 24.10 and before) or
#             `apk list --installed` (25.12 and later): name and version.
# upgradable  `opkg list-upgradable`: name, installed and available
#             version, from the lists a previous `opkg update` left in the
#             lists_dir of /etc/opkg.conf (default /var/opkg-lists, in RAM:
#             gone after a reboot). With no lists the answer is "unknown",
#             never "none". apk: not read yet (reported as such).
# At most 3000 packages; more are counted ("truncated").
#
# Text (default): "name version" (installed) or "name installed -> available"
# (upgradable) lines, "ok: ..." last. --json:
#   installed  {"manager","packages":[{"name","version"}],"count","truncated"}
#   upgradable {"manager","lists","packages":[{"name","installed","available"}],
#               "count","truncated"}  lists: present|missing|unsupported
# --text is accepted and changes nothing.
#
# Root: opkg takes its lock in /var/lock (root).
# Exit: 0 ok (also "unknown" for want of lists), 1 the package manager
#       failed or is missing, 2 usage.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /etc/opkg.conf and the lists folder.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-packages.sh installed [--json] | upgradable [--json]   (text by default; --text accepted)" >&2
    exit 2
}

what="${1:-}"
case "$what" in
    installed|upgradable) ;;
    *) usage ;;
esac
shift
JSON=0
for a in "$@"; do
    case "$a" in
        --json) JSON=1 ;;
        --text) ;;
        *) usage ;;
    esac
done

tmp_init openwrt-packages
if command -v opkg > /dev/null 2>&1; then
    mgr=opkg
elif command -v apk > /dev/null 2>&1; then
    mgr=apk
else
    echo "failed: neither opkg nor apk found" >&2
    exit 1
fi

lists=present
if [ "$what" = installed ]; then
    if [ "$mgr" = opkg ]; then
        opkg list-installed > "$TMPD/out" 2> "$TMPD/err"
    else
        apk list --installed > "$TMPD/out" 2> "$TMPD/err"
    fi
    rc=$?
elif [ "$mgr" = apk ]; then
    lists=unsupported
    : > "$TMPD/out"
    rc=0
else
    ld="$(awk '$1 == "lists_dir" { print $3 }' "$ROOT/etc/opkg.conf" 2> /dev/null | tail -n 1)"
    [ -n "$ld" ] || ld=/var/opkg-lists
    if [ -d "$ROOT$ld" ] && [ -n "$(ls -A "$ROOT$ld" 2> /dev/null)" ]; then
        opkg list-upgradable > "$TMPD/out" 2> "$TMPD/err"
        rc=$?
    else
        lists=missing
        : > "$TMPD/out"
        rc=0
    fi
fi
if [ "$rc" -ne 0 ]; then
    echo "failed: $mgr exited $rc: $(head -n 1 "$TMPD/err")" >&2
    exit 1
fi

awk -v json="$JSON" -v what="$what" -v mgr="$mgr" -v lists="$lists" "$AWK_LIB"'
BEGIN { MAX = 3000 }
NF == 0 { next }
{
    nm = ""; v1 = ""; v2 = ""
    if (mgr == "opkg") {
        # "name - version" or "name - installed - available"
        n = split($0, f, " - ")
        nm = f[1]; v1 = f[2]; v2 = f[3]
    } else {
        # apk: "name-version arch {origin} (license) [installed]"
        w = $1
        if (match(w, /-[0-9][^-]*-r[0-9]+$/)) { nm = substr(w, 1, RSTART - 1); v1 = substr(w, RSTART + 1) } else nm = w
    }
    if (nm == "") next
    c++
    if (c > MAX) { trunc++; next }
    pn[c] = nm; pa[c] = v1; pb[c] = v2
}
END {
    if (c > MAX) c = MAX
    if (json != 1) {
        for (i = 1; i <= c; i++) {
            if (what == "installed") print pn[i] " " pa[i]
            else print pn[i] " " pa[i] " -> " pb[i]
        }
        if (trunc > 0) printf "truncated: %d left out (at most %d)\n", trunc, MAX
        if (what == "installed") printf "ok: %d packages installed (%s)\n", c + trunc, mgr
        else if (lists == "missing") printf "ok: upgradable unknown: no package lists (opkg update has not run since boot)\n"
        else if (lists == "unsupported") printf "ok: upgradable not read with apk yet\n"
        else printf "ok: %d packages upgradable (%s lists)\n", c + trunc, mgr
        exit
    }
    printf "{\"manager\":%s", js(mgr)
    if (what == "upgradable") printf ",\"lists\":%s", js(lists)
    printf ",\"packages\":["
    for (i = 1; i <= c; i++) {
        if (what == "installed") printf "%s{\"name\":%s,\"version\":%s}", (i > 1 ? "," : ""), js(pn[i]), js(pa[i])
        else printf "%s{\"name\":%s,\"installed\":%s,\"available\":%s}", (i > 1 ? "," : ""), js(pn[i]), js(pa[i]), js(pb[i])
    }
    printf "],\"count\":%d,\"truncated\":%d}\n", c + trunc, trunc
}' "$TMPD/out"
