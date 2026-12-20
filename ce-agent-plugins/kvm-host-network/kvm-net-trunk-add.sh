#!/bin/bash
# shellcheck disable=SC2034  # KN_ME/KN_USAGE/L_* are read by the sourced library and its callers
# kvm-net-trunk-add - add a VLAN-aware trunk bridge on a NIC.
#
#   kvm-net-trunk-add.sh [--preview] <bridge> <nic> <vlan-ids>
#
# <vlan-ids> is a comma list, such as 10,20,201: the VLANs the NIC carries,
# tagged. Writes /etc/network/interfaces.d/<bridge> and runs `ifup <bridge>`:
#
#   iface <bridge> inet manual
#           pre-up ip link add name <bridge> type bridge || true
#           pre-up ip link set dev <bridge> type bridge vlan_filtering 1 vlan_default_pvid 0 stp_state 0 forward_delay 0
#           pre-up ip link set dev <nic> master <bridge>
#           pre-up bridge vlan add dev <nic> vid <id>        (one line per id)
#           pre-up ip link set dev <nic> up
#           up ip link set dev <bridge> up
#           down ip link set dev <bridge> down
#           post-down ip link del dev <bridge> || true
#
#   auto <bridge>
#
# The bridge is closed by default: a new port carries no VLAN until it is set
# (kvm-net-nic-attach with --tagged or --untagged, kvm-net-vlan-add), and
# untagged frames on the NIC go nowhere.
#
# Not found (nothing changed, exit 4): a NIC that does not exist.
# Refused (nothing changed, exit 3): an id outside 1-4094 or twice in the
# list; a NIC that is lo, a bridge, a VLAN device or already in a bridge; a NIC
# with an address (the kernel's own link-local ones do not count) or a default
# route, since bridging it would cut the host off; an id that has a VLAN device
# on the NIC (named); a bridge name that has a device, a file in interfaces.d
# or an ifupdown stanza; a host without this plugin's libvirt hook, which sets
# the guests' VLANs again at each start. If `ifup` fails, or the bridge is not
# as asked afterwards, the file and the bridge are removed again.
# --preview runs every check, prints the file and the command, changes nothing.
#
# Needs root. Exit: 0 done (or previewed), 1 failed, 2 usage, 3 refused,
# 4 the NIC is not found.
set -euo pipefail
exec 0< /dev/null
KN_ME=kvm-net-trunk-add
KN_USAGE="kvm-net-trunk-add.sh [--preview] <bridge> <nic> <vlan-ids>"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-net-lib/kvm-net-lib.sh
. "$HERE/kvm-net-lib/kvm-net-lib.sh"

preview=0
if [[ ${1:-} == --preview ]]; then
    preview=1
    shift
fi
(( $# == 3 )) || kn_usage
br="$1"
nic="$2"
kn_check_ifname "$br"
[[ $br != *.* ]] || kn_refuse "bridge name $br has a dot: ifupdown may skip the file of that name"
kn_check_ifname "$nic"
kn_ids "$3"
vids="$KN_IDS"
file="$KN_IFDIR/$br"
hostfile="$KN_HOST_IFDIR/$br"
(( preview )) || kn_lock

kn_load_links
kn_link_exists "$nic" || kn_notfound "NIC $nic does not exist"
[[ $nic != lo ]] || kn_refuse "lo is not a network card"
[[ ${L_KIND[$nic]} != bridge ]] || kn_refuse "$nic is a bridge, not a NIC"
[[ ${L_KIND[$nic]} != vlan ]] || kn_refuse "$nic is a VLAN device, not a NIC"
[[ -z ${L_MASTER[$nic]} ]] || kn_refuse "$nic is already a port of ${L_MASTER[$nic]}"
kn_load_addrs
[[ -z ${L_GADDR[$nic]:-} ]] || kn_refuse "$nic carries an address (${L_GADDR[$nic]}): in a bridge the host would no longer be reached on it"
kn_load_routes
for r in "${ROUTES[@]:-}"; do
    [[ -n $r ]] || continue
    IFS='|' read -r dst _ dev _ <<< "$r"
    [[ $dst == default && $dev == "$nic" ]] && kn_refuse "the default route goes through $nic: in a bridge the host would be cut off"
done
[[ ! -e $file && ! -L $file ]] || kn_refuse "$hostfile already exists"
kn_link_exists "$br" && kn_refuse "device $br already exists"
kn_defines "$br" && kn_refuse "an ifupdown file already defines $br"
for v in $vids; do kn_no_vlan_dev "$nic" "$v"; done
kn_need_hook
kn_need_bridge_tool

content="$(kn_trunk_text "$br" "$nic" "$vids")"
if (( preview )); then
    echo "preview: nothing changed. Would write $hostfile:"
    printf '%s\n' "$content"
    echo "preview: would run: ifup $br"
    exit 0
fi

[[ -d $KN_IFDIR ]] || kn_fail "$KN_HOST_IFDIR does not exist"
tmp="$KN_IFDIR/.$br.new.$$"
trap 'rm -f "$tmp"' EXIT
printf '%s\n' "$content" > "$tmp"
chmod 644 "$tmp"
# ln fails if the name appeared meanwhile: never overwrites
ln "$tmp" "$file" 2> /dev/null || kn_refuse "$hostfile already exists"
rm -f "$tmp"

# check_up: the bridge is there, filters, and the NIC carries exactly the ids
check_up() {
    kn_load_links
    kn_link_exists "$br" || { err="$br is not present afterwards"; return 1; }
    [[ ${L_KIND[$br]} == bridge && ${L_FILTER[$br]:-0} == 1 && ${L_DPVID[$br]:-1} == 0 ]] || { err="VLAN filtering is not on, or a new port gets a VLAN"; return 1; }
    [[ ${L_MASTER[$nic]} == "$br" ]] || { err="$nic is not a port of $br"; return 1; }
    kp_live "$nic" || { err="$KP_ERR"; return 1; }
    [[ $KP_LIVE == "$vids" ]] || { err="$nic carries '$KP_LIVE', not '$vids'"; return 1; }
}
rc=0
err="$(ifup "$br" 2>&1)" || rc=1
if (( rc == 0 )); then check_up || rc=2; fi
if (( rc != 0 )); then
    why="$err"
    # ifupdown counts the bridge as up when ifup worked; take that back too
    if (( rc == 2 )); then ifdown "$br" > /dev/null 2>&1 || true; fi
    rm -f "$file"
    kn_load_links
    if kn_link_exists "$br"; then ip link del "$br" 2> /dev/null || true; fi
    echo "$KN_ME: failed: ifup $br: ${why:-no output} (the file was removed again)" >&2
    exit 1
fi
echo "trunk bridge $br added: $hostfile, $nic tagged ${vids// /,}, new ports carry nothing, ifup done"
