#!/bin/bash
# shellcheck disable=SC2034  # KV_ME/KV_USAGE are read by the sourced library
# kvm-vm-disk-change - hand a whole host disk to a guest, or take it back.
#
#   kvm-vm-disk-change.sh attach NAME byid:ID [bus=virtio|scsi|sata] [boot=N] [--preview]
#   kvm-vm-disk-change.sh detach NAME byid:ID [--preview]
#
# The disk is named by its /dev/disk/by-id name. Only a guest kvm-vm defined,
# shut off, whose definition matches its record: the disk is added to the
# record or removed from it, and the guest is defined again from the record
# (as kvm-vm-define does). Detach never touches the disk's contents.
#
# attach: the checks of kvm-vm-define (a whole disk, not in use on the host,
# in no other guest under any of its names). The same disk with the same bus
# and boot again is NO CHANGE; with another bus or boot it is refused.
# detach: a disk the guest does not have is exit 4.
#
# Exit 0 done or no change, 1 failed, 2 usage, 3 refused, 4 not found,
# 10 preview. Needs root (qemu:///system read-write).
set -euo pipefail
exec 0< /dev/null
KV_ME="kvm-vm-disk-change"
KV_USAGE="kvm-vm-disk-change.sh attach NAME byid:ID [bus=virtio|scsi|sata] [boot=N] [--preview] | detach NAME byid:ID [--preview]"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-vm-lib/kvm-vm-lib.sh
. "$HERE/kvm-vm-lib/kvm-vm-lib.sh"

kv_tokens "$@"
(( $# )) || kv_usage
action="$1"
shift
[[ $action == attach || $action == detach ]] || kv_usage "unknown subcommand '$action'"
preview=0
pos=()
opts=()
while (( $# )); do
    case "$1" in
        --preview) preview=1 ;;
        -*) kv_usage "unknown flag '$1'" ;;
        bus=*|boot=*) opts+=("$1") ;;
        *) pos+=("$1") ;;
    esac
    shift
done
(( ${#pos[@]} == 2 )) || kv_usage "$action takes a guest name and a disk"
name="${pos[0]}"
kv_is_name "$name" || kv_usage "'$name' is not a guest name"
[[ $action == attach || ${#opts[@]} == 0 ]] || kv_usage "detach takes no bus= or boot="
spec="${pos[1]}"
for o in "${opts[@]}"; do spec+=",$o"; done
kv_set_disk "$spec"
want_id="${D_ID[0]}"
want_bus="${D_BUS[0]}"
want_boot="${D_BOOT[0]}"

kv_need_virsh
kv_lock
kv_load_guests
kv_need_managed "$name"
kv_read_record "$name"
at=-1
for i in "${!D_ID[@]}"; do
    [[ ${D_ID[$i]} == "$want_id" ]] && at=$i
done

if [[ $action == attach ]]; then
    if (( at >= 0 )); then
        if [[ ${D_BUS[$at]} == "$want_bus" && ${D_BOOT[$at]} == "$want_boot" ]]; then
            echo "NO CHANGE - guest $name already has disk byid:$want_id (bus=$want_bus${want_boot:+, boot=$want_boot})"
            echo "ok: guest $name unchanged"
            exit 0
        fi
        kv_refuse "guest $name already has disk byid:$want_id with bus=${D_BUS[$at]}${D_BOOT[$at]:+, boot=${D_BOOT[$at]}}; detach it first to change bus or boot"
    fi
    D_ID+=("$want_id")
    D_BUS+=("$want_bus")
    D_BOOT+=("$want_boot")
else
    (( at >= 0 )) || kv_notfound "guest $name has no disk byid:$want_id"
    D_ID=("${D_ID[@]:0:at}" "${D_ID[@]:at+1}")
    D_BUS=("${D_BUS[@]:0:at}" "${D_BUS[@]:at+1}")
    D_BOOT=("${D_BOOT[@]:0:at}" "${D_BOOT[@]:at+1}")
fi

kv_load_host
kv_load_used
kv_define_values "$preview" change
