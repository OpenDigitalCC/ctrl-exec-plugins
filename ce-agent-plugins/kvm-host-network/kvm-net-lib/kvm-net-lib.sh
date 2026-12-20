#!/bin/bash
# shellcheck disable=SC2034  # KN_ME/KN_USAGE/L_* are read by the sourced library and its callers
# kvm-net-lib.sh - shared helpers of the kvm-host-network scripts (sourced,
# never run on its own; not an agent script).
#
# Reads the host the scripts run on: links, addresses and routes from
# iproute2 (`ip -o`), the ifupdown files, and libvirt guests through virsh
# against qemu:///system. Every function that finds a problem refuses with
# `kn_refuse` (exit 3, message on stderr, nothing changed), `kn_notfound`
# (exit 4, the thing named does not exist) or `kn_fail`.
#
# Test-only environment (leave unset): KVM_NET_ROOT=DIR is a prefix for
# /etc and /run; KVM_NET_DETACH_WAIT=N is how many seconds kvm-net-nic-detach
# waits for a hot-unplug to show (default 3). The tools (ip, bridge, ifup, ifdown, virsh, hostname) are found on
# PATH, so a test puts stubs first.
#
# Needs bash 4.4 or later (associative arrays, ${var,,}).

PATH="${PATH:-/usr/bin:/bin}:/usr/sbin:/sbin"
export PATH

KN_ROOT="${KVM_NET_ROOT:-}"
KN_IFACES="$KN_ROOT/etc/network/interfaces"
KN_IFDIR="$KN_ROOT/etc/network/interfaces.d"
KN_HOST_IFDIR=/etc/network/interfaces.d
KN_URI=qemu:///system
KN_PORTDIR="$KN_ROOT/etc/kvm-host-network/ports.d"
KN_HOST_PORTDIR=/etc/kvm-host-network/ports.d
KN_HOOK="$KN_ROOT/etc/libvirt/hooks/qemu.d/kvm-host-network"
KN_HOST_HOOK=/etc/libvirt/hooks/qemu.d/kvm-host-network

# the VLANs of a port: records and the live setting (shared with the hook)
# shellcheck source=kvm-net-lib/kvm-net-ports.sh
. "$(dirname "${BASH_SOURCE[0]}")/kvm-net-ports.sh"

kn_refuse() { echo "$KN_ME: refused: $*" >&2; exit 3; }
kn_fail() { echo "$KN_ME: failed: $*" >&2; exit 1; }
# kn_notfound: the guest, NIC or file the call names does not exist (exit 4,
# message on stderr, nothing changed). Not a refusal: a caller can tell "no
# such thing" from "the request is not allowed".
kn_notfound() { echo "$KN_ME: not found: $*" >&2; exit 4; }
# kn_pending: the change is not complete yet (exit 5, message on stderr;
# kvm-net-nic-detach only).
kn_pending() { echo "$KN_ME: pending: $*" >&2; exit 5; }
kn_usage() { echo "usage: $KN_USAGE" >&2; exit 2; }

# --- shape checks -----------------------------------------------------------

# A VLAN id: 1-4094, no leading zero.
kn_check_id() {
    if [[ $1 =~ ^[1-9][0-9]{0,3}$ ]] && (( $1 <= 4094 )); then return 0; fi
    kn_refuse "VLAN id must be a whole number from 1 to 4094 (got '$1')"
}
# A network device name: what the kernel accepts (at most 15 characters).
kn_check_ifname() {
    [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,14}$ ]] || kn_refuse "'$1' is not a valid interface name"
}
kn_check_guest() {
    [[ $1 =~ ^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$ ]] || kn_refuse "'$1' is not a valid guest name"
}
# A unicast MAC, six colon-separated hex pairs. Sets KN_MAC (lower case).
kn_check_mac() {
    [[ $1 =~ ^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$ ]] || kn_refuse "'$1' is not a MAC address (aa:bb:cc:dd:ee:ff)"
    KN_MAC="${1,,}"
    local first=$((16#${KN_MAC:0:2}))
    (( first & 1 )) && kn_refuse "MAC $KN_MAC is a multicast address"
    [[ $KN_MAC != 00:00:00:00:00:00 ]] || kn_refuse "MAC 00:00:00:00:00:00 is not usable"
    return 0
}

# --- links, addresses, routes -----------------------------------------------

declare -A L_MAC L_KIND L_MASTER L_PARENT L_VID L_STATE L_ADDR L_GADDR L_FILTER L_DPVID
L_NAMES=()
ROUTES=()

# kn_load_links: fills L_NAMES and the L_* tables from `ip -o -d link show`.
# L_KIND is "bridge", "vlan" or "" (every link has an entry, so [[ -v ]] tells
# whether a name exists). For a bridge, L_FILTER is 1 when VLAN filtering is on
# (0 when off) and L_DPVID the VLAN a new port gets (0: none).
kn_load_links() {
    local out line name rest parent
    local re_head='^[0-9]+:[[:space:]]+([^[:space:]:]+):[[:space:]]+<[^>]*>(.*)$'
    local re_br='\\[[:space:]]+bridge[[:space:]]'
    local re_vlan='vlan[[:space:]]+protocol[[:space:]]+[^[:space:]]+[[:space:]]+id[[:space:]]+([0-9]+)'
    L_NAMES=(); L_MAC=(); L_KIND=(); L_MASTER=(); L_PARENT=(); L_VID=(); L_STATE=(); L_FILTER=(); L_DPVID=()
    out="$(ip -o -d link show)" || kn_fail "ip link show failed"
    while IFS= read -r line; do
        [[ $line =~ $re_head ]] || continue
        name="${BASH_REMATCH[1]}"
        rest="${BASH_REMATCH[2]}"
        parent=''
        if [[ $name == *@* ]]; then
            parent="${name#*@}"
            name="${name%%@*}"
        fi
        L_NAMES+=("$name")
        L_KIND[$name]=''
        L_MAC[$name]=''
        L_MASTER[$name]=''
        L_PARENT[$name]=''
        L_VID[$name]=''
        L_STATE[$name]=''
        if [[ $rest =~ master[[:space:]]+([^[:space:]]+) ]]; then L_MASTER[$name]="${BASH_REMATCH[1]}"; fi
        if [[ $rest =~ state[[:space:]]+([A-Z]+) ]]; then L_STATE[$name]="${BASH_REMATCH[1]}"; fi
        if [[ $rest =~ link/ether[[:space:]]+([0-9A-Fa-f:]{17}) ]]; then L_MAC[$name]="${BASH_REMATCH[1],,}"; fi
        if [[ $rest =~ $re_vlan ]]; then
            L_KIND[$name]=vlan
            L_VID[$name]="${BASH_REMATCH[1]}"
            L_PARENT[$name]="$parent"
        elif [[ $rest =~ $re_br ]]; then
            L_KIND[$name]=bridge
            L_FILTER[$name]=0
            L_DPVID[$name]=1
            if [[ $rest =~ vlan_filtering[[:space:]]+1([^0-9]|$) ]]; then L_FILTER[$name]=1; fi
            if [[ $rest =~ vlan_default_pvid[[:space:]]+([0-9]+) ]]; then L_DPVID[$name]="${BASH_REMATCH[1]}"; fi
        fi
    done <<< "$out"
}

kn_link_exists() { [[ -v "L_KIND[$1]" ]]; }

# kn_load_addrs: L_ADDR[<name>] = space-separated addresses with prefix (all
# of them); L_GADDR[<name>] = the same without the scope-link ones (the
# kernel's own fe80::/10 and 169.254/16 addresses, which every bridge on an
# IPv6 host carries and nobody configured).
kn_load_addrs() {
    local out line name addr re='^[0-9]+:[[:space:]]+([^[:space:]]+)[[:space:]]+inet6?[[:space:]]+([^[:space:]]+)'
    local re_link='[[:space:]]scope[[:space:]]+link([[:space:]]|$)'
    L_ADDR=(); L_GADDR=()
    out="$(ip -o addr show)" || kn_fail "ip addr show failed"
    while IFS= read -r line; do
        [[ $line =~ $re ]] || continue
        name="${BASH_REMATCH[1]%%@*}"
        addr="${BASH_REMATCH[2]}"
        L_ADDR[$name]="${L_ADDR[$name]:+${L_ADDR[$name]} }$addr"
        [[ $line =~ $re_link ]] && continue
        L_GADDR[$name]="${L_GADDR[$name]:+${L_GADDR[$name]} }$addr"
    done <<< "$out"
}

# kn_load_routes: ROUTES = lines "dst|via|dev|src|metric|proto". The delimiter
# is a pipe, not a tab: a tab is IFS whitespace, so `read` would merge the
# empty fields of a route without a gateway and shift every later field. Read
# with IFS='|'.
kn_load_routes() {
    local fam out line tok dst via dev src metric proto
    local -a t
    ROUTES=()
    for fam in -4 -6; do
        out="$(ip -o "$fam" route show 2> /dev/null)" || continue
        while IFS= read -r line; do
            [[ -n $line ]] || continue
            read -r -a t <<< "$line"
            dst="${t[0]}"; via=''; dev=''; src=''; metric=''; proto=''
            local i=1
            while (( i < ${#t[@]} )); do
                tok="${t[$i]}"
                case "$tok" in
                    via) via="${t[$((i + 1))]:-}"; i=$((i + 1)) ;;
                    dev) dev="${t[$((i + 1))]:-}"; i=$((i + 1)) ;;
                    src) src="${t[$((i + 1))]:-}"; i=$((i + 1)) ;;
                    metric) metric="${t[$((i + 1))]:-}"; i=$((i + 1)) ;;
                    proto) proto="${t[$((i + 1))]:-}"; i=$((i + 1)) ;;
                esac
                i=$((i + 1))
            done
            ROUTES+=("$dst|$via|$dev|$src|$metric|$proto")
        done <<< "$out"
    done
}

# --- ifupdown files ---------------------------------------------------------

# kn_ifiles: the ifupdown files that exist, one path per line (under the test
# root when KVM_NET_ROOT is set).
kn_ifiles() {
    local f
    [[ -f $KN_IFACES ]] && echo "$KN_IFACES"
    if [[ -d $KN_IFDIR ]]; then
        for f in "$KN_IFDIR"/*; do
            [[ -f $f ]] && echo "$f"
        done
    fi
    return 0
}

# kn_defines NAME: true when any ifupdown file has an `iface NAME` stanza.
kn_defines() {
    local f
    while IFS= read -r f; do
        grep -Eq "^[[:space:]]*iface[[:space:]]+$1([[:space:]]|\$)" "$f" && return 0
    done < <(kn_ifiles)
    return 1
}

# kn_read_ifile FILE: RED_CONTENT = the file with the value of every
# credential-like option replaced by <redacted>; RED_NAMES = the option names
# left out. An option is credential-like when its name (lower case, _ as -)
# contains ssid, psk, pass, secret, key, wep, token or eap; the command hooks
# (up, pre-up, ...) are never treated as options of that kind.
kn_read_ifile() {
    local line indent opt n val
    local re='^([[:space:]]*)([A-Za-z][A-Za-z0-9_-]*)([[:space:]]+[^[:space:]].*)?$'
    local sens='(ssid|psk|pass|secret|key|wep|token|eap)'
    RED_CONTENT=''
    RED_NAMES=()
    while IFS= read -r line || [[ -n $line ]]; do
        if [[ $line =~ $re ]]; then
            indent="${BASH_REMATCH[1]}"
            opt="${BASH_REMATCH[2]}"
            val="${BASH_REMATCH[3]}"
            n="${opt,,}"
            n="${n//_/-}"
            case "$n" in
                up|pre-up|post-up|down|pre-down|post-down) ;;
                *)
                    if [[ -n $val && $n =~ $sens ]]; then
                        line="$indent$opt <redacted>"
                        case " ${RED_NAMES[*]:-} " in
                            *" $n "*) ;;
                            *) RED_NAMES+=("$n") ;;
                        esac
                    fi ;;
            esac
        fi
        RED_CONTENT+="$line"$'\n'
    done < "$1"
}

# --- libvirt ----------------------------------------------------------------

kn_virsh() { virsh -c "$KN_URI" "$@"; }

GUESTS=()
declare -A G_STATE
NICS=()   # "guest<TAB>where<TAB>iface<TAB>type<TAB>source<TAB>model<TAB>mac"

# kn_load_guests: GUESTS, G_STATE and NICS (a NIC appears once for its saved
# definition, where=config, and once for the running guest, where=live).
kn_load_guests() {
    local names dom state out line live
    GUESTS=(); G_STATE=(); NICS=()
    command -v virsh > /dev/null 2>&1 || kn_fail "virsh is not installed (libvirt-clients)"
    names="$(kn_virsh list --all --name)" || kn_fail "virsh list failed (is libvirtd running?)"
    while IFS= read -r dom; do
        [[ -n $dom ]] || continue
        GUESTS+=("$dom")
        state="$(kn_virsh domstate "$dom" 2> /dev/null)" || state=unknown
        state="${state//[$'\r\n']/}"
        G_STATE[$dom]="$state"
        live=1
        case "$state" in 'shut off'|crashed|unknown) live=0 ;; esac
        if out="$(kn_virsh domiflist --inactive "$dom" 2> /dev/null)"; then
            while IFS= read -r line; do
                [[ -n $line ]] && NICS+=("$dom"$'\t'config$'\t'"$line")
            done < <(kn_parse_domiflist <<< "$out")
        elif (( live == 0 )); then
            kn_fail "virsh domiflist $dom failed"
        fi
        if (( live )); then
            out="$(kn_virsh domiflist "$dom")" || kn_fail "virsh domiflist $dom failed"
            while IFS= read -r line; do
                [[ -n $line ]] && NICS+=("$dom"$'\t'live$'\t'"$line")
            done < <(kn_parse_domiflist <<< "$out")
        fi
    done <<< "$names"
}

# kn_parse_domiflist: virsh domiflist table on stdin -> tab-separated
# iface type source model mac (MAC in lower case).
kn_parse_domiflist() {
    awk 'NR > 2 && NF >= 5 { printf "%s\t%s\t%s\t%s\t%s\n", $1, $2, $3, $4, tolower($5) }'
}

kn_guest_exists() {
    local g
    for g in "${GUESTS[@]:-}"; do
        [[ $g == "$1" ]] && return 0
    done
    return 1
}

# kn_guest_live DOM: true when the guest is running (or paused...), so the
# running definition can be changed with --live.
kn_guest_live() {
    case "${G_STATE[$1]:-}" in 'shut off'|crashed|unknown|'') return 1 ;; esac
    return 0
}

# kn_json STRING: a quoted, escaped JSON string.
kn_json() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    s="${s//$'\n'/\\n}"
    s="${s//$'\t'/\\t}"
    s="${s//$'\r'/\\r}"
    s="${s//[[:cntrl:]]/ }"
    printf '"%s"' "$s"
}
# kn_arr ITEM...: a JSON array of already-encoded items.
kn_arr() {
    local IFS=,
    printf '[%s]' "$*"
}

# kn_bridge_users BRIDGE: prints one line per guest NIC row (saved or running)
# whose source is BRIDGE, or whose libvirt network is bridged on BRIDGE:
# "guest<TAB>where<TAB>mac<TAB>via". Needs kn_load_guests. A NIC in both the
# saved definition and the running guest has two rows.
kn_bridge_users() {
    local row dom where iface type src model mac nets net nxml
    local -a f
    local -A netbr
    nets="$(kn_virsh net-list --all --name 2> /dev/null)" || nets=''
    while IFS= read -r net; do
        [[ -n $net ]] || continue
        nxml="$(kn_virsh net-dumpxml "$net" 2> /dev/null)" || continue
        if [[ $nxml =~ \<bridge[[:space:]]+name=[\'\"]([^\'\"]+)[\'\"] ]]; then
            netbr[$net]="${BASH_REMATCH[1]}"
        fi
    done <<< "$nets"
    for row in "${NICS[@]:-}"; do
        [[ -n $row ]] || continue
        IFS=$'\t' read -r -a f <<< "$row"
        dom="${f[0]}"; where="${f[1]}"; iface="${f[2]}"; type="${f[3]}"; src="${f[4]}"; model="${f[5]}"; mac="${f[6]}"
        if [[ $type == bridge && $src == "$1" ]]; then
            printf '%s\t%s\t%s\t%s\n' "$dom" "$where" "$mac" "bridge $1"
        elif [[ $type == network && ${netbr[$src]:-} == "$1" ]]; then
            printf '%s\t%s\t%s\t%s\n' "$dom" "$where" "$mac" "libvirt network $src"
        fi
    done
}

# --- VLANs on a trunk bridge -------------------------------------------------

# kn_ids IDS: KN_IDS = the ids of a comma list, sorted, space-separated.
kn_ids() {
    kp_split "$1" || kn_refuse "$KP_ERR"
    KN_IDS="$KP_LIST"
}

# kn_need_hook: refuses when the libvirt hook is not installed: the VLANs of a
# guest NIC would then be gone at the guest's next start.
kn_need_hook() {
    [[ -f $KN_HOOK && -x $KN_HOOK ]] || kn_refuse "the libvirt hook $KN_HOST_HOOK is not installed, so a guest NIC would lose its VLANs at the next guest start: run install.sh of this plugin, then restart libvirtd"
}
kn_need_bridge_tool() {
    command -v bridge > /dev/null 2>&1 || kn_fail "bridge is not installed (iproute2)"
}

# kn_lock: one change at a time to trunk files and records (held to the end of
# the script; a change reads, then writes).
kn_lock() {
    local lockfile="$KN_ROOT/run/kvm-host-network.lock"
    { exec 9> "$lockfile"; } 2> /dev/null || kn_fail "cannot open ${lockfile#"$KN_ROOT"}"
    flock -w 30 9 || kn_fail "another change of this plugin is still running"
}

# kn_write FILE CONTENT: writes FILE in one step, mode 644; 1 on failure.
kn_write() {
    local tmp="${1%/*}/.${1##*/}.new.$$"
    if { printf '%s' "$2" > "$tmp"; } 2> /dev/null && chmod 644 "$tmp" && mv -f "$tmp" "$1"; then return 0; fi
    rm -f "$tmp"
    return 1
}

# kn_trunk_text BRIDGE NIC IDS: the ifupdown file of a trunk bridge. Filtering
# is on, and a new port's VLAN is none, before the NIC joins.
kn_trunk_text() {
    local v
    echo "iface $1 inet manual"
    echo "        pre-up ip link add name $1 type bridge || true"
    echo "        pre-up ip link set dev $1 type bridge vlan_filtering 1 vlan_default_pvid 0 stp_state 0 forward_delay 0"
    echo "        pre-up ip link set dev $2 master $1"
    for v in $3; do echo "        pre-up bridge vlan add dev $2 vid $v"; done
    echo "        pre-up ip link set dev $2 up"
    echo "        up ip link set dev $1 up"
    echo "        down ip link set dev $1 down"
    echo "        post-down ip link del dev $1 || true"
    echo
    echo "auto $1"
}

# kn_read_trunk BRIDGE: TR_NIC and TR_IDS from the bridge's file; 1 unless the
# file is exactly what kn_trunk_text writes.
kn_read_trunk() {
    local path="$KN_IFDIR/$1" line
    local re_nic='^ +pre-up ip link set dev ([A-Za-z0-9][A-Za-z0-9._-]*) master '
    local re_vid='^ +pre-up bridge vlan add dev [^ ]+ vid ([0-9]+)$'
    local -a ids=()
    TR_NIC=''; TR_IDS=''
    [[ -f $path && ! -L $path ]] || return 1
    while IFS= read -r line; do
        if [[ $line =~ $re_nic ]]; then
            TR_NIC="${BASH_REMATCH[1]}"
        elif [[ $line =~ $re_vid ]]; then
            ids+=("${BASH_REMATCH[1]}")
            kp_valid_id "${ids[-1]}" || return 1
        fi
    done < "$path"
    [[ -n $TR_NIC ]] && (( ${#ids[@]} )) || return 1
    kp_sort "${ids[@]}"
    TR_IDS="$KP_LIST"
    [[ "$(cat "$path")" == "$(kn_trunk_text "$1" "$TR_NIC" "$TR_IDS")" ]]
}

# kn_vlan_dev NIC ID: KN_VDEV = the VLAN device with that id on NIC ('' if
# none): one that exists, or one an ifupdown file would make there.
kn_vlan_dev() {
    local n f line re
    KN_VDEV=''
    for n in "${L_NAMES[@]}"; do
        [[ ${L_KIND[$n]} == vlan && ${L_PARENT[$n]} == "$1" && ${L_VID[$n]} == "$2" ]] && { KN_VDEV="$n"; return 0; }
    done
    re="^[^#]*ip link add link ${1//./[.]} name ([^[:space:]]+) type vlan id $2([^0-9]|\$)"
    while IFS= read -r f; do
        while IFS= read -r line || [[ -n $line ]]; do
            [[ $line =~ $re ]] && { KN_VDEV="${BASH_REMATCH[1]}"; return 0; }
        done < "$f"
    done < <(kn_ifiles)
    return 0
}
kn_no_vlan_dev() {
    kn_vlan_dev "$1" "$2"
    [[ -z $KN_VDEV ]] || kn_refuse "VLAN $2 has the VLAN device $KN_VDEV on $1, which takes its frames before a bridge does"
}

# kn_filtering_bridge BRIDGE: refuses unless it is a bridge with VLAN
# filtering on whose new ports carry nothing.
kn_filtering_bridge() {
    kn_link_exists "$1" || kn_notfound "bridge $1 does not exist"
    [[ ${L_KIND[$1]} == bridge ]] || kn_refuse "$1 is not a bridge"
    (( ${L_FILTER[$1]} )) || kn_refuse "$1 is a plain bridge, without VLAN filtering"
    [[ ${L_DPVID[$1]} == 0 ]] || kn_refuse "$1 gives every new port VLAN ${L_DPVID[$1]} (vlan_default_pvid); a NIC must carry nothing until its VLANs are set"
}

# kn_record_text GUEST BRIDGE TAGGED PVID
kn_record_text() {
    echo "# kvm-host-network: the VLANs of this guest NIC; change them with kvm-net-vlan-add and kvm-net-vlan-remove"
    echo "guest=$1"
    echo "bridge=$2"
    echo "tagged=${3// /,}"
    echo "pvid=$4"
}

# kn_save_record MAC: KN_OLD_RECORD = its text now, KN_HAD_RECORD 1 or 0, for
# kn_restore_record.
kn_save_record() {
    KN_HAD_RECORD=0; KN_OLD_RECORD=''
    if [[ -e $KN_PORTDIR/$1 || -L $KN_PORTDIR/$1 ]]; then
        [[ -f $KN_PORTDIR/$1 && ! -L $KN_PORTDIR/$1 ]] || kn_refuse "$KN_HOST_PORTDIR/$1 is not a plain file"
        KN_HAD_RECORD=1
        KN_OLD_RECORD="$(cat "$KN_PORTDIR/$1")"$'\n'
    fi
}
kn_del_record() { rm -f "${KN_PORTDIR:?}/${1:?}"; }
kn_restore_record() {
    if (( KN_HAD_RECORD )); then kn_write "$KN_PORTDIR/$1" "$KN_OLD_RECORD"; else kn_del_record "$1"; fi
}
# kn_put_record MAC GUEST BRIDGE TAGGED PVID: writes the record, or deletes it
# when no VLAN is left (no record and an empty one mean the same).
kn_put_record() {
    if [[ -z $4 && -z $5 ]]; then kn_del_record "$1"; return; fi
    ( umask 022; mkdir -p "$KN_PORTDIR" ) 2> /dev/null || return 1
    kn_write "$KN_PORTDIR/$1" "$(kn_record_text "$2" "$3" "$4" "$5")"$'\n'
}

# kn_load_records: REC_MACS, and RC_GUEST, RC_BRIDGE, RC_TAGGED, RC_PVID by
# MAC; REC_BAD = "file<TAB>why" for each file that is not a valid record.
declare -A RC_GUEST RC_BRIDGE RC_TAGGED RC_PVID
REC_MACS=()
REC_BAD=()
kn_load_records() {
    local f mac
    REC_MACS=(); REC_BAD=(); RC_GUEST=(); RC_BRIDGE=(); RC_TAGGED=(); RC_PVID=()
    [[ -d $KN_PORTDIR ]] || return 0
    for f in "$KN_PORTDIR"/*; do
        [[ -e $f || -L $f ]] || continue
        mac="${f##*/}"
        if [[ ! $mac =~ ^([0-9a-f]{2}:){5}[0-9a-f]{2}$ ]]; then
            REC_BAD+=("$KN_HOST_PORTDIR/$mac"$'\t'"the file name is not a MAC address")
        elif kp_read_record "$f"; then
            REC_MACS+=("$mac")
            RC_GUEST[$mac]="$R_GUEST"; RC_BRIDGE[$mac]="$R_BRIDGE"; RC_TAGGED[$mac]="$R_TAGGED"; RC_PVID[$mac]="$R_PVID"
        else
            REC_BAD+=("$KN_HOST_PORTDIR/$mac"$'\t'"$KP_ERR")
        fi
    done
    return 0
}

# kn_live_dev GUEST MAC: KN_DEV = the host device of the running guest's NIC
# ('' when it is not live).
kn_live_dev() {
    local row
    local -a f
    KN_DEV=''
    for row in "${NICS[@]:-}"; do
        [[ -n $row ]] || continue
        IFS=$'\t' read -r -a f <<< "$row"
        [[ ${f[0]} == "$1" && ${f[1]} == live && ${f[6]} == "$2" && ${f[2]} != - ]] && KN_DEV="${f[2]}"
    done
    return 0
}

# kn_describe TAGGED PVID: "tagged 10,20, untagged 201" for messages.
kn_describe() {
    local s=''
    [[ -n $1 ]] && s="tagged ${1// /,}"
    [[ -n $2 ]] && s+="${s:+, }untagged $2"
    echo "${s:-no VLAN}"
}

# kn_not_on_trunk BRIDGE IDS: a note line for the ids the bridge's trunk NIC
# does not carry; nothing when it carries them all.
kn_not_on_trunk() {
    local v miss=''
    kn_read_trunk "$1" || return 0
    for v in $2; do
        [[ " $TR_IDS " == *" $v "* ]] || miss+="${miss:+,}$v"
    done
    [[ -z $miss ]] || echo "note: the trunk NIC $TR_NIC does not carry VLAN $miss: it only joins guests on $1"
}

# kn_guest_list: lines of kn_bridge_users on stdin -> KN_USERS ("guest G, MAC M
# (config and live, bridge B); ...") and KN_NUSERS; a NIC in the saved
# definition and in the running guest is one NIC.
kn_guest_list() {
    local dom where mac via k
    local -a keys=()
    local -A u_where=() u_via=()
    KN_USERS=''
    while IFS=$'\t' read -r dom where mac via; do
        [[ -n $dom ]] || continue
        k="$dom"$'\t'"$mac"
        if [[ -v "u_where[$k]" ]]; then
            u_where[$k]+=" and $where"
        else
            keys+=("$k")
            u_where[$k]="$where"
            u_via[$k]="$via"
        fi
    done
    KN_NUSERS=${#keys[@]}
    for k in "${keys[@]}"; do
        KN_USERS+="${KN_USERS:+; }guest ${k%%$'\t'*}, MAC ${k#*$'\t'} (${u_where[$k]}, ${u_via[$k]})"
    done
}

# kn_dev_nic DEV: DN_GUEST and DN_MAC of the running guest NIC on host device
# DEV ('' when it is not a guest's). Needs kn_load_guests.
kn_dev_nic() {
    local row
    local -a f
    DN_GUEST=''; DN_MAC=''
    for row in "${NICS[@]:-}"; do
        [[ -n $row ]] || continue
        IFS=$'\t' read -r -a f <<< "$row"
        [[ ${f[1]} == live && ${f[2]} == "$1" ]] && { DN_GUEST="${f[0]}"; DN_MAC="${f[6]}"; }
    done
    return 0
}

# kn_find_guest_nic BRIDGE MAC: GN_GUEST = the guest with that NIC on BRIDGE
# ('' if none), GN_DEV = its host device when it is live and a port of BRIDGE.
kn_find_guest_nic() {
    local dom mac
    GN_GUEST=''; GN_DEV=''
    while IFS=$'\t' read -r dom _ mac _; do
        [[ $mac == "$2" ]] || continue
        [[ -z $GN_GUEST || $GN_GUEST == "$dom" ]] || kn_refuse "guests $GN_GUEST and $dom both have a NIC with MAC $2 on $1"
        GN_GUEST="$dom"
    done < <(kn_bridge_users "$1")
    [[ -n $GN_GUEST ]] || return 0
    kn_live_dev "$GN_GUEST" "$2"
    [[ -n $KN_DEV && ${L_MASTER[$KN_DEV]:-} == "$1" ]] && GN_DEV="$KN_DEV"
    return 0
}

# kn_change_guest_nic MAC GUEST BRIDGE TAGGED PVID DEV: writes the record, then
# sets the running port DEV ('' when there is none). On failure both are put
# back as they were and the script fails. Sets KN_WHERE for the report. Needs
# kn_save_record MAC before it.
kn_change_guest_nic() {
    local why was='' back
    if [[ -n $6 ]]; then
        kp_live "$6" || kn_fail "$KP_ERR (nothing changed)"
        was="$KP_LIVE"
    fi
    kn_put_record "$1" "$2" "$3" "$4" "$5" || kn_fail "could not change $KN_HOST_PORTDIR/$1 (nothing changed)"
    KN_WHERE="its record; the guest's NIC is not running, it is set at the guest's next start"
    [[ -n $6 ]] || return 0
    KN_WHERE="running port $6 and its record"
    kp_set "$6" "$4" "$5" && return 0
    why="$KP_ERR"
    back="the record and the port were put back"
    kn_restore_record "$1" || back="the record could not be put back"
    kn_put_port_back "$6" "$was" || back+="; the port could not be put back and was closed"
    kn_fail "$why ($back)"
}

# kn_put_port_back DEV TOKENS: the setting the port had; closes it when that
# cannot be done.
kn_put_port_back() {
    local t tagged='' pvid=''
    for t in $2; do
        case "$t" in *:PU) pvid="${t%%:*}" ;; *:*) ;; *) tagged+="${tagged:+ }$t" ;; esac
    done
    kp_set "$1" "$tagged" "$pvid" && return 0
    kp_close "$1" || true
    return 1
}
