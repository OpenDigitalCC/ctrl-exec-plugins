#!/bin/bash
# shellcheck disable=SC2034  # KN_ME/KN_USAGE/L_* are read by the sourced library and its callers
# kvm-net-bridge-add - add a VLAN bridge br-<id> on vlan<id> on a trunk NIC.
#
#   kvm-net-bridge-add.sh [--preview] <vlan-id> <trunk-nic>
#
# Writes /etc/network/interfaces.d/<id> in the host's pattern and runs
# `ifup br-<id>`:
#
#   iface br-<id> inet manual
#           pre-up ip link set <trunk-nic> up
#           pre-up ip link add link <trunk-nic> name vlan<id> type vlan id <id> || true
#           bridge_stp off
#           bridge_waitport 0
#           bridge_fd 0
#           bridge_ports vlan<id>
#           post-down ip link del vlan<id> || true
#
#   auto br-<id>
#
# Not found (nothing changed, exit 4): a trunk that is not an existing device.
# Refused (nothing changed, exit 3): an id outside 1-4094; a trunk that is
# a bridge, a VLAN device or lo; an id that a trunk bridge carries on the same
# NIC (vlan<id> would take its frames); an id that
# already has a file in interfaces.d, an `iface br-<id>` or `iface vlan<id>`
# in any ifupdown file, a device br-<id> or vlan<id>. Only the new names
# br-<id> and vlan<id> are created: the LAN bridge, the physical NICs'
# stanzas and the host address are never edited. If `ifup` fails the file and
# any device it half-created are removed again.
# --preview runs every check, prints the file and the command, changes nothing.
#
# Needs root. Exit: 0 done (or previewed), 1 failed (ifup failed), 2 usage,
# 3 refused, 4 the trunk NIC is not found.
set -euo pipefail
exec 0< /dev/null
KN_ME=kvm-net-bridge-add
KN_USAGE="kvm-net-bridge-add.sh [--preview] <vlan-id> <trunk-nic>"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-net-lib/kvm-net-lib.sh
. "$HERE/kvm-net-lib/kvm-net-lib.sh"

preview=0
if [[ ${1:-} == --preview ]]; then
    preview=1
    shift
fi
(( $# == 2 )) || kn_usage
id="$1"
trunk="$2"
kn_check_id "$id"
kn_check_ifname "$trunk"

br="br-$id"
vl="vlan$id"
file="$KN_IFDIR/$id"
hostfile="$KN_HOST_IFDIR/$id"

kn_load_links
kn_link_exists "$trunk" || kn_notfound "trunk NIC $trunk does not exist"
[[ $trunk != lo ]] || kn_refuse "trunk NIC lo is not a network card"
[[ ${L_KIND[$trunk]} != bridge ]] || kn_refuse "trunk $trunk is a bridge, not a NIC"
[[ ${L_KIND[$trunk]} != vlan ]] || kn_refuse "trunk $trunk is a VLAN device, not a NIC"
[[ ! -e $file && ! -L $file ]] || kn_refuse "$hostfile already exists"
kn_link_exists "$br" && kn_refuse "device $br already exists"
kn_link_exists "$vl" && kn_refuse "device $vl already exists"
kn_defines "$br" && kn_refuse "an ifupdown file already defines $br"
kn_defines "$vl" && kn_refuse "an ifupdown file already defines $vl"

# a trunk bridge on the same NIC, in its file or as it runs now
while IFS= read -r f; do
    kn_read_trunk "${f##*/}" && [[ $TR_NIC == "$trunk" && " $TR_IDS " == *" $id "* ]] \
        && kn_refuse "trunk bridge ${f##*/} carries VLAN $id on $trunk: $vl would take its frames"
done < <(kn_ifiles)
master="${L_MASTER[$trunk]}"
if [[ -n $master && ${L_FILTER[$master]:-0} == 1 ]]; then
    kp_live "$trunk" || kn_fail "$KP_ERR"
    for t in $KP_LIVE; do
        [[ ${t%%:*} == "$id" ]] && kn_refuse "trunk bridge $master carries VLAN $id on $trunk: $vl would take its frames"
    done
fi

content="iface $br inet manual
        pre-up ip link set $trunk up
        pre-up ip link add link $trunk name $vl type vlan id $id || true
        bridge_stp off
        bridge_waitport 0
        bridge_fd 0
        bridge_ports $vl
        post-down ip link del $vl || true

auto $br
"

if (( preview )); then
    echo "preview: nothing changed. Would write $hostfile:"
    printf '%s' "$content"
    echo "preview: would run: ifup $br"
    exit 0
fi

[[ -d $KN_IFDIR ]] || kn_fail "$KN_HOST_IFDIR does not exist"
tmp="$KN_IFDIR/.$id.new.$$"
trap 'rm -f "$tmp"' EXIT
printf '%s' "$content" > "$tmp"
chmod 644 "$tmp"
# ln fails if the name appeared meanwhile: never overwrites
ln "$tmp" "$file" 2> /dev/null || kn_refuse "$hostfile already exists"
rm -f "$tmp"

rc=0
err="$(ifup "$br" 2>&1)" || rc=$?
if (( rc == 0 )); then
    kn_load_links
    if ! kn_link_exists "$br"; then
        rc=1
        err="$br is not present afterwards"
    fi
fi
if (( rc != 0 )); then
    rm -f "$file"
    kn_load_links
    if kn_link_exists "$br"; then ip link del "$br" 2> /dev/null || true; fi
    if kn_link_exists "$vl"; then ip link del "$vl" 2> /dev/null || true; fi
    echo "$KN_ME: failed: ifup $br: ${err:-no output} (the file was removed again)" >&2
    exit 1
fi
echo "bridge $br added: $hostfile, vlan$id on $trunk, ifup done"
