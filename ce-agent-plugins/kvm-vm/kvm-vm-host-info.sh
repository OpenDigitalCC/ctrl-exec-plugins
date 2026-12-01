#!/bin/bash
# shellcheck disable=SC2034  # KV_ME/KV_USAGE are read by the sourced library
# kvm-vm-host-info - whether this host can run guests, and what kvm-vm treats
# as the host's own. Changes nothing.
#
#   kvm-vm-host-info.sh show [--json]
#
# Prints /dev/kvm, the virtualisation flag (vmx or svm) and nested; CPU model,
# sockets, cores and threads; memory; huge pages; NUMA nodes; the libvirt and
# QEMU versions; OVMF; the IOMMU (groups) and vfio-pci; the plugin's storage
# pool; and the reservations the refusals use: the host's disks in use (with
# their controllers), the management interfaces (with their PCI functions),
# the boot VGA and kvm-vm.conf's reserve_disk/reserve_pci. A missing tool or
# package is reported as absent with its Debian package (still exit 0).
#
# Text by default, one JSON object with --json. Reads /proc, /sys and
# libvirt's read-only socket, so it runs as any user.
# Exit 0 ok, 1 failed, 2 usage.
set -euo pipefail
exec 0< /dev/null
KV_ME="kvm-vm-host-info"
KV_USAGE="kvm-vm-host-info.sh show [--json]"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-vm-lib/kvm-vm-lib.sh
. "$HERE/kvm-vm-lib/kvm-vm-lib.sh"

kv_tokens "$@"
(( $# )) || kv_usage
[[ $1 == show ]] || kv_usage "unknown subcommand '$1'"
shift
json=0
while (( $# )); do
    case "$1" in
        --json) (( json == 0 )) || kv_usage "--json given twice"; json=1 ;;
        *) kv_usage "unknown argument '$1'" ;;
    esac
    shift
done

kv_load_host
missing=()   # "tool|package"

host="$(kv_cat "$KV_PROC/sys/kernel/hostname")"
kvm=false
[[ -e $KV_DEVKVM ]] && kvm=true
flags="$(grep -m1 '^flags' "$KV_PROC/cpuinfo" 2> /dev/null || true)"
virt=none
[[ " $flags " == *' vmx '* ]] && virt=vmx
[[ " $flags " == *' svm '* ]] && virt=svm
nested=unknown
for m in kvm_intel kvm_amd; do
    if [[ -r $KV_SYS/module/$m/parameters/nested ]]; then nested="$(kv_cat "$KV_SYS/module/$m/parameters/nested")"; fi
done
model="$(awk -F': ' '/^model name/ { print $2; exit }' "$KV_PROC/cpuinfo" 2> /dev/null || true)"
threads="$(kv_cpus)"
sockets="$(awk -F': ' '/^physical id/ { s[$2] = 1 } END { n = 0; for (k in s) n++; print n }' "$KV_PROC/cpuinfo" 2> /dev/null || echo 0)"
per="$(awk -F': ' '/^cpu cores/ { print $2; exit }' "$KV_PROC/cpuinfo" 2> /dev/null || true)"
if (( sockets == 0 )); then sockets=1; fi
cores=$(( ${per:-0} * sockets ))
(( cores > 0 )) || cores="$threads"
mem_total="$(kv_mem_total_mib)"
ma="$(kv_meminfo MemAvailable)"
mem_avail=$(( ${ma:-0} / 1024 ))

hp_txt=()
hp_js=()
for d in "$KV_SYS"/kernel/mm/hugepages/hugepages-*kB; do
    [[ -d $d ]] || continue
    sz="${d##*hugepages-}"
    sz="${sz%kB}"
    tot="$(kv_cat "$d/nr_hugepages")"
    fr="$(kv_cat "$d/free_hugepages")"
    hp_txt+=("${sz} KiB: total ${tot:-0}, free ${fr:-0}")
    hp_js+=("{\"size_kib\":$sz,\"total\":${tot:-0},\"free\":${fr:-0}}")
done
numa_txt=()
numa_js=()
for d in "$KV_SYS"/devices/system/node/node*; do
    [[ -d $d ]] || continue
    nn="${d##*node}"
    cl="$(kv_cat "$d/cpulist")"
    nm="$(awk '/MemTotal/ { print int($(NF-1) / 1024); exit }' "$d/meminfo" 2> /dev/null || true)"
    numa_txt+=("node$nn: cpus $cl, memory ${nm:-?} MiB")
    numa_js+=("{\"node\":$nn,\"cpus\":$(kv_json "$cl"),\"memory_mib\":${nm:-0}}")
done

libvirt=absent
qemu=absent
if command -v virsh > /dev/null 2>&1; then
    if ver="$(kv_ro version 2> /dev/null)"; then
        libvirt="$(sed -n 's/^Using library: libvirt \([^ ]*\).*/\1/p' <<< "$ver")"
        qemu="$(sed -n 's/^Running hypervisor: QEMU \([^ ]*\).*/\1/p' <<< "$ver")"
        libvirt="${libvirt:-unknown}"
    else
        libvirt="unreachable (virsh -r version failed: is libvirtd running?)"
    fi
else
    missing+=("virsh|libvirt-clients")
fi
if [[ -z $qemu || $qemu == absent ]]; then
    if command -v qemu-system-x86_64 > /dev/null 2>&1; then
        qemu="$(qemu-system-x86_64 --version 2> /dev/null | sed -n 's/^QEMU emulator version \([^ ]*\).*/\1/p')"
        qemu="${qemu:-installed}"
    else
        qemu=absent
        missing+=("qemu-system-x86_64|qemu-system-x86")
    fi
fi
ovmf_code=false
ovmf_vars=false
[[ -f $KV_OVMF/OVMF_CODE_4M.fd ]] && ovmf_code=true
[[ -f $KV_OVMF/OVMF_VARS_4M.fd ]] && ovmf_vars=true
[[ $ovmf_code == true && $ovmf_vars == true ]] || missing+=("OVMF_CODE_4M.fd/OVMF_VARS_4M.fd|ovmf")
groups="$(kv_iommu_count)"
vfio="$(kv_vfio)"
lspci=false
if command -v lspci > /dev/null 2>&1; then lspci=true; else missing+=("lspci|pciutils (optional: device names)"); fi

pool_state=absent
pool_type='' pool_path='' pool_cap='' pool_avail=''
if [[ $libvirt != absent && $libvirt != unreachable* ]]; then
    if pinfo="$(kv_ro pool-info "$KV_POOL" 2> /dev/null)"; then
        pool_state="$(sed -n 's/^State:[[:space:]]*//p' <<< "$pinfo")"
        pool_cap="$(sed -n 's/^Capacity:[[:space:]]*//p' <<< "$pinfo")"
        pool_avail="$(sed -n 's/^Available:[[:space:]]*//p' <<< "$pinfo")"
        pxml="$(kv_ro pool-dumpxml "$KV_POOL" 2> /dev/null || true)"
        [[ $pxml =~ \<pool[[:space:]]+type=[\'\"]([a-z]+) ]] && pool_type="${BASH_REMATCH[1]}"
        [[ $pxml =~ \<path\>([^\<]*)\</path\> ]] && pool_path="${BASH_REMATCH[1]}"
    fi
fi

# reservations
rd_txt=()
rd_js=()
mapfile -t rdisks < <(printf '%s\n' "${!RES_DISK[@]}" | sort)
for w in "${rdisks[@]}"; do
    [[ -n $w ]] || continue
    p="$(kv_pci_of "${BLK_PATH[$w]:-}")"
    rd_txt+=("  $w${p:+ $p}: $(kv_disk_reason "$w")")
    rd_js+=("{\"disk\":$(kv_json "$w"),\"pci\":$(kv_json "$p"),\"reasons\":$(kv_json "$(kv_disk_reason "$w")")}")
done
ri_txt=()
ri_js=()
for n in "${MGMT_ORDER[@]}"; do
    p=''
    if [[ -e $KV_SYS/class/net/$n/device ]]; then p="$(kv_pci_of "$(readlink -f "$KV_SYS/class/net/$n/device")")"; fi
    ri_txt+=("  $n${p:+ $p}: ${MGMT_IF[$n]}")
    ri_js+=("{\"interface\":$(kv_json "$n"),\"pci\":$(kv_json "$p"),\"reason\":$(kv_json "${MGMT_IF[$n]}")}")
done
rp_txt=()
rp_js=()
mapfile -t rpci < <(printf '%s\n' "${!RES_PCI[@]}" | sort)
for a in "${rpci[@]}"; do
    [[ -n $a ]] || continue
    rp_txt+=("  $a: ${RES_PCI[$a]}")
    rp_js+=("{\"address\":$(kv_json "$a"),\"reason\":$(kv_json "${RES_PCI[$a]}")}")
done
m_js=()
for m in "${missing[@]}"; do
    m_js+=("{\"tool\":$(kv_json "${m%%|*}"),\"package\":$(kv_json "${m#*|}")}")
done

if (( json )); then
    printf '{"host":%s,"kvm":%s,"virtualisation":%s,"nested":%s,' "$(kv_json "$host")" "$kvm" "$(kv_json "$virt")" "$(kv_json "$nested")"
    printf '"cpu":{"model":%s,"sockets":%s,"cores":%s,"threads":%s},' "$(kv_json "$model")" "$sockets" "$cores" "$threads"
    printf '"memory_mib":{"total":%s,"available":%s},"hugepages":%s,"numa":%s,' "$mem_total" "$mem_avail" "$(kv_jarr "${hp_js[@]}")" "$(kv_jarr "${numa_js[@]}")"
    printf '"libvirt":%s,"qemu":%s,"ovmf":{"code_4m":%s,"vars_4m":%s},' "$(kv_json "$libvirt")" "$(kv_json "$qemu")" "$ovmf_code" "$ovmf_vars"
    printf '"iommu":{"on":%s,"groups":%s},"vfio_pci":%s,"lspci":%s,' "$( (( groups > 0 )) && echo true || echo false)" "$groups" "$(kv_json "$vfio")" "$lspci"
    printf '"pool":{"name":%s,"state":%s,"type":%s,"path":%s,"capacity":%s,"available":%s},' "$(kv_json "$KV_POOL")" "$(kv_json "$pool_state")" "$(kv_json "$pool_type")" "$(kv_json "$pool_path")" "$(kv_json "$pool_cap")" "$(kv_json "$pool_avail")"
    printf '"absent":%s,"reserved":{"disks":%s,"interfaces":%s,"pci":%s}}\n' "$(kv_jarr "${m_js[@]}")" "$(kv_jarr "${rd_js[@]}")" "$(kv_jarr "${ri_js[@]}")" "$(kv_jarr "${rp_js[@]}")"
    exit 0
fi

echo "host: $host"
if [[ $kvm == true ]]; then echo "kvm: /dev/kvm present"; else echo "kvm: /dev/kvm absent (guests can run under tcg only)"; fi
echo "virtualisation: $virt, nested $nested"
echo "cpu: ${model:-unknown}; sockets $sockets, cores $cores, threads $threads"
echo "memory: total $mem_total MiB, available $mem_avail MiB"
echo "hugepages: ${hp_txt[*]:-none}"
echo "numa:"
for l in "${numa_txt[@]}"; do echo "  $l"; done
echo "libvirt: $libvirt"
echo "qemu: $qemu"
if [[ $ovmf_code == true && $ovmf_vars == true ]]; then
    echo "ovmf: $KV_OVMF_HOST/OVMF_CODE_4M.fd and OVMF_VARS_4M.fd present"
else
    echo "ovmf: absent (Debian package ovmf; firmware uefi is refused without it)"
fi
if (( groups > 0 )); then
    echo "iommu: on ($groups groups)"
else
    echo "iommu: off (no IOMMU groups: intel_iommu=on or amd_iommu=on, and iommu=pt, on the kernel command line)"
fi
echo "vfio-pci: ${vfio:-not available}"
if [[ $pool_state == absent ]]; then
    echo "pool $KV_POOL: absent"
else
    echo "pool $KV_POOL: type ${pool_type:-?}, path ${pool_path:-?}, $pool_state, capacity $pool_cap, available $pool_avail"
fi
for m in "${missing[@]}"; do echo "absent: ${m%%|*} (Debian package ${m#*|})"; done
echo "reserved disks:"
for l in "${rd_txt[@]}"; do echo "$l"; done
echo "reserved interfaces:"
for l in "${ri_txt[@]}"; do echo "$l"; done
echo "reserved PCI functions:"
for l in "${rp_txt[@]}"; do echo "$l"; done
echo "ok: host $host"
