#!/bin/bash
# shellcheck disable=SC2034  # tables filled here are read by the scripts that source this file
# kvm-vm-lib.sh - shared helpers of the kvm-vm scripts (sourced, never run on
# its own; not an agent script).
#
# Reads the host the scripts run on: /sys, /proc, /dev/disk/by-id, iproute2
# (`ip -o`), and libvirt guests through virsh against qemu:///system (reads on
# the read-only socket, `virsh -r`). Every problem ends the script with
# kv_usage (exit 2), kv_fail (1), kv_refuse (3) or kv_notfound (4); checks that
# can find several problems collect them with kv_reason and kv_missing and
# end with kv_settle, so a refusal names every reason.
#
# Test-only environment (leave unset):
#   KVM_VM_ROOT=DIR       a prefix for /sys, /proc, /dev/kvm, /dev/disk/by-id,
#                         /usr/share/OVMF, /lib/modules, /etc/ctrl-exec-kvm-vm,
#                         /var/lib/ctrl-exec-kvm-vm and /var/log/libvirt/qemu
#   KVM_VM_LOCK_WAIT=N    seconds a change waits for the lock (default 30)
#   KVM_VM_TICK=N         seconds between two polls of a shutdown (default 1)
# The tools (virsh, ip, lspci) are found on PATH, so a test puts stubs first.
#
# Needs bash 4.4 or later.

PATH="${PATH:-/usr/bin:/bin}:/usr/sbin:/sbin"
export PATH

KV_ROOT="${KVM_VM_ROOT:-}"
KV_SYS="$KV_ROOT/sys"
KV_PROC="$KV_ROOT/proc"
KV_BYID_HOST=/dev/disk/by-id
KV_BYID="$KV_ROOT$KV_BYID_HOST"
KV_DEVKVM="$KV_ROOT/dev/kvm"
KV_OVMF_HOST=/usr/share/OVMF
KV_OVMF="$KV_ROOT$KV_OVMF_HOST"
KV_ETC="$KV_ROOT/etc/ctrl-exec-kvm-vm"
KV_CONF="$KV_ETC/kvm-vm.conf"
KV_STATE="$KV_ROOT/var/lib/ctrl-exec-kvm-vm"
KV_RECORDS="$KV_STATE/records"
KV_TMP="$KV_STATE/tmp"
KV_LOGDIR_HOST=/var/log/libvirt/qemu
KV_LOGDIR="$KV_ROOT$KV_LOGDIR_HOST"
KV_URI=qemu:///system
KV_NS=urn:ctrl-exec:kvm-vm:1

# --- exits --------------------------------------------------------------------

kv_usage() {
    if [[ -n ${1:-} ]]; then echo "$KV_ME: $1" >&2; fi
    echo "usage: $KV_USAGE" >&2
    exit 2
}
kv_fail() { echo "$KV_ME: failed: $*" >&2; exit 1; }
kv_refuse() { echo "$KV_ME: refused: $*" >&2; exit 3; }
kv_notfound() { echo "$KV_ME: not found: $*" >&2; exit 4; }

KV_REASONS=()
KV_MISSING=()
kv_reason() {
    local r
    for r in "${KV_REASONS[@]}"; do
        if [[ $r == "$*" ]]; then return 0; fi
    done
    KV_REASONS+=("$*")
}
kv_missing() { KV_MISSING+=("$*"); }
# kv_settle: exit 4 naming every missing thing, else exit 3 naming every
# reason, else return.
kv_settle() {
    local IFS=';'
    if (( ${#KV_MISSING[@]} )); then
        local s="${KV_MISSING[*]}"
        kv_notfound "${s//;/; }"
    fi
    if (( ${#KV_REASONS[@]} )); then
        local s="${KV_REASONS[*]}"
        kv_refuse "${s//;/; }"
    fi
    return 0
}

# kv_tokens ARG...: every argument is a plain token (letters, digits and
# _ . , : = @ + -), else exit 2 before anything is read.
kv_tokens() {
    local a
    for a in "$@"; do
        [[ $a =~ ^[A-Za-z0-9_.,:=@+-]+$ ]] || kv_usage "every argument must be a plain token (letters, digits and _ . , : = @ + - only)"
    done
    return 0
}

# --- grammar --------------------------------------------------------------------

KV_RE_NAME='^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$'
KV_RE_BYID='^[A-Za-z0-9][A-Za-z0-9._:+@-]{0,200}$'
KV_RE_IF='^[A-Za-z0-9][A-Za-z0-9._-]{0,14}$'
KV_RE_MAC='^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$'
KV_RE_PCI='^(([0-9A-Fa-f]{4}):)?([0-9A-Fa-f]{2}):([0-9A-Fa-f]{2})\.([0-7])$'
KV_RE_UUID='^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'

kv_is_name() { [[ $1 =~ $KV_RE_NAME ]]; }

# kv_pci_norm ADDR: prints the address as 0000:03:00.0 (domain 0000 when
# left out), or returns 1.
kv_pci_norm() {
    [[ $1 =~ $KV_RE_PCI ]] || return 1
    local d="${BASH_REMATCH[2]:-0000}"
    printf '%s:%s:%s.%s\n' "${d,,}" "${BASH_REMATCH[3],,}" "${BASH_REMATCH[4],,}" "${BASH_REMATCH[5]}"
}

# --- the record values ------------------------------------------------------------
#
# A guest's values, from the arguments of define or from a record file. Each
# setter checks the grammar. A bad value ends the script: a usage error (exit
# 2) for an argument, a refusal naming the line (exit 3) for a record line
# (KV_ERR_PREFIX set, "record of NAME, line N: ").

R_NAME='' R_UUID='' R_MEMORY='' R_VCPUS='' R_FIRMWARE='' R_MACHINE='' R_ACCEL=''
R_AUTOSTART='' R_WATCHDOG=''
D_ID=() D_BUS=() D_BOOT=()
N_BR=() N_MAC=() N_MODEL=() N_MTU=() N_BOOT=()
H_ADDR=()
KV_ERR_PREFIX=''

kv_values_reset() {
    R_NAME='' R_UUID='' R_MEMORY='' R_VCPUS='' R_FIRMWARE='' R_MACHINE='' R_ACCEL=''
    R_AUTOSTART='' R_WATCHDOG=''
    D_ID=() D_BUS=() D_BOOT=()
    N_BR=() N_MAC=() N_MODEL=() N_MTU=() N_BOOT=()
    H_ADDR=()
}

kv_err() {
    if [[ -n $KV_ERR_PREFIX ]]; then kv_refuse "$KV_ERR_PREFIX$*"; fi
    kv_usage "$*"
}

# kv_set KEY VALUE
kv_set() {
    local k="$1" v="$2"
    case "$k" in
        name) kv_is_name "$v" || kv_err "name '$v' is not a guest name (letters, digits, . _ -, at most 64)"
              R_NAME="$v" ;;
        uuid) [[ $v =~ $KV_RE_UUID ]] || kv_err "uuid '$v' is not a UUID"
              R_UUID="$v" ;;
        memory) [[ $v =~ ^[1-9][0-9]{0,8}$ ]] || kv_err "memory '$v' is not a whole number of MiB"
                R_MEMORY="$v" ;;
        vcpus) [[ $v =~ ^[1-9][0-9]{0,3}$ ]] || kv_err "vcpus '$v' is not a whole number"
               R_VCPUS="$v" ;;
        firmware) [[ $v == uefi || $v == bios ]] || kv_err "firmware must be uefi or bios (got '$v')"
                  R_FIRMWARE="$v" ;;
        machine) [[ $v == q35 || $v == pc ]] || kv_err "machine must be q35 or pc (got '$v')"
                 R_MACHINE="$v" ;;
        accel) [[ $v == kvm || $v == tcg ]] || kv_err "accel must be kvm or tcg (got '$v')"
               R_ACCEL="$v" ;;
        autostart) [[ $v == on || $v == off ]] || kv_err "autostart must be on or off (got '$v')"
                   R_AUTOSTART="$v" ;;
        watchdog) [[ $v =~ ^(i6300esb|itco),(reset|poweroff|pause|none)$ ]] || kv_err "watchdog must be MODEL,ACTION with MODEL i6300esb or itco and ACTION reset, poweroff, pause or none (got '$v')"
                  R_WATCHDOG="$v" ;;
        disk) kv_set_disk "$v" ;;
        nic) kv_set_nic "$v" ;;
        hostdev) local a
                 a="$(kv_pci_norm "$v")" || kv_err "hostdev '$v' is not a PCI address (0000:03:00.0 or 03:00.0)"
                 H_ADDR+=("$a") ;;
        *) kv_err "unknown value '$k'" ;;
    esac
}

# kv_set_disk byid:ID[,bus=B][,boot=N]
kv_set_disk() {
    local -a p
    local src id bus='' boot='' o
    IFS=, read -r -a p <<< "$1"
    src="${p[0]:-}"
    case "$src" in
        byid:*) id="${src#byid:}" ;;
        vol:*) kv_err "disk '$src': volumes (vol:) come with phase 2 of kvm-vm; this version takes byid: disks only" ;;
        *) kv_err "disk '$src' must be byid:ID (the name in /dev/disk/by-id)" ;;
    esac
    [[ $id =~ $KV_RE_BYID ]] || kv_err "disk '$src': '$id' is not a /dev/disk/by-id name"
    for o in "${p[@]:1}"; do
        case "$o" in
            bus=virtio|bus=scsi|bus=sata) [[ -z $bus ]] || kv_err "disk '$1' names bus twice"; bus="${o#bus=}" ;;
            boot=*) [[ -z $boot ]] || kv_err "disk '$1' names boot twice"
                    [[ ${o#boot=} =~ ^[1-9][0-9]?$ ]] || kv_err "disk '$1': boot must be a number from 1 to 32"
                    boot="${o#boot=}" ;;
            *) kv_err "disk '$1': '$o' is not bus=virtio|scsi|sata or boot=N" ;;
        esac
    done
    D_ID+=("$id")
    D_BUS+=("${bus:-virtio}")
    D_BOOT+=("$boot")
}

# kv_set_nic BRIDGE,mac=MAC[,model=M][,mtu=N][,boot=N]
kv_set_nic() {
    local -a p
    local br mac='' model='' mtu='' boot='' o
    IFS=, read -r -a p <<< "$1"
    br="${p[0]:-}"
    [[ $br =~ $KV_RE_IF ]] || kv_err "nic '$1': '$br' is not a bridge name"
    for o in "${p[@]:1}"; do
        case "$o" in
            mac=*) [[ -z $mac ]] || kv_err "nic '$1' names mac twice"
                   [[ ${o#mac=} =~ $KV_RE_MAC ]] || kv_err "nic '$1': '${o#mac=}' is not a MAC address"
                   mac="${o#mac=}"; mac="${mac,,}" ;;
            model=virtio|model=e1000e) [[ -z $model ]] || kv_err "nic '$1' names model twice"; model="${o#model=}" ;;
            mtu=*) [[ -z $mtu ]] || kv_err "nic '$1' names mtu twice"
                   [[ ${o#mtu=} =~ ^[1-9][0-9]{2,4}$ ]] || kv_err "nic '$1': mtu must be a number"
                   mtu="${o#mtu=}" ;;
            boot=*) [[ -z $boot ]] || kv_err "nic '$1' names boot twice"
                    [[ ${o#boot=} =~ ^[1-9][0-9]?$ ]] || kv_err "nic '$1': boot must be a number from 1 to 32"
                    boot="${o#boot=}" ;;
            *) kv_err "nic '$1': '$o' is not mac=, model=virtio|e1000e, mtu= or boot=" ;;
        esac
    done
    [[ -n $mac ]] || kv_err "nic '$1' has no mac= (every NIC names its MAC)"
    N_BR+=("$br")
    N_MAC+=("$mac")
    N_MODEL+=("${model:-virtio}")
    N_MTU+=("$mtu")
    N_BOOT+=("$boot")
}

# kv_record_text: the canonical record of the R_*, D_*, N_* and H_* values.
kv_record_text() {
    local i
    echo "# kvm-vm record: written by kvm-vm; change it only through kvm-vm"
    echo "format=1"
    echo "name=$R_NAME"
    echo "uuid=$R_UUID"
    echo "memory=$R_MEMORY"
    echo "vcpus=$R_VCPUS"
    echo "firmware=$R_FIRMWARE"
    echo "machine=$R_MACHINE"
    echo "accel=$R_ACCEL"
    echo "autostart=$R_AUTOSTART"
    if [[ -n $R_WATCHDOG ]]; then echo "watchdog=$R_WATCHDOG"; fi
    for i in "${!D_ID[@]}"; do
        echo "disk=byid:${D_ID[$i]},bus=${D_BUS[$i]}${D_BOOT[$i]:+,boot=${D_BOOT[$i]}}"
    done
    for i in "${!N_MAC[@]}"; do
        echo "nic=${N_BR[$i]},mac=${N_MAC[$i]},model=${N_MODEL[$i]},mtu=${N_MTU[$i]}${N_BOOT[$i]:+,boot=${N_BOOT[$i]}}"
    done
    for i in "${!H_ADDR[@]}"; do
        echo "hostdev=${H_ADDR[$i]}"
    done
}

kv_record_file() { echo "$KV_RECORDS/$1"; }

# kv_read_record NAME: fills the values from the stored record. Returns 1 when
# there is no record; refuses (exit 3) naming the line that fails a check.
kv_read_record() {
    local f n=0 line k v seen_format=0
    f="$(kv_record_file "$1")"
    [[ -f $f ]] || return 1
    kv_values_reset
    while IFS= read -r line || [[ -n $line ]]; do
        n=$((n + 1))
        [[ -z $line || $line == '#'* ]] && continue
        [[ $line =~ ^([a-z]+)=([A-Za-z0-9_.,:=@+-]+)$ ]] || kv_refuse "record of $1, line $n: not KEY=VALUE with a plain-token value"
        k="${BASH_REMATCH[1]}"
        v="${BASH_REMATCH[2]}"
        if [[ $k == format ]]; then
            [[ $v == 1 ]] || kv_refuse "record of $1, line $n: format $v is not known (1)"
            seen_format=1
            continue
        fi
        case "$k" in
            name|uuid|memory|vcpus|firmware|machine|accel|autostart|watchdog)
                local cur="R_${k^^}"
                [[ -z ${!cur} ]] || kv_refuse "record of $1, line $n: $k given twice" ;;
        esac
        KV_ERR_PREFIX="record of $1, line $n: "
        kv_set "$k" "$v"
        KV_ERR_PREFIX=''
    done < "$f"
    (( seen_format )) || kv_refuse "record of $1: no format=1 line"
    for k in name uuid memory vcpus firmware machine accel autostart; do
        local cur="R_${k^^}"
        [[ -n ${!cur} ]] || kv_refuse "record of $1: no $k= line"
    done
    [[ $R_NAME == "$1" ]] || kv_refuse "record of $1: names guest $R_NAME"
    return 0
}

kv_sha() { sha256sum | cut -d' ' -f1; }

# --- reading files ----------------------------------------------------------------

kv_cat() { local v=''; if [[ -r $1 ]]; then v="$(< "$1")"; fi; printf '%s' "$v"; }

# kv_conf: reads kvm-vm.conf (optional): pool=, reserve_disk=, reserve_pci=.
KV_POOL=default
KV_CONF_DISKS=()
KV_CONF_PCI=()
kv_conf() {
    local line n=0 a
    KV_POOL=default
    KV_CONF_DISKS=()
    KV_CONF_PCI=()
    [[ -f $KV_CONF ]] || return 0
    [[ -r $KV_CONF ]] || kv_fail "cannot read $KV_CONF (make it 0644: the reads run as nobody)"
    while IFS= read -r line || [[ -n $line ]]; do
        n=$((n + 1))
        line="${line%%#*}"
        line="${line//[[:space:]]/}"
        [[ -n $line ]] || continue
        case "$line" in
            pool=*) kv_is_name "${line#pool=}" || kv_fail "kvm-vm.conf line $n: pool name '${line#pool=}' is not valid"
                    KV_POOL="${line#pool=}" ;;
            reserve_disk=*) [[ ${line#reserve_disk=} =~ $KV_RE_BYID ]] || kv_fail "kvm-vm.conf line $n: reserve_disk must be a /dev/disk/by-id name"
                            KV_CONF_DISKS+=("${line#reserve_disk=}") ;;
            reserve_pci=*) a="$(kv_pci_norm "${line#reserve_pci=}")" || kv_fail "kvm-vm.conf line $n: reserve_pci must be a PCI address"
                           KV_CONF_PCI+=("$a") ;;
            *) kv_fail "kvm-vm.conf line $n: unknown setting (pool=, reserve_disk=, reserve_pci=)" ;;
        esac
    done < "$KV_CONF"
}

# kv_pci_of PATH: the PCI address nearest the end of a resolved sysfs path
# (the device behind a block device or a network interface), or nothing.
kv_pci_of() {
    local -a parts
    local i
    IFS=/ read -r -a parts <<< "$1"
    for (( i = ${#parts[@]} - 1; i >= 0; i-- )); do
        if [[ ${parts[$i]} =~ ^[0-9a-f]{4}:[0-9a-f]{2}:[0-9a-f]{2}\.[0-7]$ ]]; then
            echo "${parts[$i]}"
            return 0
        fi
    done
    return 0
}

# --- block devices and the disks in use ------------------------------------------

declare -A BLK_DEV BLK_PATH DEV_BLK BLK_PARENT RES_DISK
BLK_NAMES=()

kv_load_block() {
    local d n p
    BLK_DEV=() BLK_PATH=() DEV_BLK=() BLK_PARENT=() BLK_NAMES=()
    for d in "$KV_SYS"/class/block/*; do
        [[ -e $d ]] || continue
        n="${d##*/}"
        BLK_NAMES+=("$n")
        BLK_DEV[$n]="$(kv_cat "$d/dev")"
        DEV_BLK[${BLK_DEV[$n]}]="$n"
        p="$(readlink -f "$d")"
        BLK_PATH[$n]="$p"
        if [[ -f $d/partition ]]; then
            p="${p%/*}"
            BLK_PARENT[$n]="${p##*/}"
        fi
    done
}

# kv_wholes NAME: the whole disks under a block device: a partition gives its
# disk; a device with slaves (dm, md, bcache) gives the disks under each
# slave; a whole disk gives itself.
kv_wholes() {
    local n="$1" s found=0
    if [[ -n ${BLK_PARENT[$n]:-} ]]; then
        kv_wholes "${BLK_PARENT[$n]}"
        return 0
    fi
    for s in "$KV_SYS/class/block/$n/slaves"/*; do
        [[ -e $s || -L $s ]] || continue
        found=1
        kv_wholes "${s##*/}"
    done
    (( found )) || echo "$n"
    return 0
}

# kv_blk_of_path PATH: the kernel name of a host block device path such as
# /dev/md0, /dev/mapper/vg0-srv or /dev/disk/by-id/ata-X (resolved under
# KVM_VM_ROOT), or nothing.
kv_blk_of_path() {
    local p="$1" r n d
    [[ $p == /dev/* ]] || return 0
    r="$(readlink -f "$KV_ROOT$p" 2> /dev/null)" || r=''
    n="${r##*/}"
    if [[ -n $n && -n ${BLK_DEV[$n]+x} ]]; then
        echo "$n"
        return 0
    fi
    if [[ $p == /dev/mapper/* ]]; then
        for d in "$KV_SYS"/class/block/dm-*; do
            if [[ $(kv_cat "$d/dm/name") == "${p#/dev/mapper/}" ]]; then
                echo "${d##*/}"
                return 0
            fi
        done
    fi
    return 0
}

kv_res_disk() {
    local w="$1" why="$2"
    case " ${RES_DISK[$w]:-} " in *" $why;"*) return 0 ;; esac
    RES_DISK[$w]="${RES_DISK[$w]:+${RES_DISK[$w]} }$why;"
}

# kv_load_reserved_disks: RES_DISK[<whole disk>] = its reasons. Needs
# kv_load_block and kv_conf.
kv_load_reserved_disks() {
    local line mm mp src n w via id h x
    local -a f
    RES_DISK=()
    if [[ -r $KV_PROC/self/mountinfo ]]; then
        while IFS= read -r line || [[ -n $line ]]; do
            read -r -a f <<< "$line"
            mm="${f[2]:-}"
            mp="${f[4]:-}"
            src="${line#* - }"
            src="${src#* }"
            src="${src%% *}"
            n="${DEV_BLK[$mm]:-}"
            if [[ -z $n || $mm == 0:* ]]; then n="$(kv_blk_of_path "$src")"; fi
            [[ -n $n ]] || continue
            while IFS= read -r w; do
                via=''
                [[ $w == "$n" ]] || via=" via $n"
                kv_res_disk "$w" "holds $mp$via"
            done < <(kv_wholes "$n")
        done < "$KV_PROC/self/mountinfo"
    fi
    if [[ -r $KV_PROC/swaps ]]; then
        while IFS= read -r line || [[ -n $line ]]; do
            read -r -a f <<< "$line"
            [[ ${f[0]:-} == /dev/* ]] || continue
            n="$(kv_blk_of_path "${f[0]}")"
            [[ -n $n ]] || continue
            while IFS= read -r w; do
                via=''
                [[ $w == "$n" ]] || via=" via $n"
                kv_res_disk "$w" "holds swap$via"
            done < <(kv_wholes "$n")
        done < "$KV_PROC/swaps"
    fi
    # a disk with a holder (or a partition with one) is in use
    for n in "${BLK_NAMES[@]}"; do
        for h in "$KV_SYS/class/block/$n/holders"/*; do
            [[ -e $h || -L $h ]] || continue
            w="${BLK_PARENT[$n]:-$n}"
            [[ -z ${BLK_PARENT[$w]:-} ]] || continue
            kv_res_disk "$w" "has holder ${h##*/}${BLK_PARENT[$n]:+ on $n}"
        done
    done
    for id in "${KV_CONF_DISKS[@]}"; do
        x="$(readlink -f "$KV_BYID/$id" 2> /dev/null)" || continue
        n="${x##*/}"
        [[ -n ${BLK_DEV[$n]+x} ]] || continue
        while IFS= read -r w; do
            kv_res_disk "$w" "reserve_disk $id in kvm-vm.conf"
        done < <(kv_wholes "$n")
    done
    return 0
}

# kv_disk_reason WHOLE: the reasons, without the trailing separators.
kv_disk_reason() {
    local r="${RES_DISK[$1]:-}"
    r="${r%;}"
    echo "${r//;/,}"
}

# --- network interfaces and the management interfaces -----------------------------

declare -A MGMT_IF HOST_MAC
MGMT_ORDER=()

kv_mgmt_add() {
    local n="$1" why="$2" l
    [[ -z ${MGMT_IF[$n]+x} ]] || return 0
    MGMT_IF[$n]="$why"
    MGMT_ORDER+=("$n")
    for l in "$KV_SYS/class/net/$n/brif"/*; do
        [[ -e $l || -L $l ]] || continue
        kv_mgmt_add "${l##*/}" "port of $n"
    done
    for l in "$KV_SYS/class/net/$n"/lower_*; do
        [[ -e $l || -L $l ]] || continue
        l="${l##*/}"
        kv_mgmt_add "${l#lower_}" "lower device of $n"
    done
    return 0
}

# kv_load_mgmt: MGMT_IF[<interface>] = why it is a management interface:
# a global address, a default route, or below such an interface.
kv_load_mgmt() {
    local out line n a dev fam
    local -a f
    MGMT_IF=() MGMT_ORDER=()
    out="$(ip -o addr show)" || kv_fail "ip addr show failed"
    while IFS= read -r line; do
        [[ $line == *' scope global'* ]] || continue
        read -r -a f <<< "$line"
        n="${f[1]%%@*}"
        a="${f[3]:-}"
        kv_mgmt_add "$n" "address $a"
    done <<< "$out"
    for fam in -4 -6; do
        out="$(ip -o "$fam" route show default 2> /dev/null)" || continue
        while IFS= read -r line; do
            [[ $line =~ [[:space:]]dev[[:space:]]+([^[:space:]]+) ]] || continue
            dev="${BASH_REMATCH[1]}"
            if [[ -n ${MGMT_IF[$dev]+x} ]]; then
                [[ ${MGMT_IF[$dev]} == *'default route'* ]] || MGMT_IF[$dev]+=", default route"
            else
                kv_mgmt_add "$dev" "default route"
            fi
        done <<< "$out"
    done
    return 0
}

# kv_load_host_macs: HOST_MAC[<mac>] = interface, every host interface.
kv_load_host_macs() {
    local out line
    HOST_MAC=()
    out="$(ip -o link show)" || kv_fail "ip link show failed"
    while IFS= read -r line; do
        if [[ $line =~ ^[0-9]+:[[:space:]]+([^[:space:]:@]+).*link/ether[[:space:]]+([0-9A-Fa-f:]{17}) ]]; then
            HOST_MAC[${BASH_REMATCH[2],,}]="${BASH_REMATCH[1]}"
        fi
    done <<< "$out"
}

kv_is_bridge() { [[ -d $KV_SYS/class/net/$1/bridge ]]; }
kv_if_exists() { [[ -e $KV_SYS/class/net/$1 ]]; }
kv_if_mtu() { kv_cat "$KV_SYS/class/net/$1/mtu"; }

# --- PCI ----------------------------------------------------------------------------

declare -A RES_PCI

kv_pci_dir() { echo "$KV_SYS/bus/pci/devices/$1"; }
kv_pci_exists() { [[ -e $KV_SYS/bus/pci/devices/$1 ]]; }
kv_pci_class() { local c; c="$(kv_cat "$(kv_pci_dir "$1")/class")"; c="${c#0x}"; echo "${c:0:4}"; }
kv_pci_vendor() { local c; c="$(kv_cat "$(kv_pci_dir "$1")/vendor")"; echo "${c#0x}"; }
kv_pci_device() { local c; c="$(kv_cat "$(kv_pci_dir "$1")/device")"; echo "${c#0x}"; }
kv_pci_driver() {
    local l
    l="$(kv_pci_dir "$1")/driver"
    if [[ -e $l || -L $l ]]; then l="$(readlink "$l")"; echo "${l##*/}"; fi
    return 0
}
kv_pci_group() {
    local l
    l="$(kv_pci_dir "$1")/iommu_group"
    if [[ -e $l || -L $l ]]; then l="$(readlink "$l")"; echo "${l##*/}"; fi
    return 0
}
kv_group_members() {
    local m
    for m in "$KV_SYS/kernel/iommu_groups/$1/devices"/*; do
        [[ -e $m || -L $m ]] || continue
        echo "${m##*/}"
    done
}
kv_pci_is_bridge() { local c; c="$(kv_pci_class "$1")"; [[ $c == 0600 || $c == 0604 ]]; }

kv_iommu_on() {
    local g
    for g in "$KV_SYS/kernel/iommu_groups"/*; do
        [[ -e $g ]] && return 0
    done
    return 1
}
kv_iommu_count() {
    local g n=0
    for g in "$KV_SYS/kernel/iommu_groups"/*; do
        [[ -e $g ]] && n=$((n + 1))
    done
    echo "$n"
}
kv_kernel() { kv_cat "$KV_PROC/sys/kernel/osrelease"; }
# kv_vfio: how vfio-pci is available (loaded or built in, a module), or nothing
kv_vfio() {
    local k m
    if [[ -d $KV_SYS/module/vfio_pci ]]; then echo "loaded or built in"; return 0; fi
    k="$(kv_kernel)"
    for m in "$KV_ROOT/lib/modules/$k/kernel/drivers/vfio/pci"/vfio-pci.ko*; do
        if [[ -e $m ]]; then echo "module"; return 0; fi
    done
    return 0
}

# kv_load_reserved_pci: RES_PCI[<address>] = why. Needs kv_load_block,
# kv_load_reserved_disks, kv_load_mgmt and kv_conf.
kv_load_reserved_pci() {
    local n p w d a
    RES_PCI=()
    for n in "${MGMT_ORDER[@]}"; do
        d="$KV_SYS/class/net/$n/device"
        [[ -e $d ]] || continue
        p="$(kv_pci_of "$(readlink -f "$d")")"
        [[ -n $p ]] || continue
        [[ -n ${RES_PCI[$p]+x} ]] || RES_PCI[$p]="management interface $n (${MGMT_IF[$n]})"
    done
    for w in "${!RES_DISK[@]}"; do
        p="$(kv_pci_of "${BLK_PATH[$w]:-}")"
        [[ -n $p ]] || continue
        [[ -n ${RES_PCI[$p]+x} ]] || RES_PCI[$p]="controller of disk $w, in use ($(kv_disk_reason "$w"))"
    done
    for d in "$KV_SYS"/bus/pci/devices/*; do
        [[ -e $d ]] || continue
        if [[ $(kv_cat "$d/boot_vga") == 1 ]]; then
            a="${d##*/}"
            [[ -n ${RES_PCI[$a]+x} ]] || RES_PCI[$a]="boot VGA"
        fi
    done
    for a in "${KV_CONF_PCI[@]}"; do
        [[ -n ${RES_PCI[$a]+x} ]] || RES_PCI[$a]="reserve_pci in kvm-vm.conf"
    done
    return 0
}

# kv_load_host: everything the checks need about the host.
kv_load_host() {
    kv_conf
    kv_load_block
    kv_load_reserved_disks
    kv_load_mgmt
    kv_load_host_macs
    kv_load_reserved_pci
}

# --- libvirt --------------------------------------------------------------------

kv_ro() { virsh -r -c "$KV_URI" "$@"; }
kv_rw() { virsh -c "$KV_URI" "$@"; }
kv_need_virsh() {
    command -v virsh > /dev/null 2>&1 || kv_fail "virsh is not installed (Debian package libvirt-clients)"
}

# kv_parse_xml: domain XML (as virsh dumpxml prints it) on stdin -> one
# tab-separated row per fact:
#   domtype T | uuid U | memory MIB | vcpu N | firmware efi|bios | machine M
#   meta SHA256 | disk TYPE DEVICE SOURCE TARGET BUS BOOT
#   nic TYPE MAC SOURCE MODEL MTU LINK BOOT TARGET | hostdev ADDR | watchdog MODEL ACTION
#   serial_log PATH
kv_parse_xml() {
    awk '
    function attr(s, n,   i, m, q) {
        i = index(s, " " n "=")
        if (i == 0) return ""
        m = substr(s, i + length(n) + 2)
        q = substr(m, 1, 1)
        m = substr(m, 2)
        i = index(m, q)
        if (i == 0) return ""
        return substr(m, 1, i - 1)
    }
    function inner(s, tag,   i, m) {
        i = index(s, ">")
        m = substr(s, i + 1)
        i = index(m, "</" tag ">")
        if (i) m = substr(m, 1, i - 1)
        return m
    }
    function pad(s, w) {
        s = tolower(s)
        sub(/^0x/, "", s)
        while (length(s) > w && substr(s, 1, 1) == "0") s = substr(s, 2)
        while (length(s) < w) s = "0" s
        return s
    }
    BEGIN { OFS = "\037"; efi = 0 }
    /<domain[ >]/ && !seen { seen = 1; print "domtype", attr($0, "type") }
    /<uuid>/ { print "uuid", inner($0, "uuid") }
    /<memory[ >]/ && !in_dev {
        u = attr($0, "unit"); v = inner($0, "memory") + 0
        if (u == "" || u == "KiB" || u == "k") v = v / 1024
        else if (u == "GiB" || u == "G") v = v * 1024
        else if (u == "b" || u == "bytes") v = v / 1048576
        print "memory", int(v)
    }
    /<vcpu[ >]/ { print "vcpu", inner($0, "vcpu") }
    /<os[ >]/ { in_os = 1; if (attr($0, "firmware") == "efi") efi = 1 }
    /<\/os>/ { in_os = 0 }
    in_os && /<type / { print "machine", attr($0, "machine") }
    in_os && /<loader / && attr($0, "type") == "pflash" { efi = 1 }
    /urn:ctrl-exec:kvm-vm:1/ && / sha256=/ { print "meta", attr($0, "sha256") }
    /<devices>/ { in_dev = 1 }
    /<\/devices>/ { in_dev = 0 }
    /<disk / { in_disk = 1; dt = attr($0, "type"); dd = attr($0, "device"); src = ""; tgt = ""; bus = ""; boot = ""; next }
    in_disk && /<source / { src = attr($0, "dev"); if (src == "") src = attr($0, "file"); if (src == "" && attr($0, "pool") != "") src = attr($0, "pool") "/" attr($0, "volume") }
    in_disk && /<target / { tgt = attr($0, "dev"); bus = attr($0, "bus") }
    in_disk && /<boot / { boot = attr($0, "order") }
    in_disk && /<\/disk>/ { in_disk = 0; print "disk", dt, dd, src, tgt, bus, boot }
    /<interface / { in_if = 1; it = attr($0, "type"); mac = ""; src = ""; model = ""; mtu = ""; link = ""; boot = ""; tdev = ""; next }
    in_if && /<mac / { mac = tolower(attr($0, "address")) }
    in_if && /<source / { src = attr($0, "bridge"); if (src == "") src = attr($0, "network"); if (src == "") src = attr($0, "dev") }
    in_if && /<model / { model = attr($0, "type") }
    in_if && /<mtu / { mtu = attr($0, "size") }
    in_if && /<link / { link = attr($0, "state") }
    in_if && /<boot / { boot = attr($0, "order") }
    in_if && /<target / { tdev = attr($0, "dev") }
    in_if && /<\/interface>/ { in_if = 0; print "nic", it, mac, src, model, mtu, link, boot, tdev }
    /<hostdev / { in_hd = 1; hok = (attr($0, "mode") == "subsystem" && attr($0, "type") == "pci"); haddr = ""; next }
    in_hd && /<source[ >]/ { in_src = 1 }
    in_hd && in_src && /<address / { haddr = pad(attr($0, "domain"), 4) ":" pad(attr($0, "bus"), 2) ":" pad(attr($0, "slot"), 2) "." pad(attr($0, "function"), 1) }
    in_hd && /<\/source>/ { in_src = 0 }
    in_hd && /<\/hostdev>/ { in_hd = 0; in_src = 0; if (hok) print "hostdev", haddr; else print "hostdev", "other" }
    /<watchdog / { print "watchdog", attr($0, "model"), attr($0, "action") }
    /<serial / { in_ser = 1 }
    in_ser && /<log / { print "serial_log", attr($0, "file") }
    /<\/serial>/ { in_ser = 0 }
    END { print "firmware", (efi ? "efi" : "bios") }
    '
}

GUESTS=()
declare -A G_STATE G_AUTO G_MSAVE G_CFG G_LIVE

# kv_load_guests: GUESTS and, per guest, G_STATE (running, shut off,
# paused, ...), G_AUTO (on|off), G_MSAVE (yes|no), G_CFG (the parsed saved
# definition) and G_LIVE (the parsed running definition, when it runs).
kv_load_guests() {
    local names dom info line xml
    GUESTS=() G_STATE=() G_AUTO=() G_MSAVE=() G_CFG=() G_LIVE=()
    kv_need_virsh
    names="$(kv_ro list --all --name)" || kv_fail "virsh list failed (is libvirtd running?)"
    while IFS= read -r dom; do
        [[ -n $dom ]] || continue
        GUESTS+=("$dom")
        info="$(kv_ro dominfo "$dom")" || kv_fail "virsh dominfo $dom failed"
        G_STATE[$dom]=unknown
        G_AUTO[$dom]=off
        G_MSAVE[$dom]=no
        while IFS= read -r line; do
            case "$line" in
                State:*) line="${line#State:}"; line="${line#"${line%%[![:space:]]*}"}"; G_STATE[$dom]="$line" ;;
                Autostart:*) [[ $line == *enable* ]] && G_AUTO[$dom]=on ;;
                'Managed save:'*) [[ $line == *yes* ]] && G_MSAVE[$dom]=yes ;;
            esac
        done <<< "$info"
        xml="$(kv_ro dumpxml --inactive "$dom")" || kv_fail "virsh dumpxml --inactive $dom failed"
        G_CFG[$dom]="$(kv_parse_xml <<< "$xml")"
        if kv_running "$dom"; then
            xml="$(kv_ro dumpxml "$dom")" || kv_fail "virsh dumpxml $dom failed"
            G_LIVE[$dom]="$(kv_parse_xml <<< "$xml")"
        fi
    done <<< "$names"
    return 0
}

kv_guest_exists() {
    local g
    for g in "${GUESTS[@]}"; do
        [[ $g == "$1" ]] && return 0
    done
    return 1
}
# kv_running DOM: running or paused (anything but shut off and crashed).
kv_running() {
    case "${G_STATE[$1]:-}" in 'shut off'|crashed|unknown|'') return 1 ;; esac
    return 0
}

# kv_rows DOM cfg|live KIND: the parsed rows of one kind, without the kind.
kv_rows() {
    local src
    if [[ $2 == live ]]; then src="${G_LIVE[$1]:-}"; else src="${G_CFG[$1]:-}"; fi
    [[ -n $src ]] || return 0
    awk -F'\037' -v k="$3" '$1 == k { sub(/^[^\037]*\037/, ""); print }' <<< "$src"
}
# kv_row1 DOM cfg|live KIND: the first such row.
kv_row1() {
    local src
    if [[ $2 == live ]]; then src="${G_LIVE[$1]:-}"; else src="${G_CFG[$1]:-}"; fi
    [[ -n $src ]] || return 0
    awk -F'\037' -v k="$3" '$1 == k { sub(/^[^\037]*\037/, ""); print; exit }' <<< "$src"
}

# kv_def_record DOM: the saved definition written as record lines (no
# comment, no format line), to compare with the record.
kv_def_record() {
    local dom="$1" m t dt dd src tgt bus boot it mac model mtu link tdev a b
    echo "name=$dom"
    echo "uuid=$(kv_row1 "$dom" cfg uuid)"
    echo "memory=$(kv_row1 "$dom" cfg memory)"
    echo "vcpus=$(kv_row1 "$dom" cfg vcpu)"
    if [[ $(kv_row1 "$dom" cfg firmware) == efi ]]; then echo "firmware=uefi"; else echo "firmware=bios"; fi
    m="$(kv_row1 "$dom" cfg machine)"
    case "$m" in
        q35|pc-q35-*) m=q35 ;;
        pc|pc-i440fx-*) m=pc ;;
    esac
    echo "machine=$m"
    t="$(kv_row1 "$dom" cfg domtype)"
    case "$t" in kvm) echo "accel=kvm" ;; qemu) echo "accel=tcg" ;; *) echo "accel=$t" ;; esac
    echo "autostart=${G_AUTO[$dom]:-off}"
    while IFS=$'\x1f' read -r a b; do
        [[ -n $a ]] && echo "watchdog=$a,$b"
    done < <(kv_rows "$dom" cfg watchdog)
    while IFS=$'\x1f' read -r dt dd src tgt bus boot; do
        [[ -n $dt$dd ]] || continue
        if [[ $dt == block && $dd == disk && $src == "$KV_BYID_HOST/"* ]]; then
            echo "disk=byid:${src#"$KV_BYID_HOST/"},bus=$bus${boot:+,boot=$boot}"
        else
            echo "disk=$dt:$dd:$src,target=$tgt"
        fi
    done < <(kv_rows "$dom" cfg disk)
    while IFS=$'\x1f' read -r it mac src model mtu link boot tdev; do
        [[ -n $it ]] || continue
        if [[ $it == bridge ]]; then
            echo "nic=$src,mac=$mac,model=$model${mtu:+,mtu=$mtu}${boot:+,boot=$boot}"
        else
            echo "nic=$it:$src,mac=$mac,model=$model"
        fi
    done < <(kv_rows "$dom" cfg nic)
    while IFS= read -r a; do
        [[ -n $a ]] && echo "hostdev=$a"
    done < <(kv_rows "$dom" cfg hostdev)
    return 0
}

# kv_record_state DOM: sets KV_MANAGED (yes|no), KV_RECSTATE (matches,
# differs or none) and KV_DIFFS (the differing lines, "record: X" and
# "definition: X"). A guest is managed when the plugin holds its record and
# its saved definition carries the marker; it matches when the marker's hash
# is the record's and the definition says what the record says.
kv_record_state() {
    local dom="$1" f meta rec def line machine
    local -A in_rec in_def
    KV_MANAGED=no
    KV_RECSTATE=none
    KV_DIFFS=()
    f="$(kv_record_file "$dom")"
    meta="$(kv_row1 "$dom" cfg meta)"
    [[ -f $f ]] || return 0
    [[ -n $meta ]] && KV_MANAGED=yes
    rec="$(grep -Ev '^(#|format=|$)' "$f" || true)"
    def="$(kv_def_record "$dom")"
    while IFS= read -r line; do [[ -n $line ]] && in_rec[$line]=1; done <<< "$rec"
    while IFS= read -r line; do [[ -n $line ]] && in_def[$line]=1; done <<< "$def"
    # q35 carries an iTCO watchdog of its own, which libvirt writes into the
    # definition: it differs only when the record names another one
    machine="$(grep -m1 '^machine=' <<< "$def" || true)"
    if [[ $machine == machine=q35 && -n ${in_def[watchdog=itco,reset]+x} && -z ${in_rec[watchdog=itco,reset]+x} ]]; then
        unset 'in_def[watchdog=itco,reset]'
    fi
    for line in "${!in_rec[@]}"; do
        [[ -n ${in_def[$line]+x} ]] || KV_DIFFS+=("record: $line")
    done
    for line in "${!in_def[@]}"; do
        [[ -n ${in_rec[$line]+x} ]] || KV_DIFFS+=("definition: $line")
    done
    if [[ -z $meta ]]; then
        KV_DIFFS+=("definition: no kvm-vm marker")
    elif [[ $meta != "$(kv_sha < "$f")" ]]; then
        KV_DIFFS+=("definition: marker hash $meta is not the record's")
    fi
    if (( ${#KV_DIFFS[@]} )); then
        KV_RECSTATE=differs
        mapfile -t KV_DIFFS < <(printf '%s\n' "${KV_DIFFS[@]}" | sort)
    else
        KV_RECSTATE=matches
    fi
    return 0
}

# kv_need_managed DOM: the guest exists (exit 4), was defined by kvm-vm and
# its definition matches its record (exit 3).
kv_need_managed() {
    kv_guest_exists "$1" || kv_notfound "guest $1 does not exist"
    kv_record_state "$1"
    [[ $KV_MANAGED == yes ]] || kv_refuse "guest $1 was not defined by kvm-vm"
    if [[ $KV_RECSTATE != matches ]]; then
        local IFS=';'
        local s="${KV_DIFFS[*]}"
        kv_refuse "guest $1's definition differs from its record (${s//;/; }); define it again from the same values or undefine it"
    fi
    return 0
}

# --- what the guests use --------------------------------------------------------

declare -A USED_DISK USED_MAC USED_PCI

kv_used_add() {
    # shellcheck disable=SC2178  # a nameref to the table named by the caller
    local -n tbl="$1"
    local key="$2" who="$3"
    case " ${tbl[$key]:-} " in *" $who "*) return 0 ;; esac
    tbl["$key"]="${tbl[$key]:+${tbl[$key]} }$who"
}

# kv_load_used: USED_DISK[<major:minor>], USED_MAC[<mac>] and USED_PCI[<address>]
# = the guests (saved or running definitions) that use them. Needs
# kv_load_guests and kv_load_block.
kv_load_used() {
    local dom where dt dd src rest n mac a
    USED_DISK=() USED_MAC=() USED_PCI=()
    for dom in "${GUESTS[@]}"; do
        for where in cfg live; do
            while IFS=$'\x1f' read -r dt dd src rest; do
                [[ $dt == block && -n $src ]] || continue
                n="$(kv_blk_of_path "$src")"
                [[ -n $n ]] || continue
                kv_used_add USED_DISK "${BLK_DEV[$n]}" "$dom"
            done < <(kv_rows "$dom" "$where" disk)
            while IFS=$'\x1f' read -r dt mac rest; do
                [[ -n $mac ]] && kv_used_add USED_MAC "$mac" "$dom"
            done < <(kv_rows "$dom" "$where" nic)
            while IFS= read -r a; do
                [[ -n $a && $a != other ]] && kv_used_add USED_PCI "$a" "$dom"
            done < <(kv_rows "$dom" "$where" hostdev)
        done
    done
    return 0
}

# kv_others TABLE KEY SELF: the guests other than SELF in TABLE[KEY].
kv_others() {
    # shellcheck disable=SC2178  # a nameref to the table named by the caller
    local -n tbl="$1"
    local g out=''
    for g in ${tbl[$2]:-}; do
        [[ $g == "$3" ]] || out+="${out:+, }$g"
    done
    echo "$out"
}

# --- the checks of a definition ---------------------------------------------------

kv_meminfo() { awk -v k="$1:" '$1 == k { print $2; exit }' "$KV_PROC/meminfo" 2> /dev/null; }
kv_mem_total_mib() { local k; k="$(kv_meminfo MemTotal)"; echo $(( ${k:-0} / 1024 )); }
kv_cpus() { local n; n="$(grep -c '^processor' "$KV_PROC/cpuinfo" 2> /dev/null)" || n=0; echo "$n"; }
kv_ovmf_ok() { [[ -f $KV_OVMF/OVMF_CODE_4M.fd && -f $KV_OVMF/OVMF_VARS_4M.fd ]]; }

# kv_check_hostdevs SELF ADDR...: the device passthrough rules for the
# addresses a guest would have (the request). Collects missing and reasons.
kv_check_hostdevs() {
    local self="$1" a m g c drv who
    shift
    local -A req
    for a in "$@"; do req[$a]=1; done
    for a in "$@"; do
        kv_pci_exists "$a" || kv_missing "PCI device $a"
    done
    (( ${#KV_MISSING[@]} )) && return 0
    (( $# )) || return 0
    if ! kv_iommu_on; then
        kv_reason "the IOMMU is off ($KV_SYS/kernel/iommu_groups is empty): add intel_iommu=on or amd_iommu=on, and iommu=pt, to the kernel command line"
        return 0
    fi
    [[ -n $(kv_vfio) ]] || kv_reason "vfio-pci is not available (not loaded, not built in, and no module for kernel $(kv_kernel))"
    for a in "$@"; do
        c="$(kv_pci_class "$a")"
        if [[ $c == 0600 || $c == 0604 ]]; then kv_reason "$a is a host or PCI bridge (class $c)"; continue; fi
        [[ -z ${RES_PCI[$a]+x} ]] || kv_reason "$a is reserved: ${RES_PCI[$a]}"
        who="$(kv_others USED_PCI "$a" "$self")"
        [[ -z $who ]] || kv_reason "$a is in the definition of guest $who"
        g="$(kv_pci_group "$a")"
        while IFS= read -r m; do
            [[ -n $m && $m != "$a" ]] || continue
            kv_pci_is_bridge "$m" && continue
            if [[ -z ${req[$m]+x} ]]; then
                drv="$(kv_pci_driver "$m")"
                kv_reason "$a: IOMMU group $g also holds $m (${drv:-no driver}), which is not named: name every function of the group"
            fi
            [[ -z ${RES_PCI[$m]+x} ]] || kv_reason "$a: IOMMU group $g also holds $m, which is reserved: ${RES_PCI[$m]}"
            who="$(kv_others USED_PCI "$m" "$self")"
            [[ -z $who ]] || kv_reason "$a: IOMMU group $g also holds $m, which is in the definition of guest $who"
        done < <(kv_group_members "$g")
    done
    return 0
}

# kv_check_values SELF: every check of the values against the host. Fills
# missing NIC MTUs from their bridge. Collects missing and reasons.
kv_check_values() {
    local self="$1" i n x mm who mt id total cpus key
    local -A seen boots
    total="$(kv_mem_total_mib)"
    cpus="$(kv_cpus)"
    if (( R_MEMORY < 64 || R_MEMORY > total )); then
        kv_reason "memory $R_MEMORY MiB is outside 64 to $total (the host's memory)"
    fi
    if (( R_VCPUS > cpus )); then
        kv_reason "vcpus $R_VCPUS is more than the host's $cpus logical CPUs"
    fi
    if [[ $R_FIRMWARE == uefi ]] && ! kv_ovmf_ok; then
        kv_reason "firmware uefi needs OVMF ($KV_OVMF_HOST/OVMF_CODE_4M.fd and OVMF_VARS_4M.fd): install the Debian package ovmf"
    fi
    if [[ $R_ACCEL == kvm && ! -e $KV_DEVKVM ]]; then
        kv_reason "accel kvm needs /dev/kvm, which this host does not have (no VT-x/AMD-V, or the kvm module is not loaded); accel tcg is for a test bench only"
    fi
    if [[ ${R_WATCHDOG%%,*} == itco && $R_MACHINE == pc ]]; then
        kv_reason "watchdog itco needs machine q35 (it is part of the q35 chipset)"
    fi
    (( ${#D_ID[@]} <= 16 )) || kv_reason "${#D_ID[@]} disks: at most 16"
    (( ${#N_MAC[@]} <= 8 )) || kv_reason "${#N_MAC[@]} NICs: at most 8"
    (( ${#H_ADDR[@]} <= 8 )) || kv_reason "${#H_ADDR[@]} PCI devices: at most 8"
    for x in "${D_BOOT[@]}" "${N_BOOT[@]}"; do
        [[ -n $x ]] || continue
        (( x <= 32 )) || kv_reason "boot order $x is outside 1 to 32"
        [[ -z ${boots[$x]+x} ]] || kv_reason "boot order $x is given twice"
        boots[$x]=1
    done
    # disks
    for i in "${!D_ID[@]}"; do
        id="${D_ID[$i]}"
        [[ -z ${seen[d:$id]+x} ]] || { kv_reason "disk byid:$id is named twice"; continue; }
        seen[d:$id]=1
        if [[ ! -e $KV_BYID/$id ]]; then
            kv_missing "disk $KV_BYID_HOST/$id"
            continue
        fi
        x="$(readlink -f "$KV_BYID/$id")"
        n="${x##*/}"
        if [[ -z ${BLK_DEV[$n]+x} ]]; then
            kv_reason "disk byid:$id ($n) is not a block device the kernel lists"
            continue
        fi
        if [[ -n ${BLK_PARENT[$n]:-} ]]; then
            kv_reason "disk byid:$id is a partition ($n of ${BLK_PARENT[$n]}): name the whole disk"
            continue
        fi
        if [[ $n == dm-* || $n == md* ]]; then
            kv_reason "disk byid:$id is $n, not a whole disk"
            continue
        fi
        [[ -z ${RES_DISK[$n]+x} ]] || kv_reason "disk byid:$id ($n) is in use on the host: $(kv_disk_reason "$n")"
        mm="${BLK_DEV[$n]}"
        [[ -z ${seen[mm:$mm]+x} ]] || kv_reason "disk byid:$id is $n, which is named twice under different names"
        seen[mm:$mm]=1
        who="$(kv_others USED_DISK "$mm" "$self")"
        [[ -z $who ]] || kv_reason "disk byid:$id ($n) is in the definition of guest $who"
    done
    # NICs
    for i in "${!N_MAC[@]}"; do
        x="${N_MAC[$i]}"
        [[ -z ${seen[m:$x]+x} ]] || kv_reason "MAC $x is named twice"
        seen[m:$x]=1
        if (( 16#${x:0:2} & 1 )); then kv_reason "MAC $x is a multicast address"; fi
        [[ $x != 00:00:00:00:00:00 ]] || kv_reason "MAC 00:00:00:00:00:00 is not usable"
        [[ -z ${HOST_MAC[$x]+x} ]] || kv_reason "MAC $x is in use by host interface ${HOST_MAC[$x]}"
        who="$(kv_others USED_MAC "$x" "$self")"
        [[ -z $who ]] || kv_reason "MAC $x is in use by guest $who"
        n="${N_BR[$i]}"
        if ! kv_if_exists "$n"; then
            kv_missing "bridge $n"
            continue
        fi
        if ! kv_is_bridge "$n"; then
            kv_reason "$n is not a bridge"
            continue
        fi
        mt="$(kv_if_mtu "$n")"
        [[ -n ${N_MTU[i]} ]] || N_MTU[i]="$mt"
        if (( N_MTU[i] < 576 || N_MTU[i] > 9216 )); then
            kv_reason "NIC $x: MTU ${N_MTU[$i]} is outside 576 to 9216"
        elif [[ -n $mt ]] && (( N_MTU[i] > mt )); then
            kv_reason "NIC $x: MTU ${N_MTU[$i]} is above the MTU of bridge $n ($mt)"
        fi
    done
    # PCI devices
    for x in "${H_ADDR[@]}"; do
        [[ -z ${seen[h:$x]+x} ]] || kv_reason "PCI device $x is named twice"
        seen[h:$x]=1
    done
    kv_check_hostdevs "$self" "${H_ADDR[@]}"
    return 0
}

# --- the domain XML ---------------------------------------------------------------

kv_x() {
    local s="$1"
    s="${s//&/&amp;}"
    s="${s//</&lt;}"
    s="${s//>/&gt;}"
    s="${s//\'/&apos;}"
    s="${s//\"/&quot;}"
    printf '%s' "$s"
}

# kv_xml SHA: the domain XML of the values, with the record's hash in the marker.
kv_xml() {
    local sha="$1" i bus tgt n_v=0 n_s=0 n_a=0 scsi=0 letters=abcdefghijklmnop d f
    local dtype=kvm
    [[ $R_ACCEL == tcg ]] && dtype=qemu
    echo "<domain type='$dtype'>"
    echo "  <name>$(kv_x "$R_NAME")</name>"
    echo "  <uuid>$(kv_x "$R_UUID")</uuid>"
    echo "  <metadata>"
    echo "    <kv:record xmlns:kv='$KV_NS' sha256='$(kv_x "$sha")'/>"
    echo "  </metadata>"
    echo "  <memory unit='MiB'>$(kv_x "$R_MEMORY")</memory>"
    echo "  <vcpu>$(kv_x "$R_VCPUS")</vcpu>"
    if [[ $R_FIRMWARE == uefi ]]; then
        echo "  <os firmware='efi'>"
        echo "    <type arch='x86_64' machine='$(kv_x "$R_MACHINE")'>hvm</type>"
        echo "    <firmware>"
        echo "      <feature enabled='no' name='secure-boot'/>"
        echo "    </firmware>"
        echo "  </os>"
    else
        echo "  <os>"
        echo "    <type arch='x86_64' machine='$(kv_x "$R_MACHINE")'>hvm</type>"
        echo "  </os>"
    fi
    echo "  <features>"
    echo "    <acpi/>"
    echo "    <apic/>"
    echo "  </features>"
    [[ $R_ACCEL == kvm ]] && echo "  <cpu mode='host-passthrough'/>"
    echo "  <on_poweroff>destroy</on_poweroff>"
    echo "  <on_reboot>restart</on_reboot>"
    echo "  <on_crash>destroy</on_crash>"
    echo "  <devices>"
    for i in "${!D_ID[@]}"; do
        bus="${D_BUS[$i]}"
        case "$bus" in
            virtio) tgt="vd${letters:n_v:1}"; n_v=$((n_v + 1)) ;;
            scsi) tgt="sd${letters:n_s + n_a:1}"; n_s=$((n_s + 1)); scsi=1 ;;
            sata) tgt="sd${letters:n_s + n_a:1}"; n_a=$((n_a + 1)) ;;
        esac
        echo "    <disk type='block' device='disk'>"
        echo "      <driver name='qemu' type='raw' cache='none' io='native' discard='unmap'/>"
        echo "      <source dev='$KV_BYID_HOST/$(kv_x "${D_ID[$i]}")'/>"
        echo "      <target dev='$tgt' bus='$(kv_x "$bus")'/>"
        [[ -n ${D_BOOT[$i]} ]] && echo "      <boot order='$(kv_x "${D_BOOT[$i]}")'/>"
        echo "    </disk>"
    done
    (( scsi )) && echo "    <controller type='scsi' index='0' model='virtio-scsi'/>"
    for i in "${!N_MAC[@]}"; do
        echo "    <interface type='bridge'>"
        echo "      <mac address='$(kv_x "${N_MAC[$i]}")'/>"
        echo "      <source bridge='$(kv_x "${N_BR[$i]}")'/>"
        echo "      <model type='$(kv_x "${N_MODEL[$i]}")'/>"
        echo "      <mtu size='$(kv_x "${N_MTU[$i]}")'/>"
        [[ -n ${N_BOOT[$i]} ]] && echo "      <boot order='$(kv_x "${N_BOOT[$i]}")'/>"
        echo "    </interface>"
    done
    for i in "${!H_ADDR[@]}"; do
        IFS=':.' read -r d b s f <<< "${H_ADDR[$i]}"
        echo "    <hostdev mode='subsystem' type='pci' managed='yes'>"
        echo "      <source>"
        echo "        <address domain='0x$(kv_x "$d")' bus='0x$(kv_x "$b")' slot='0x$(kv_x "$s")' function='0x$(kv_x "$f")'/>"
        echo "      </source>"
        echo "    </hostdev>"
    done
    echo "    <serial type='pty'>"
    echo "      <log file='$KV_LOGDIR_HOST/$(kv_x "$R_NAME")-serial0.log' append='on'/>"
    echo "      <target port='0'/>"
    echo "    </serial>"
    echo "    <console type='pty'>"
    echo "      <target type='serial' port='0'/>"
    echo "    </console>"
    if [[ -n $R_WATCHDOG ]]; then
        echo "    <watchdog model='$(kv_x "${R_WATCHDOG%%,*}")' action='$(kv_x "${R_WATCHDOG#*,}")'/>"
    fi
    echo "    <rng model='virtio'>"
    echo "      <backend model='random'>/dev/urandom</backend>"
    echo "    </rng>"
    echo "  </devices>"
    echo "</domain>"
}

# --- changes ----------------------------------------------------------------------

# kv_lock: an exclusive lock on the plugin's state, so two changes never
# interleave (waits up to 30 s, then exit 1 busy).
kv_lock() {
    mkdir -p "$KV_STATE" 2> /dev/null || kv_fail "cannot create $KV_STATE"
    { exec 9>> "$KV_STATE/lock"; } 2> /dev/null || kv_fail "cannot open $KV_STATE/lock"
    flock -w "${KVM_VM_LOCK_WAIT:-30}" 9 || kv_fail "busy: another kvm-vm change holds $KV_STATE/lock"
}

# kv_state_dirs: the state folders. The records are readable by every local
# user (0755 folder, 0644 files): they hold no secret, and the reads run as
# nobody and compare them with the definitions. tmp/ is root's alone.
kv_state_dirs() {
    mkdir -p "$KV_STATE" 2> /dev/null || kv_fail "cannot create $KV_STATE"
    if [[ ! -d $KV_RECORDS ]]; then
        mkdir -m 755 "$KV_RECORDS" 2> /dev/null || kv_fail "cannot create $KV_RECORDS"
    fi
    if [[ ! -d $KV_TMP ]]; then
        mkdir -m 700 "$KV_TMP" 2> /dev/null || kv_fail "cannot create $KV_TMP"
    fi
}

# kv_record_diff OLD NEW: "- line" for each line only in OLD, "+ line" for
# each line only in NEW (the comment and format lines left out).
kv_record_diff() {
    local line
    local -A o n
    while IFS= read -r line; do [[ -n $line && $line != '#'* ]] && o[$line]=1; done <<< "$1"
    while IFS= read -r line; do [[ -n $line && $line != '#'* ]] && n[$line]=1; done <<< "$2"
    while IFS= read -r line; do
        [[ -n $line && $line != '#'* && -z ${n[$line]+x} ]] && echo "- $line"
    done <<< "$1"
    while IFS= read -r line; do
        [[ -n $line && $line != '#'* && -z ${o[$line]+x} ]] && echo "+ $line"
    done <<< "$2"
    return 0
}

# kv_define_values PREVIEW WHAT: the common path of define, from-record and
# every hardware change. The values are set; runs every check, then prints
# NO CHANGE, the preview (exit 10) or applies: checks, new record, XML,
# virsh define, the record renamed into place (the previous one kept as
# <name>.prev), autostart. Needs kv_load_host, kv_load_guests, kv_load_used.
kv_define_values() {
    local preview="$1" what="$2" g="$R_NAME" exists=0 recf old='' new sha xml
    recf="$(kv_record_file "$g")"
    kv_guest_exists "$g" && exists=1
    if (( exists )); then
        kv_record_state "$g"
        [[ $KV_MANAGED == yes ]] || kv_reason "guest $g was not defined by kvm-vm"
    fi
    if [[ -f $recf ]]; then old="$(< "$recf")"$'\n'; fi
    if [[ -z $R_UUID ]]; then
        R_UUID="$(grep -m1 '^uuid=' <<< "$old" || true)"
        R_UUID="${R_UUID#uuid=}"
        if [[ -z $R_UUID ]] && (( exists )); then R_UUID="$(kv_row1 "$g" cfg uuid)"; fi
        if [[ -z $R_UUID ]]; then
            R_UUID="$(kv_cat "$KV_PROC/sys/kernel/random/uuid")"
            [[ $R_UUID =~ $KV_RE_UUID ]] || kv_fail "could not make a UUID"
        fi
    fi
    kv_check_values "$g"
    if (( ${#KV_MISSING[@]} )); then kv_settle; fi
    new="$(kv_record_text)"$'\n'
    if (( exists )) && [[ $KV_MANAGED == yes && $new == "$old" && $KV_RECSTATE == matches ]]; then
        kv_settle
        echo "NO CHANGE - guest $g already has this definition"
        echo "ok: guest $g unchanged"
        exit 0
    fi
    if (( exists )) && [[ $KV_MANAGED == yes && $KV_RECSTATE == differs && $new != "$old" ]]; then
        local IFS=';'
        local s="${KV_DIFFS[*]}"
        kv_reason "guest $g's definition differs from its record (${s//;/; }): define it again from the record's own values first"
        unset IFS
    fi
    if (( exists )); then
        if kv_running "$g"; then
            kv_reason "guest $g is ${G_STATE[$g]}: shut it down first"
        elif [[ ${G_MSAVE[$g]:-no} == yes ]]; then
            kv_reason "guest $g has a managed-save image: start it and shut it down, or discard the image, first"
        fi
    fi
    kv_settle
    sha="$(printf '%s' "$new" | kv_sha)"
    xml="$(kv_xml "$sha")"
    if [[ $preview == 1 ]]; then
        echo "PREVIEW - nothing changed"
        echo "would $what guest $g"
        echo "record:"
        kv_record_diff "$old" "$new"
        echo "xml:"
        echo "$xml"
        echo "ok: guest $g would be ${what}d"
        exit 10
    fi
    kv_apply "$g" "$new" "$xml" "$exists"
    echo "APPLIED - guest $g ${what}d"
    echo "record:"
    kv_record_diff "$old" "$new"
    echo "ok: guest $g ${what}d; autostart $R_AUTOSTART"
    exit 0
}

# kv_apply NAME RECORD XML EXISTED
kv_apply() {
    local g="$1" rec="$2" xml="$3" existed="$4" recf trec txml prev='' err
    kv_state_dirs
    recf="$(kv_record_file "$g")"
    trec="$KV_TMP/$g.record.$$"
    txml="$KV_TMP/$g.xml.$$"
    printf '%s' "$rec" > "$trec" || kv_fail "cannot write $trec"
    chmod 644 "$trec"
    printf '%s\n' "$xml" > "$txml" || kv_fail "cannot write $txml"
    if [[ $existed == 1 ]]; then
        prev="$KV_TMP/$g.prev.xml.$$"
        if ! kv_rw dumpxml --inactive "$g" > "$prev"; then
            rm -f "$trec" "$txml" "$prev"
            kv_fail "virsh dumpxml --inactive $g failed; nothing changed"
        fi
    fi
    if ! err="$(kv_rw define "$txml" 2>&1)"; then
        rm -f "$trec" "$txml" "$prev"
        kv_fail "virsh define: ${err:-no output} (libvirt keeps the previous definition; the record is unchanged)"
    fi
    if ! { { [[ ! -f $recf ]] || cp -p "$recf" "$recf.prev"; } 2> /dev/null && mv -f "$trec" "$recf" 2> /dev/null; }; then
        rm -f "$trec" "$txml"
        if [[ -n $prev ]]; then
            if kv_rw define "$prev" > /dev/null 2>&1; then
                rm -f "$prev"
                kv_fail "could not write the record $recf; the previous definition was defined again"
            fi
            kv_fail "could not write the record $recf, and defining the previous definition again failed: it is kept in $prev"
        fi
        if kv_rw undefine --nvram "$g" > /dev/null 2>&1; then
            kv_fail "could not write the record $recf; the new guest was undefined again"
        fi
        kv_fail "could not write the record $recf, and undefining the new guest failed"
    fi
    rm -f "$txml" "$prev"
    if [[ $R_AUTOSTART == on ]]; then
        err="$(kv_rw autostart "$g" 2>&1)" || kv_fail "guest $g defined and its record written, but virsh autostart failed: ${err:-no output}"
    else
        err="$(kv_rw autostart --disable "$g" 2>&1)" || kv_fail "guest $g defined and its record written, but virsh autostart --disable failed: ${err:-no output}"
    fi
    return 0
}

# --- output -----------------------------------------------------------------------

# kv_json STRING: a quoted, escaped JSON string.
kv_json() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    s="${s//$'\n'/\\n}"
    s="${s//$'\t'/\\t}"
    s="${s//$'\r'/\\r}"
    s="${s//[[:cntrl:]]/ }"
    printf '"%s"' "$s"
}
# kv_jarr ITEM...: a JSON array of already-encoded items.
kv_jarr() {
    local IFS=,
    printf '[%s]' "$*"
}
# kv_jstrs STRING...: a JSON array of strings.
kv_jstrs() {
    local -a a=()
    local s
    for s in "$@"; do a+=("$(kv_json "$s")"); done
    kv_jarr "${a[@]}"
}
