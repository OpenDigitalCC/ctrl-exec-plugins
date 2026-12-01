#!/bin/bash
# shellcheck disable=SC2034  # KN_ME/KN_USAGE/L_* are read by the sourced library and its callers
# kvm-net-nic-attach - add a virtio NIC on a bridge to a libvirt guest.
#
#   kvm-net-nic-attach.sh [--preview] <guest> <bridge> <mac>
#
# Runs, against qemu:///system,
#   virsh attach-interface --domain <guest> --type bridge --source <bridge>
#         --model virtio --mac <mac> --live --config
# so the NIC is in the running guest and in its saved definition. A guest that
# is shut off gets --config only (the report says so).
#
# Not found (nothing changed, exit 4): a guest libvirt does not know; a bridge
# that is not an existing device on the host.
# Refused (nothing changed, exit 3): a bridge that is not a bridge device; a MAC that is malformed,
# multicast, or already in use on the host - on any host interface, or in any
# guest's saved definition or running definition (that guest included).
# --preview runs every check and prints the command.
#
# Needs root. Exit: 0 done (or previewed), 1 failed (virsh failed), 2 usage,
# 3 refused, 4 the guest or the bridge is not found. Arguments are plain tokens (letters, digits, _ . : -).
set -euo pipefail
exec 0< /dev/null
KN_ME=kvm-net-nic-attach
KN_USAGE="kvm-net-nic-attach.sh [--preview] <guest> <bridge> <mac>"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-net-lib/kvm-net-lib.sh
. "$HERE/kvm-net-lib/kvm-net-lib.sh"

preview=0
if [[ ${1:-} == --preview ]]; then
    preview=1
    shift
fi
(( $# == 3 )) || kn_usage
guest="$1"
bridge="$2"
kn_check_guest "$guest"
kn_check_ifname "$bridge"
kn_check_mac "$3"
mac="$KN_MAC"

kn_load_links
kn_link_exists "$bridge" || kn_notfound "bridge $bridge does not exist"
[[ ${L_KIND[$bridge]} == bridge ]] || kn_refuse "$bridge is not a bridge"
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
    exit 0
fi

err="$("${cmd[@]}" 2>&1)" || kn_fail "virsh attach-interface: ${err:-no output}"
echo "guest $guest: NIC $mac added on $bridge (virtio), $mode"
