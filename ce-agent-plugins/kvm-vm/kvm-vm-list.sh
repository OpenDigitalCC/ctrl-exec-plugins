#!/bin/bash
# shellcheck disable=SC2034  # KV_ME/KV_USAGE are read by the sourced library
# kvm-vm-list - the guests of this host, or one guest in detail. Changes nothing.
#
#   kvm-vm-list.sh list [--json]
#   kvm-vm-list.sh status NAME [--json]
#
# list: every guest with its state, vCPUs, memory (MiB), autostart, managed
# (yes when kvm-vm holds its record and the definition carries kvm-vm's
# marker) and record (matches, differs or none).
#
# status: one guest: state and reason, vCPUs, memory, firmware, machine,
# accel, autostart, managed-save image; disks (target, bus, source, boot);
# NICs (MAC, bridge, model, MTU, link, boot, saved and/or live); PCI devices
# with their IOMMU group; watchdog; the console log file and its size; the
# record state with the differing lines; for a managed guest the record.
# Not found (exit 4): an unknown guest.
#
# Text by default, one JSON object with --json. Reads libvirt on its
# read-only socket (virsh -r), so it runs as any user.
# Exit 0 ok, 1 failed, 2 usage, 4 not found.
set -euo pipefail
exec 0< /dev/null
KV_ME="kvm-vm-list"
KV_USAGE="kvm-vm-list.sh list [--json] | status NAME [--json]"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-vm-lib/kvm-vm-lib.sh
. "$HERE/kvm-vm-lib/kvm-vm-lib.sh"

kv_tokens "$@"
(( $# )) || kv_usage
action="$1"
shift
json=0
pos=()
while (( $# )); do
    case "$1" in
        --json) (( json == 0 )) || kv_usage "--json given twice"; json=1 ;;
        -*) kv_usage "unknown flag '$1'" ;;
        *) pos+=("$1") ;;
    esac
    shift
done
case "$action" in
    list) (( ${#pos[@]} == 0 )) || kv_usage "list takes no guest name" ;;
    status) (( ${#pos[@]} == 1 )) || kv_usage "status takes one guest name"
            kv_is_name "${pos[0]}" || kv_usage "'${pos[0]}' is not a guest name" ;;
    *) kv_usage "unknown subcommand '$action'" ;;
esac

kv_load_guests

if [[ $action == list ]]; then
    rows=()
    for g in "${GUESTS[@]}"; do
        kv_record_state "$g"
        vc="$(kv_row1 "$g" cfg vcpu)"
        mem="$(kv_row1 "$g" cfg memory)"
        if (( json )); then
            rows+=("{\"name\":$(kv_json "$g"),\"state\":$(kv_json "${G_STATE[$g]}"),\"vcpus\":${vc:-0},\"memory_mib\":${mem:-0},\"autostart\":$(kv_json "${G_AUTO[$g]}"),\"managed\":$(kv_json "$KV_MANAGED"),\"record\":$(kv_json "$KV_RECSTATE")}")
        else
            rows+=("$g|${G_STATE[$g]}|${vc:-?}|${mem:-?}|${G_AUTO[$g]}|$KV_MANAGED|$KV_RECSTATE")
        fi
    done
    if (( json )); then
        printf '{"guests":%s}\n' "$(kv_jarr "${rows[@]}")"
        exit 0
    fi
    fmt='%-20s %-9s %5s %10s %-9s %-7s %s\n'
    # shellcheck disable=SC2059  # the format is the fixed one above
    printf "$fmt" NAME STATE VCPUS MEMORY_MIB AUTOSTART MANAGED RECORD
    for r in "${rows[@]}"; do
        IFS='|' read -r a b c d e f h <<< "$r"
        # shellcheck disable=SC2059
        printf "$fmt" "$a" "$b" "$c" "$d" "$e" "$f" "$h"
    done
    echo "ok: ${#GUESTS[@]} guests"
    exit 0
fi

# --- status ---------------------------------------------------------------------
g="${pos[0]}"
if ! kv_guest_exists "$g"; then
    if [[ -f $(kv_record_file "$g") ]]; then
        kv_notfound "guest $g does not exist in libvirt (kvm-vm holds a record for it: kvm-vm-define from-record $g defines it again)"
    fi
    kv_notfound "guest $g does not exist"
fi
kv_record_state "$g"
reason="$(kv_ro domstate --reason "$g" 2> /dev/null)" || reason="${G_STATE[$g]}"
reason="${reason%%$'\n'*}"
vc="$(kv_row1 "$g" cfg vcpu)"
mem="$(kv_row1 "$g" cfg memory)"
fw="$(kv_row1 "$g" cfg firmware)"
[[ $fw == efi ]] && fw=uefi
machine="$(kv_row1 "$g" cfg machine)"
dt="$(kv_row1 "$g" cfg domtype)"
case "$dt" in qemu) accel=tcg ;; *) accel="$dt" ;; esac

# disks
d_txt=()
d_js=()
while IFS=$'\x1f' read -r t dev src tgt bus boot; do
    [[ -n $t$dev ]] || continue
    if [[ $t == block && $src == "$KV_BYID_HOST/"* ]]; then
        label="byid:${src#"$KV_BYID_HOST/"}"
    elif [[ $t == volume ]]; then
        label="vol:$src"
    else
        label="other:$t:$dev${src:+:$src}"
    fi
    d_txt+=("  $tgt  bus=$bus  $label${boot:+  boot=$boot}")
    d_js+=("{\"target\":$(kv_json "$tgt"),\"bus\":$(kv_json "$bus"),\"source\":$(kv_json "$label"),\"boot\":$(kv_json "$boot")}")
done < <(kv_rows "$g" cfg disk)

# NICs: saved and/or live, by MAC
declare -A nic_row nic_where
nic_order=()
for where in cfg live; do
    while IFS=$'\x1f' read -r it mac src model mtu link boot tdev; do
        [[ -n $it ]] || continue
        if [[ -z ${nic_where[$mac]+x} ]]; then
            nic_order+=("$mac")
            nic_row[$mac]="$it"$'\x1f'"$src"$'\x1f'"$model"$'\x1f'"$mtu"$'\x1f'"$link"$'\x1f'"$boot"$'\x1f'"$tdev"
            nic_where[$mac]=''
        elif [[ $where == live ]]; then
            nic_row[$mac]="$it"$'\x1f'"$src"$'\x1f'"$model"$'\x1f'"$mtu"$'\x1f'"$link"$'\x1f'"$boot"$'\x1f'"$tdev"
        fi
        if [[ $where == cfg ]]; then
            nic_where[$mac]+="saved"
        else
            nic_where[$mac]+="${nic_where[$mac]:+,}live"
        fi
    done < <(kv_rows "$g" "$where" nic)
done
n_txt=()
n_js=()
for mac in "${nic_order[@]}"; do
    IFS=$'\x1f' read -r it src model mtu link boot tdev <<< "${nic_row[$mac]}"
    link="${link:-up}"
    n_txt+=("  $mac  $it=$src  model=$model  mtu=${mtu:--}  link=$link${boot:+  boot=$boot}  ${nic_where[$mac]}${tdev:+  device=$tdev}")
    n_js+=("{\"mac\":$(kv_json "$mac"),\"type\":$(kv_json "$it"),\"source\":$(kv_json "$src"),\"model\":$(kv_json "$model"),\"mtu\":$(kv_json "$mtu"),\"link\":$(kv_json "$link"),\"boot\":$(kv_json "$boot"),\"saved\":$([[ ${nic_where[$mac]} == *saved* ]] && echo true || echo false),\"live\":$([[ ${nic_where[$mac]} == *live* ]] && echo true || echo false),\"device\":$(kv_json "$tdev")}")
done

# PCI devices
p_txt=()
p_js=()
while IFS= read -r a; do
    [[ -n $a ]] || continue
    grp=''
    [[ $a != other ]] && grp="$(kv_pci_group "$a")"
    p_txt+=("  $a  iommu group ${grp:-?}")
    p_js+=("{\"address\":$(kv_json "$a"),\"iommu_group\":$(kv_json "$grp")}")
done < <(kv_rows "$g" cfg hostdev)

# watchdog
w_txt=()
w_js=()
while IFS=$'\x1f' read -r m act; do
    [[ -n $m ]] || continue
    w_txt+=("$m $act")
    w_js+=("{\"model\":$(kv_json "$m"),\"action\":$(kv_json "$act")}")
done < <(kv_rows "$g" cfg watchdog)

# console log
log="$(kv_row1 "$g" cfg serial_log)"
logsize=''
if [[ -n $log ]]; then
    if [[ -r $KV_ROOT$log ]]; then
        logsize="$(stat -c %s "$KV_ROOT$log" 2> /dev/null)" || logsize=''
    elif [[ ! -e $KV_ROOT$log && -r ${KV_ROOT}${log%/*} ]]; then
        logsize=absent
    else
        logsize="not readable here"
    fi
fi

recf="$(kv_record_file "$g")"
rec_lines=()
if [[ $KV_MANAGED == yes && -r $recf ]]; then
    mapfile -t rec_lines < <(grep -Ev '^(#|$)' "$recf")
fi

if (( json )); then
    printf '{"name":%s,"state":%s,"reason":%s,"vcpus":%s,"memory_mib":%s,"firmware":%s,"machine":%s,"accel":%s,"autostart":%s,"managed_save":%s,' \
        "$(kv_json "$g")" "$(kv_json "${G_STATE[$g]}")" "$(kv_json "$reason")" "${vc:-0}" "${mem:-0}" \
        "$(kv_json "$fw")" "$(kv_json "$machine")" "$(kv_json "$accel")" "$(kv_json "${G_AUTO[$g]}")" "$(kv_json "${G_MSAVE[$g]}")"
    printf '"disks":%s,"nics":%s,"pci_devices":%s,"watchdogs":%s,' \
        "$(kv_jarr "${d_js[@]}")" "$(kv_jarr "${n_js[@]}")" "$(kv_jarr "${p_js[@]}")" "$(kv_jarr "${w_js[@]}")"
    printf '"console_log":{"file":%s,"size":%s},"managed":%s,"record":%s,"differences":%s,"record_lines":%s}\n' \
        "$(kv_json "$log")" "$(kv_json "$logsize")" "$(kv_json "$KV_MANAGED")" "$(kv_json "$KV_RECSTATE")" \
        "$(kv_jstrs "${KV_DIFFS[@]}")" "$(kv_jstrs "${rec_lines[@]}")"
    exit 0
fi

echo "guest: $g"
echo "state: $reason"
echo "vcpus: ${vc:-?}"
echo "memory: ${mem:-?} MiB"
echo "firmware: $fw"
echo "machine: $machine"
echo "accel: $accel"
echo "autostart: ${G_AUTO[$g]}"
echo "managed save: ${G_MSAVE[$g]}"
echo "disks:"
for l in "${d_txt[@]}"; do echo "$l"; done
echo "nics:"
for l in "${n_txt[@]}"; do echo "$l"; done
echo "pci devices:"
for l in "${p_txt[@]}"; do echo "$l"; done
echo "watchdog: ${w_txt[*]:-none}"
if [[ -n $log ]]; then
    case "$logsize" in
        absent|'not readable here') echo "console log: $log ($logsize)" ;;
        *) echo "console log: $log (${logsize:-?} bytes)" ;;
    esac
else
    echo "console log: none (no serial log in the definition)"
fi
echo "managed: $KV_MANAGED"
echo "record: $KV_RECSTATE"
for l in "${KV_DIFFS[@]}"; do echo "  $l"; done
if (( ${#rec_lines[@]} )); then
    echo "record lines:"
    for l in "${rec_lines[@]}"; do echo "  $l"; done
fi
echo "ok: guest $g ${G_STATE[$g]}"
