#!/bin/bash
# shellcheck disable=SC2034  # KN_ME/KN_USAGE/L_* are read by the sourced library and its callers
# kvm-net-nic-attach - add a virtio NIC on a bridge to a libvirt guest.
#
#   kvm-net-nic-attach.sh [--preview] [--tagged <vlan-ids>] [--untagged <vlan-id>]
#                         <guest> <bridge> <mac>
#
# Runs, against qemu:///system,
#   virsh attach-interface --domain <guest> --type bridge --source <bridge>
#         --model virtio --mac <mac> --live --config
# so the NIC is in the running guest and in its saved definition. A guest that
# is shut off gets --config only (the report says so).
#
# On a VLAN-filtering bridge (kvm-net-trunk-add) the VLANs the NIC carries are
# given with --tagged (a comma list), --untagged (one id, the port's PVID), or
# both, and at least one of them is needed: such a bridge gives a new port
# nothing. They are written to /etc/kvm-host-network/ports.d/<mac>, from which
# the plugin's libvirt hook sets them at every guest start, then the NIC is
# attached and, in a running guest, its port is set. All of it is undone when a
# step fails. An id the trunk NIC does not carry is allowed (it joins guests on
# the bridge) and noted. On a plain bridge the two options are refused.
#
# Not found (nothing changed, exit 4): a guest libvirt does not know; a bridge
# that is not an existing device on the host.
# Refused (nothing changed, exit 3): a bridge that is not a bridge device; a MAC that is malformed,
# multicast, or already in use on the host - on any host interface, or in any
# guest's saved definition or running definition (that guest included); a
# VLAN-filtering bridge without --tagged or --untagged, or a plain one with
# them; an id outside 1-4094, twice in the list, or both tagged and untagged; a
# filtering bridge that gives new ports a VLAN; VLANs on a host without this
# plugin's libvirt hook.
# --preview runs every check and prints the command.
#
# Needs root. Exit: 0 done (or previewed), 1 failed (virsh failed), 2 usage,
# 3 refused, 4 the guest or the bridge is not found. Arguments are plain tokens (letters, digits, _ . : -).
set -euo pipefail
exec 0< /dev/null
KN_ME=kvm-net-nic-attach
KN_USAGE="kvm-net-nic-attach.sh [--preview] [--tagged <vlan-ids>] [--untagged <vlan-id>] <guest> <bridge> <mac>"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-net-lib/kvm-net-lib.sh
. "$HERE/kvm-net-lib/kvm-net-lib.sh"

preview=0
vlans=0
tagged=''
pvid=''
while [[ ${1:-} == --* ]]; do
    case "$1" in
        --preview) preview=1 ;;
        --tagged)
            (( $# > 1 )) || kn_usage
            kn_ids "$2"
            tagged="$KN_IDS"
            vlans=1
            shift ;;
        --untagged)
            (( $# > 1 )) || kn_usage
            kn_check_id "$2"
            pvid="$2"
            vlans=1
            shift ;;
        *) kn_usage ;;
    esac
    shift
done
(( $# == 3 )) || kn_usage
guest="$1"
bridge="$2"
kn_check_guest "$guest"
kn_check_ifname "$bridge"
kn_check_mac "$3"
mac="$KN_MAC"
if [[ -n $pvid && " $tagged " == *" $pvid "* ]]; then kn_refuse "VLAN $pvid is given both tagged and untagged"; fi
(( preview || ! vlans )) || kn_lock

kn_load_links
kn_link_exists "$bridge" || kn_notfound "bridge $bridge does not exist"
[[ ${L_KIND[$bridge]} == bridge ]] || kn_refuse "$bridge is not a bridge"
if (( vlans )); then
    (( ${L_FILTER[$bridge]} )) || kn_refuse "$bridge is a plain bridge, without VLAN filtering: --tagged and --untagged are for a trunk bridge"
    kn_filtering_bridge "$bridge"
    kn_need_hook
    kn_need_bridge_tool
elif (( ${L_FILTER[$bridge]} )); then
    kn_refuse "$bridge filters by VLAN: give the NIC's VLANs with --tagged, --untagged or both, or it would carry nothing"
fi
for n in "${L_NAMES[@]}"; do
    [[ ${L_MAC[$n]} == "$mac" ]] && kn_refuse "MAC $mac is already in use on the host (interface $n)"
done

kn_load_guests
kn_guest_exists "$guest" || kn_notfound "guest $guest does not exist"
for row in "${NICS[@]:-}"; do
    [[ -n $row ]] || continue
    IFS=$'\t' read -r -a f <<< "$row"
    [[ ${f[6]} == "$mac" ]] && kn_refuse "MAC $mac is already in use by guest ${f[0]} (${f[1]} definition)"
done

flags=(--config)
mode="saved definition only (guest is ${G_STATE[$guest]})"
if kn_guest_live "$guest"; then
    flags=(--live --config)
    mode="running guest and saved definition"
fi
cmd=(virsh -c "$KN_URI" attach-interface --domain "$guest" --type bridge --source "$bridge" --model virtio --mac "$mac" "${flags[@]}")

if (( preview )); then
    echo "preview: nothing changed. Would run: ${cmd[*]}"
    echo "preview: NIC $mac on $bridge in guest $guest: $mode"
    if (( vlans )); then
        echo "preview: would first write $KN_HOST_PORTDIR/$mac: $(kn_describe "$tagged" "$pvid")"
        kn_not_on_trunk "$bridge" "$tagged $pvid"
    fi
    exit 0
fi

if (( vlans )); then
    # the record first: a guest start from here on already finds it
    kn_save_record "$mac"
    if ! kn_put_record "$mac" "$guest" "$bridge" "$tagged" "$pvid"; then
        kn_restore_record "$mac" || true
        kn_fail "could not write $KN_HOST_PORTDIR/$mac (nothing changed)"
    fi
    if ! err="$("${cmd[@]}" 2>&1)"; then
        back="the VLAN record was taken back"
        kn_restore_record "$mac" || back="the VLAN record could not be taken back"
        kn_fail "virsh attach-interface: ${err:-no output} ($back)"
    fi
    what="its VLANs are set at the guest's next start"
    if kn_guest_live "$guest"; then
        kn_load_links
        kn_load_guests
        kn_live_dev "$guest" "$mac"
        why=''
        if [[ -z $KN_DEV || ${L_MASTER[$KN_DEV]:-} != "$bridge" ]]; then
            why="the NIC's host device is not found on $bridge"
        elif ! kp_set "$KN_DEV" "$tagged" "$pvid"; then
            why="$KP_ERR"
            kp_close "$KN_DEV" || why+="; the port could not be closed"
        fi
        if [[ -n $why ]]; then
            back="the NIC was detached and the VLAN record taken back"
            kn_virsh detach-interface --domain "$guest" --type bridge --mac "$mac" "${flags[@]}" > /dev/null 2>&1 || true
            kn_load_guests
            for row in "${NICS[@]:-}"; do
                IFS=$'\t' read -r -a f <<< "$row"
                [[ ${f[0]:-} == "$guest" && ${f[6]:-} == "$mac" ]] && back="the VLAN record was taken back, but the guest still has the NIC (${f[1]} definition), with no VLAN: run kvm-net-nic-detach"
            done
            kn_restore_record "$mac" || back+="; the VLAN record could not be taken back"
            kn_fail "$why ($back)"
        fi
        what="port $KN_DEV is set"
    fi
    echo "guest $guest: NIC $mac added on $bridge (virtio), $mode; $(kn_describe "$tagged" "$pvid"), $what"
    kn_not_on_trunk "$bridge" "$tagged $pvid"
    exit 0
fi

err="$("${cmd[@]}" 2>&1)" || kn_fail "virsh attach-interface: ${err:-no output}"
echo "guest $guest: NIC $mac added on $bridge (virtio), $mode"
