#!/bin/bash
# shellcheck disable=SC2034  # KV_ME/KV_USAGE are read by the sourced library
# kvm-vm-autostart - start a guest with the host, or not.
#
#   kvm-vm-autostart.sh set NAME on|off [--preview]
#
# virsh autostart [--disable]. Acts on any guest, in any state (autostart is
# libvirt state, not hardware). For a guest kvm-vm defined it also writes
# autostart= in the record and the record's new hash into the definition's
# marker (virsh metadata --config), so the guest keeps matching its record.
# Setting the value the guest already has is NO CHANGE.
#
# Not found (exit 4): an unknown guest. Refused (exit 3): a guest kvm-vm
# defined whose definition differs from its record.
#
# Exit 0 done or no change, 1 failed, 2 usage, 3 refused, 4 not found,
# 10 preview. Needs root (qemu:///system read-write).
set -euo pipefail
exec 0< /dev/null
KV_ME="kvm-vm-autostart"
KV_USAGE="kvm-vm-autostart.sh set NAME on|off [--preview]"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-vm-lib/kvm-vm-lib.sh
. "$HERE/kvm-vm-lib/kvm-vm-lib.sh"

kv_tokens "$@"
(( $# )) || kv_usage
[[ $1 == set ]] || kv_usage "unknown subcommand '$1'"
shift
preview=0
pos=()
while (( $# )); do
    case "$1" in
        --preview) preview=1 ;;
        -*) kv_usage "unknown flag '$1'" ;;
        *) pos+=("$1") ;;
    esac
    shift
done
(( ${#pos[@]} == 2 )) || kv_usage "set takes a guest name and on or off"
name="${pos[0]}"
want="${pos[1]}"
kv_is_name "$name" || kv_usage "'$name' is not a guest name"
[[ $want == on || $want == off ]] || kv_usage "the value is on or off"

kv_need_virsh
kv_lock
kv_load_guests
kv_guest_exists "$name" || kv_notfound "guest $name does not exist"
cur="${G_AUTO[$name]}"
kv_record_state "$name"
if [[ $KV_MANAGED == yes && $KV_RECSTATE != matches ]]; then
    IFS=';'
    s="${KV_DIFFS[*]}"
    unset IFS
    kv_refuse "guest $name's definition differs from its record (${s//;/; })"
fi
if [[ $cur == "$want" ]]; then
    echo "NO CHANGE - guest $name autostart is already $want"
    echo "ok: guest $name autostart $want"
    exit 0
fi
flag=()
[[ $want == off ]] && flag=(--disable)
if (( preview )); then
    echo "PREVIEW - nothing changed"
    echo "would run: virsh autostart ${flag[*]:+${flag[*]} }$name"
    [[ $KV_MANAGED == yes ]] && echo "would set autostart=$want in the record of $name"
    echo "ok: guest $name autostart would be $want"
    exit 10
fi

err="$(kv_rw autostart "${flag[@]}" "$name" 2>&1)" || kv_fail "virsh autostart: ${err:-no output}"
if [[ $KV_MANAGED == yes ]]; then
    undo() {
        local back=()
        [[ $cur == off ]] && back=(--disable)
        kv_rw autostart "${back[@]}" "$name" > /dev/null 2>&1 || true
    }
    kv_read_record "$name"
    R_AUTOSTART="$want"
    rec="$(kv_record_text)"$'\n'
    sha="$(printf '%s' "$rec" | kv_sha)"
    kv_state_dirs
    recf="$(kv_record_file "$name")"
    trec="$KV_TMP/$name.record.$$"
    if ! printf '%s' "$rec" > "$trec" 2> /dev/null; then
        undo
        kv_fail "cannot write $trec; autostart set back to $cur"
    fi
    chmod 644 "$trec"
    if ! err="$(kv_rw metadata --domain "$name" --uri "$KV_NS" --key kv --set "<record sha256='$sha'/>" --config 2>&1)"; then
        rm -f "$trec"
        undo
        kv_fail "virsh metadata: ${err:-no output}; autostart set back to $cur, the record is unchanged"
    fi
    if ! { cp -p "$recf" "$recf.prev" 2> /dev/null && mv -f "$trec" "$recf" 2> /dev/null; }; then
        rm -f "$trec"
        old="$(kv_sha < "$recf")"
        kv_rw metadata --domain "$name" --uri "$KV_NS" --key kv --set "<record sha256='$old'/>" --config > /dev/null 2>&1 || true
        undo
        kv_fail "could not write the record $recf; autostart and the marker set back"
    fi
fi
echo "APPLIED - guest $name autostart $want"
[[ $KV_MANAGED == yes ]] && echo "record: autostart=$want"
echo "ok: guest $name autostart $want"
