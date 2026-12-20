#!/bin/bash
# shellcheck disable=SC2034  # KN_ME/KN_USAGE/L_* are read by the sourced library and its callers
# kvm-net-vlan-remove - take one VLAN off a port of a trunk bridge.
#
#   kvm-net-vlan-remove.sh [--preview] [--untagged] <bridge> <port> <vlan-id>
#
# <port> is the trunk NIC's name, or a guest NIC's MAC. Without --untagged the
# id is one the port carries tagged, with it the port's untagged VLAN (PVID).
# The running port and the file or record are changed together, as
# kvm-net-vlan-add does; the first is put back when the second fails. A guest
# NIC whose last VLAN goes carries nothing, and its record is deleted. A record
# whose guest or NIC is gone can be cleared this way too.
#
# Not found (nothing changed, exit 4): the bridge; a NIC that is not the trunk
# NIC of the bridge; a MAC without a record for the bridge; an id the port does
# not carry that way.
# Refused (nothing changed, exit 3): an id outside 1-4094; on the trunk NIC:
# --untagged, its last id (kvm-net-trunk-remove removes the bridge), an id that
# a VLAN device with an address on top of the bridge uses (the host may be
# reached over it), an id that guest NICs on the bridge still use (named).
# --preview runs every check and prints the change.
#
# Needs root. Exit: 0 done (or previewed), 1 failed, 2 usage, 3 refused,
# 4 the bridge, the port or the id on it is not found.
set -euo pipefail
exec 0< /dev/null
KN_ME=kvm-net-vlan-remove
KN_USAGE="kvm-net-vlan-remove.sh [--preview] [--untagged] <bridge> <port> <vlan-id>"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-net-lib/kvm-net-lib.sh
. "$HERE/kvm-net-lib/kvm-net-lib.sh"

preview=0
untagged=0
while [[ ${1:-} == --* ]]; do
    case "$1" in
        --preview) preview=1 ;;
        --untagged) untagged=1 ;;
        *) kn_usage ;;
    esac
    shift
done
(( $# == 3 )) || kn_usage
br="$1"
port="$2"
id="$3"
kn_check_ifname "$br"
is_mac=0
if [[ $port == *:* ]]; then kn_check_mac "$port"; port="$KN_MAC"; is_mac=1; else kn_check_ifname "$port"; fi
kn_check_id "$id"
(( is_mac || ! untagged )) || kn_refuse "the trunk NIC carries tagged VLANs only: --untagged is for a guest NIC's MAC"
(( preview )) || kn_lock
kn_load_links
kn_filtering_bridge "$br"
kn_need_bridge_tool
kn_load_guests

if (( ! is_mac )); then
    # --- the trunk NIC: its file and the running port
    file="$KN_IFDIR/$br"
    hostfile="$KN_HOST_IFDIR/$br"
    kn_read_trunk "$br" || kn_refuse "$hostfile is not a trunk bridge file of this plugin"
    [[ $port == "$TR_NIC" ]] || kn_notfound "$port is not the trunk NIC of $br (that is $TR_NIC)"
    [[ ${L_MASTER[$port]:-} == "$br" ]] || kn_refuse "$port is not a port of $br at the moment"
    [[ " $TR_IDS " == *" $id "* ]] || kn_notfound "$port does not carry VLAN $id on $br"
    [[ $TR_IDS != "$id" ]] || kn_refuse "VLAN $id is the last one on $port: kvm-net-trunk-remove removes the bridge"
    # the host itself, on a VLAN device on top of the bridge
    kn_load_addrs
    for n in "${L_NAMES[@]}"; do
        if [[ ${L_KIND[$n]} == vlan && ${L_PARENT[$n]} == "$br" && ${L_VID[$n]} == "$id" && -n ${L_GADDR[$n]:-} ]]; then
            kn_refuse "the host has an address on VLAN $id (${L_GADDR[$n]} on $n): it may be reached over it"
        fi
    done
    # guest NICs: by record, and by what the other ports carry now
    kn_load_records
    list=''
    for mac in "${REC_MACS[@]}"; do
        [[ ${RC_BRIDGE[$mac]} == "$br" && " ${RC_TAGGED[$mac]} ${RC_PVID[$mac]} " == *" $id "* ]] || continue
        list+="${list:+; }guest ${RC_GUEST[$mac]}, MAC $mac"
    done
    for n in "${L_NAMES[@]}"; do
        [[ ${L_MASTER[$n]} == "$br" && $n != "$port" ]] || continue
        kp_live "$n" || kn_fail "$KP_ERR"
        for t in $KP_LIVE; do
            [[ ${t%%:*} == "$id" ]] || continue
            kn_dev_nic "$n"
            if [[ -z $DN_MAC ]]; then
                list+="${list:+; }port $n"
            elif [[ "$list;" != *"MAC $DN_MAC;"* ]]; then
                list+="${list:+; }guest $DN_GUEST, MAC $DN_MAC"
            fi
        done
    done
    [[ -z $list ]] || kn_refuse "VLAN $id is still used on $br: $list"
    new=''
    for v in $TR_IDS; do [[ $v == "$id" ]] || new+="${new:+ }$v"; done
    if (( preview )); then
        echo "preview: nothing changed. Would run: bridge vlan del dev $port vid $id"
        echo "preview: would write $hostfile: $port tagged ${new// /,}"
        exit 0
    fi
    kp_live "$port" || kn_fail "$KP_ERR"
    live=0
    for t in $KP_LIVE; do [[ ${t%%:*} == "$id" ]] && live=1; done
    old="$(cat "$file")"$'\n'
    kn_write "$file" "$(kn_trunk_text "$br" "$port" "$new")"$'\n' || kn_fail "could not write $hostfile (nothing changed)"
    if (( live )) && ! err="$(bridge vlan del dev "$port" vid "$id" 2>&1)"; then
        back="$hostfile was put back"
        kn_write "$file" "$old" || back="and $hostfile could not be put back: it has no VLAN $id, the port does"
        kn_fail "bridge vlan del dev $port vid $id: ${err:-no output} ($back)"
    fi
    echo "bridge $br: VLAN $id removed from the trunk NIC $port, running port and $hostfile (now tagged ${new// /,})"
    exit 0
fi

# --- a guest NIC: its record and, when it is live, the running port
kn_save_record "$port"
(( KN_HAD_RECORD )) || kn_notfound "NIC $port has no VLANs set on $br"
kp_read_record "$KN_PORTDIR/$port" || kn_refuse "$KN_HOST_PORTDIR/$port is not a valid record ($KP_ERR)"
[[ $R_BRIDGE == "$br" ]] || kn_notfound "NIC $port has no VLANs set on $br (its record is for $R_BRIDGE)"
guest="$R_GUEST"
tagged="$R_TAGGED"
pvid="$R_PVID"
if (( untagged )); then
    [[ $pvid == "$id" ]] || kn_notfound "NIC $port of guest $guest does not carry VLAN $id untagged (it has $(kn_describe "$tagged" "$pvid"))"
    pvid=''
else
    [[ " $tagged " == *" $id "* ]] || kn_notfound "NIC $port of guest $guest does not carry VLAN $id tagged (it has $(kn_describe "$tagged" "$pvid"))"
    new=''
    for v in $tagged; do [[ $v == "$id" ]] || new+="${new:+ }$v"; done
    tagged="$new"
fi
kn_find_guest_nic "$br" "$port"
dev=''
[[ $GN_GUEST == "$guest" ]] && dev="$GN_DEV"
now="$(kn_describe "$tagged" "$pvid")"
if (( preview )); then
    if [[ $now == "no VLAN" ]]; then
        echo "preview: nothing changed. Would delete $KN_HOST_PORTDIR/$port: the NIC carries nothing then"
    else
        echo "preview: nothing changed. Would write $KN_HOST_PORTDIR/$port: guest $guest, $br, $now"
    fi
    [[ -z $dev ]] || echo "preview: would set the running port $dev to it"
    exit 0
fi
kn_change_guest_nic "$port" "$guest" "$br" "$tagged" "$pvid" "$dev"
echo "guest $guest: VLAN $id removed from NIC $port on $br, $KN_WHERE (now $now)"
