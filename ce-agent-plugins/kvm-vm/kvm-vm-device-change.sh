#!/bin/bash
# shellcheck disable=SC2034  # KV_ME/KV_USAGE are read by the sourced library
# kvm-vm-device-change - pass host PCI devices through to a guest, or take
# them back.
#
#   kvm-vm-device-change.sh attach NAME ADDR... [--preview]
#   kvm-vm-device-change.sh detach NAME ADDR... [--preview]
#
# ADDR is 0000:03:00.0 (03:00.0 is read as domain 0000). Only a guest kvm-vm
# defined, shut off, whose definition matches its record: the devices are
# added to the record or removed from it and the guest is defined again from
# the record, each as <hostdev managed='yes'> (libvirt binds vfio-pci when the
# guest starts and gives the device back when it stops; this script never
# writes to sysfs).
#
# Every function of an IOMMU group is named in one call. Refused (exit 3,
# every reason named): the IOMMU off; vfio-pci not available; a host or PCI
# bridge; a reserved device (a management interface's function, the
# controller of a disk in use, the boot VGA, reserve_pci); a device in another
# guest; a group with a function that is not named, reserved or in another
# guest. Attach of devices already on the guest is NO CHANGE. Not found
# (exit 4): an unknown address; detach of an address the guest does not have.
#
# Exit 0 done or no change, 1 failed, 2 usage, 3 refused, 4 not found,
# 10 preview. Needs root (qemu:///system read-write).
set -euo pipefail
exec 0< /dev/null
KV_ME="kvm-vm-device-change"
KV_USAGE="kvm-vm-device-change.sh attach|detach NAME ADDR... [--preview]"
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
while (( $# )); do
    case "$1" in
        --preview) preview=1 ;;
        -*) kv_usage "unknown flag '$1'" ;;
        *) pos+=("$1") ;;
    esac
    shift
done
(( ${#pos[@]} >= 2 )) || kv_usage "$action takes a guest name and one or more PCI addresses"
name="${pos[0]}"
kv_is_name "$name" || kv_usage "'$name' is not a guest name"
want=()
declare -A named
for a in "${pos[@]:1}"; do
    n="$(kv_pci_norm "$a")" || kv_usage "'$a' is not a PCI address (0000:03:00.0 or 03:00.0)"
    [[ -z ${named[$n]+x} ]] || kv_usage "$n is named twice"
    named[$n]=1
    want+=("$n")
done

kv_need_virsh
kv_lock
kv_load_guests
kv_need_managed "$name"
kv_read_record "$name"
declare -A have
for a in "${H_ADDR[@]}"; do have[$a]=1; done

if [[ $action == attach ]]; then
    add=()
    for a in "${want[@]}"; do
        [[ -n ${have[$a]+x} ]] || add+=("$a")
    done
    if (( ${#add[@]} == 0 )); then
        echo "NO CHANGE - guest $name already has ${want[*]}"
        echo "ok: guest $name unchanged"
        exit 0
    fi
    H_ADDR+=("${add[@]}")
else
    for a in "${want[@]}"; do
        [[ -n ${have[$a]+x} ]] || kv_missing "guest $name has no PCI device $a"
    done
    kv_settle
    keep=()
    for a in "${H_ADDR[@]}"; do
        [[ -n ${named[$a]+x} ]] || keep+=("$a")
    done
    H_ADDR=("${keep[@]}")
fi

kv_load_host
kv_load_used
kv_define_values "$preview" change
