#!/bin/bash
# shellcheck disable=SC2034  # KV_ME/KV_USAGE are read by the sourced library
# kvm-vm-define - define a libvirt guest from checked values, or again from
# its record.
#
#   kvm-vm-define.sh define --name NAME --memory MIB --vcpus N --firmware uefi|bios
#       [--machine q35|pc] [--accel kvm|tcg] [--autostart on|off]
#       [--watchdog MODEL,ACTION] [--preview] DEVICE...
#   kvm-vm-define.sh from-record NAME [--preview]
#
# DEVICE is disk=byid:ID[,bus=virtio|scsi|sata][,boot=N],
# nic=BRIDGE,mac=MAC[,model=virtio|e1000e][,mtu=N][,boot=N] or hostdev=ADDR.
# The values become the guest's record (/var/lib/ctrl-exec-kvm-vm/records/
# NAME); the domain XML is generated from the record, with one fixed template
# per element, and is the only thing that reaches `virsh define`. A NIC's MTU
# defaults to its bridge's. The UUID is made once and kept.
#
# from-record NAME takes the stored record as its input and checks every line
# as it would check the arguments (a line that fails is refused by number).
#
# Repeat: the same values again on a guest that matches its record is
# NO CHANGE. A changed record needs the guest shut off. Refused (exit 3,
# every reason named): a guest of that name that kvm-vm did not define; a
# guest that is not shut off or has a managed-save image; a managed guest
# whose definition differs from its record, unless the values are the
# record's own; memory or vCPUs beyond the host; uefi without OVMF; kvm
# without /dev/kvm; itco on machine pc; a disk that is a partition, in use on
# the host or in another guest; a MAC in use; an MTU above the bridge's; a PCI
# device that may not be passed through. Not found (exit 4): a by-id name or
# a bridge that does not exist, a PCI address, a record (from-record).
#
# Exit 0 done or no change, 1 failed, 2 usage, 3 refused, 4 not found,
# 10 preview. Needs root (qemu:///system read-write).
set -euo pipefail
exec 0< /dev/null
KV_ME="kvm-vm-define"
KV_USAGE="kvm-vm-define.sh define --name NAME --memory MIB --vcpus N --firmware uefi|bios [--machine q35|pc] [--accel kvm|tcg] [--autostart on|off] [--watchdog MODEL,ACTION] [--preview] DEVICE... | from-record NAME [--preview]"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-vm-lib/kvm-vm-lib.sh
. "$HERE/kvm-vm-lib/kvm-vm-lib.sh"

kv_tokens "$@"
(( $# )) || kv_usage
sub="$1"
shift
preview=0
case "$sub" in
    define)
        declare -A given
        devs=()
        while (( $# )); do
            case "$1" in
                --preview) preview=1 ;;
                --name|--memory|--vcpus|--firmware|--machine|--accel|--autostart|--watchdog)
                    k="${1#--}"
                    [[ -z ${given[$k]+x} ]] || kv_usage "--$k given twice"
                    (( $# >= 2 )) || kv_usage "--$k needs a value"
                    [[ $2 != --* ]] || kv_usage "--$k needs a value"
                    given[$k]=1
                    kv_set "$k" "$2"
                    shift ;;
                disk=*|nic=*|hostdev=*) devs+=("$1") ;;
                *) kv_usage "unknown argument '$1'" ;;
            esac
            shift
        done
        for k in name memory vcpus firmware; do
            [[ -n ${given[$k]+x} ]] || kv_usage "--$k is required"
        done
        [[ -n ${given[machine]+x} ]] || R_MACHINE=q35
        [[ -n ${given[accel]+x} ]] || R_ACCEL=kvm
        [[ -n ${given[autostart]+x} ]] || R_AUTOSTART=off
        for d in "${devs[@]}"; do
            kv_set "${d%%=*}" "${d#*=}"
        done
        kv_need_virsh
        kv_lock
        ;;
    from-record)
        name=''
        while (( $# )); do
            case "$1" in
                --preview) preview=1 ;;
                -*) kv_usage "unknown flag '$1'" ;;
                *) [[ -z $name ]] || kv_usage "from-record takes one guest name"
                   name="$1" ;;
            esac
            shift
        done
        [[ -n $name ]] || kv_usage "from-record needs a guest name"
        kv_is_name "$name" || kv_usage "'$name' is not a guest name"
        kv_need_virsh
        kv_lock
        kv_read_record "$name" || kv_notfound "no record for guest $name in $KV_RECORDS"
        ;;
    *) kv_usage "unknown subcommand '$sub'" ;;
esac

kv_load_host
kv_load_guests
kv_load_used
kv_define_values "$preview" define
