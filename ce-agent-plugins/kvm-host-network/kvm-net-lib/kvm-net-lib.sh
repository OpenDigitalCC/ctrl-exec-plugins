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
# /etc/network; KVM_NET_DETACH_WAIT=N is how many seconds kvm-net-nic-detach
# waits for a hot-unplug to show (default 3). The tools (ip, ifup, ifdown, virsh, hostname) are found on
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

declare -A L_MAC L_KIND L_MASTER L_PARENT L_VID L_STATE L_ADDR L_GADDR
L_NAMES=()
ROUTES=()

# kn_load_links: fills L_NAMES and the L_* tables from `ip -o -d link show`.
# L_KIND is "bridge", "vlan" or "" (every link has an entry, so [[ -v ]] tells
# whether a name exists).
kn_load_links() {
    local out line name rest parent
    local re_head='^[0-9]+:[[:space:]]+([^[:space:]:]+):[[:space:]]+<[^>]*>(.*)$'
    local re_br='\\[[:space:]]+bridge[[:space:]]'
    local re_vlan='vlan[[:space:]]+protocol[[:space:]]+[^[:space:]]+[[:space:]]+id[[:space:]]+([0-9]+)'
    L_NAMES=(); L_MAC=(); L_KIND=(); L_MASTER=(); L_PARENT=(); L_VID=(); L_STATE=()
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
