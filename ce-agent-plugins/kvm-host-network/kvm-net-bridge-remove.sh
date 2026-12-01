#!/bin/bash
# shellcheck disable=SC2034  # KN_ME/KN_USAGE/L_* are read by the sourced library and its callers
# kvm-net-bridge-remove - remove a VLAN bridge this plugin's pattern made.
#
#   kvm-net-bridge-remove.sh [--preview] <vlan-id>
#
# Runs `ifdown br-<id>` (the file's post-down deletes vlan<id>) and deletes
# /etc/network/interfaces.d/<id>.
#
# Not found (nothing changed, exit 4): no file for the id.
# Refused (nothing changed, exit 3): an id outside 1-4094;
# a file that is not exactly the pattern kvm-net-bridge-add writes (any other
# line, any other stanza, an address); a bridge that has a guest NIC on it in
# a saved definition or on a running guest (also through a libvirt network
# bridged on it; every such NIC is named); a bridge with a member other than
# vlan<id>; a bridge with an address (the kernel's own link-local addresses,
# scope link, do not count). So the LAN
# bridge, the physical NICs and anything hand-written are never touched.
# --preview runs every check and prints what it would do.
#
# Needs root. Exit: 0 done (or previewed), 1 failed (ifdown failed), 2 usage,
# 3 refused, 4 no file for the id.
set -euo pipefail
exec 0< /dev/null
KN_ME=kvm-net-bridge-remove
KN_USAGE="kvm-net-bridge-remove.sh [--preview] <vlan-id>"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-net-lib/kvm-net-lib.sh
. "$HERE/kvm-net-lib/kvm-net-lib.sh"

preview=0
if [[ ${1:-} == --preview ]]; then
    preview=1
    shift
fi
(( $# == 1 )) || kn_usage
id="$1"
kn_check_id "$id"

br="br-$id"
vl="vlan$id"
file="$KN_IFDIR/$id"
hostfile="$KN_HOST_IFDIR/$id"

[[ -f $file && ! -L $file ]] || kn_notfound "$hostfile does not exist: $br was not made by kvm-net-bridge-add"

# the file must be exactly our pattern (the trunk NIC is the only free part)
nic='[A-Za-z0-9][A-Za-z0-9._-]{0,14}'
patterns=(
    "^iface $br inet manual\$"
    "^[[:space:]]+pre-up ip link set $nic up\$"
    "^[[:space:]]+pre-up ip link add link $nic name $vl type vlan id $id \\|\\| true\$"
    "^[[:space:]]+bridge_stp off\$"
    "^[[:space:]]+bridge_waitport 0\$"
    "^[[:space:]]+bridge_fd 0\$"
    "^[[:space:]]+bridge_ports $vl\$"
    "^[[:space:]]+post-down ip link del $vl \\|\\| true\$"
    "^auto $br\$"
)
seen_iface=0
seen_auto=0
seen_ports=0
while IFS= read -r line || [[ -n $line ]]; do
    [[ -z ${line//[[:space:]]/} ]] && continue
    ok=0
    for p in "${patterns[@]}"; do
        [[ $line =~ $p ]] && { ok=1; break; }
    done
    (( ok )) || kn_refuse "$hostfile is not in this plugin's pattern (line: $line)"
    [[ $line == "iface $br inet manual" ]] && seen_iface=1
    [[ $line == "auto $br" ]] && seen_auto=1
    [[ $line =~ bridge_ports ]] && seen_ports=1
done < "$file"
(( seen_iface && seen_auto && seen_ports )) || kn_refuse "$hostfile is not in this plugin's pattern (incomplete)"

kn_load_links
kn_load_addrs
if kn_link_exists "$br"; then
    [[ ${L_KIND[$br]} == bridge ]] || kn_refuse "$br is not a bridge"
fi

# guest NICs on the bridge (saved definitions and running guests)
kn_load_guests
users="$(kn_bridge_users "$br")"
if [[ -n $users ]]; then
    # one entry per NIC (dom + MAC); a NIC in the saved definition and the
    # running guest is one NIC "config and live"
    keys=()
    declare -A u_where u_via
    while IFS=$'\t' read -r dom where mac via; do
        k="$dom"$'\t'"$mac"
        if [[ -v "u_where[$k]" ]]; then
            u_where[$k]+=" and $where"
        else
            keys+=("$k")
            u_where[$k]="$where"
            u_via[$k]="$via"
        fi
    done <<< "$users"
    list=''
    for k in "${keys[@]}"; do
        list+="${list:+; }guest ${k%%$'\t'*}, MAC ${k#*$'\t'} (${u_where[$k]}, ${u_via[$k]})"
    done
    if (( ${#keys[@]} == 1 )); then
        kn_refuse "$br still has a guest NIC: $list"
    fi
    kn_refuse "$br still has ${#keys[@]} guest NICs: $list"
fi

# members: only vlan<id> may be left (a tap of a guest would be listed above)
for m in "${L_NAMES[@]}"; do
    [[ ${L_MASTER[$m]} == "$br" && $m != "$vl" ]] && kn_refuse "$br has a member other than $vl: $m"
done
[[ -z ${L_GADDR[$br]:-} ]] || kn_refuse "$br carries an address (${L_GADDR[$br]}): not made by this plugin"

if (( preview )); then
    echo "preview: nothing changed. Would run: ifdown $br"
    echo "preview: would delete $hostfile"
    exit 0
fi

if kn_link_exists "$br"; then
    err="$(ifdown "$br" 2>&1)" || kn_fail "ifdown $br: ${err:-no output} (the file was kept)"
fi
rm -f "$file"
echo "bridge $br removed: ifdown done, $hostfile deleted"
