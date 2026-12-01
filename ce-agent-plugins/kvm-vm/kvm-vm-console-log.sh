#!/bin/bash
# shellcheck disable=SC2034  # KV_ME/KV_USAGE are read by the sourced library
# kvm-vm-console-log - the tail of a guest's serial console log. Changes nothing.
#
#   kvm-vm-console-log.sh tail NAME [--lines N] [--grep TOKEN] [--json]
#
# The last N lines (1-2000, default 200) of
# /var/log/libvirt/qemu/<NAME>-serial0.log, the file a kvm-vm definition
# has libvirt write the serial console to. --grep keeps only the lines that
# contain TOKEN, a fixed string (never a pattern), before the last N are
# taken. Terminal escape sequences (ESC [ ... final byte, ESC ] ... BEL or
# ESC \, and other ESC sequences) are removed; other control characters
# except tab are replaced by '?'.
#
# What a guest prints cannot be redacted: install the script with
# output=confidential in scripts.conf, so its output is never stored (and it
# runs synchronously only). Not found (exit 4): an unknown guest; a guest
# with no log file. Refused (exit 3): N outside 1-2000.
#
# Text by default (the lines, then one result line), one JSON object with
# --json. Exit 0 ok, 1 failed, 2 usage, 3 refused, 4 not found. Needs root
# (the log is root's, 0600).
set -euo pipefail
exec 0< /dev/null
KV_ME="kvm-vm-console-log"
KV_USAGE="kvm-vm-console-log.sh tail NAME [--lines N] [--grep TOKEN] [--json]"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-vm-lib/kvm-vm-lib.sh
. "$HERE/kvm-vm-lib/kvm-vm-lib.sh"

kv_tokens "$@"
(( $# )) || kv_usage
[[ $1 == tail ]] || kv_usage "unknown subcommand '$1'"
shift
json=0
lines=''
token=''
grep_set=0
name=''
while (( $# )); do
    case "$1" in
        --json) (( json == 0 )) || kv_usage "--json given twice"; json=1 ;;
        --lines)
            [[ -z $lines ]] || kv_usage "--lines given twice"
            (( $# >= 2 )) || kv_usage "--lines needs a number"
            [[ $2 =~ ^[0-9]{1,6}$ ]] || kv_usage "--lines needs a number"
            lines="$2"
            shift ;;
        --grep)
            (( grep_set == 0 )) || kv_usage "--grep given twice"
            (( $# >= 2 )) || kv_usage "--grep needs a token"
            [[ $2 != --* ]] || kv_usage "--grep needs a token"
            token="$2"
            grep_set=1
            shift ;;
        -*) kv_usage "unknown flag '$1'" ;;
        *) [[ -z $name ]] || kv_usage "one guest name only"
           name="$1" ;;
    esac
    shift
done
[[ -n $name ]] || kv_usage "a guest name is required"
kv_is_name "$name" || kv_usage "'$name' is not a guest name"
lines="${lines:-200}"
if (( 10#$lines < 1 || 10#$lines > 2000 )); then
    kv_refuse "--lines $lines is outside 1 to 2000"
fi
lines=$((10#$lines))

kv_need_virsh
names="$(kv_ro list --all --name)" || kv_fail "virsh list failed (is libvirtd running?)"
found=0
while IFS= read -r g; do
    [[ $g == "$name" ]] && found=1
done <<< "$names"
(( found )) || kv_notfound "guest $name does not exist"
host_file="$KV_LOGDIR_HOST/$name-serial0.log"
file="$KV_LOGDIR/$name-serial0.log"
[[ -f $file ]] || kv_notfound "guest $name has no console log ($host_file)"
[[ -r $file ]] || kv_fail "cannot read $host_file (the script needs root)"

# clean: removes terminal escape sequences (CSI, OSC, the other ESC
# sequences), then replaces every other control character but tab with '?'
E=$'\033'
BEL=$'\007'
clean() {
    LC_ALL=C sed -E -e "s/${E}\[[0-?]*[ -.\/]*[@-~]//g" -e "s/${E}\][^${BEL}${E}]*(${BEL}|${E}\\\\)//g" \
        -e "s/${E}[ -.\/]*[0-~]//g" | LC_ALL=C tr '\000-\010\013-\037\177' '?'
}
if (( grep_set )); then
    out="$(grep -F -- "$token" "$file" | tail -n "$lines" | clean)" || out=''
else
    out="$(tail -n "$lines" "$file" | clean)"
fi
mapfile -t got <<< "$out"
[[ -n $out ]] || got=()

if (( json )); then
    printf '{"guest":%s,"file":%s,"grep":%s,"lines":%s}\n' "$(kv_json "$name")" "$(kv_json "$host_file")" \
        "$(if (( grep_set )); then kv_json "$token"; else echo null; fi)" "$(kv_jstrs "${got[@]}")"
    exit 0
fi
for l in "${got[@]}"; do printf '%s\n' "$l"; done
echo "ok: ${#got[@]} lines of $host_file${token:+ containing \"$token\"}"
