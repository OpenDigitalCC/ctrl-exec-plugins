#!/bin/sh
# openwrt-dns-serve-change - let one outside zone ask the router's dnsmasq
# for names, from one named source: the router's one dnsmasq instance made to
# answer on that zone's networks, and the firewall rule that lets the source
# in, made and removed together. Applied with rollback.
#
#   openwrt-dns-serve-change.sh allow --zone ZONE --src-ip CIDR [--window SECONDS] [--preview]
#   openwrt-dns-serve-change.sh deny --zone ZONE [--window SECONDS] [--preview]
#
# One instance: the router's own dnsmasq (the "main" instance, the first
# dnsmasq section of /etc/config/dhcp). It answers everything it answers for
# its own clients (lease names, host, domain and address records, and names
# it forwards upstream: recursion) to the source the firewall lets in. There
# is no second instance and no restriction of the names: the control is the
# firewall rule's source (src_ip), nothing else.
#
# What stops the main instance answering on a zone, from OpenWrt's own
# /etc/init.d/dnsmasq (24.10.4 and 25.12.6 alike): it passes list interface
# as --interface, list notinterface as --except-interface, list
# listen_address as --listen-address and option localservice 1 as
# --local-service, and no other option decides where it listens. With none of
# interface, notinterface and listen_address set dnsmasq listens on every
# interface (bind-dynamic with nonwildcard), the zone's included; the
# firewall's input chain is what keeps outsiders out, and the rule below
# opens it for one source. So allow changes these, and only these:
#   notinterface   the zone's networks are taken out of the list (items it
#                  holds: --except-interface would keep dnsmasq off them)
#   interface      when the list is set, the zone's networks are added to it
#                  (it listens on the listed interfaces only)
#   localservice   --local-service drops queries from a source that is not on
#                  a subnet of the router. When CIDR lies inside a subnet of
#                  one of the zone's networks (a static ipaddr and netmask, or
#                  ipaddr/N, in /etc/config/network), the source is local and
#                  it stays as it is. When it does not (a source across a
#                  router, a zone network with no static address) localservice
#                  is set to 0 if it is on: the firewall rule is the list of
#                  who may ask. It is only ever set when it is needed.
# listen_address is not touched: a main instance that has one is refused (it
# would answer on those addresses only).
#
# Every value changed on the main section is recorded on it, so deny puts it
# back exactly (ZONE is the zone name; every record is removed by deny):
#   ce_serve_src_ZONE   CIDR (the serve's marker)
#   ce_serve_cut_ZONE   list: the items taken out of notinterface
#   ce_serve_nif_ZONE   list: the notinterface list as it was (its order)
#   ce_serve_add_ZONE   list: the items added to interface
#   ce_serve_ls0_ZONE   1: this serve needs localservice 0
#   ce_serve_ls_ZONE    localservice as it was ("1", ... or "absent"), when
#                       this serve changed it
# Two zones served at once share the main section: localservice goes back
# when the last serve that needs 0 is denied (the first one's record is handed
# on), a list item both took out or added stays out or in until the last one
# is denied.
#
# firewall.ceserve_ZONE (a rule, marker ce_managed openwrt-dns-serve): src
# ZONE, src_ip CIDR, proto tcp udp, dest_port 53 to the router, family ipv4,
# target ACCEPT.
#
# ZONE: a firewall zone (at most 11 characters: letters, digits, _). CIDR: an
# IPv4 address or A.B.C.D/N, N 1-32. One serve per zone; allow again with the
# same values is "NO CHANGE", with another source it is refused (deny first).
#
# Refused (exit 3, nothing changed): a ZONE that does not exist or has no
# network, or holds loopback; another dnsmasq instance (a second dnsmasq
# section that is not ours, enabled, port not 0) that already binds one of the
# zone's networks (from 0.3.27: its interface list names it, or it has no
# interface list and no notinterface excluding it, or its listen_address is
# an address of the network) while allow would make the main instance bind it
# too: two instances on one address, the main one fails to start and nothing
# answers; the refusal names the instance and what it binds; no dnsmasq section, or the main instance
# disabled, or with port 0, or with a listen_address list; a notinterface or
# interface list that has an item with a space (it would be rewritten); a
# firewall rule named ceserve_ZONE that this plugin did not make; a zone
# served already from another source; a serve record without its rule or the
# rule without its record (deny the zone first); an apply with rollback
# pending. Not found (exit 4): deny of a ZONE with no serve.
#
# From 0.3.23: that version made a second dnsmasq instance, dhcp.ceserve_ZONE
# (marker ce_managed openwrt-dns-serve, ce_main_notif on it: the zone's
# networks it added to the main instance's notinterface list), beside the
# rule. deny removes it and takes ce_main_notif back, as 0.3.23 did. allow
# over it, from the same source, converts it in one change: the instance goes,
# the notinterface list comes back, then the one-instance form is applied.
#
# Health check at the confirm (allow only, from 0.3.27): openwrt-network-confirm
# confirm dns_serve first proves dnsmasq runs steadily (procd, three polls
# one second apart: a crash loop fails it) and answers a local name at the
# addresses of the main instance's networks and, when it listens there, at
# 127.0.0.1; if not, the change is rolled back as an unconfirmed one is, and
# the output says why.
#
# Apply: staged in an rpcd session and applied with rollback (a firewall
# rule can cut the router off): rpcd restores the dhcp and firewall config
# after WINDOW seconds (default 60, 10-600) unless
# `openwrt-network-confirm.sh confirm dns_serve` runs first. The script reloads
# dnsmasq (/etc/init.d/dnsmasq reload) right after the apply, so the one
# instance runs the new settings when it reports (a failed reload is printed);
# procd's own reload on config.change follows, and again if rpcd rolls the
# change back.
# --preview prints the uci
# changes under "PREVIEW - nothing changed" and exits 10; the checks run first.
#
# Output (stdout): a heading line, then the changes as uci commands, then
# what changed on the main instance and the rule:
#   APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_serve
#   main instance (dhcp.cfg0e0000): notinterface -wan; localservice 1 -> 0
#   firewall rule (firewall.ceserve_wan): tcp udp 53 from zone wan src_ip 10.125.202.0/24 ACCEPT
#   PREVIEW - nothing changed
#   NO CHANGE - zone wan is served already: src_ip 10.125.202.0/24 (main instance dhcp.cfg0e0000, firewall.ceserve_wan)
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
uci_rows network | sed "s/^/network$TAB/" >> "$T/rows"
: > "$T/why"
: > "$T/noop"
: > "$T/warn"
: > "$T/info"
: > "$T/chk"
sec="ceserve_$zone"
awk -F "$TAB" -v sub_="$sub" -v zone="$zone" -v cidr="$cidr" -v sec="$sec" -v whyf="$T/why" -v nof="$T/noop" \
    -v infof="$T/info" -v chkf="$T/chk" "$DNSM_AWK$NET_AWK"'
function no(m) { print m > whyf; bad = 1 }
function isour_fw(s) { return fv[s, "ce_managed"] == "openwrt-dns-serve" }
function truthy(v) { v = tolower(v); return (v == "1" || v == "yes" || v == "on" || v == "true" || v == "enabled") }
function nl_str(    i, l) { l = ""; for (i = 1; i <= NLN; i++) l = l (i > 1 ? " " : "") NL[i]; return l }
function in_res(v,    i) { for (i = 1; i <= NR_; i++) if (RES[i] == v) return 1; return 0 }
# the options of the main section: MO[1..NMO]
function main_opts(    q, qq, n) {
    NMO = 0
    for (q in dm_lc) { n = split(q, qq, SUBSEP); if (qq[1] == DM_MAIN) { NMO++; MO[NMO] = qq[2] } }
}
# 1 when a serve of another zone than z has item v in its ce_serve_<kind>_ list
function other_has(kind, z, v,    i, p) {
    p = "ce_serve_" kind "_"
    for (i = 1; i <= NMO; i++) if (index(MO[i], p) == 1 && substr(MO[i], length(p) + 1) != z && dm_has(DM_MAIN, MO[i], v)) return 1
    return 0
}
# the zone of another serve that needs localservice 0, or ""
function other_ls0(z,    i, p) {
    p = "ce_serve_ls0_"
    for (i = 1; i <= NMO; i++) if (index(MO[i], p) == 1 && substr(MO[i], length(p) + 1) != z) return substr(MO[i], length(p) + 1)
    return ""
}
# the plan lines that take the one-instance serve of zone z off the main section; the
# main instance line (what changed) in MAININFO
function undo_main(z,    R, i, it, n, oz, pv, k, kinds, nk, mi, t) {
    R = DM_MAINR; mi = ""
    if (dm_c(DM_MAIN, "ce_serve_cut_" z) > 0) {
        dm_nl_load(DM_MAIN, "notinterface")
        if (dm_nl_spaced()) { no("the notinterface list of dhcp." DM_MAIN " has an item with a space: not rewritten"); return }
        split("", RES); NR_ = 0
        n = dm_c(DM_MAIN, "ce_serve_nif_" z)
        for (i = 1; i <= n; i++) {
            it = dm_i(DM_MAIN, "ce_serve_nif_" z, i)
            if ((dm_nl_has(it) || dm_has(DM_MAIN, "ce_serve_cut_" z, it)) && !in_res(it)) { NR_++; RES[NR_] = it }
        }
        for (i = 1; i <= NLN; i++) if (!in_res(NL[i])) { NR_++; RES[NR_] = NL[i] }
        NLN = NR_
        for (i = 1; i <= NR_; i++) NL[i] = RES[i]
        dm_nl_emit(DM_MAIN, "notinterface")
        t = ""
        n = dm_c(DM_MAIN, "ce_serve_cut_" z)
        for (i = 1; i <= n; i++) t = t " +" dm_i(DM_MAIN, "ce_serve_cut_" z, i)
        mi = mi (mi == "" ? "" : "; ") "notinterface" t
    }
    if (dm_c(DM_MAIN, "ce_serve_add_" z) > 0) {
        dm_nl_load(DM_MAIN, "interface")
        if (dm_nl_spaced()) { no("the interface list of dhcp." DM_MAIN " has an item with a space: not rewritten"); return }
        t = ""
        n = dm_c(DM_MAIN, "ce_serve_add_" z)
        for (i = 1; i <= n; i++) {
            it = dm_i(DM_MAIN, "ce_serve_add_" z, i)
            if (!other_has("add", z, it) && dm_nl_del(it)) t = t " -" it
        }
        dm_nl_emit(DM_MAIN, "interface")
        if (t != "") mi = mi (mi == "" ? "" : "; ") "interface" t
    }
    if (dm_c(DM_MAIN, "ce_serve_ls_" z) > 0) {
        pv = dm_o(DM_MAIN, "ce_serve_ls_" z)
        oz = other_ls0(z)
        if (oz != "") {
            # another serve still needs localservice 0: it takes over the way back
            if (dm_c(DM_MAIN, "ce_serve_ls_" oz) == 0) printf "set\tdhcp\t%s\tce_serve_ls_%s\t%s\n", R, oz, pv
            mi = mi (mi == "" ? "" : "; ") "localservice stays 0 (zone " oz " needs it)"
        } else {
            if (pv == "absent") printf "delopt\tdhcp\t%s\tlocalservice\n", R
            else printf "set\tdhcp\t%s\tlocalservice\t%s\n", R, pv
            mi = mi (mi == "" ? "" : "; ") "localservice 0 -> " pv
        }
    }
    nk = split("src cut nif add ls0 ls", kinds, " ")
    for (k = 1; k <= nk; k++) if (dm_c(DM_MAIN, "ce_serve_" kinds[k] "_" z) > 0) printf "delopt\tdhcp\t%s\tce_serve_%s_%s\n", R, kinds[k], z
    MAININFO = mi
}
# 1 when item x of another instance'"'"'s interface or notinterface list names network n (by its uci name or its device)
function names_net(x, n) { return x == n || (n in ndev && x == ndev[n]) }
function lst_names(t, o, n,    i, c) { c = dm_c(t, o); for (i = 1; i <= c; i++) if (names_net(dm_i(t, o, i), n)) return 1; return 0 }
# what binds network n in dnsmasq section t, from /etc/init.d/dnsmasq (24.10 and 25.12): a listen_address list
# (--listen-address, the interface lists are not what decides where it listens: match the network'"'"'s static
# addresses), else the interface list (--interface) less the notinterface list (--except-interface), else every
# interface less notinterface. "" when it does not bind the network (or cannot be told)
function binds_net(t, n,    c, i, k, a, na_, ip) {
    c = dm_c(t, "listen_address")
    if (c > 0) {
        na_ = split(substr(_na[n], 2), a, SUBSEP)
        for (i = 1; i <= c; i++) for (k = 1; k <= na_; k++) { ip = a[k]; sub(/\/.*/, "", ip); if (ip == dm_i(t, "listen_address", i)) return "listen_address " ip }
        return ""
    }
    if (lst_names(t, "notinterface", n)) return ""
    if (dm_c(t, "interface") > 0) return lst_names(t, "interface", n) ? "its interface list names " n : ""
    return "no interface list, so every interface (notinterface does not exclude " n ")"
}
# the plan lines that take a 0.3.23 serve instance away: its section and what it added to the
# main instance'"'"'s notinterface list (NL holds the list after, nothing emitted: the caller does)
function undo_legacy(s,    n, i, it, j, keep) {
    n = dm_c(s, "ce_main_notif")
    dm_nl_load(DM_MAIN, "notinterface")
    for (i = 1; i <= n; i++) {
        it = dm_i(s, "ce_main_notif", i); keep = 0
        for (j = 1; j <= DM_NSERVE; j++) if (DM_SERVE[j] != s && dm_has(DM_SERVE[j], "interface", it)) keep = 1
        if (!keep) dm_nl_del(it)
    }
}
$1 == "D" { if ($2 == "X" || $2 == "S") dm_row($2, $3, $4, ""); else dm_row($2, $3, $4, $5); next }
$1 == "network" { if ($2 == "O" && ($4 == "device" || $4 == "ifname")) ndev[$3] = $5; net_row(); next }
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
    mk = (DM_MAIN != "") ? dm_o(DM_MAIN, "ce_serve_src_" zone) : ""
    if (DM_MAIN != "") main_opts()
    if (sub_ == "deny") {
        if (!dsec && !fsec && mk == "") exit 4
        if (dsec && !ours_d) no("dhcp." sec " was not made by openwrt-dns-serve-change: not removed")
        if (fsec && !ours_f) no("firewall." sec " was not made by openwrt-dns-serve-change: not removed")
        if (dsec && mk != "") no("dhcp." sec " (a 0.3.23 serve) and ce_serve_src_" zone " on dhcp." DM_MAIN " both exist: remove one by hand first")
        if (mk != "" || (dsec && dm_c(sec, "ce_main_notif") > 0)) {
            if (DM_MAIN == "") no("there is no dnsmasq section in /etc/config/dhcp")
            else if (DM_MAINR == "") no("the real name of the main dnsmasq section is unknown (uci -X show dhcp)")
        }
        if (bad) exit
        if (dsec) {
            printf "del\tdhcp\t%s\n", dm_rn(sec)
            printf "dhcp.%s=absent ", sec > chkf
            n = dm_c(sec, "ce_main_notif")
            if (n > 0) {
                undo_legacy(sec)
                if (dm_nl_spaced()) { no("the notinterface list of dhcp." DM_MAIN " has an item with a space: not rewritten"); exit }
                dm_nl_emit(DM_MAIN, "notinterface")
            }
        }
        if (fsec) { printf "del\tfirewall\t%s\n", sec; printf "firewall.%s=absent ", sec > chkf }
        MAININFO = ""
        if (mk != "") {
            undo_main(zone)
            if (bad) exit
            printf "dhcp.%s.ce_serve_src_%s== ", DM_MAINR, zone > chkf
        }
        printf "removed: serve zone=%s src=%s (firewall.%s%s%s)\n", zone, (mk != "" ? mk : dm_o(sec, "ce_src_ip")), sec, (fsec ? "" : " was gone"), (dsec ? "; the 0.3.23 serve instance dhcp." sec " removed" : "") > infof
        if (MAININFO != "") printf "main instance (dhcp.%s): %s\n", DM_MAIN, MAININFO > infof
        exit
    }
    # allow
    # the zone and its networks
    nz = ""
    for (i = 1; i <= nf; i++) if (ft[fs[i]] == "zone" && fv[fs[i], "name"] == zone) { nz = fs[i]; break }
    if (nz == "") { no("zone " zone " does not exist"); exit }
    znets = fv[nz, "network"]
    nn = split(znets, zn, " ")
    if (nn == 0) no("zone " zone " has no network: dnsmasq answers on the interfaces of a zone'"'"'s networks")
    for (i = 1; i <= nn; i++) if (zn[i] == "loopback" || zn[i] == "lo") no("zone " zone " holds the loopback network")
    # the main instance
    if (DM_MAIN == "") { no("there is no dnsmasq section in /etc/config/dhcp"); exit }
    if (DM_MAINR == "") { no("the real name of " DM_MAIN " is unknown (uci -X show dhcp)"); exit }
    if (dm_o(DM_MAIN, "disabled") == "1") no("the main dnsmasq instance (dhcp." DM_MAIN ") is disabled")
    if (dm_o(DM_MAIN, "port") == "0") no("the main dnsmasq instance (dhcp." DM_MAIN ") has port 0: it does not answer DNS")
    if (dm_c(DM_MAIN, "listen_address") > 0) no("the main dnsmasq instance (dhcp." DM_MAIN ") has a listen_address list: it answers on those addresses only, and the address of zone " zone " is not among them; add it to the list or clear the list first")
    # what is there already
    if (dsec && !ours_d) no("dhcp." sec " exists and was not made by openwrt-dns-serve-change")
    if (fsec && !ours_f) no("firewall." sec " exists and was not made by openwrt-dns-serve-change")
    if (dsec && mk != "") no("dhcp." sec " (a 0.3.23 serve) and ce_serve_src_" zone " on dhcp." DM_MAIN " both exist: deny the zone first")
    if (bad) exit
    legacy = 0
    if (mk != "") {
        if (!fsec) { no("zone " zone " has a serve record on dhcp." DM_MAIN " (ce_serve_src_" zone ") but no firewall rule: deny the zone first"); exit }
        if (mk == cidr && fv[sec, "src"] == zone && fv[sec, "src_ip"] == cidr) { print "NO CHANGE - zone " zone " is served already: src_ip " cidr " (main instance dhcp." DM_MAIN ", firewall." sec ")" > nof; exit }
        no("zone " zone " is served already with src_ip " mk " (dhcp." DM_MAIN ", firewall." sec "): deny it first")
        exit
    }
    if (dsec) {
        if (!fsec) { no("dhcp." sec " (a 0.3.23 serve) exists without its firewall rule: deny the zone first"); exit }
        if (dm_o(sec, "ce_src_ip") != cidr) { no("zone " zone " is served already with src_ip " dm_o(sec, "ce_src_ip") " (the 0.3.23 serve dhcp." sec "): deny it first"); exit }
        if (fv[sec, "src"] != zone || fv[sec, "src_ip"] != cidr) { no("firewall." sec " of the 0.3.23 serve does not match zone " zone " and src_ip " cidr ": deny the zone first"); exit }
        legacy = 1
    } else if (fsec) { no("firewall." sec " exists without a serve record on dhcp." DM_MAIN ": deny the zone first"); exit }
    # the notinterface list: the 0.3.23 additions back, then the zone'"'"'s networks out
    dm_nl_load(DM_MAIN, "notinterface")
    orig_nif = nl_str()
    if (dm_nl_spaced()) { no("the notinterface list of dhcp." DM_MAIN " has an item with a space: not rewritten"); exit }
    if (legacy) undo_legacy(sec)
    before = nl_str()
    cut = ""
    for (i = 1; i <= nn; i++) if (dm_nl_has(zn[i])) { dm_nl_del(zn[i]); cut = cut (cut == "" ? "" : " ") zn[i] }
    fin_nif = nl_str()
    if (fin_nif != orig_nif) dm_nl_emit(DM_MAIN, "notinterface")
    # the interface list: the zone'"'"'s networks in, when the list is set
    add = ""
    if (dm_c(DM_MAIN, "interface") > 0) {
        dm_nl_load(DM_MAIN, "interface")
        if (dm_nl_spaced()) { no("the interface list of dhcp." DM_MAIN " has an item with a space: not rewritten"); exit }
        for (i = 1; i <= nn; i++) if (!dm_nl_has(zn[i])) { dm_nl_add(zn[i]); add = add (add == "" ? "" : " ") zn[i] }
        if (add != "") dm_nl_emit(DM_MAIN, "interface")
    }
    # another dnsmasq instance already bound to the zone'"'"'s networks: the main instance binding them too
    # fails to start ("failed to create listening socket ... Address in use"), procd gives up after a few
    # crashes and nothing answers, the LAN included. Only a change that makes the main instance bind
    # a network it did not matters.
    if (cut != "" || add != "") {
        for (i = 1; i <= dm_n; i++) {
            t = dm_sec[i]
            if (dm_type[t] != "dnsmasq" || t == DM_MAIN || dm_o(t, "ce_managed") == "openwrt-dns-serve") continue
            if (dm_o(t, "disabled") == "1" || dm_o(t, "port") == "0") continue
            for (k = 1; k <= nn; k++) {
                bw = binds_net(t, zn[k])
                if (bw != "") { no("dhcp." t " (another dnsmasq instance) already binds network " zn[k] " of zone " zone ": " bw ". The main instance (dhcp." DM_MAIN ") would bind it too, fail to start (Address in use) and nothing would answer. Make the main instance the only one on " zn[k] " (remove or re-scope dhcp." t ") first"); exit }
            }
        }
    }
    # localservice: needed 0 unless CIDR lies inside a subnet of the zone'"'"'s networks
    net_done()
    split(cidr, cp, "/"); cn = ip2n(cp[1]); pc = (cp[2] == "") ? 32 : cp[2] + 0
    inside = 0
    for (i = 1; i <= nn; i++) for (k = 1; k <= NETS; k++)
        if (nnet[k] == zn[i] && pc >= nplen[k] && cn >= nbase[k] && cn < nbase[k] + nsize[k]) inside = 1
    cl = dm_o(DM_MAIN, "localservice")
    needls0 = !inside
    lschange = (needls0 && truthy(cl))
    # the records and the rule
    if (legacy) printf "del\tdhcp\t%s\n", dm_rn(sec)
    printf "set\tdhcp\t%s\tce_serve_src_%s\t%s\n", DM_MAINR, zone, cidr
    if (cut != "") {
        printf "list\tdhcp\t%s\tce_serve_cut_%s\t%s\n", DM_MAINR, zone, cut
        printf "list\tdhcp\t%s\tce_serve_nif_%s\t%s\n", DM_MAINR, zone, before
    }
    if (add != "") printf "list\tdhcp\t%s\tce_serve_add_%s\t%s\n", DM_MAINR, zone, add
    if (needls0) printf "set\tdhcp\t%s\tce_serve_ls0_%s\t1\n", DM_MAINR, zone
    if (lschange) {
        printf "set\tdhcp\t%s\tce_serve_ls_%s\t%s\n", DM_MAINR, zone, cl
        printf "set\tdhcp\t%s\tlocalservice\t0\n", DM_MAINR
    }
    if (!legacy) {
        printf "add\tfirewall\trule\t%s\n", sec
        printf "set\tfirewall\t%s\tname\t%s\n", sec, sec
        printf "set\tfirewall\t%s\tce_managed\topenwrt-dns-serve\n", sec
        printf "set\tfirewall\t%s\tsrc\t%s\n", sec, zone
        printf "list\tfirewall\t%s\tsrc_ip\t%s\n", sec, cidr
        printf "set\tfirewall\t%s\tproto\ttcp udp\n", sec
        printf "set\tfirewall\t%s\tdest_port\t53\n", sec
        printf "set\tfirewall\t%s\tfamily\tipv4\n", sec
        printf "set\tfirewall\t%s\ttarget\tACCEPT\n", sec
    }
    mi = ""
    t = ""
    no_ = split(orig_nif, oa, " "); nf_ = split(fin_nif, fa, " ")
    for (i = 1; i <= no_; i++) { hit = 0; for (j = 1; j <= nf_; j++) if (fa[j] == oa[i]) hit = 1; if (!hit) t = t " -" oa[i] }
    for (i = 1; i <= nf_; i++) { hit = 0; for (j = 1; j <= no_; j++) if (oa[j] == fa[i]) hit = 1; if (!hit) t = t " +" fa[i] }
    if (t != "") mi = "notinterface" t
    if (add != "") { t = ""; nad = split(add, aa, " "); for (i = 1; i <= nad; i++) t = t " +" aa[i]; mi = mi (mi == "" ? "" : "; ") "interface" t }
    if (lschange) mi = mi (mi == "" ? "" : "; ") "localservice " cl " -> 0"
    if (mi == "") mi = "unchanged (it answers on " znets " already" (needls0 ? "; localservice is off" : "") ")"
    if (legacy) printf "the 0.3.23 serve instance dhcp.%s removed; the main instance'"'"'s notinterface list back as it was before it\n", sec > infof
    printf "main instance (dhcp.%s): %s\n", DM_MAIN, mi > infof
    printf "firewall rule (firewall.%s): tcp udp 53 from zone %s src_ip %s ACCEPT\n", sec, zone, cidr > infof
    printf "firewall.%s=present dhcp.%s.ce_serve_src_%s==%s", sec, DM_MAINR, zone, cidr > chkf
    if (legacy) printf " dhcp.%s=absent", sec > chkf
}' "$T/rows" > "$T/plan"
rc=$?
if [ "$rc" = 4 ]; then
    echo "not found: zone $zone has no serve; nothing changed" >&2
    exit 4
fi
[ "$rc" = 0 ] || chg_awk_failed "$rc"

# shellcheck disable=SC2034  # read by chg_finish (openwrt-network.lib)
# The firewall rule is the access control, and procd loads it a second or so after the apply
# (measured, 0.3.25), so it is loaded here too. allow: dnsmasq first, the rule (the door) last,
# so what opens answers from the new configuration; deny: the rule first, so the door closes
# before the script returns.
if [ "$sub" = allow ]; then CHG_RELOAD="dnsmasq firewall"; CHG_HEALTH=dns; else CHG_RELOAD="firewall dnsmasq"; fi
chk="$(cat "$T/chk" 2> /dev/null)"
chg_finish "$preview" "dns-serve-$sub" dns_serve "$window" "${chk% }"
