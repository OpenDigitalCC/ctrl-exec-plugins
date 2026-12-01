#!/bin/sh
# openwrt-port-forward-change - add or remove a port forward (a uci firewall
# redirect, target DNAT), applied with rollback.
#
#   openwrt-port-forward-change.sh add --name NAME --zone ZONE --proto tcp|udp|tcpudp
#       --port P[-P] --to A.B.C.D [--to-port P] [--from SRC[,SRC..]]
#       [--window SECONDS] [--preview]
#   openwrt-port-forward-change.sh remove --name NAME [--window SECONDS] [--preview]
#
# add     forwards PROTO port P (or a range P-P) arriving from zone ZONE (the
#         outer zone, such as wan) to A.B.C.D, port --to-port (default: the
#         same port; not with a range). --from allows only those sources
#         (IPv4 addresses or CIDRs, at most 8, separated by commas); without
#         it any source. Made: firewall.cepf_<NAME> (redirect: name NAME,
#         target DNAT, src ZONE, proto, src_dport, dest = the zone of the
#         network that holds A.B.C.D, dest_ip, dest_port, family ipv4, and
#         src_ip with --from). fw4 takes one src_ip per redirect, so each
#         further --from source is a section of its own, cepf_<NAME>__2,
#         cepf_<NAME>__3 ..., the same but for src_ip. IPv4 only: a port
#         forward is DNAT.
# remove  deletes the sections add made for NAME (cepf_<NAME> and
#         cepf_<NAME>__<N>, of type redirect). Only those: a forward made by
#         LuCI or by hand is never removed (it could be the one the router's
#         own access depends on).
#
# NAME: a-z first, then a-z 0-9 _, at most 20, no "__", no "_" at the end. A
# forward that is there already, identical, is not made twice: "NO CHANGE",
# exit 0.
#
# Refused (exit 3, nothing changed): a NAME that exists (any other way);
# a ZONE that does not exist; an inner address in no network of the router,
# in a network no zone lists, in ZONE itself, or the network, broadcast or
# router address of its network; an enabled DNAT forward from ZONE (any, also
# by hand) whose protocol and port overlap; remove of a NAME whose redirect
# this script did not make; an apply with rollback pending.
# Not found (exit 4): remove of a NAME with no forward at all.
#
# Apply: a forward can cut the router off from its dispatcher (the outer
# port of a forward from the dispatcher's zone takes the agent's port away),
# so it is applied as openwrt-network-add is: staged in an rpcd session,
# applied with rollback, and rpcd restores the firewall config after WINDOW
# seconds (default 60, 10-600) unless `openwrt-network-confirm.sh confirm
# NAME` runs first. --preview prints the uci changes under "PREVIEW -
# nothing changed" and exits 10; the checks run first.
#
# Output (stdout): a heading line, then the changes as uci commands:
#   APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm web
#   PREVIEW - nothing changed
#   NO CHANGE - port forward web is there already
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
    echo "usage: openwrt-port-forward-change.sh add --name NAME --zone ZONE --proto tcp|udp|tcpudp" >&2
    echo "         --port P[-P] --to A.B.C.D [--to-port P] [--from SRC[,SRC..]] [--window SECONDS] [--preview]" >&2
    echo "       openwrt-port-forward-change.sh remove --name NAME [--window SECONDS] [--preview]" >&2
    exit 2
}
bad() { echo "openwrt-port-forward-change: $1" >&2; usage; }

# port_ok VALUE: a port 1-65535, or a range P-P with the first below the last
port_ok() {
    case "$1" in
        *-*) num_ok "${1%-*}" 1 65535 && num_ok "${1#*-}" 1 65535 && [ "${1%-*}" -lt "${1#*-}" ] ;;
        *) num_ok "$1" 1 65535 ;;
    esac
}
# cidr4_ok VALUE: an IPv4 address, or one with /0-32
cidr4_ok() {
    case "$1" in
        */*) ip4_ok "${1%/*}" && num_ok "${1#*/}" 0 32 ;;
        *) ip4_ok "$1" ;;
    esac
}

sub="${1:-}"
case "$sub" in
    add|remove) shift ;;
    *) usage ;;
esac
name='' zone='' proto='' port='' to='' toport='' from='' window=60 preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --name|--zone|--proto|--port|--to|--to-port|--from|--window) [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    v="$2"
    case "$1" in
        --name) cename_ok "$v" || bad "--name: a-z first, then a-z 0-9 _, at most 20, no __ and no _ at the end"; name="$v" ;;
        --zone)
            case "$v" in ''|[!A-Za-z]*|*[!A-Za-z0-9_]*) bad "--zone: a firewall zone name" ;; esac
            [ "${#v}" -le 11 ] || bad "--zone: at most 11 characters"
            zone="$v" ;;
        --proto)
            case "$v" in
                tcp|udp) proto="$v" ;;
                tcpudp) proto="tcp udp" ;;
                *) bad "--proto: tcp, udp or tcpudp" ;;
            esac ;;
        --port) port_ok "$v" || bad "--port: a port 1-65535 or a range P-P"; port="$v" ;;
        --to) ip4_ok "$v" || bad "--to: an IPv4 address, A.B.C.D"; to="$v" ;;
        --to-port) num_ok "$v" 1 65535 || bad "--to-port: a port 1-65535"; toport="$v" ;;
        --from)
            rest="$v,"
            k=0
            while [ -n "$rest" ]; do
                f="${rest%%,*}"
                rest="${rest#*,}"
                cidr4_ok "$f" || bad "--from: IPv4 addresses or CIDRs separated by commas"
                case " $from " in *" $f "*) bad "--from names $f twice" ;; esac
                from="${from:+$from }$f"
                k=$((k + 1))
            done
            [ "$k" -le 8 ] || bad "--from: at most 8 sources" ;;
        --window) window_ok "$v" || bad "--window: seconds, 10-600"; window="$v" ;;
    esac
    shift 2
done
[ -n "$name" ] || bad "--name is required"
if [ "$sub" = add ]; then
    [ -n "$zone" ] && [ -n "$proto" ] && [ -n "$port" ] && [ -n "$to" ] || bad "add needs --zone, --proto, --port and --to"
    case "$port" in *-*) [ -z "$toport" ] || bad "--to-port cannot go with a port range (the inner ports are the outer ones)" ;; esac
    [ -n "$toport" ] || toport="$port"
else
    [ -z "$zone$proto$port$to$toport$from" ] || bad "remove takes --name only (and --window, --preview)"
fi

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
tmp_init openwrt-port-forward-change
T="$TMPD"
[ "$preview" = 1 ] || refuse_if_pending

uci_rows firewall | sed "s/^/firewall$TAB/" > "$T/rows"
uci_rows network | sed "s/^/network$TAB/" >> "$T/rows"
: > "$T/why"
: > "$T/have"
: > "$T/exists"
awk -F "$TAB" -v sub_="$sub" -v name="$name" -v zone="$zone" -v proto="$proto" -v port="$port" \
    -v to="$to" -v toport="$toport" -v from="$from" -v whyf="$T/why" -v havef="$T/have" -v existf="$T/exists" "$NET_AWK"'
$1 == "network" { net_row(); next }
$1 == "firewall" && $2 == "S" { ft[$3] = $4; nf++; fs[nf] = $3; next }
$1 == "firewall" {
    # test, then assign (busybox awk makes the element before the right-hand side)
    if (($3 SUBSEP $4) in fo) fo[$3, $4] = fo[$3, $4] " " $5; else fo[$3, $4] = $5
    if ($2 == "O") forder[$3] = forder[$3] SUBSEP $4
    next
}
function no(msg) { print msg > whyf; bad = 1 }
function mine(s) { return s == "cepf_" name || s ~ ("^cepf_" name "__[0-9]+$") }
function lo(p) { return (index(p, "-") ? substr(p, 1, index(p, "-") - 1) : p) + 0 }
function hi(p) { return (index(p, "-") ? substr(p, index(p, "-") + 1) : p) + 0 }
function pshare(a, b,    x) { if (a == "" || b == "") return 1; if (a == "all" || b == "all") return 1; return (index(" " a " ", " tcp ") && index(" " b " ", " tcp ")) || (index(" " a " ", " udp ") && index(" " b " ", " udp ")) }
END {
    if (sub_ == "remove") {
        for (i = 1; i <= nf; i++) { s = fs[i]; if (mine(s) && ft[s] == "redirect") { printf "del\tfirewall\t%s\n", s; h++ } }
        if (h) exit
        for (i = 1; i <= nf; i++) { s = fs[i]; if (ft[s] == "redirect" && fo[s, "name"] == name) { no("the forward named " name " (firewall." s ") was not made by openwrt-port-forward-change: not removed"); exit } }
        exit 4
    }
    # what is there for NAME, in the plan form, to tell a repeat
    for (i = 1; i <= nf; i++) {
        s = fs[i]
        if (!mine(s)) continue
        printf "add\tfirewall\t%s\t%s\n", ft[s], s > havef
        k = split(substr(forder[s], 2), ol, SUBSEP)
        for (j = 1; j <= k; j++) printf "set\tfirewall\t%s\t%s\t%s\n", s, ol[j], fo[s, ol[j]] > havef
    }
    for (i = 1; i <= nf; i++) if (ft[fs[i]] == "zone") zn[fo[fs[i], "name"]] = fs[i]
    if (!(zone in zn)) no("zone " zone " does not exist")
    for (i = 1; i <= nf; i++) if (mine(fs[i])) { print "firewall." fs[i] " exists (a port forward named " name ", made otherwise)" > existf; break }
    # the inner side: the network that holds the address, and its zone
    net_done()
    a = ip2n(to); k = net_of(a); dz = ""
    if (k == 0) no(to " lies in no network of the router")
    else {
        if (a == nbase[k] || a == nbase[k] + nsize[k] - 1) no(to " is the network or broadcast address of network " nnet[k])
        if (a == nrouter[k]) no(to " is the router address of network " nnet[k])
        for (z in zn) if (index(" " fo[zn[z], "network"] " ", " " nnet[k] " ")) dz = z
        if (dz == "") no("network " nnet[k] " (which holds " to ") is in no firewall zone")
        else if (dz == zone) no(to " is in zone " zone " itself (network " nnet[k] ")")
    }
    # an enabled DNAT forward from the same zone on a shared port
    for (i = 1; i <= nf; i++) {
        s = fs[i]
        if (ft[s] != "redirect" || mine(s) || fo[s, "enabled"] == "0") continue
        if (fo[s, "target"] != "" && fo[s, "target"] != "DNAT") continue
        if (fo[s, "src"] != zone || fo[s, "src_dport"] == "" || !pshare(fo[s, "proto"], proto)) continue
        if (lo(fo[s, "src_dport"]) <= hi(port) && lo(port) <= hi(fo[s, "src_dport"])) no("firewall." s " (" fo[s, "name"] ") forwards " fo[s, "proto"] " port " fo[s, "src_dport"] " from " zone " already")
    }
    if (bad) exit
    n = split(from, fl, " "); if (n == 0) n = 1
    for (j = 1; j <= n; j++) {
        s = "cepf_" name (j > 1 ? "__" j : "")
        printf "add\tfirewall\tredirect\t%s\n", s
        printf "set\tfirewall\t%s\tname\t%s\n", s, name
        printf "set\tfirewall\t%s\ttarget\tDNAT\n", s
        printf "set\tfirewall\t%s\tsrc\t%s\n", s, zone
        printf "set\tfirewall\t%s\tproto\t%s\n", s, proto
        printf "set\tfirewall\t%s\tsrc_dport\t%s\n", s, port
        printf "set\tfirewall\t%s\tdest\t%s\n", s, dz
        printf "set\tfirewall\t%s\tdest_ip\t%s\n", s, to
        printf "set\tfirewall\t%s\tdest_port\t%s\n", s, toport
        printf "set\tfirewall\t%s\tfamily\tipv4\n", s
        if (fl[j] != "") printf "set\tfirewall\t%s\tsrc_ip\t%s\n", s, fl[j]
    }
}' "$T/rows" > "$T/plan"
rc=$?
if [ "$rc" = 4 ]; then
    echo "not found: no port forward named $name; nothing changed" >&2
    exit 4
fi
if [ "$rc" != 0 ]; then
    # a plan made by a failing awk may be part of one: never apply it
    echo "failed: the checks could not run (awk exited $rc); nothing changed" >&2
    exit 1
fi
# NAME there already: a repeat (exactly what add would make) is no change,
# anything else is refused
if [ -s "$T/have" ]; then
    if [ ! -s "$T/why" ] && cmp -s "$T/have" "$T/plan"; then
        echo "NO CHANGE - port forward $name is there already"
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

if [ "$sub" = add ]; then check="firewall.cepf_$name=present"; else check="firewall.cepf_$name=absent"; fi
if ! apply_plan "$T/plan" "port-forward-$sub" "$name" "$window" "$check"; then
    echo "failed, nothing changed: $FAIL_WHY" >&2
    log "port-forward $sub $name failed, nothing changed: $FAIL_WHY"
    exit 1
fi
echo "APPLIED - rollback in $window s unless confirmed: openwrt-network-confirm confirm $name"
plan_print "$T/plan"
exit 0
