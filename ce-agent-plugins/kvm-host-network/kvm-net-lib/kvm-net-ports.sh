#!/bin/bash
# shellcheck disable=SC2034  # KP_*/R_* are read by the scripts and the hook that source this
# kvm-net-ports.sh - the VLANs of a bridge port: the record the plugin keeps
# for a guest NIC, and the port's live setting (sourced, never run on its own).
#
# Used by the kvm-host-network scripts (through kvm-net-lib.sh) and by the
# libvirt hook. The hook runs while libvirtd waits for it, so nothing here may
# call virsh or anything else that asks libvirt: it would never be answered.
# Every function returns 0 or 1 (KP_ERR says why) and never exits.
#
# A record is /etc/kvm-host-network/ports.d/<mac>, root's, one per guest NIC:
#   guest=router-01
#   bridge=br-trunk
#   tagged=10,20
#   pvid=201
# It is read as data, never sourced. All four keys are there once each;
# tagged and pvid may be empty. Lines starting with # are comments.
#
# A port's setting is a sorted, space-separated list of tokens: "20" is
# tagged, "201:PU" the untagged id (PVID, sent untagged). A port changed by
# hand can also have "30:P" or "30:U".

KP_ERR=''

# kp_valid_id ID: a VLAN id, 1-4094, no leading zero.
kp_valid_id() { [[ $1 =~ ^[1-9][0-9]{0,3}$ ]] && (( $1 <= 4094 )); }

# kp_sort WORD...: sets KP_LIST, the words sorted by number, once each.
kp_sort() {
    KP_LIST=''
    (( $# )) || return 0
    KP_LIST="$(printf '%s\n' "$@" | sort -t: -k1,1n -u)"
    KP_LIST="${KP_LIST//$'\n'/ }"
}

# kp_split IDS: KP_LIST = the ids of a comma list, sorted; 1 when the list is
# malformed, holds an id out of range or an id twice.
kp_split() {
    local id seen=' '
    local -a ids
    KP_LIST=''
    [[ $1 =~ ^[0-9]+(,[0-9]+)*$ ]] || { KP_ERR="'$1' is not a comma-separated list of VLAN ids"; return 1; }
    IFS=, read -r -a ids <<< "$1"
    for id in "${ids[@]}"; do
        kp_valid_id "$id" || { KP_ERR="VLAN id must be a whole number from 1 to 4094 (got '$id')"; return 1; }
        case "$seen" in *" $id "*) KP_ERR="VLAN id $id is in the list twice"; return 1 ;; esac
        seen+="$id "
    done
    kp_sort "${ids[@]}"
}

# kp_read_record FILE: R_GUEST, R_BRIDGE, R_TAGGED (space-separated), R_PVID.
kp_read_record() {
    local line key val
    local -A got=()
    R_GUEST=''; R_BRIDGE=''; R_TAGGED=''; R_PVID=''
    [[ -f $1 && ! -L $1 ]] || { KP_ERR="not a plain file"; return 1; }
    [[ -O $1 ]] || { KP_ERR="not owned by root"; return 1; }
    [[ -r $1 ]] || { KP_ERR="cannot be read"; return 1; }
    while IFS= read -r line || [[ -n $line ]]; do
        [[ -z $line || $line == '#'* ]] && continue
        [[ $line =~ ^(guest|bridge|tagged|pvid)=([A-Za-z0-9._,-]*)$ ]] || { KP_ERR="a line that is not part of a record"; return 1; }
        key="${BASH_REMATCH[1]}"
        val="${BASH_REMATCH[2]}"
        [[ ! -v "got[$key]" ]] || { KP_ERR="$key is there twice"; return 1; }
        got[$key]="$val"
    done < "$1"
    for key in guest bridge tagged pvid; do
        [[ -v "got[$key]" ]] || { KP_ERR="$key is missing"; return 1; }
    done
    [[ ${got[guest]} =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]] || { KP_ERR="guest is not a guest name"; return 1; }
    [[ ${got[bridge]} =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,14}$ ]] || { KP_ERR="bridge is not an interface name"; return 1; }
    KP_LIST=''
    if [[ -n ${got[tagged]} ]]; then kp_split "${got[tagged]}" || return 1; fi
    if [[ -n ${got[pvid]} ]]; then
        kp_valid_id "${got[pvid]}" || { KP_ERR="pvid is not a VLAN id"; return 1; }
        case " $KP_LIST " in *" ${got[pvid]} "*) KP_ERR="id ${got[pvid]} is both tagged and the PVID"; return 1 ;; esac
    fi
    R_GUEST="${got[guest]}"; R_BRIDGE="${got[bridge]}"; R_TAGGED="$KP_LIST"; R_PVID="${got[pvid]}"
}

# kp_tokens TAGGED PVID: KP_LIST = the setting as tokens.
kp_tokens() {
    # shellcheck disable=SC2086  # TAGGED is a list of ids
    kp_sort $1 ${2:+"$2:PU"}
}

# kp_live DEV: KP_LIVE = the port's setting as tokens ('' when it has none).
kp_live() {
    local out line word flags v from to
    local -a w toks=()
    KP_LIVE=''
    out="$(bridge vlan show dev "$1" 2>&1)" || { KP_ERR="bridge vlan show dev $1: ${out:-no output}"; return 1; }
    while IFS= read -r line; do
        [[ $line == port[[:space:]]* ]] && continue
        read -r -a w <<< "$line"
        (( ${#w[@]} )) || continue
        # the first line of a port starts with its name, the others with blanks
        if [[ $line != [[:space:]]* ]]; then
            [[ ${w[0]} == "$1" ]] || continue
            w=("${w[@]:1}")
        fi
        word="${w[0]:-}"
        [[ $word =~ ^([0-9]+)(-([0-9]+))?$ ]] || continue
        from="${BASH_REMATCH[1]}"
        to="${BASH_REMATCH[3]:-$from}"
        flags=''
        [[ " ${w[*]} " == *" PVID "* ]] && flags+=P
        [[ " ${w[*]} " == *" Untagged "* ]] && flags+=U
        for (( v = from; v <= to; v++ )); do toks+=("$v${flags:+:$flags}"); done
    done <<< "$out"
    kp_sort "${toks[@]}"
    KP_LIVE="$KP_LIST"
}

# kp_close DEV: takes every VLAN off the port; it then carries nothing.
kp_close() {
    local out
    out="$(bridge vlan del dev "$1" vid 1-4094 2>&1)" || { KP_ERR="bridge vlan del dev $1 vid 1-4094: ${out:-no output}"; return 1; }
}

# kp_set DEV TAGGED PVID: the port carries exactly these VLANs afterwards.
# What should not be there goes first, then what is missing is added; a VLAN
# that is already right is not touched, so its traffic does not stop. The
# result is read back. On failure the port is left as far as it got.
kp_set() {
    local want t out
    kp_tokens "$2" "$3"
    want="$KP_LIST"
    kp_live "$1" || return 1
    for t in $KP_LIVE; do
        [[ " $want " == *" $t "* ]] && continue
        out="$(bridge vlan del dev "$1" vid "${t%%:*}" 2>&1)" || { KP_ERR="bridge vlan del dev $1 vid ${t%%:*}: ${out:-no output}"; return 1; }
    done
    for t in $want; do
        [[ " $KP_LIVE " == *" $t "* ]] && continue
        if [[ $t == *:PU ]]; then
            out="$(bridge vlan add dev "$1" vid "${t%%:*}" pvid untagged 2>&1)" || { KP_ERR="bridge vlan add dev $1 vid ${t%%:*} pvid untagged: ${out:-no output}"; return 1; }
        else
            out="$(bridge vlan add dev "$1" vid "$t" 2>&1)" || { KP_ERR="bridge vlan add dev $1 vid $t: ${out:-no output}"; return 1; }
        fi
    done
    kp_live "$1" || return 1
    [[ $KP_LIVE == "$want" ]] || { KP_ERR="$1 has '$KP_LIVE' afterwards, not '$want'"; return 1; }
}
