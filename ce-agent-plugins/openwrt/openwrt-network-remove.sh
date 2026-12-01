#!/bin/sh
# openwrt-network-remove - remove a network that openwrt-network-add made, as
# one unit, applied with rollback.
#
#   openwrt-network-remove.sh remove --name NAME [--window SECONDS] [--preview]
#
# Only a network this plugin added is removed: network.NAME must carry
# option ce_managed 'openwrt-network' (the add sets it), and so must
# dhcp.NAME when it exists. Removed with it: dhcp.NAME and the firewall
# sections the add made for it (ce_NAME_zone, ce_NAME_fwd_<zone> whose src
# is that zone, ce_NAME_dns, ce_NAME_dhcp). Nothing else is touched.
#
# Refused (exit 3, nothing changed): no network.NAME; one without the
# marker (made by hand, LuCI or anything else); a dhcp.NAME without the
# marker; any other section that still refers to the network or its zone (a
# forwarding or rule from another zone, another zone listing the network, a
# route or DHCP section naming it): remove those first. Also refused while
# another apply with rollback is pending.
#
# Apply, confirm, rollback and preview exactly as openwrt-network-add.sh:
# rollback in WINDOW seconds (default 60, 10-600) unless
# `openwrt-network-confirm.sh confirm NAME` runs first.
#
# Output (stdout): a heading line, then the changes as uci commands:
#   APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm vlan201
#   PREVIEW - nothing changed
# Refusals and failures go to stderr.
#
# Needs root (rpcd sessions and uci writes over ubus).
# Exit: 0 applied, pending confirm; 1 failed, nothing changed; 2 usage;
#       3 refused, nothing changed; 10 preview, nothing changed.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /var/run; leave it unset.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"

usage() {
    echo "usage: openwrt-network-remove.sh remove --name NAME [--window SECONDS] [--preview]" >&2
    exit 2
}
bad() { echo "openwrt-network-remove: $1" >&2; usage; }

[ "${1:-}" = remove ] || usage
shift
name='' window=60 preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift ;;
        --name)
            [ $# -ge 2 ] || bad "--name needs a value"
            name_ok "$2" || bad "--name: a-z first, then a-z 0-9 _, at most 12"
            name="$2"; shift 2 ;;
        --window)
            [ $# -ge 2 ] || bad "--window needs a value"
            window_ok "$2" || bad "--window: seconds, 10-600"
            window="$2"; shift 2 ;;
        *) bad "unknown argument" ;;
    esac
done
[ -n "$name" ] || bad "--name is required"

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }

T="${TMPDIR:-/tmp}/openwrt-network-remove.$$"
trap 'rm -rf "$T"' EXIT
trap 'exit 130' INT TERM
mkdir -p "$T" || exit 1

# a pending apply first: its change is already in the configs read below
[ "$preview" = 1 ] || refuse_if_pending

for c in network dhcp firewall; do
    uci_rows "$c" | sed "s/^/$c$TAB/" >> "$T/rows"
done

# One pass: the plan (stdout) and the reasons to refuse (why file).
awk -F "$TAB" -v name="$name" -v mark="$MARK" -v whyf="$T/why" '
$2 == "S" { t[$1, $3] = $4; secs[$1, ++n[$1]] = $3; next }
# test, then assign (busybox awk makes the element before the right-hand side)
{ if (($1, $3, $4) in v) v[$1, $3, $4] = v[$1, $3, $4] SUBSEP $5; else v[$1, $3, $4] = $5 }
function has(c, s, o, x,    l, k, i) { k = split(v[c, s, o], l, SUBSEP); for (i = 1; i <= k; i++) if (l[i] == x) return 1; return 0 }
function no(msg) { print msg > whyf; bad = 1 }
END {
    if (t["network", name] == "") { no("network." name " does not exist"); exit }
    if (t["network", name] != "interface") { no("network." name " is a " t["network", name] ", not an interface"); exit }
    if (v["network", name, "ce_managed"] != mark) { no("network." name " was not added by openwrt-network-add (no ce_managed marker): not removed"); exit }
    dh = (t["dhcp", name] != "")
    if (dh && v["dhcp", name, "ce_managed"] != mark) no("dhcp." name " was not added by openwrt-network-add (no ce_managed marker)")
    zs = "ce_" name "_zone"
    zone = (t["firewall", zs] == "zone") ? v["firewall", zs, "name"] : ""
    # our firewall sections, exactly as the add names them
    for (i = 1; i <= n["firewall"]; i++) {
        s = secs["firewall", i]
        if (s == zs && zone != "") { mine[s] = 1; continue }
        if ((s == "ce_" name "_dns" || s == "ce_" name "_dhcp") && t["firewall", s] == "rule" && zone != "" && v["firewall", s, "src"] == zone) { mine[s] = 1; continue }
        if (t["firewall", s] == "forwarding" && zone != "" && v["firewall", s, "src"] == zone && s == "ce_" name "_fwd_" v["firewall", s, "dest"]) { mine[s] = 1; continue }
    }
    # anything else that still refers to the network or the zone
    for (i = 1; i <= n["firewall"]; i++) {
        s = secs["firewall", i]
        if (s in mine) continue
        if (zone != "" && (v["firewall", s, "src"] == zone || v["firewall", s, "dest"] == zone)) no("firewall." s " refers to zone " zone)
        if (t["firewall", s] == "zone" && has("firewall", s, "network", name)) no("firewall." s " lists network " name)
    }
    for (i = 1; i <= n["network"]; i++) {
        s = secs["network", i]
        if (s != name && v["network", s, "interface"] == name) no("network." s " refers to interface " name)
    }
    for (i = 1; i <= n["dhcp"]; i++) {
        s = secs["dhcp", i]
        if (s != name && v["dhcp", s, "interface"] == name) no("dhcp." s " refers to interface " name)
    }
    if (bad) exit
    for (i = n["firewall"]; i >= 1; i--) { s = secs["firewall", i]; if ((s in mine) && s != zs) printf "del\tfirewall\t%s\n", s }
    if (zs in mine) printf "del\tfirewall\t%s\n", zs
    if (dh) printf "del\tdhcp\t%s\n", name
    printf "del\tnetwork\t%s\n", name
}' "$T/rows" > "$T/plan" || {
    # a plan made by a failing awk may be part of one: never apply it
    echo "failed: the checks could not run (awk exited $?); nothing changed" >&2
    exit 1
}

if [ -s "$T/why" ]; then
    echo "refused, nothing changed:" >&2
    sed 's/^/  /' "$T/why" >&2
    exit 3
fi

if [ "$preview" = 1 ]; then
    echo "PREVIEW - nothing changed"
    plan_print "$T/plan"
    exit 10
fi

if ! apply_plan "$T/plan" remove "$name" "$window"; then
    echo "failed, nothing changed: $FAIL_WHY" >&2
    log "remove $name failed, nothing changed: $FAIL_WHY"
    exit 1
fi
echo "APPLIED - rollback in $window s unless confirmed: openwrt-network-confirm confirm $name"
plan_print "$T/plan"
exit 0
