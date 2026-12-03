#!/bin/sh
# openwrt-dns-serve-change - let one outside zone ask the router's dnsmasq
# for the router's domain, and nothing else: a second dnsmasq instance bound
# to that zone's interface, the firewall rule that lets the named source in,
# made and removed together. Applied with rollback.
#
#   openwrt-dns-serve-change.sh allow --zone ZONE --src-ip CIDR [--window SECONDS] [--preview]
#   openwrt-dns-serve-change.sh deny --zone ZONE [--window SECONDS] [--preview]
#
# Why a second instance: dnsmasq has no per-interface or per-source rule for
# recursion. The router's own dnsmasq (the "main" instance) answers every name
# for the clients it serves, so an interface it listens on would get that
# recursion too. So the main instance is told to leave ZONE's interface alone
# (notinterface) and a second instance, which has no upstream server but the
# main instance, listens there:
#
#   source --> ZONE's interface --> instance ceserve_ZONE --> 127.0.0.1 --> main
#                                     server=/DOMAIN/127.0.0.1               answers
#                                     noresolv, no other server              DOMAIN
#
# Names under DOMAIN are forwarded to the main instance on 127.0.0.1, which
# answers them as it does for its own clients: DHCP lease names, host and
# domain records and address entries alike (the second instance cannot read
# the main instance's leases itself, so forwarding is how lease names are
# served). Every other name has no server to go to: dnsmasq answers REFUSED.
#
# allow   makes, in one apply:
#   dhcp.ceserve_ZONE (a dnsmasq section, marker ce_managed
#     openwrt-dns-serve; ce_zone, ce_src_ip): list interface = the networks of
#     ZONE; list notinterface lo (a second instance would otherwise bind
#     127.0.0.1, which the main instance holds); noresolv 1 (no upstream from
#     the resolv file); list server '/DOMAIN/127.0.0.1' (the main instance's
#     port when it has one); localservice 0 (the source need not be on the
#     zone's own subnet: the firewall rule is the list of who may ask);
#     rebind_protection 0 (it would drop the private addresses the domain
#     answers with: its only upstream is the main instance); boguspriv 0;
#     cachesize 0; localuse 0 (it leaves /tmp/resolv.conf to the main
#     instance); leasefile /tmp/dhcp.leases.ceserve_ZONE (never the main
#     instance's); nonwildcard 1.
#   dhcp.@dnsmasq[0] (the main instance): ZONE's networks added to its
#     notinterface list when it has no interface list (those added are
#     recorded in ce_main_notif on the instance section, so deny removes
#     exactly those); nothing else of it changes.
#   firewall.ceserve_ZONE (a rule, marker ce_managed openwrt-dns-serve):
#     src ZONE, src_ip CIDR, proto tcp udp, dest_port 53 to the router,
#     family ipv4, target ACCEPT.
# deny    deletes both sections and takes back what allow added to the main
#         instance's notinterface list; the lists come back as they were (an
#         emptied list is deleted). Only sections this plugin made.
#
# ZONE: a firewall zone (at most 11 characters: letters, digits, _). CIDR: an
# IPv4 address or A.B.C.D/N, N 1-32. One serve per zone; allow again with the
# same values is "NO CHANGE", with others it is refused (deny first).
#
# Refused (exit 3, nothing changed): a ZONE that does not exist or has no
# network, or holds loopback; no dnsmasq section, or the main instance
# disabled, or with port 0, or with an interface list that lacks loopback or
# names the zone's network, or a notinterface list that holds loopback; no
# domain set (openwrt-dns-domain-change set --domain ...); a DHCP pool that
# serves one of the zone's networks (a second instance would serve DHCP
# there too: ignore it with option ignore 1 first); a section named
# ceserve_ZONE, in dhcp or firewall, that this plugin did not make; deny of
# the same; a list that holds an item with a space; an apply with rollback
# pending. Not found (exit 4): deny of a ZONE with no serve.
#
# What is shared with the main instance: OpenWrt gives every dnsmasq instance
# the dhcp, host, domain, cname sections that carry no `option instance`. The
# second instance therefore also reads the router's host and domain records
# and answers a record's name itself, in the domain or not; names that no
# record, lease or address entry defines are refused. Keep host and domain
# records inside the domain (the usual case) or give them `option instance`.
#
# Apply: staged in an rpcd session and applied with rollback (a firewall
# rule can cut the router off): rpcd restores the dhcp and firewall config
# after WINDOW seconds (default 60, 10-600) unless
# `openwrt-network-confirm.sh confirm dns_serve` runs first. procd starts
# or stops the instance when it reloads dnsmasq. --preview prints the uci
# changes under "PREVIEW - nothing changed" and exits 10; the checks run first.
#
# Output (stdout): a heading line, then the changes as uci commands, then the
# serve:
#   APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_serve
#   PREVIEW - nothing changed
#   NO CHANGE - zone wan is served already: ...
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
    echo "usage: openwrt-dns-serve-change.sh allow --zone ZONE --src-ip CIDR [--window SECONDS] [--preview]" >&2
    echo "       openwrt-dns-serve-change.sh deny --zone ZONE [--window SECONDS] [--preview]" >&2
    exit 2
}
bad() { echo "openwrt-dns-serve-change: $1" >&2; usage; }

sub="${1:-}"
case "$sub" in
    allow|deny) shift ;;
    *) usage ;;
esac
zone='' cidr='' window=60 preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift; continue ;;
        --zone|--src-ip|--window) [ $# -ge 2 ] || bad "$1 needs a value" ;;
        *) bad "unknown argument" ;;
    esac
    v="$2"
    case "$1" in
        --zone)
            case "$v" in ''|[!A-Za-z]*|*[!A-Za-z0-9_]*) bad "--zone: a firewall zone name" ;; esac
            [ "${#v}" -le 11 ] || bad "--zone: at most 11 characters"
            zone="$v" ;;
        --src-ip)
            case "$v" in
                */*)
                    ip4_ok "${v%/*}" && num_ok "${v#*/}" 1 32 || bad "--src-ip: an IPv4 address or A.B.C.D/N, N 1-32 (not /0: name the host or network)" ;;
                *) ip4_ok "$v" || bad "--src-ip: an IPv4 address or A.B.C.D/N, N 1-32" ;;
            esac
            cidr="$v" ;;
        --window) window_ok "$v" || bad "--window: seconds, 10-600"; window="$v" ;;
    esac
    shift 2
done
[ -n "$zone" ] || bad "--zone is required"
if [ "$sub" = allow ]; then
    [ -n "$cidr" ] || bad "allow needs --src-ip"
else
    [ -z "$cidr" ] || bad "deny takes --zone only (and --window, --preview)"
fi

command -v uci > /dev/null 2>&1 || { echo "failed: uci not found; nothing changed" >&2; exit 1; }
tmp_init openwrt-dns-serve-change
T="$TMPD"
[ "$preview" = 1 ] || refuse_if_pending

dnsm_rows "$T/d"
sed "s/^/D$TAB/" "$T/d" > "$T/rows"
uci_rows firewall | sed "s/^/F$TAB/" >> "$T/rows"
: > "$T/why"
: > "$T/noop"
: > "$T/warn"
: > "$T/info"
sec="ceserve_$zone"
awk -F "$TAB" -v sub_="$sub" -v zone="$zone" -v cidr="$cidr" -v sec="$sec" -v whyf="$T/why" -v nof="$T/noop" \
    -v infof="$T/info" "$DNSM_AWK"'
function no(m) { print m > whyf; bad = 1 }
function isour_fw(s) { return fv[s, "ce_managed"] == "openwrt-dns-serve" }
$1 == "D" { if ($2 == "X" || $2 == "S") dm_row($2, $3, $4, ""); else dm_row($2, $3, $4, $5); next }
$1 == "F" {
    if ($2 == "S") { ft[$3] = $4; nf++; fs[nf] = $3; next }
    q = $3 SUBSEP $4
    if (q in fv) fv[q] = fv[q] " " $5; else fv[q] = $5
    next
}
END {
    dm_pick()
    dsec = (dm_type[sec] != "")
    fsec = (sec in ft)
    ours_d = (dsec && dm_type[sec] == "dnsmasq" && dm_o(sec, "ce_managed") == "openwrt-dns-serve")
    ours_f = (fsec && ft[sec] == "rule" && isour_fw(sec))
    if (sub_ == "deny") {
        if (!dsec && !fsec) exit 4
        if (dsec && !ours_d) no("dhcp." sec " was not made by openwrt-dns-serve-change: not removed")
        if (fsec && !ours_f) no("firewall." sec " was not made by openwrt-dns-serve-change: not removed")
        if (bad) exit
        if (dsec) printf "del\tdhcp\t%s\n", dm_rn(sec)
        if (fsec) printf "del\tfirewall\t%s\n", sec
        n = dsec ? dm_c(sec, "ce_main_notif") : 0
        if (n > 0) {
            if (DM_MAINR == "") { no("the real name of the main dnsmasq section is unknown (uci -X show dhcp)"); exit }
            dm_nl_load(DM_MAIN, "notinterface")
            if (dm_nl_spaced()) { no("the notinterface list of dhcp." DM_MAIN " has an item with a space: not rewritten"); exit }
            for (i = 1; i <= n; i++) {
                it = dm_i(sec, "ce_main_notif", i); keep = 0
                for (j = 1; j <= DM_NSERVE; j++) if (DM_SERVE[j] != sec && dm_has(DM_SERVE[j], "interface", it)) keep = 1
                if (!keep) dm_nl_del(it)
            }
            dm_nl_emit(DM_MAIN, "notinterface")
        }
        printf "removed: serve zone=%s src=%s (dhcp.%s%s, firewall.%s%s)\n", zone, dm_o(sec, "ce_src_ip"), sec, (dsec ? "" : " was gone"), sec, (fsec ? "" : " was gone") > infof
        exit
    }
    # allow
    # the zone and its networks
    nz = ""
    for (i = 1; i <= nf; i++) if (ft[fs[i]] == "zone" && fv[fs[i], "name"] == zone) { nz = fs[i]; break }
    if (nz == "") { no("zone " zone " does not exist"); exit }
    znets = fv[nz, "network"]
    nn = split(znets, zn, " ")
    if (nn == 0) no("zone " zone " has no network: the instance listens on the interfaces of a zone'"'"'s networks")
    for (i = 1; i <= nn; i++) if (zn[i] == "loopback" || zn[i] == "lo") no("zone " zone " holds the loopback network")
    # the main instance
    if (DM_MAIN == "") { no("there is no dnsmasq section in /etc/config/dhcp"); exit }
    if (DM_MAINR == "") { no("the real name of " DM_MAIN " is unknown (uci -X show dhcp)"); exit }
    dom = dm_o(DM_MAIN, "domain")
    if (dom == "") no("the router has no domain (dnsmasq option domain of dhcp." DM_MAIN "): set one first (openwrt-dns-domain-change set --domain ...)")
    if (dm_o(DM_MAIN, "disabled") == "1") no("the main dnsmasq instance (dhcp." DM_MAIN ") is disabled")
    mp = dm_o(DM_MAIN, "port")
    if (mp == "0") no("the main dnsmasq instance (dhcp." DM_MAIN ") has port 0: it does not answer DNS")
    tgt = "127.0.0.1"
    if (mp != "" && mp != "53") tgt = "127.0.0.1#" mp
    if (dm_has(DM_MAIN, "notinterface", "loopback") || dm_has(DM_MAIN, "notinterface", "lo")) no("the main dnsmasq instance does not listen on loopback (its notinterface list holds it): the serve instance forwards to 127.0.0.1")
    haslist = (dm_c(DM_MAIN, "interface") > 0)
    if (haslist) {
        if (!dm_has(DM_MAIN, "interface", "loopback") && !dm_has(DM_MAIN, "interface", "lo")) no("the main dnsmasq instance has an interface list without loopback: it does not answer on 127.0.0.1, where the serve instance forwards")
        for (i = 1; i <= nn; i++) if (dm_has(DM_MAIN, "interface", zn[i])) no("the main dnsmasq instance listens on " zn[i] " explicitly (its interface list): it would answer there with recursion")
    }
    # DHCP pools on the zone'"'"'s networks
    for (i = 1; i <= dm_n; i++) {
        s = dm_sec[i]
        if (dm_type[s] != "dhcp" || dm_o(s, "ignore") == "1") continue
        for (k = 1; k <= nn; k++) if (dm_o(s, "interface") == zn[k]) no("dhcp." s " serves DHCP on " zn[k] " (zone " zone "): the second instance would serve it there too; set option ignore 1 on it first")
    }
    # what is there already
    if (dsec && !ours_d) no("dhcp." sec " exists and was not made by openwrt-dns-serve-change")
    if (fsec && !ours_f) no("firewall." sec " exists and was not made by openwrt-dns-serve-change")
    if (dsec && !fsec && ours_d) no("dhcp." sec " exists without its firewall rule: deny the zone first")
    if (fsec && !dsec && ours_f) no("firewall." sec " exists without its instance: deny the zone first")
    if (bad) exit
    want_srv = "/" dom "/" tgt
    if (dsec) {
        same = (dm_o(sec, "ce_zone") == zone && dm_o(sec, "ce_src_ip") == cidr && dm_c(sec, "server") == 1 && dm_i(sec, "server", 1) == want_srv && dm_c(sec, "interface") == nn)
        for (i = 1; same && i <= nn; i++) if (!dm_has(sec, "interface", zn[i])) same = 0
        if (same && fv[sec, "src"] == zone && fv[sec, "src_ip"] == cidr) { print "NO CHANGE - zone " zone " is served already: src_ip " cidr ", domain " dom " (dhcp." sec ", firewall." sec ")" > nof; exit }
        no("zone " zone " is served already with src_ip " dm_o(sec, "ce_src_ip") " and domain/forward " dm_i(sec, "server", 1) " (dhcp." sec "): deny it first")
        exit
    }
    # the main instance leaves the zone'"'"'s interfaces alone
    add = ""
    if (!haslist) {
        dm_nl_load(DM_MAIN, "notinterface")
        if (dm_nl_spaced()) { no("the notinterface list of dhcp." DM_MAIN " has an item with a space: not rewritten"); exit }
        for (i = 1; i <= nn; i++) if (!dm_nl_has(zn[i])) { dm_nl_add(zn[i]); add = add (add == "" ? "" : " ") zn[i] }
    }
    printf "add\tdhcp\tdnsmasq\t%s\n", sec
    printf "set\tdhcp\t%s\tce_managed\topenwrt-dns-serve\n", sec
    printf "set\tdhcp\t%s\tce_zone\t%s\n", sec, zone
    printf "set\tdhcp\t%s\tce_src_ip\t%s\n", sec, cidr
    if (add != "") printf "list\tdhcp\t%s\tce_main_notif\t%s\n", sec, add
    printf "list\tdhcp\t%s\tinterface\t%s\n", sec, znets
    printf "list\tdhcp\t%s\tnotinterface\tlo\n", sec
    printf "set\tdhcp\t%s\tnoresolv\t1\n", sec
    printf "set\tdhcp\t%s\tnonwildcard\t1\n", sec
    printf "set\tdhcp\t%s\tlocalservice\t0\n", sec
    printf "set\tdhcp\t%s\tlocaluse\t0\n", sec
    printf "set\tdhcp\t%s\trebind_protection\t0\n", sec
    printf "set\tdhcp\t%s\tboguspriv\t0\n", sec
    printf "set\tdhcp\t%s\tcachesize\t0\n", sec
    printf "set\tdhcp\t%s\tleasefile\t/tmp/dhcp.leases.%s\n", sec, sec
    printf "list\tdhcp\t%s\tserver\t%s\n", sec, want_srv
    if (add != "") dm_nl_emit(DM_MAIN, "notinterface")
    printf "add\tfirewall\trule\t%s\n", sec
    printf "set\tfirewall\t%s\tname\t%s\n", sec, sec
    printf "set\tfirewall\t%s\tce_managed\topenwrt-dns-serve\n", sec
    printf "set\tfirewall\t%s\tsrc\t%s\n", sec, zone
    printf "list\tfirewall\t%s\tsrc_ip\t%s\n", sec, cidr
    printf "set\tfirewall\t%s\tproto\ttcp udp\n", sec
    printf "set\tfirewall\t%s\tdest_port\t53\n", sec
    printf "set\tfirewall\t%s\tfamily\tipv4\n", sec
    printf "set\tfirewall\t%s\ttarget\tACCEPT\n", sec
    printf "serve zone=%s src=%s domain=%s interfaces=%s forward=%s instance=dhcp.%s rule=firewall.%s ours=yes\n", zone, cidr, dom, znets, want_srv, sec, sec > infof
    if (add != "") printf "main instance (dhcp.%s): notinterface +%s\n", DM_MAIN, add > infof
}' "$T/rows" > "$T/plan"
rc=$?
if [ "$rc" = 4 ]; then
    echo "not found: zone $zone has no serve; nothing changed" >&2
    exit 4
fi
[ "$rc" = 0 ] || chg_awk_failed "$rc"

if [ "$sub" = allow ]; then chk="dhcp.$sec=present firewall.$sec=present"; else chk="dhcp.$sec=absent firewall.$sec=absent"; fi
chg_finish "$preview" "dns-serve-$sub" dns_serve "$window" "$chk"
