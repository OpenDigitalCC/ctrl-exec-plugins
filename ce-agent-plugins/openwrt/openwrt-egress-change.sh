#!/bin/sh
# openwrt-egress-change - allow the inner side to reach one host for a
# while (an entry that expires by itself), or remove such an entry.
#
#   openwrt-egress-change.sh add-timed --name NAME --zone ZONE --host ADDR[/P] --minutes M
#       [--to-zone ZONE] [--proto tcp|udp|tcpudp|any] [--port P[-P]] [--preview]
#   openwrt-egress-change.sh remove --name NAME [--preview]
#
# add-timed  makes firewall.ceeg_<NAME>, a rule: from zone ZONE (the inner
#            side) to zone --to-zone (default wan), destination ADDR (an
#            IPv4 or IPv6 address or CIDR), --proto (default any) and
#            --port (with tcp, udp or tcpudp), ACCEPT, until M minutes from
#            now (1-43200, 30 days). For a zone whose forwarding to the
#            outer zone is closed (no forwarding, a REJECT policy), it opens
#            exactly that host.
# remove     deletes firewall.ceeg_<NAME>; only those, never a rule made by
#            hand or by openwrt-firewall-rule-change.
#
# How expiry runs: in the kernel. The rule carries fw4's stop_date (local
# time, the router's clock and time zone), which fw4 writes as an nftables
# `meta time <= "..."` match: from that moment the rule matches nothing,
# with no timer, cron job or process, across firewall reloads and reboots.
# The section itself stays in the config, marked expired by
# openwrt-egress-list, until the next add-timed or remove deletes every
# expired entry of ours (printed). Its option ce_expires holds the epoch.
# The clock must be right: before 2025 the router's clock counts as unset
# and add-timed is refused.
#
# Repeat: add-timed of NAME with the same zone, host, protocol and port
# renews it (RENEWED, the new end); with other values it is refused.
#
# Refused (exit 3, nothing changed): a zone that does not exist, the same
# zone on both sides, a NAME that is a section of another kind or another
# entry, a port without tcp/udp, an unset clock. Not found (exit 4):
# remove of no such entry.
#
# Apply: at once, without rollback: the rule only accepts traffic the
# router forwards; it cannot cut the router off from its dispatcher. Then
# the firewall is reloaded. --preview prints the uci changes under
# "PREVIEW - nothing changed" and exits 10.
#
# Output (stdout): a heading, then the changes as uci commands:
#   APPLIED - web allowed until 2026-12-01T18:30:00 (local), 1796149800
#   RENEWED - web allowed until ...
#   REMOVED - web
# Needs root (rpcd sessions, uci over ubus, fw4).
# Exit: 0 applied; 1 failed, nothing changed; 2 usage; 3 refused;
#       4 not found; 10 preview.
#
# POSIX sh for busybox ash: no bashisms.
# shellcheck disable=SC2015  # A && B || bad: bad exits, so it is if-then-else here
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-egress-change.sh add-timed --name NAME --zone ZONE --host ADDR[/P] --minutes M" >&2
    echo "         [--to-zone ZONE] [--proto tcp|udp|tcpudp|any] [--port P[-P]] [--preview]" >&2
    echo "       openwrt-egress-change.sh remove --name NAME [--preview]" >&2
    exit 2
}
bad() { echo "openwrt-egress-change: $1" >&2; usage; }
zone_ok() {
    case "$1" in ''|[!A-Za-z]*|*[!A-Za-z0-9_]*) return 1 ;; esac
    [ "${#1}" -le 11 ]
}

sub="${1:-}"
case "$sub" in
    add-timed|remove) shift ;;
    *) usage ;;
esac
name='' zone='' tozone='' host='' minutes='' proto='' port='' preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --name|--zone|--to-zone|--host|--minutes|--proto|--port) [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    v="$2"
    case "$1" in
        --name) cename_ok "$v" || bad "--name: a-z first, then a-z 0-9 _, at most 20, no __ and no _ at the end"; name="$v" ;;
        --zone) zone_ok "$v" || bad "--zone: a firewall zone name"; zone="$v" ;;
        --to-zone) zone_ok "$v" || bad "--to-zone: a firewall zone name"; tozone="$v" ;;
        --host) cidr_any_ok "$v" || bad "--host: an IPv4 or IPv6 address or CIDR"; host="$v" ;;
        --minutes) num_ok "$v" 1 43200 || bad "--minutes: 1-43200"; minutes="$v" ;;
        --proto)
            case "$v" in
                tcp|udp) proto="$v" ;;
                tcpudp) proto="tcp udp" ;;
                any) proto=all ;;
                *) bad "--proto: tcp, udp, tcpudp or any" ;;
            esac ;;
        --port)
            case "$v" in
                *-*) num_ok "${v%-*}" 1 65535 && num_ok "${v#*-}" 1 65535 && [ "${v%-*}" -lt "${v#*-}" ] || bad "--port: a port or a range P-P" ;;
                *) num_ok "$v" 1 65535 || bad "--port: a port 1-65535 or a range P-P" ;;
            esac
            port="$v" ;;
    esac
    shift 2
done
[ -n "$name" ] || bad "--name is required"
if [ "$sub" = add-timed ]; then
    [ -n "$zone" ] && [ -n "$host" ] && [ -n "$minutes" ] || bad "add-timed needs --zone, --host and --minutes"
    [ -n "$tozone" ] || tozone=wan
    [ -n "$proto" ] || proto=all
    [ -z "$port" ] || [ "$proto" != all ] || bad "--port needs --proto tcp, udp or tcpudp"
else
    [ -z "$zone$tozone$host$minutes$proto$port" ] || bad "remove takes --name only (and --preview)"
fi

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
now="$(date +%s)"
if [ "$sub" = add-timed ] && [ "$now" -lt 1735689600 ]; then
    echo "refused, nothing changed: the router's clock reads $(date -u '+%Y-%m-%d') (before 2025): it is not set, and an entry's end is read by that clock" >&2
    exit 3
fi
exp=$((now + ${minutes:-0} * 60))
until_l="$(date -d "@$exp" '+%Y-%m-%dT%H:%M:%S' 2> /dev/null)"
[ "$sub" = remove ] || [ -n "$until_l" ] || { echo "failed: date cannot write the end time; nothing changed" >&2; exit 1; }
case "$host" in *:*) fam=ipv6 ;; *) fam=ipv4 ;; esac

tmp_init openwrt-egress-change
T="$TMPD"
[ "$preview" = 1 ] || refuse_if_pending
uci_rows firewall > "$T/rows"
: > "$T/why"
awk -F "$TAB" -v sub_="$sub" -v name="$name" -v zone="$zone" -v tz="$tozone" -v host="$host" -v proto="$proto" \
    -v port="$port" -v fam="$fam" -v now="$now" -v ex="$exp" -v until="$until_l" -v whyf="$T/why" '
$1 == "S" { t[$2] = $3; n++; sec[n] = $2; next }
{ if (($2 SUBSEP $3) in o) o[$2, $3] = o[$2, $3] " " $4; else o[$2, $3] = $4 }
function no(m) { print m > whyf; bad = 1 }
END {
    s = "ceeg_" name
    # expired entries of ours, not NAME: deleted with this change
    for (i = 1; i <= n; i++) { x = sec[i]; if (x != s && x ~ /^ceeg_/ && t[x] == "rule" && o[x, "ce_expires"] != "" && o[x, "ce_expires"] + 0 < now + 0) gone[x] = 1 }
    if (sub_ == "remove") {
        if (!(s in t)) { for (i = 1; i <= n; i++) if (t[sec[i]] == "rule" && o[sec[i], "name"] == name && sec[i] !~ /^ceeg_/) { no("the rule named " name " (firewall." sec[i] ") was not made by openwrt-egress-change: not removed"); exit }; exit 4 }
        if (t[s] != "rule" || o[s, "ce_managed"] != "openwrt-egress") { no("firewall." s " is not an egress entry of openwrt-egress-change"); exit }
        printf "del\tfirewall\t%s\n", s
        for (x in gone) printf "del\tfirewall\t%s\n", x
        exit
    }
    for (i = 1; i <= n; i++) if (t[sec[i]] == "zone") zn[o[sec[i], "name"]] = 1
    if (!(zone in zn)) no("zone " zone " does not exist")
    if (!(tz in zn)) no("zone " tz " does not exist")
    if (zone == tz) no("the inner and the outer zone are both " zone)
    if (bad) exit
    if (s in t) {
        if (t[s] != "rule" || o[s, "ce_managed"] != "openwrt-egress") { no("firewall." s " exists and is not an egress entry of openwrt-egress-change"); exit }
        if (o[s, "src"] != zone || o[s, "dest"] != tz || o[s, "dest_ip"] != host || o[s, "proto"] != proto || o[s, "dest_port"] != port) { no("egress entry " name " exists with other values (remove it first)"); exit }
        printf "set\tfirewall\t%s\tstop_date\t%s\n", s, until
        printf "set\tfirewall\t%s\tce_expires\t%s\n", s, ex
        print "renew" > (whyf ".renew")
    } else {
        printf "add\tfirewall\trule\t%s\n", s
        printf "set\tfirewall\t%s\tname\t%s\n", s, name
        printf "set\tfirewall\t%s\tsrc\t%s\n", s, zone
        printf "set\tfirewall\t%s\tdest\t%s\n", s, tz
        printf "set\tfirewall\t%s\tdest_ip\t%s\n", s, host
        printf "set\tfirewall\t%s\tfamily\t%s\n", s, fam
        printf "set\tfirewall\t%s\tproto\t%s\n", s, proto
        if (port != "") printf "set\tfirewall\t%s\tdest_port\t%s\n", s, port
        printf "set\tfirewall\t%s\ttarget\tACCEPT\n", s
        printf "set\tfirewall\t%s\tstop_date\t%s\n", s, until
        printf "set\tfirewall\t%s\tce_expires\t%s\n", s, ex
        printf "set\tfirewall\t%s\tce_managed\topenwrt-egress\n", s
    }
    for (x in gone) printf "del\tfirewall\t%s\n", x
}' "$T/rows" > "$T/plan"
rc=$?
if [ "$rc" = 4 ]; then
    echo "not found: no egress entry named $name; nothing changed" >&2
    exit 4
fi
if [ "$rc" != 0 ]; then
    echo "failed: the checks could not run (awk exited $rc); nothing changed" >&2
    exit 1
fi
if [ -s "$T/why" ]; then
    echo "refused, nothing changed:" >&2
    sed 's/^/  /' "$T/why" >&2
    exit 3
fi
if [ "$sub" = remove ]; then
    head="REMOVED - $name"
elif [ -f "$T/why.renew" ]; then
    head="RENEWED - $name allowed until $until_l (local), $exp"
else
    head="APPLIED - $name allowed until $until_l (local), $exp"
fi
if [ "$preview" = 1 ]; then
    echo "PREVIEW - nothing changed (would be: $head)"
    plan_print "$T/plan"
    exit 10
fi
if ! apply_now "$T/plan" "egress-$sub" "$name"; then
    echo "failed, nothing changed: $FAIL_WHY" >&2
    log "egress $sub $name failed, nothing changed: $FAIL_WHY"
    exit 1
fi
service_reload firewall
echo "$head"
plan_print "$T/plan"
echo "$RELOAD_NOTE"
exit 0
