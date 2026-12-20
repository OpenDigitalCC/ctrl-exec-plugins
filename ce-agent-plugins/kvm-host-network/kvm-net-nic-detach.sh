#!/bin/bash
# shellcheck disable=SC2034  # KN_ME/KN_USAGE/L_* are read by the sourced library and its callers
# kvm-net-nic-detach - remove a guest's NIC, found by its MAC.
#
#   kvm-net-nic-detach.sh [--preview] <guest> <mac>
#
# Finds the NIC with that MAC on the guest (saved definition and/or running
# guest) and runs, against qemu:///system,
#   virsh detach-interface --domain <guest> --type <type> --mac <mac>
#         [--live] [--config]
# with --live when the running guest has it and --config when the saved
# definition has it (normally both).
#
# Not found (nothing changed, exit 4): a guest libvirt does not know; a MAC
# the guest has no NIC for (in neither the saved definition nor the running
# guest). Refused (nothing changed, exit 3): a MAC that is malformed.
# --preview runs every check and prints the command.
#
# After the detach the live and saved tables are read again. A hot-unplug the
# guest does not acknowledge (no OS, no ACPI/PCIe handler) leaves the NIC in
# the running guest although virsh returned 0; the saved definition is then
# already without it. That is reported as pending, not as done, and exits 5.
# The wait for the guest is KVM_NET_DETACH_WAIT seconds (default 3, test-only
# override). Running the same detach again finds the NIC in the running guest
# and asks the guest again.
#
# A NIC on a trunk bridge also loses its VLAN record
# (/etc/kvm-host-network/ports.d/<mac>), once it is out of the saved
# definition. If the running guest has not released it by then, its port is
# closed: it carries no VLAN any more.
#
# Needs root. Exit: 0 done (or previewed), 1 failed, 2 usage, 3 refused,
# 4 the guest or the NIC is not found,
# 5 (this script only) the NIC is gone from the saved definition but the running guest has not
# released it (the unplug is pending).
set -euo pipefail
exec 0< /dev/null
KN_ME=kvm-net-nic-detach
KN_USAGE="kvm-net-nic-detach.sh [--preview] <guest> <mac>"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-net-lib/kvm-net-lib.sh
. "$HERE/kvm-net-lib/kvm-net-lib.sh"

preview=0
if [[ ${1:-} == --preview ]]; then
    preview=1
    shift
fi
(( $# == 2 )) || kn_usage
guest="$1"
kn_check_guest "$guest"
kn_check_mac "$2"
mac="$KN_MAC"

# find_nic: sets in_config, in_live, type and source_ from the NICS table.
find_nic() {
    local row f
    in_config=0
    in_live=0
    type=''
    source_=''
    for row in "${NICS[@]:-}"; do
        [[ -n $row ]] || continue
        IFS=$'\t' read -r -a f <<< "$row"
        [[ ${f[0]} == "$guest" && ${f[6]} == "$mac" ]] || continue
        type="${f[3]}"
        source_="${f[4]}"
        [[ ${f[1]} == config ]] && in_config=1
        [[ ${f[1]} == live ]] && in_live=1
    done
    return 0
}

kn_load_guests
kn_guest_exists "$guest" || kn_notfound "guest $guest does not exist"
find_nic
(( in_config || in_live )) || kn_notfound "guest $guest has no NIC with MAC $mac"
[[ $type =~ ^[a-z]+$ ]] || kn_fail "unexpected NIC type '$type'"

flags=()
where=''
(( in_live )) && { flags+=(--live); where+="running guest"; }
(( in_config )) && { flags+=(--config); where+="${where:+ and }saved definition"; }
cmd=(virsh -c "$KN_URI" detach-interface --domain "$guest" --type "$type" --mac "$mac" "${flags[@]}")

# a VLAN record of this NIC (an unreadable one is left for kvm-net-show to name)
record=0
if kp_read_record "$KN_PORTDIR/$mac" && [[ $R_GUEST == "$guest" ]]; then record=1; fi

if (( preview )); then
    echo "preview: nothing changed. Would run: ${cmd[*]}"
    echo "preview: NIC $mac ($type $source_) of guest $guest: $where"
    (( ! record )) || echo "preview: would delete its VLAN record $KN_HOST_PORTDIR/$mac ($(kn_describe "$R_TAGGED" "$R_PVID"))"
    exit 0
fi
(( ! record )) || kn_lock

err="$("${cmd[@]}" 2>&1)" || kn_fail "virsh detach-interface: ${err:-no output}"

# read the tables again: virsh returns 0 when it has asked the guest to
# release the device, not when the guest has
was_config=$in_config
was_live=$in_live
was_type="$type"
was_source="$source_"
waited=0
limit="${KVM_NET_DETACH_WAIT:-3}"
while :; do
    kn_load_guests
    find_nic
    (( in_live )) || break
    (( waited < limit )) || break
    sleep 1
    waited=$((waited + 1))
done
if (( was_config && in_config )); then
    kn_fail "virsh detach-interface returned 0 but NIC $mac is still in the saved definition of guest $guest"
fi
said=''
if (( record )); then
    said="; its VLAN record was deleted"
    kn_del_record "$mac" || said="; its VLAN record could not be deleted"
fi
if (( was_live && in_live )); then
    if (( record )); then
        kn_live_dev "$guest" "$mac"
        if [[ -n $KN_DEV ]] && kp_close "$KN_DEV"; then
            said+=" and its port $KN_DEV closed"
        else
            said+=", but its port could not be closed (${KP_ERR:-no host device})"
        fi
    fi
    saved=''
    (( was_config )) && saved="; the saved definition no longer has it"
    kn_pending "guest $guest: NIC $mac is still in the running guest: the unplug is pending, the guest did not acknowledge it${saved}${said}. Nothing more is done; the NIC goes when the guest releases it or at the guest's next restart."
fi
echo "guest $guest: NIC $mac removed ($was_type $was_source), $where$said"
