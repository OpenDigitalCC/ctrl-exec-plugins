#!/bin/bash
# shellcheck disable=SC2034  # KN_ME/KN_USAGE/L_* are read by the sourced library and its callers
# kvm-net-trunk-remove - remove a trunk bridge kvm-net-trunk-add made.
#
#   kvm-net-trunk-remove.sh [--preview] <bridge>
#
# Runs `ifdown <bridge>` (the file's post-down deletes the bridge, which
# releases the NIC) and deletes /etc/network/interfaces.d/<bridge>.
#
# Not found (nothing changed, exit 4): no file for the bridge.
# Refused (nothing changed, exit 3): a file that is not exactly what
# kvm-net-trunk-add writes; a bridge with a guest NIC on it, in a saved
# definition or in a running guest (each is named); a guest NIC's VLAN record
# for the bridge (named; kvm-net-vlan-remove clears one whose guest is gone); a
# port other than the trunk NIC; an address on the bridge (link-local ones do
# not count); a VLAN device on top of the bridge.
# --preview runs every check and prints what it would do.
#
# Needs root. Exit: 0 done (or previewed), 1 failed (ifdown failed), 2 usage,
# 3 refused, 4 no file for the bridge.
set -euo pipefail
exec 0< /dev/null
KN_ME=kvm-net-trunk-remove
KN_USAGE="kvm-net-trunk-remove.sh [--preview] <bridge>"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-net-lib/kvm-net-lib.sh
. "$HERE/kvm-net-lib/kvm-net-lib.sh"

preview=0
if [[ ${1:-} == --preview ]]; then
    preview=1
    shift
fi
(( $# == 1 )) || kn_usage
br="$1"
kn_check_ifname "$br"
file="$KN_IFDIR/$br"
hostfile="$KN_HOST_IFDIR/$br"
(( preview )) || kn_lock

[[ -f $file && ! -L $file ]] || kn_notfound "$hostfile does not exist: $br was not made by kvm-net-trunk-add"
kn_read_trunk "$br" || kn_refuse "$hostfile is not in this plugin's pattern for a trunk bridge"
nic="$TR_NIC"

kn_load_links
kn_load_addrs
if kn_link_exists "$br"; then
    [[ ${L_KIND[$br]} == bridge ]] || kn_refuse "$br is not a bridge"
fi
kn_load_guests
kn_guest_list < <(kn_bridge_users "$br")
(( KN_NUSERS != 1 )) || kn_refuse "$br still has a guest NIC: $KN_USERS"
(( KN_NUSERS == 0 )) || kn_refuse "$br still has $KN_NUSERS guest NICs: $KN_USERS"
kn_load_records
list=''
for mac in "${REC_MACS[@]}"; do
    [[ ${RC_BRIDGE[$mac]} == "$br" ]] || continue
    list+="${list:+; }guest ${RC_GUEST[$mac]}, MAC $mac ($(kn_describe "${RC_TAGGED[$mac]}" "${RC_PVID[$mac]}"))"
done
[[ -z $list ]] || kn_refuse "$br still has VLAN records of guest NICs: $list"
for m in "${L_NAMES[@]}"; do
    [[ ${L_MASTER[$m]} == "$br" && $m != "$nic" ]] && kn_refuse "$br has a port other than $nic: $m"
    [[ ${L_KIND[$m]} == vlan && ${L_PARENT[$m]} == "$br" ]] && kn_refuse "the VLAN device $m is on $br"
done
[[ -z ${L_GADDR[$br]:-} ]] || kn_refuse "$br carries an address (${L_GADDR[$br]}): not made by this plugin"

if (( preview )); then
    echo "preview: nothing changed. Would run: ifdown $br"
    echo "preview: would delete $hostfile"
    exit 0
fi

if kn_link_exists "$br"; then
    err="$(ifdown "$br" 2>&1)" || kn_fail "ifdown $br: ${err:-no output} (the file was kept)"
    kn_load_links
    if kn_link_exists "$br"; then kn_fail "ifdown $br: $br is still there (the file was kept)"; fi
fi
rm -f "$file"
echo "trunk bridge $br removed: ifdown done, $nic released, $hostfile deleted"
