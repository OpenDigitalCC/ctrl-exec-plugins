#!/bin/sh
# openwrt-firewall-rule-change - add or remove a named firewall rule (a uci
# firewall rule section), IPv4 and IPv6, applied with rollback.
#
#   openwrt-firewall-rule-change.sh add --name NAME --src ZONE --dest ZONE|router
#       --target accept|reject|drop [--proto tcp|udp|tcpudp|icmp|any] [--port P[-P][,P[-P]..]]
#       [--src-ip ADDR[,ADDR..]] [--src-mac MAC[,MAC..]] [--dest-ip ADDR[,ADDR..]]
#       [--family 4|6] [--window SECONDS] [--preview]
#   openwrt-firewall-rule-change.sh remove --name NAME [--window SECONDS] [--preview]
#
# add     makes firewall.cerule_<NAME>: name NAME, src ZONE, dest ZONE (none
#         with "router": the rule is for traffic to the router itself),
#         src_ip, src_mac and dest_ip lists, proto, dest_port, family, target.
#         ADDR is an IPv4 or IPv6 address or prefix (192.0.2.10,
#         198.51.100.0/24, 2001:db8::20, 2001:db8:5::/48), at most 16 per
#         list: an inbound IPv6 rule names the outside hosts allowed in with
#         --src-ip. --proto defaults to any; --port (the destination ports)
#         needs tcp, udp or tcpudp. --port is one port or range, or a list
#         of them separated by commas (80,443,2222,7443 or 22,8000-8010):
#         each a port 1-65535 or a range P1-P2 with P1 <= P2, none named
#         twice or inside another, at most 16; the rule gets them all as
#         one dest_port, space-separated (dest_port '80 443 2222 7443'). A
#         bad entry is a usage error naming that entry. --src-mac names the
#         source by MAC address, six pairs of hex digits joined by ":", at
#         most 16, none twice, written in lower case as a src_mac list: the
#         rule follows a machine whose address changes with its DHCP lease.
#         With --src-ip too, a packet must match both. A MAC says nothing
#         about the family. It matches only a source on the same layer-2
#         segment as the router (behind another router, the packet carries
#         that router's MAC), and its owner can set it: it identifies a
#         machine, it does not authenticate it. The family is the addresses' (both lists
#         IPv4: ipv4; both IPv6: ipv6; mixed: none, fw4 then makes the rule
#         for each family it can), or --family; an address of another
#         family than --family, or a source list of one family and a
#         destination list of the other, is a usage error (the rule could
#         never match).
# remove  deletes firewall.cerule_<NAME>. Only rules this script made: a
#         rule made by LuCI or by hand (it may be the one that lets the
#         dispatcher in) is never removed.
#
# NAME: a-z first, then a-z 0-9 _, at most 20 characters, no "__", no "_" at
# the end (the section is cerule_<NAME>: uci's limits on a name). A
# rule that is there already, identical, is not made twice: "NO CHANGE",
# exit 0.
#
# Refused (exit 3, nothing changed): a zone that does not exist; a NAME that
# exists made otherwise; remove of a rule this script did not make; an
# apply with rollback pending. Not found (exit 4): remove of no such rule.
#
# Apply: a rule can cut the router off from its dispatcher (a reject of the
# dispatcher's traffic to the router), so it is applied as
# openwrt-network-add is: staged in an rpcd session, applied with rollback,
# and rpcd restores the firewall config after WINDOW seconds (default 60,
# 10-600) unless `openwrt-network-confirm.sh confirm NAME` runs first.
# --preview prints the uci changes under "PREVIEW - nothing changed" and exits
# 10; the checks run first.
#
# Output (stdout): a heading line, then the changes as uci commands:
#   APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm ssh6
#   PREVIEW - nothing changed
#   NO CHANGE - firewall rule ssh6 is there already
# Refusals and failures go to stderr.
#
# Needs root (rpcd sessions and uci writes over ubus).
# Exit: 0 applied pending confirm (or no change); 1 failed, nothing changed;
#       2 usage; 3 refused, nothing changed; 4 not found; 10 preview.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /var/run; leave it unset.
# shellcheck disable=SC2015  # A && B || bad: bad exits, so it is if-then-else here
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-firewall-rule-change.sh add --name NAME --src ZONE --dest ZONE|router" >&2
    echo "         --target accept|reject|drop [--proto tcp|udp|tcpudp|icmp|any] [--port P[-P][,P[-P]..]]" >&2
    echo "         [--src-ip ADDR[,ADDR..]] [--src-mac MAC[,MAC..]] [--dest-ip ADDR[,ADDR..]] [--family 4|6]" >&2
    echo "         [--window SECONDS] [--preview]" >&2
    echo "       openwrt-firewall-rule-change.sh remove --name NAME [--window SECONDS] [--preview]" >&2
    echo "  NAME: a-z first, then a-z 0-9 _, at most 20 characters (no __, no _ at the end)" >&2
    echo "  --port: up to 16 ports or ranges P1-P2 (P1 <= P2), separated by commas, such as 80,443,8000-8010" >&2
    echo "  --src-mac: up to 16 MAC addresses (aa:bb:cc:00:00:01), separated by commas; with --src-ip both must match." >&2
    echo "    A MAC matches only a machine on the same layer-2 segment as the router, and its owner can set it:" >&2
    echo "    it identifies a machine, it does not authenticate it" >&2
    exit 2
}
bad() { echo "openwrt-firewall-rule-change: $1" >&2; usage; }

zone_ok() {
    case "$1" in ''|[!A-Za-z]*|*[!A-Za-z0-9_]*) return 1 ;; esac
    [ "${#1}" -le 11 ]
}
# port_list VALUE: the ports and ranges of VALUE (commas) space-separated in
# PORTS, in the order given; a bad entry is a usage error naming it
port_list() {
    PORTS='' pl_spans='' pl_rest="$1,"
    pl_k=0
    while [ -n "$pl_rest" ]; do
        pl_x="${pl_rest%%,*}"
        pl_rest="${pl_rest#*,}"
        case "$pl_x" in
            '') bad "--port: an empty entry (a comma at an end, or two together)" ;;
            *-*-*) bad "--port: $pl_x is not a port or a range P1-P2" ;;
            *-*)
                pl_lo="${pl_x%-*}" pl_hi="${pl_x#*-}"
                num_ok "$pl_lo" 1 65535 && num_ok "$pl_hi" 1 65535 || bad "--port: $pl_x is not a range P1-P2 of ports 1-65535"
                [ "$pl_lo" -le "$pl_hi" ] || bad "--port: $pl_x runs backwards (P1 must not be above P2)" ;;
            *)
                num_ok "$pl_x" 1 65535 || bad "--port: $pl_x is not a port 1-65535"
                pl_lo="$pl_x" pl_hi="$pl_x" ;;
        esac
        # each entry before: LO:HI:ENTRY
        for pl_s in $pl_spans; do
            pl_a="${pl_s%%:*}" pl_s="${pl_s#*:}"
            pl_b="${pl_s%%:*}" pl_s="${pl_s#*:}"
            [ "$pl_x" != "$pl_s" ] || bad "--port names $pl_x twice"
            [ "$pl_hi" -lt "$pl_a" ] || [ "$pl_lo" -gt "$pl_b" ] || bad "--port: $pl_x overlaps $pl_s"
        done
        pl_spans="$pl_spans $pl_lo:$pl_hi:$pl_x"
        PORTS="${PORTS:+$PORTS }$pl_x"
        pl_k=$((pl_k + 1))
    done
    [ "$pl_k" -le 16 ] || bad "--port: at most 16 ports or ranges"
}
# addr_fam VALUE: prints 4 or 6 for an IPv4 or IPv6 address or prefix; 1 if
# it is neither
addr_fam() {
    case "$1" in
        */*/*) return 1 ;;
        */*) a="${1%/*}" p="${1#*/}" ;;
        *) a="$1" p='' ;;
    esac
    if ip4_ok "$a"; then
        [ -z "$p" ] || num_ok "$p" 0 32 || return 1
        echo 4
    elif ip6_ok "$a"; then
        [ -z "$p" ] || num_ok "$p" 0 128 || return 1
        echo 6
    else
        return 1
    fi
}
# addr_list FLAG VALUE: the addresses of VALUE (commas) space-separated in
# LIST, their families in FAMS ("4", "6" or "4 6")
addr_list() {
    LIST='' FAMS='' rest="$2,"
    k=0
    while [ -n "$rest" ]; do
        x="${rest%%,*}"
        rest="${rest#*,}"
        f="$(addr_fam "$x")" || bad "$1: IPv4 or IPv6 addresses or prefixes separated by commas"
        x="$(echo "$x" | tr 'A-F' 'a-f')"
        case " $LIST " in *" $x "*) bad "$1 names $x twice" ;; esac
        LIST="${LIST:+$LIST }$x"
        case " $FAMS " in *" $f "*) ;; *) FAMS="${FAMS:+$FAMS }$f" ;; esac
        k=$((k + 1))
    done
    [ "$k" -le 16 ] || bad "$1: at most 16 addresses"
}
# mac_list VALUE: the MAC addresses of VALUE (commas) space-separated in
# MACS, in lower case, in the order given; a bad entry is a usage error
# naming it
mac_list() {
    MACS='' ml_rest="$1,"
    ml_k=0
    while [ -n "$ml_rest" ]; do
        ml_x="${ml_rest%%,*}"
        ml_rest="${ml_rest#*,}"
        [ -n "$ml_x" ] || bad "--src-mac: an empty entry (a comma at an end, or two together)"
        mac_ok "$ml_x" || bad "--src-mac: $ml_x is not six pairs of hex digits joined by : (aa:bb:cc:00:00:01)"
        ml_x="$(echo "$ml_x" | tr 'A-F' 'a-f')"
        case " $MACS " in *" $ml_x "*) bad "--src-mac names $ml_x twice" ;; esac
        MACS="${MACS:+$MACS }$ml_x"
        ml_k=$((ml_k + 1))
    done
    [ "$ml_k" -le 16 ] || bad "--src-mac: at most 16 MAC addresses"
}

sub="${1:-}"
case "$sub" in
    add|remove) shift ;;
    *) usage ;;
esac
name='' src='' dest='' target='' proto='' port='' sips='' smacs='' dips='' sfam='' dfam='' family='' window=60 preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --name|--src|--dest|--target|--proto|--port|--src-ip|--src-mac|--dest-ip|--family|--window) [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    v="$2"
    case "$1" in
        --name) cename_ok "$v" || bad "--name: a-z first, then a-z 0-9 _, at most 20 characters, no __ and no _ at the end"; name="$v" ;;
        --src) zone_ok "$v" || bad "--src: a firewall zone name"; src="$v" ;;
        --dest) [ "$v" = router ] || zone_ok "$v" || bad "--dest: a firewall zone name, or router"; dest="$v" ;;
        --target)
            case "$v" in
                accept) target=ACCEPT ;; reject) target=REJECT ;; drop) target=DROP ;;
                *) bad "--target: accept, reject or drop" ;;
            esac ;;
        --proto)
            case "$v" in
                tcp|udp|icmp) proto="$v" ;;
                tcpudp) proto="tcp udp" ;;
                any) proto=all ;;
                *) bad "--proto: tcp, udp, tcpudp, icmp or any" ;;
            esac ;;
        --port) port_list "$v"; port="$PORTS" ;;
        --src-ip) addr_list --src-ip "$v"; sips="$LIST"; sfam="$FAMS" ;;
        --src-mac) mac_list "$v"; smacs="$MACS" ;;
        --dest-ip) addr_list --dest-ip "$v"; dips="$LIST"; dfam="$FAMS" ;;
        --family)
            case "$v" in 4) family=ipv4 ;; 6) family=ipv6 ;; *) bad "--family: 4 or 6" ;; esac ;;
        --window) window_ok "$v" || bad "--window: seconds, 10-600"; window="$v" ;;
    esac
    shift 2
done
[ -n "$name" ] || bad "--name is required"
if [ "$sub" = add ]; then
    [ -n "$src" ] && [ -n "$dest" ] && [ -n "$target" ] || bad "add needs --src, --dest and --target"
    [ -n "$proto" ] || proto=all
    if [ -n "$port" ]; then
        case "$proto" in tcp|udp|"tcp udp") ;; *) bad "--port needs --proto tcp, udp or tcpudp" ;; esac
    fi
    # the family: --family, else the addresses' own
    has4=0 has6=0
    case " $sfam $dfam " in *" 4 "*) has4=1 ;; esac
    case " $sfam $dfam " in *" 6 "*) has6=1 ;; esac
    if [ -n "$family" ]; then
        f="${family#ipv}"
        for x in $sfam $dfam; do [ "$x" = "$f" ] || bad "--family $f, but an address is IPv$x"; done
    else
        [ "$has4$has6" = 10 ] && family=ipv4
        [ "$has4$has6" = 01 ] && family=ipv6
        [ "$sfam" = 4 ] && [ "$dfam" = 6 ] && bad "--src-ip is IPv4 only and --dest-ip IPv6 only: the rule could never match"
        [ "$sfam" = 6 ] && [ "$dfam" = 4 ] && bad "--src-ip is IPv6 only and --dest-ip IPv4 only: the rule could never match"
    fi
else
    [ -z "$src$dest$target$proto$port$sips$smacs$dips$family" ] || bad "remove takes --name only (and --window, --preview)"
fi

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
tmp_init openwrt-firewall-rule-change
T="$TMPD"
[ "$preview" = 1 ] || refuse_if_pending

uci_rows firewall > "$T/rows"
: > "$T/why"
: > "$T/have"
: > "$T/exists"
s="cerule_$name"
awk -F "$TAB" -v sub_="$sub" -v name="$name" -v sec="$s" -v src="$src" -v dest="$dest" -v whyf="$T/why" \
    -v havef="$T/have" -v existf="$T/exists" '
$1 == "S" { ft[$2] = $3; nf++; fs[nf] = $2; next }
{
    # test, then assign (busybox awk makes the element before the right-hand side)
    if (($2 SUBSEP $3) in fo) fo[$2, $3] = fo[$2, $3] " " $4
    else { fo[$2, $3] = $4; forder[$2] = forder[$2] SUBSEP $3; fk[$2, $3] = $1 }
}
function no(msg) { print msg > whyf }
END {
    if (sub_ == "remove") {
        if (ft[sec] == "rule") exit
        for (i = 1; i <= nf; i++) { s = fs[i]; if (ft[s] == "rule" && fo[s, "name"] == name) { no("the rule named " name " (firewall." s ") was not made by openwrt-firewall-rule-change: not removed"); exit } }
        exit 4
    }
    if (sec in ft) {
        printf "add\tfirewall\t%s\t%s\n", ft[sec], sec > havef
        k = split(substr(forder[sec], 2), ol, SUBSEP)
        for (j = 1; j <= k; j++) printf "%s\tfirewall\t%s\t%s\t%s\n", (fk[sec, ol[j]] == "L" ? "list" : "set"), sec, ol[j], fo[sec, ol[j]] > havef
        print "firewall." sec " exists (a rule named " name ", made otherwise)" > existf
    }
    for (i = 1; i <= nf; i++) if (ft[fs[i]] == "zone") zn[fo[fs[i], "name"]] = 1
    if (!(src in zn)) no("zone " src " does not exist (--src)")
    if (dest != "router" && !(dest in zn)) no("zone " dest " does not exist (--dest)")
}' "$T/rows"
rc=$?
if [ "$rc" = 4 ]; then
    echo "not found: no firewall rule named $name; nothing changed" >&2
    exit 4
fi
if [ "$rc" != 0 ]; then
    echo "failed: the checks could not run (awk exited $rc); nothing changed" >&2
    exit 1
fi

if [ "$sub" = remove ]; then
    [ -s "$T/why" ] || printf 'del\tfirewall\t%s\n' "$s" > "$T/plan"
else
    {
        printf 'add\tfirewall\trule\t%s\n' "$s"
        printf 'set\tfirewall\t%s\tname\t%s\n' "$s" "$name"
        printf 'set\tfirewall\t%s\tsrc\t%s\n' "$s" "$src"
        [ "$dest" = router ] || printf 'set\tfirewall\t%s\tdest\t%s\n' "$s" "$dest"
        [ -z "$sips" ] || printf 'list\tfirewall\t%s\tsrc_ip\t%s\n' "$s" "$sips"
        [ -z "$smacs" ] || printf 'list\tfirewall\t%s\tsrc_mac\t%s\n' "$s" "$smacs"
        [ -z "$dips" ] || printf 'list\tfirewall\t%s\tdest_ip\t%s\n' "$s" "$dips"
        printf 'set\tfirewall\t%s\tproto\t%s\n' "$s" "$proto"
        [ -z "$port" ] || printf 'set\tfirewall\t%s\tdest_port\t%s\n' "$s" "$port"
        [ -z "$family" ] || printf 'set\tfirewall\t%s\tfamily\t%s\n' "$s" "$family"
        printf 'set\tfirewall\t%s\ttarget\t%s\n' "$s" "$target"
    } > "$T/plan"
fi
# NAME there already: a repeat (exactly what add would make) is no change,
# anything else is refused
if [ -s "$T/have" ]; then
    if [ ! -s "$T/why" ] && cmp -s "$T/have" "$T/plan"; then
        echo "NO CHANGE - firewall rule $name is there already"
        plan_print "$T/have"
        exit 0
    fi
    cat "$T/exists" >> "$T/why"
fi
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

if [ "$sub" = add ]; then check="firewall.$s=present"; else check="firewall.$s=absent"; fi
if ! apply_plan "$T/plan" "rule-$sub" "$name" "$window" "$check"; then
    echo "failed, nothing changed: $FAIL_WHY" >&2
    log "rule $sub $name failed, nothing changed: $FAIL_WHY"
    exit 1
fi
echo "APPLIED - rollback in $window s unless confirmed: openwrt-network-confirm confirm $name"
plan_print "$T/plan"
exit 0
