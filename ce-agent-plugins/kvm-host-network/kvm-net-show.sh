#!/bin/bash
# shellcheck disable=SC2034  # KN_ME/KN_USAGE/L_* are read by the sourced library and its callers
# kvm-net-show - the network of a Debian KVM host, read only.
#
#   kvm-net-show.sh show [--json]
#
# Prints a readable text listing by default and JSON with --json (--text is
# accepted and does nothing: text is the default; the default was JSON before
# 0.3.15). Reports:
#   interfaces  name, state, MAC, kind (bridge, vlan or plain), master bridge,
#               VLAN id and parent, addresses          (ip -o -d link, addr)
#   bridges     name and members (derived from master), and whether VLAN
#               filtering is on; for each port of a filtering bridge its
#               tagged ids and untagged id (PVID) as they are now, the guest
#               NIC it is, and whether that differs from what is recorded:
#               the bridge's file for the trunk NIC, the plugin's record for
#               a guest NIC
#   vlan records  the recorded VLANs of each guest NIC, running or not, and
#               any file there that is not a valid record
#   vlans       name, id and parent device
#   routes      dst, via, dev, src, metric, proto      (ip route, v4 and v6)
#   ifupdown    /etc/network/interfaces and each file of interfaces.d with
#               the value of every credential-like option (wpa-psk, wpa-ssid,
#               anything with psk, pass, secret, key, token ...) left out:
#               the line reads "<option> <redacted>" and the file's
#               "redacted" list names the option
#   guests      each libvirt guest (qemu:///system), its state and NICs: MAC,
#               model, type, source (bridge or network), whether the NIC is in
#               the saved definition and/or live, and its host device
#
# Changes nothing. A missing libvirt is not an error: "libvirt" says
# "absent" and "guests" is empty. Needs root for virsh against
# qemu:///system and to read every ifupdown file.
# Exit: 0 ok, 1 a tool failed, 2 usage.
set -euo pipefail
exec 0< /dev/null
KN_ME=kvm-net-show
KN_USAGE="kvm-net-show.sh show [--json]"
HERE="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=kvm-net-lib/kvm-net-lib.sh
. "$HERE/kvm-net-lib/kvm-net-lib.sh"

[[ ${1:-} == show ]] || kn_usage
text=1
case "$#" in
    1) ;;
    2)
        case "$2" in
            --json) text=0 ;;
            --text) text=1 ;;
            *) kn_usage ;;
        esac ;;
    *) kn_usage ;;
esac

kn_load_links
kn_load_addrs
kn_load_routes

libvirt=ok
if command -v virsh > /dev/null 2>&1; then
    kn_load_guests
else
    libvirt=absent
    GUESTS=(); NICS=()
fi

kn_load_records

host="$(hostname 2> /dev/null || uname -n)"

# host path of an ifupdown file (the test root prefix is not part of it)
host_path() { echo "${1#"$KN_ROOT"}"; }

# nic_fields GUEST MAC: one merged NIC per MAC of a guest, from NICS.
# Sets N_TYPE N_SOURCE N_MODEL N_CONFIG N_LIVE N_DEV.
nic_fields() {
    local row f
    N_TYPE=''; N_SOURCE=''; N_MODEL=''; N_CONFIG=false; N_LIVE=false; N_DEV=''
    for row in "${NICS[@]:-}"; do
        [[ -n $row ]] || continue
        IFS=$'\t' read -r -a f <<< "$row"
        [[ ${f[0]} == "$1" && ${f[6]} == "$2" ]] || continue
        N_TYPE="${f[3]}"; N_SOURCE="${f[4]}"; N_MODEL="${f[5]}"
        if [[ ${f[1]} == config ]]; then
            N_CONFIG=true
        else
            N_LIVE=true
            [[ ${f[2]} == - ]] || N_DEV="${f[2]}"
        fi
    done
}

# port_fields PORT BRIDGE: the VLANs of a port of a filtering bridge. Sets
# P_TAGGED, P_PVID and P_OTHER (ids that are only PVID or only untagged), P_GUEST
# and P_MAC for a guest NIC, P_REC (1 when a setting is recorded for it) with
# P_RTAGGED and P_RPVID, and P_DIFF (true when the port has something else; a
# guest NIC without a record should have nothing).
port_fields() {
    local t
    kp_live "$1" || kn_fail "$KP_ERR"
    P_TAGGED=''; P_PVID=''; P_OTHER=''; P_REC=0; P_RTAGGED=''; P_RPVID=''; P_DIFF=false
    for t in $KP_LIVE; do
        case "$t" in
            *:PU) P_PVID="${t%%:*}" ;;
            *:P) P_PVID="${t%%:*}"; P_OTHER+="${P_OTHER:+ }$t" ;;
            *:*) P_OTHER+="${P_OTHER:+ }$t" ;;
            *) P_TAGGED+="${P_TAGGED:+ }$t" ;;
        esac
    done
    kn_dev_nic "$1"
    P_GUEST="$DN_GUEST"; P_MAC="$DN_MAC"
    if [[ -n $P_MAC && ${RC_BRIDGE[$P_MAC]:-} == "$2" && ${RC_GUEST[$P_MAC]:-} == "$P_GUEST" ]]; then
        P_REC=1; P_RTAGGED="${RC_TAGGED[$P_MAC]}"; P_RPVID="${RC_PVID[$P_MAC]}"
    elif kn_read_trunk "$2" && [[ $TR_NIC == "$1" ]]; then
        P_REC=1; P_RTAGGED="$TR_IDS"
    fi
    if (( P_REC )) || [[ -n $P_MAC ]]; then
        kp_tokens "$P_RTAGGED" "$P_RPVID"
        [[ $KP_LIST == "$KP_LIVE" ]] || P_DIFF=true
    fi
}

# guest_macs GUEST: its MACs, once each, in order.
guest_macs() {
    local row f seen=' '
    for row in "${NICS[@]:-}"; do
        [[ -n $row ]] || continue
        IFS=$'\t' read -r -a f <<< "$row"
        [[ ${f[0]} == "$1" ]] || continue
        case "$seen" in *" ${f[6]} "*) continue ;; esac
        seen+="${f[6]} "
        echo "${f[6]}"
    done
}

if (( text )); then
    echo "host: $host"
    echo
    echo "interfaces:"
    for n in "${L_NAMES[@]}"; do
        line="  $n  ${L_STATE[$n]:-?}"
        [[ -n ${L_MAC[$n]} ]] && line+="  mac=${L_MAC[$n]}"
        [[ -n ${L_KIND[$n]} ]] && line+="  kind=${L_KIND[$n]}"
        [[ -n ${L_MASTER[$n]} ]] && line+="  master=${L_MASTER[$n]}"
        [[ -n ${L_ADDR[$n]:-} ]] && line+="  addr=${L_ADDR[$n]}"
        echo "$line"
    done
    echo
    echo "bridges:"
    for n in "${L_NAMES[@]}"; do
        [[ ${L_KIND[$n]} == bridge ]] || continue
        mem=''
        for m in "${L_NAMES[@]}"; do
            [[ ${L_MASTER[$m]} == "$n" ]] && mem+="${mem:+ }$m"
        done
        line="  $n  members=${mem:--}"
        (( ${L_FILTER[$n]} )) || { echo "$line"; continue; }
        echo "$line  vlan-filtering=on  new-port-vlan=${L_DPVID[$n]/#0/none}"
        for m in "${L_NAMES[@]}"; do
            [[ ${L_MASTER[$m]} == "$n" ]] || continue
            port_fields "$m" "$n"
            line="    $m  tagged=${P_TAGGED// /,}  untagged=${P_PVID:--}"
            [[ -n $P_TAGGED ]] || line="    $m  tagged=-  untagged=${P_PVID:--}"
            [[ -z $P_OTHER ]] || line+="  odd=${P_OTHER// /,}"
            [[ -z $P_MAC ]] || line+="  guest=$P_GUEST mac=$P_MAC"
            if [[ $P_DIFF == true ]]; then
                if (( P_REC )); then line+="  DIFFERS: recorded $(kn_describe "$P_RTAGGED" "$P_RPVID")"; else line+="  DIFFERS: nothing is recorded"; fi
            fi
            echo "$line"
        done
    done
    if (( ${#REC_MACS[@]} + ${#REC_BAD[@]} )); then
        echo
        echo "vlan records (guest NICs):"
        for m in "${REC_MACS[@]}"; do
            echo "  $m  guest=${RC_GUEST[$m]}  bridge=${RC_BRIDGE[$m]}  $(kn_describe "${RC_TAGGED[$m]}" "${RC_PVID[$m]}")"
        done
        for m in "${REC_BAD[@]}"; do echo "  ${m%%$'\t'*}  IGNORED: ${m#*$'\t'}"; done
    fi
    echo
    echo "vlans:"
    for n in "${L_NAMES[@]}"; do
        [[ ${L_KIND[$n]} == vlan ]] || continue
        echo "  $n  id=${L_VID[$n]}  parent=${L_PARENT[$n]}"
    done
    echo
    echo "routes:"
    for r in "${ROUTES[@]:-}"; do
        [[ -n $r ]] || continue
        IFS='|' read -r dst via dev src metric proto <<< "$r"
        line="  $dst"
        [[ -n $via ]] && line+=" via $via"
        [[ -n $dev ]] && line+=" dev $dev"
        [[ -n $src ]] && line+=" src $src"
        [[ -n $metric ]] && line+=" metric $metric"
        [[ -n $proto ]] && line+=" proto $proto"
        echo "$line"
    done
    echo
    echo "ifupdown:"
    while IFS= read -r f; do
        kn_read_ifile "$f"
        hdr="  == $(host_path "$f")"
        (( ${#RED_NAMES[@]} )) && hdr+=" (values left out: ${RED_NAMES[*]})"
        echo "$hdr =="
        printf '%s' "$RED_CONTENT" | sed 's/^/  /'
    done < <(kn_ifiles)
    echo
    echo "guests: (libvirt $libvirt)"
    for g in "${GUESTS[@]:-}"; do
        [[ -n $g ]] || continue
        echo "  $g  (${G_STATE[$g]})"
        while IFS= read -r mac; do
            [[ -n $mac ]] || continue
            nic_fields "$g" "$mac"
            where=''
            [[ $N_CONFIG == true ]] && where+="config "
            [[ $N_LIVE == true ]] && where+="live${N_DEV:+ $N_DEV}"
            echo "    $mac  ${N_MODEL}  ${N_TYPE} ${N_SOURCE}  [${where% }]"
        done < <(guest_macs "$g")
    done
    exit 0
fi

# --- JSON ---
ifs=()
for n in "${L_NAMES[@]}"; do
    o="{\"name\":$(kn_json "$n"),\"state\":$(kn_json "${L_STATE[$n]}")"
    o+=",\"mac\":$(kn_json "${L_MAC[$n]}"),\"kind\":$(kn_json "${L_KIND[$n]}")"
    [[ -n ${L_MASTER[$n]} ]] && o+=",\"master\":$(kn_json "${L_MASTER[$n]}")"
    if [[ ${L_KIND[$n]} == vlan ]]; then
        o+=",\"vlan_id\":${L_VID[$n]},\"parent\":$(kn_json "${L_PARENT[$n]}")"
    fi
    items=()
    for a in ${L_ADDR[$n]:-}; do items+=("$(kn_json "$a")"); done
    o+=",\"addresses\":$(kn_arr "${items[@]:-}")}"
    ifs+=("$o")
done

brs=()
for n in "${L_NAMES[@]}"; do
    [[ ${L_KIND[$n]} == bridge ]] || continue
    items=()
    for m in "${L_NAMES[@]}"; do
        [[ ${L_MASTER[$m]} == "$n" ]] && items+=("$(kn_json "$m")")
    done
    o="{\"name\":$(kn_json "$n"),\"members\":$(kn_arr "${items[@]:-}")"
    if (( ${L_FILTER[$n]} )); then
        items=()
        for m in "${L_NAMES[@]}"; do
            [[ ${L_MASTER[$m]} == "$n" ]] || continue
            port_fields "$m" "$n"
            p="{\"name\":$(kn_json "$m"),\"tagged\":[${P_TAGGED// /,}],\"pvid\":${P_PVID:-null}"
            [[ -z $P_OTHER ]] || p+=",\"odd\":$(kn_json "$P_OTHER")"
            [[ -z $P_MAC ]] || p+=",\"guest\":$(kn_json "$P_GUEST"),\"mac\":$(kn_json "$P_MAC")"
            if (( P_REC )); then p+=",\"recorded\":{\"tagged\":[${P_RTAGGED// /,}],\"pvid\":${P_RPVID:-null}}"; else p+=",\"recorded\":null"; fi
            items+=("$p,\"differs\":$P_DIFF}")
        done
        o+=",\"vlan_filtering\":true,\"default_pvid\":${L_DPVID[$n]},\"ports\":$(kn_arr "${items[@]:-}")"
    else
        o+=",\"vlan_filtering\":false"
    fi
    brs+=("$o}")
done

vls=()
for n in "${L_NAMES[@]}"; do
    [[ ${L_KIND[$n]} == vlan ]] || continue
    vls+=("{\"name\":$(kn_json "$n"),\"vlan_id\":${L_VID[$n]},\"parent\":$(kn_json "${L_PARENT[$n]}")}")
done

recs=()
for m in "${REC_MACS[@]}"; do
    recs+=("{\"mac\":$(kn_json "$m"),\"guest\":$(kn_json "${RC_GUEST[$m]}"),\"bridge\":$(kn_json "${RC_BRIDGE[$m]}"),\"tagged\":[${RC_TAGGED[$m]// /,}],\"pvid\":${RC_PVID[$m]:-null}}")
done
for m in "${REC_BAD[@]}"; do
    recs+=("{\"file\":$(kn_json "${m%%$'\t'*}"),\"error\":$(kn_json "${m#*$'\t'}")}")
done

rts=()
for r in "${ROUTES[@]:-}"; do
    [[ -n $r ]] || continue
    IFS='|' read -r dst via dev src metric proto <<< "$r"
    o="{\"dst\":$(kn_json "$dst")"
    [[ -n $via ]] && o+=",\"via\":$(kn_json "$via")"
    [[ -n $dev ]] && o+=",\"dev\":$(kn_json "$dev")"
    [[ -n $src ]] && o+=",\"src\":$(kn_json "$src")"
    [[ -n $metric ]] && o+=",\"metric\":$(kn_json "$metric")"
    [[ -n $proto ]] && o+=",\"proto\":$(kn_json "$proto")"
    rts+=("$o}")
done

fls=()
while IFS= read -r f; do
    [[ -n $f ]] || continue
    kn_read_ifile "$f"
    items=()
    for n in "${RED_NAMES[@]:-}"; do [[ -n $n ]] && items+=("$(kn_json "$n")"); done
    fls+=("{\"file\":$(kn_json "$(host_path "$f")"),\"content\":$(kn_json "$RED_CONTENT"),\"redacted\":$(kn_arr "${items[@]:-}")}")
done < <(kn_ifiles)

gs=()
for g in "${GUESTS[@]:-}"; do
    [[ -n $g ]] || continue
    nics=()
    while IFS= read -r mac; do
        [[ -n $mac ]] || continue
        nic_fields "$g" "$mac"
        o="{\"mac\":$(kn_json "$mac"),\"model\":$(kn_json "$N_MODEL"),\"type\":$(kn_json "$N_TYPE"),\"source\":$(kn_json "$N_SOURCE")"
        o+=",\"in_config\":$N_CONFIG,\"live\":$N_LIVE"
        [[ -n $N_DEV ]] && o+=",\"device\":$(kn_json "$N_DEV")"
        nics+=("$o}")
    done < <(guest_macs "$g")
    gs+=("{\"name\":$(kn_json "$g"),\"state\":$(kn_json "${G_STATE[$g]}"),\"nics\":$(kn_arr "${nics[@]:-}")}")
done

printf '{"host":%s,"interfaces":%s,"bridges":%s,"vlans":%s,"routes":%s,"ifupdown":%s,"libvirt":%s,"guests":%s,"vlan_records":%s}\n' \
    "$(kn_json "$host")" "$(kn_arr "${ifs[@]:-}")" "$(kn_arr "${brs[@]:-}")" "$(kn_arr "${vls[@]:-}")" \
    "$(kn_arr "${rts[@]:-}")" "$(kn_arr "${fls[@]:-}")" "$(kn_json "$libvirt")" "$(kn_arr "${gs[@]:-}")" \
    "$(kn_arr "${recs[@]:-}")"
