#!/bin/bash
# shellcheck disable=SC2034  # KV_ME/KV_USAGE are read by the sourced library
# kvm-vm-host-devices - the host's PCI functions and whether each may be
# passed through to a guest. Changes nothing.
#
#   kvm-vm-host-devices.sh list [--json] [--class net|storage|display|all]
#
# Each PCI function (PCI bridges are listed only as members of a group): its
# address, class, vendor and device ids, name (from lspci -mm when installed),
# bound driver, IOMMU group with every member, `reserved` with the reason
# (a management interface's function, the controller of a disk in use, the
# boot VGA, reserve_pci in kvm-vm.conf), the guests whose saved or running
# definition has it, and `free` (yes or no, with every reason): the rules of
# kvm-vm-device-change applied to this function alone.
#
# Text by default, one JSON object with --json. Reads sysfs and libvirt's
# read-only socket (virsh -r), so it runs as any user.
# Exit 0 ok, 1 failed, 2 usage.
set -euo pipefail
exec 0< /dev/null
KV_ME="kvm-vm-host-devices"
KV_USAGE="kvm-vm-host-devices.sh list [--json] [--class net|storage|display|all]"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-vm-lib/kvm-vm-lib.sh
. "$HERE/kvm-vm-lib/kvm-vm-lib.sh"

kv_tokens "$@"
(( $# )) || kv_usage
[[ $1 == list ]] || kv_usage "unknown subcommand '$1'"
shift
json=0
class=''
while (( $# )); do
    case "$1" in
        --json) (( json == 0 )) || kv_usage "--json given twice"; json=1 ;;
        --class)
            [[ -z $class ]] || kv_usage "--class given twice"
            (( $# >= 2 )) || kv_usage "--class needs net, storage, display or all"
            case "$2" in net|storage|display|all) class="$2" ;; *) kv_usage "--class needs net, storage, display or all" ;; esac
            shift ;;
        *) kv_usage "unknown argument '$1'" ;;
    esac
    shift
done
class="${class:-all}"

kv_load_host
kv_load_guests
kv_load_used

declare -A NAME
if command -v lspci > /dev/null 2>&1; then
    while IFS= read -r line; do
        if [[ $line =~ ^([0-9a-fA-F:.]+)[[:space:]]+\"[^\"]*\"[[:space:]]+\"([^\"]*)\"[[:space:]]+\"([^\"]*)\" ]]; then
            NAME[${BASH_REMATCH[1],,}]="${BASH_REMATCH[2]} ${BASH_REMATCH[3]}"
        fi
    done < <(lspci -mm -D 2> /dev/null || true)
fi

txt=()
js=()
count=0
for d in "$KV_SYS"/bus/pci/devices/*; do
    [[ -e $d ]] || continue
    addr="${d##*/}"
    c="$(kv_pci_class "$addr")"
    [[ $c == 0600 || $c == 0604 ]] && continue
    case "$class" in
        net) [[ $c == 02* ]] || continue ;;
        storage) [[ $c == 01* ]] || continue ;;
        display) [[ $c == 03* ]] || continue ;;
    esac
    count=$((count + 1))
    ven="$(kv_pci_vendor "$addr")"
    dev="$(kv_pci_device "$addr")"
    drv="$(kv_pci_driver "$addr")"
    grp="$(kv_pci_group "$addr")"
    members=()
    if [[ -n $grp ]]; then mapfile -t members < <(kv_group_members "$grp"); fi
    res="${RES_PCI[$addr]:-}"
    assigned="$(kv_others USED_PCI "$addr" '')"
    KV_REASONS=()
    KV_MISSING=()
    kv_check_hostdevs '' "$addr"
    if (( ${#KV_REASONS[@]} )); then free=no; else free=yes; fi
    if (( json )); then
        js+=("{\"address\":$(kv_json "$addr"),\"class\":$(kv_json "$c"),\"vendor\":$(kv_json "$ven"),\"device\":$(kv_json "$dev"),\"name\":$(kv_json "${NAME[$addr]:-}"),\"driver\":$(kv_json "$drv"),\"iommu_group\":$(kv_json "$grp"),\"group_members\":$(kv_jstrs "${members[@]}"),\"reserved\":$(kv_json "$res"),\"assigned\":$(kv_json "$assigned"),\"free\":$([[ $free == yes ]] && echo true || echo false),\"reasons\":$(kv_jstrs "${KV_REASONS[@]}")}")
    else
        txt+=("$addr  class $c  $ven:$dev${NAME[$addr]:+  ${NAME[$addr]}}")
        txt+=("  driver: ${drv:-none}")
        txt+=("  iommu group: ${grp:-none}${members[*]:+ (${members[*]})}")
        [[ -z $res ]] || txt+=("  reserved: $res")
        [[ -z $assigned ]] || txt+=("  assigned: $assigned")
        if [[ $free == yes ]]; then
            txt+=("  free: yes")
        else
            for r in "${KV_REASONS[@]}"; do txt+=("  free: no: $r"); done
        fi
    fi
done

if (( json )); then
    printf '{"class":%s,"iommu_groups":%s,"vfio_pci":%s,"devices":%s}\n' "$(kv_json "$class")" "$(kv_iommu_count)" "$(kv_json "$(kv_vfio)")" "$(kv_jarr "${js[@]}")"
    exit 0
fi
for l in "${txt[@]}"; do echo "$l"; done
echo "ok: $count PCI functions (class $class), $(kv_iommu_count) IOMMU groups"
