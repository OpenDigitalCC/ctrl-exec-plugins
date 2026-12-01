#!/bin/bash
# shellcheck disable=SC2034  # KV_ME/KV_USAGE are read by the sourced library
# kvm-vm-power - start, shut down, power off or reboot a guest.
#
#   kvm-vm-power.sh start|poweroff|reboot NAME [--preview]
#   kvm-vm-power.sh shutdown NAME [--timeout S] [--preview]
#
# start     virsh start (which also restores a managed-save image). For a
#           guest kvm-vm defined, every by-id disk and PCI device of it is
#           checked again against the host's reserved resources first.
#           Already running: NO CHANGE. Paused: refused.
# shutdown  virsh shutdown (ACPI), then waits until the guest is shut off,
#           up to S seconds (10-600, default 120): exit 0 "stopped after N s",
#           or exit 1 "did not stop within S s; still running" (the caller
#           then decides on poweroff). Already shut off: NO CHANGE.
# poweroff  virsh destroy. Already shut off: NO CHANGE.
# reboot    virsh reboot (ACPI). Refused unless running. Exit 0 means the
#           request was sent; the console log shows whether the guest acted.
#
# Acts on any guest. Not found (exit 4): an unknown guest. These are actions:
# there is no rollback.
#
# Exit 0 done or no change, 1 failed, 2 usage, 3 refused, 4 not found,
# 10 preview. Needs root (qemu:///system read-write).
set -euo pipefail
exec 0< /dev/null
KV_ME="kvm-vm-power"
KV_USAGE="kvm-vm-power.sh start|shutdown|poweroff|reboot NAME [--timeout S] [--preview]"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-vm-lib/kvm-vm-lib.sh
. "$HERE/kvm-vm-lib/kvm-vm-lib.sh"

kv_tokens "$@"
(( $# )) || kv_usage
action="$1"
shift
case "$action" in
    start|shutdown|poweroff|reboot) ;;
    *) kv_usage "unknown subcommand '$action'" ;;
esac
name=''
preview=0
timeout=''
while (( $# )); do
    case "$1" in
        --preview) preview=1 ;;
        --timeout)
            [[ $action == shutdown ]] || kv_usage "--timeout is for shutdown only"
            [[ -z $timeout ]] || kv_usage "--timeout given twice"
            (( $# >= 2 )) || kv_usage "--timeout needs a number of seconds"
            [[ $2 =~ ^[0-9]{1,6}$ ]] || kv_usage "--timeout needs a number of seconds"
            timeout="$2"
            shift ;;
        -*) kv_usage "unknown flag '$1'" ;;
        *) [[ -z $name ]] || kv_usage "one guest name only"
           name="$1" ;;
    esac
    shift
done
[[ -n $name ]] || kv_usage "a guest name is required"
kv_is_name "$name" || kv_usage "'$name' is not a guest name"
timeout="${timeout:-120}"
if (( 10#$timeout < 10 || 10#$timeout > 600 )); then
    kv_refuse "--timeout $timeout is outside 10 to 600 seconds"
fi
timeout=$((10#$timeout))

kv_need_virsh
kv_lock
kv_load_guests
kv_guest_exists "$name" || kv_notfound "guest $name does not exist"
state="${G_STATE[$name]}"

nochange() {
    echo "NO CHANGE - guest $name is already $state"
    echo "ok: guest $name $state"
    exit 0
}
previewed() {
    echo "PREVIEW - nothing changed"
    echo "would run: virsh $1 $name (guest is $state)"
    echo "ok: guest $name would be ${2}"
    exit 10
}

# start_checks: a guest kvm-vm defined starts only while none of its by-id
# disks and PCI devices has become a reserved host resource.
start_checks() {
    local dt dd src rest n w a
    kv_record_state "$name"
    [[ $KV_MANAGED == yes ]] || return 0
    kv_load_host
    while IFS=$'\x1f' read -r dt dd src rest; do
        [[ $dt == block && $src == "$KV_BYID_HOST/"* ]] || continue
        n="$(kv_blk_of_path "$src")"
        if [[ -z $n ]]; then
            kv_missing "disk $src of guest $name"
            continue
        fi
        while IFS= read -r w; do
            [[ -z ${RES_DISK[$w]+x} ]] || kv_reason "disk byid:${src#"$KV_BYID_HOST/"} ($w) is in use on the host: $(kv_disk_reason "$w")"
        done < <(kv_wholes "$n")
    done < <(kv_rows "$name" cfg disk)
    while IFS= read -r a; do
        [[ -n $a && $a != other ]] || continue
        [[ -z ${RES_PCI[$a]+x} ]] || kv_reason "PCI device $a is reserved: ${RES_PCI[$a]}"
    done < <(kv_rows "$name" cfg hostdev)
    kv_settle
}

case "$action" in
    start)
        [[ $state != running ]] || nochange
        [[ $state == 'shut off' || $state == crashed ]] || kv_refuse "guest $name is $state: only a shut-off guest is started"
        start_checks
        (( preview )) && previewed start started
        err="$(kv_rw start "$name" 2>&1)" || kv_fail "virsh start $name: ${err:-no output}"
        echo "APPLIED - guest $name started"
        echo "ok: guest $name running"
        ;;
    shutdown)
        [[ $state != 'shut off' ]] || nochange
        [[ $state == running ]] || kv_refuse "guest $name is $state: shutdown asks a running guest; use poweroff"
        (( preview )) && previewed shutdown "shut down (waiting up to $timeout s)"
        err="$(kv_rw shutdown "$name" 2>&1)" || kv_fail "virsh shutdown $name: ${err:-no output}"
        waited=0
        while :; do
            now="$(kv_ro domstate "$name" 2> /dev/null)" || now=unknown
            now="${now%%$'\n'*}"
            if [[ $now == 'shut off' ]]; then
                echo "APPLIED - guest $name shut down"
                echo "ok: guest $name stopped after $waited s"
                exit 0
            fi
            (( waited < timeout )) || break
            sleep "${KVM_VM_TICK:-1}"
            waited=$((waited + 1))
        done
        kv_fail "guest $name did not stop within $timeout s; still $now"
        ;;
    poweroff)
        [[ $state != 'shut off' ]] || nochange
        (( preview )) && previewed destroy "powered off"
        err="$(kv_rw destroy "$name" 2>&1)" || kv_fail "virsh destroy $name: ${err:-no output}"
        echo "APPLIED - guest $name powered off"
        echo "ok: guest $name shut off"
        ;;
    reboot)
        [[ $state == running ]] || kv_refuse "guest $name is $state: only a running guest is rebooted"
        (( preview )) && previewed reboot "asked to reboot"
        err="$(kv_rw reboot "$name" 2>&1)" || kv_fail "virsh reboot $name: ${err:-no output}"
        echo "APPLIED - reboot requested"
        echo "ok: reboot request sent to guest $name (its console log shows whether it acted)"
        ;;
esac
