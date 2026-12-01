#!/bin/sh
# openwrt-block-change - stop one client reaching the outward zone, or lift
# that block (a uci firewall rule: reject what the client forwards there).
#
#   openwrt-block-change.sh block (--mac MAC | --address ADDRESS) [--zone ZONE] [--preview]
#   openwrt-block-change.sh lift (--mac MAC | --address ADDRESS) [--preview]
#
# block  makes firewall.ceblock_<CLIENT> (CLIENT: the MAC's hex digits, or
#        the address with "." or ":" as "_"): a rule, name
#        ce-block-<MAC|ADDRESS>, src * (any zone), dest ZONE (default wan),
#        src_mac MAC or src_ip ADDRESS (with its family), proto all, target
#        REJECT. By MAC it stops the client's IPv4 and IPv6 alike; by an
#        IPv4 address only its IPv4 (and the reverse for an IPv6 address).
# lift   deletes firewall.ceblock_<CLIENT>. Only blocks this script made; a
#        block made by hand stays (openwrt-firewall-rule-list shows it).
#
# A block that is there already, the same, is not made twice: "NO CHANGE",
# exit 0.
# Refused (exit 3, nothing changed): a ZONE that does not exist; the client
# blocked already towards another zone (lift it first); an apply with
# rollback pending. Not found (exit 4): lift of a client not blocked.
#
# Apply: a block rejects what the client sends on through the router to
# ZONE; it never touches traffic to the router itself, so it cannot cut the
# router off from its dispatcher. Staged in an rpcd session of our own and
# applied without rollback, then the firewall is reloaded. Connections the
# client has open stay up until they end (fw4 accepts established
# connections before any rule); new ones are rejected.
# --preview prints the uci changes under "PREVIEW - nothing changed" and exits
# 10; the checks run first.
#
# Output (stdout): a heading line, the changes as uci commands, the block
# (or "lifted: ..."), and "firewall: reloaded" (or why not):
#   APPLIED - block aa:bb:cc:00:00:01
#   PREVIEW - nothing changed
#   NO CHANGE - aa:bb:cc:00:00:01 is blocked from wan already
# Refusals and failures go to stderr.
#
# Needs root (uci writes over ubus) and CAP_NET_ADMIN (fw4 reload).
# Exit: 0 applied (or no change); 1 failed, nothing changed; 2 usage;
#       3 refused, nothing changed; 4 not found; 10 preview, nothing changed.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /var/run; leave it unset.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-block-change.sh block (--mac MAC | --address ADDRESS) [--zone ZONE] [--preview]" >&2
    echo "       openwrt-block-change.sh lift (--mac MAC | --address ADDRESS) [--preview]" >&2
    exit 2
}
bad() { echo "openwrt-block-change: $1" >&2; usage; }

sub="${1:-}"
case "$sub" in
    block|lift) shift ;;
    *) usage ;;
esac
mac='' addr='' zone='' preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --mac|--address|--zone) [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    case "$1" in
        --mac) mac_ok "$2" || bad "--mac: six pairs of hex digits joined by : (aa:bb:cc:00:00:01)"; mac="$(echo "$2" | tr 'A-F' 'a-f')" ;;
        --address) ip4_ok "$2" || ip6_ok "$2" || bad "--address: an IPv4 or IPv6 address"; addr="$(echo "$2" | tr 'A-F' 'a-f')" ;;
        --zone)
            case "$2" in ''|[!A-Za-z]*|*[!A-Za-z0-9_]*) bad "--zone: a firewall zone name" ;; esac
            [ "${#2}" -le 11 ] || bad "--zone: at most 11 characters"
            zone="$2" ;;
    esac
    shift 2
done
[ -n "$mac$addr" ] || bad "give --mac or --address"
[ -z "$mac" ] || [ -z "$addr" ] || bad "give --mac or --address, not both"
[ "$sub" = block ] || [ -z "$zone" ] || bad "lift takes no --zone"
[ -n "$zone" ] || zone=wan

if [ -n "$mac" ]; then
    client="$mac"
    id="$(echo "$mac" | tr -d ':')"
    match=src_mac
    family=''
else
    client="$addr"
    id="$(echo "$addr" | tr '.:' '__')"
    match=src_ip
    case "$addr" in *:*) family=ipv6 ;; *) family=ipv4 ;; esac
fi
s="ceblock_$id"

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
tmp_init openwrt-block-change
T="$TMPD"
[ "$preview" = 1 ] || refuse_if_pending

uci_rows firewall > "$T/rows"
: > "$T/why"
awk -F "$TAB" -v sub_="$sub" -v sec="$s" -v zone="$zone" -v client="$client" -v whyf="$T/why" -v nof="$T/noop" '
$1 == "S" { ft[$2] = $3; if ($3 == "zone") zs[$2] = 1; next }
$1 == "O" { fo[$2, $3] = $4 }
END {
    if (sub_ == "lift") { if (ft[sec] != "rule") exit 4; exit }
    for (z in zs) zn[fo[z, "name"]] = 1
    if (sec in ft) {
        if (ft[sec] == "rule" && fo[sec, "dest"] == zone) { print "NO CHANGE - " client " is blocked from " zone " already (section " sec ")" > nof; exit }
        print client " is blocked already towards " (fo[sec, "dest"] == "" ? "the router" : fo[sec, "dest"]) " (firewall." sec "); lift it first" > whyf
    }
    if (!(zone in zn)) print "zone " zone " does not exist" > whyf
}' "$T/rows"
rc=$?
if [ "$rc" = 4 ]; then
    echo "not found: $client is not blocked (no firewall.$s); nothing changed" >&2
    exit 4
fi
if [ "$rc" != 0 ]; then
    echo "failed: the checks could not run (awk exited $rc); nothing changed" >&2
    exit 1
fi
if [ -s "$T/noop" ]; then
    cat "$T/noop"
    exit 0
fi
if [ -s "$T/why" ]; then
    echo "refused, nothing changed:" >&2
    sed 's/^/  /' "$T/why" >&2
    exit 3
fi

if [ "$sub" = lift ]; then
    printf 'del\tfirewall\t%s\n' "$s" > "$T/plan"
else
    {
        printf 'add\tfirewall\trule\t%s\n' "$s"
        printf 'set\tfirewall\t%s\tname\tce-block-%s\n' "$s" "$client"
        printf 'set\tfirewall\t%s\tsrc\t*\n' "$s"
        printf 'set\tfirewall\t%s\tdest\t%s\n' "$s" "$zone"
        printf 'set\tfirewall\t%s\t%s\t%s\n' "$s" "$match" "$client"
        [ -z "$family" ] || printf 'set\tfirewall\t%s\tfamily\t%s\n' "$s" "$family"
        printf 'set\tfirewall\t%s\tproto\tall\n' "$s"
        printf 'set\tfirewall\t%s\ttarget\tREJECT\n' "$s"
    } > "$T/plan"
fi

if [ "$preview" = 1 ]; then
    echo "PREVIEW - nothing changed"
    plan_print "$T/plan"
    exit 10
fi

if ! apply_now "$T/plan" "$sub" "$client"; then
    echo "failed, nothing changed: $FAIL_WHY" >&2
    log "$sub $client failed, nothing changed: $FAIL_WHY"
    exit 1
fi
echo "APPLIED - $sub $client"
plan_print "$T/plan"
if [ "$sub" = lift ]; then
    echo "lifted: $client section=$s"
else
    echo "block $client to=$zone section=$s"
fi
service_reload firewall
echo "$RELOAD_NOTE"
exit 0
