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
# Refused (nothing changed, exit 1): a guest libvirt does not know; a MAC that
# is malformed or that the guest has no NIC for.
# --preview runs every check and prints the command.
#
# Needs root. Exit: 0 done (or previewed), 1 refused or failed, 2 usage.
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

kn_load_guests
kn_guest_exists "$guest" || kn_refuse "guest $guest does not exist"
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
(( in_config || in_live )) || kn_refuse "guest $guest has no NIC with MAC $mac"
[[ $type =~ ^[a-z]+$ ]] || kn_fail "unexpected NIC type '$type'"

flags=()
where=''
(( in_live )) && { flags+=(--live); where+="running guest"; }
(( in_config )) && { flags+=(--config); where+="${where:+ and }saved definition"; }
cmd=(virsh -c "$KN_URI" detach-interface --domain "$guest" --type "$type" --mac "$mac" "${flags[@]}")

if (( preview )); then
    echo "preview: nothing changed. Would run: ${cmd[*]}"
    echo "preview: NIC $mac ($type $source_) of guest $guest: $where"
    exit 0
fi

err="$("${cmd[@]}" 2>&1)" || kn_fail "virsh detach-interface: ${err:-no output}"
echo "guest $guest: NIC $mac removed ($type $source_), $where"
