#!/bin/bash
# shellcheck disable=SC2034  # KN_ME/KN_USAGE/L_* are read by the sourced library and its callers
# kvm-net-vlan-add - add one VLAN to a port of a trunk bridge.
#
#   kvm-net-vlan-add.sh [--preview] [--untagged] <bridge> <port> <vlan-id>
#
# <port> is the trunk NIC's name, or a guest NIC's MAC. The id is added tagged;
# with --untagged (guest NICs only) it is the port's untagged VLAN (PVID).
#   trunk NIC   the running port and /etc/network/interfaces.d/<bridge>
#   guest NIC   its record (/etc/kvm-host-network/ports.d/<mac>) and, when the
#               guest is running, the port, which then carries exactly the
#               record; a shut-off guest gets it at its next start
# Both are changed or neither: the first is put back when the second fails.
#
# Not found (nothing changed, exit 4): the bridge; a NIC that is not the trunk
# NIC of the bridge; a MAC that no guest has on the bridge.
# Refused (nothing changed, exit 3): an id outside 1-4094; an id the port
# already carries; an untagged id for the trunk NIC, or a second one for a
# guest NIC; an id that has a VLAN device on the NIC (named); a bridge without
# VLAN filtering, or that gives new ports a VLAN; a trunk NIC whose bridge has
# no file of this plugin; a host without this plugin's libvirt hook.
# --preview runs every check and prints the change.
#
# Needs root. Exit: 0 done (or previewed), 1 failed, 2 usage, 3 refused,
# 4 the bridge or the port is not found.
set -euo pipefail
exec 0< /dev/null
KN_ME=kvm-net-vlan-add
KN_USAGE="kvm-net-vlan-add.sh [--preview] [--untagged] <bridge> <port> <vlan-id>"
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

if (( ! is_mac )); then
    # --- the trunk NIC: its file and the running port
    file="$KN_IFDIR/$br"
    hostfile="$KN_HOST_IFDIR/$br"
    kn_read_trunk "$br" || kn_refuse "$hostfile is not a trunk bridge file of this plugin"
    [[ $port == "$TR_NIC" ]] || kn_notfound "$port is not the trunk NIC of $br (that is $TR_NIC)"
    [[ ${L_MASTER[$port]:-} == "$br" ]] || kn_refuse "$port is not a port of $br at the moment"
    [[ " $TR_IDS " != *" $id "* ]] || kn_refuse "$port already carries VLAN $id on $br"
    kn_no_vlan_dev "$port" "$id"
    kp_live "$port" || kn_fail "$KP_ERR"
    was=''
    for t in $KP_LIVE; do [[ ${t%%:*} == "$id" ]] && was="$t"; done
    [[ -z $was || $was == "$id" ]] || kn_refuse "$port has VLAN $id untagged, set by hand: remove that first (bridge vlan del dev $port vid $id)"
    # shellcheck disable=SC2086  # a list of ids
    kp_sort $TR_IDS "$id"
    new="$KP_LIST"
    if (( preview )); then
        echo "preview: nothing changed. Would run: bridge vlan add dev $port vid $id"
        echo "preview: would write $hostfile: $port tagged ${new// /,}"
        exit 0
    fi
    old="$(cat "$file")"$'\n'
    kn_write "$file" "$(kn_trunk_text "$br" "$port" "$new")"$'\n' || kn_fail "could not write $hostfile (nothing changed)"
    if ! err="$(bridge vlan add dev "$port" vid "$id" 2>&1)"; then
        back="$hostfile was put back"
        kn_write "$file" "$old" || back="and $hostfile could not be put back: it has VLAN $id, the port does not"
        kn_fail "bridge vlan add dev $port vid $id: ${err:-no output} ($back)"
    fi
    echo "bridge $br: VLAN $id added to the trunk NIC $port, running port and $hostfile (now tagged ${new// /,})"
    exit 0
fi

# --- a guest NIC: its record and, when it is live, the running port
kn_need_hook
kn_load_guests
kn_find_guest_nic "$br" "$port"
[[ -n $GN_GUEST ]] || kn_notfound "no guest has a NIC with MAC $port on $br"
kn_save_record "$port"
tagged=''
pvid=''
if (( KN_HAD_RECORD )); then
    kp_read_record "$KN_PORTDIR/$port" || kn_refuse "$KN_HOST_PORTDIR/$port is not a valid record ($KP_ERR): delete it and add the VLANs again"
    if [[ $R_GUEST == "$GN_GUEST" && $R_BRIDGE == "$br" ]]; then
        tagged="$R_TAGGED"
        pvid="$R_PVID"
    fi
fi
[[ " $tagged " != *" $id "* ]] || kn_refuse "NIC $port of guest $GN_GUEST already carries VLAN $id, tagged"
[[ $pvid != "$id" ]] || kn_refuse "NIC $port of guest $GN_GUEST already carries VLAN $id, untagged"
if (( untagged )); then
    [[ -z $pvid ]] || kn_refuse "NIC $port of guest $GN_GUEST already has the untagged VLAN $pvid; a port has one at most"
    pvid="$id"
else
    # shellcheck disable=SC2086  # a list of ids
    kp_sort $tagged "$id"
    tagged="$KP_LIST"
fi
[[ -z $GN_DEV ]] || kn_no_vlan_dev "$GN_DEV" "$id"
now="$(kn_describe "$tagged" "$pvid")"
note="$(kn_not_on_trunk "$br" "$id")"
if (( preview )); then
    echo "preview: nothing changed. Would write $KN_HOST_PORTDIR/$port: guest $GN_GUEST, $br, $now"
    if [[ -n $GN_DEV ]]; then echo "preview: would set the running port $GN_DEV to it"; else echo "preview: the guest's NIC is not running; it is set at the guest's next start"; fi
    [[ -z $note ]] || echo "$note"
    exit 0
fi
kn_change_guest_nic "$port" "$GN_GUEST" "$br" "$tagged" "$pvid" "$GN_DEV"
echo "guest $GN_GUEST: VLAN $id added to NIC $port on $br, $KN_WHERE (now $now)"
[[ -z $note ]] || echo "$note"
