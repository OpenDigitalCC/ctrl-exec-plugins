#!/bin/sh
# openwrt-config-restore - put a configuration archive from
# openwrt-config-backup back on the router, with a rollback unless
# confirmed.
#
#   openwrt-config-restore.sh restore [--window SECONDS] [--preview]
#
# The backup (its text or its --json form, whole) is read from stdin,
# never from an argument: declare the script `input=raw` in scripts.conf
# (install.sh does) and send the backup as the run's one input field (ced
# run ... --input-file FILE). At most 8 MiB is read.
#
# Checked first (refused, exit 3, nothing changed): the format and version;
# the target (DISTRIB_TARGET) and the board (board_name) must be this
# router's - a backup of another kind of router is never applied (remapping
# devices between boards is a later step); the archive must match its
# sha256 and be a gzip tar archive of relative paths without "..".
# The ctrl-exec agent's own identity and state (/etc/ctrl-exec-agent,
# /var/lib/ctrl-exec-agent) are never written, should the archive hold them.
#
# Apply: the files the archive replaces are copied first (a private
# archive under /var/run), the files it adds are listed, then each file is
# put in place: one that exists is written over in place (it keeps its
# owner and mode), a new one gets the archive's mode, owned by root; and
# procd's reload_config reloads each service whose
# config changed. A restore can cut the router off from its dispatcher (the
# network config is in it), and rpcd's rollback covers uci configs only, so
# it has a rollback of its own: a detached timer puts the copied files
# back, deletes the added ones and reloads again after WINDOW seconds
# (default 120, 10-600) unless `openwrt-network-confirm.sh confirm config`
# runs first (openwrt-network-confirm rollback config undoes it at once).
# While it is pending every other change script refuses. A reboot in the
# window keeps the restore (the timer is gone; as with rpcd).
# --preview runs the checks and lists what would change, "PREVIEW - nothing
# changed", exit 10.
#
# Output (stdout): a heading line, then one line per file: "changed PATH",
# "new PATH", and "unchanged: N files".
#   APPLIED - rollback in 120 s unless confirmed: openwrt-network-confirm confirm config
#   PREVIEW - nothing changed
#   NO CHANGE - every file of the backup is as it is on the router
# Refusals and failures go to stderr.
#
# Needs root (the configuration files, reload_config).
# Exit: 0 applied pending confirm (or no change); 1 failed, nothing
#       changed; 2 usage (also: no backup on stdin); 3 refused; 10 preview.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /, /etc/openwrt_release, /tmp/sysinfo and /var/run; leave it unset.
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-config-restore.sh restore [--window SECONDS] [--preview]   (the backup on stdin)" >&2
    exit 2
}
bad() { echo "openwrt-config-restore: $1" >&2; usage; }

[ "${1:-}" = restore ] || usage
shift
window=120 preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift ;;
        --window)
            [ $# -ge 2 ] || bad "--window needs a value"
            window_ok "$2" || bad "--window: seconds, 10-600"
            window="$2"; shift 2 ;;
        *) bad "unknown argument" ;;
    esac
done
for c in tar gzip sha256sum; do
    command -v "$c" > /dev/null 2>&1 || { echo "failed: $c not found; nothing changed" >&2; exit 1; }
done

tmp_init openwrt-config-restore
T="$TMPD"
head -c 8388608 > "$T/in" 2> /dev/null
exec 0< /dev/null
[ -s "$T/in" ] || bad "no backup on stdin (send openwrt-config-backup's output as the run's input: scripts.conf input=raw)"

# --- the envelope: text or JSON, to "key value" lines and the base64 ---------
if [ "$(tr -d ' \t\r\n' < "$T/in" | head -c 1)" = '{' ]; then
    tr '{}[]' ',,,,' < "$T/in" | tr ',' '\n' | sed -n 's/^[[:space:]]*"\([a-z_0-9]*\)"[[:space:]]*:[[:space:]]*"\{0,1\}\([^"]*\)"\{0,1\}[[:space:]]*$/\1 \2/p' > "$T/kv"
    sed -n 's/^archive //p' "$T/kv" > "$T/b64"
    [ "$(sed -n 's/^format //p' "$T/kv")" = openwrt-config-backup ] && fmt="$(sed -n 's/^version //p' "$T/kv")" || fmt=''
else
    tr -d '\r' < "$T/in" | awk -v kv="$T/kv" -v b="$T/b64" '
        NR == 1 { if ($1 == "OPENWRT-CONFIG-BACKUP") print "version " $2 > kv; next }
        $0 == "archive" { inb = 1; next }
        $0 == "end" { inb = 0; done = 1; next }
        inb { print > b; next }
        !done && NF >= 2 { k = $1; sub(/^[^ ]+ /, ""); print k " " $0 > kv }'
    fmt="$(sed -n 's/^version //p' "$T/kv" 2> /dev/null)"
fi
kv() { sed -n "s/^$1 //p" "$T/kv" 2> /dev/null | head -n 1; }
refuse() { echo "refused, nothing changed: $1" >&2; exit 3; }
[ "$fmt" = 1 ] || refuse "the input is no openwrt-config-backup (format 1) backup"
b_target="$(kv target)" b_board="$(kv board)" b_sum="$(kv sha256)"
rel_get() { sed -n "s/^$1='\\(.*\\)'\$/\\1/p" "$ROOT/etc/openwrt_release" 2> /dev/null | head -n 1; }
target="$(rel_get DISTRIB_TARGET)"
board="$(cat "$ROOT/tmp/sysinfo/board_name" 2> /dev/null)"
[ -n "$board" ] || board="$(ubus call system board 2> /dev/null | jflat | awk -F "$TAB" '$1 == "board_name" { print $2; exit }')"
if [ -z "$target" ] || [ -z "$board" ]; then
    echo "failed: this router's target or board cannot be read; nothing changed" >&2
    exit 1
fi
# the hook for remapping between targets and boards (device names, radio
# paths) goes here; today a backup applies to its own kind of router only
[ "$b_target" = "$target" ] || refuse "the backup is of target '${b_target:-unknown}', this router is '$target'"
[ "$b_board" = "$board" ] || refuse "the backup is of board '${b_board:-unknown}', this router is '$board'"

# --- decode: base64 to octal escapes (awk), to bytes (the shell's printf) -----
awk '
BEGIN { b = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
        for (i = 0; i < 64; i++) d[substr(b, i + 1, 1)] = i }
{
    l = q $0; gsub(/[^A-Za-z0-9+\/=]/, "", l); n = length(l); m = n - n % 4; q = substr(l, m + 1)
    out = ""
    for (i = 1; i <= m; i += 4) {
        c1 = substr(l, i, 1); c2 = substr(l, i + 1, 1); c3 = substr(l, i + 2, 1); c4 = substr(l, i + 3, 1)
        if (!(c1 in d) || !(c2 in d)) { bad = 1; exit }
        v = d[c1] * 262144 + d[c2] * 4096 + (c3 == "=" ? 0 : d[c3] * 64) + (c4 == "=" ? 0 : d[c4])
        out = out sprintf("\\%03o", int(v / 65536))
        if (c3 != "=") out = out sprintf("\\%03o", int(v / 256) % 256)
        if (c4 != "=") out = out sprintf("\\%03o", v % 256)
        if (length(out) >= 240) { print out; out = "" }
    }
    if (out != "") print out
}
END { if (bad || q != "") exit 1 }' "$T/b64" > "$T/oct" || refuse "the archive is not valid base64"
while IFS= read -r l; do
    # shellcheck disable=SC2059  # the format is octal escapes only, made above
    printf "$l"
done < "$T/oct" > "$T/a.tar.gz"
[ "$(sha256sum "$T/a.tar.gz" | cut -d ' ' -f 1)" = "$b_sum" ] || refuse "the archive does not match its sha256"
tar -tzf "$T/a.tar.gz" > "$T/members" 2> /dev/null || refuse "the archive is not a gzip tar archive"
awk '/^\// || /(^|\/)\.\.(\/|$)/ { bad = 1 } END { exit bad }' "$T/members" || refuse "the archive holds an absolute path or .."
# what is applied: the files, never the agent's own
awk '
    /\/$/ { next }
    { x = $0; sub(/^\.\//, "", x) }
    x == "etc/ctrl-exec-agent" || index(x, "etc/ctrl-exec-agent/") == 1 { next }
    x == "var/lib/ctrl-exec-agent" || index(x, "var/lib/ctrl-exec-agent/") == 1 { next }
    { print }' "$T/members" > "$T/keep"
[ -s "$T/keep" ] || refuse "the archive holds no files to restore"

# --- what changes ---------------------------------------------------------------
mkdir -p "$T/x"
tar -xzof "$T/a.tar.gz" -C "$T/x" -T "$T/keep" 2> /dev/null || { echo "failed: the archive could not be unpacked; nothing changed" >&2; exit 1; }
: > "$T/report"
: > "$T/prev"
: > "$T/new"
same=0
while IFS= read -r m; do
    f="${m#./}"
    [ -f "$T/x/$m" ] || continue
    if [ -e "$ROOT/$f" ]; then
        if cmp -s "$T/x/$m" "$ROOT/$f"; then same=$((same + 1)); continue; fi
        echo "changed /$f" >> "$T/report"
        echo "$f" >> "$T/prev"
    else
        echo "new /$f" >> "$T/report"
        echo "$f" >> "$T/new"
    fi
done < "$T/keep"
if [ ! -s "$T/report" ]; then
    echo "NO CHANGE - every file of the backup is as it is on the router ($same files)"
    exit 0
fi
if [ "$preview" = 1 ]; then
    echo "PREVIEW - nothing changed (would apply with rollback in $window s)"
    cat "$T/report"
    echo "unchanged: $same files"
    exit 10
fi

# --- apply with our own rollback ---------------------------------------------------
refuse_if_pending
mkdir -p "${STATE%/*}"
if ! tar -czf "$RESTORE_PREV.new" -C "$ROOT/" -T "$T/prev" 2> /dev/null || ! mv -f "$RESTORE_PREV.new" "$RESTORE_PREV" ||
    ! cp "$T/new" "$RESTORE_NEW"; then
    rm -f "$RESTORE_PREV.new" "$RESTORE_PREV" "$RESTORE_NEW"
    echo "failed: the files to be replaced could not be copied first; nothing changed" >&2
    exit 1
fi
started="$(date +%s)"
if ! printf 'op=config-restore\nname=config\nsid=%s\nwindow=%s\nstarted=%s\ncheck=restore\n' "$NOSID" "$window" "$started" > "$STATE.new" ||
    ! mv -f "$STATE.new" "$STATE"; then
    rm -f "$STATE.new" "$RESTORE_PREV" "$RESTORE_NEW"
    echo "failed: cannot write $STATE; nothing changed" >&2
    exit 1
fi
if ! restore_put "$T/x" "$T/keep" 2> "$T/err"; then
    why="$(head -n 1 "$T/err")"
    if restore_undo; then
        echo "failed: unpacking the archive failed ($why); the files are as they were" >&2
    else
        echo "failed: unpacking the archive failed ($why), and putting the files back failed too: run openwrt-network-confirm rollback config" >&2
    fi
    exit 1
fi
restore_reload
# the timer, detached so the run can end; it undoes only this restore
# shellcheck disable=SC2016  # expanded by the timer's own shell, from its arguments
TIMER='sleep "$1"; . "$2/openwrt-network.lib"; state_read && [ "$OP" = config-restore ] && [ "$STARTED" = "$3" ] && restore_undo'
if command -v setsid > /dev/null 2>&1; then
    setsid sh -c "$TIMER" restore-timer "$window" "$HERE" "$started" < /dev/null > /dev/null 2>&1 &
else
    (trap '' HUP; exec sh -c "$TIMER" restore-timer "$window" "$HERE" "$started") < /dev/null > /dev/null 2>&1 &
fi
echo "$!" > "$RESTORE_TIMER"
log "config-restore applied: $(wc -l < "$T/report" | tr -d ' ') files, rollback in $window s unless confirmed"
echo "APPLIED - rollback in $window s unless confirmed: openwrt-network-confirm confirm config"
cat "$T/report"
echo "unchanged: $same files"
exit 0
