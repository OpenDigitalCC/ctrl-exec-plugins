#!/bin/sh
# openwrt-vrrp - the keepalived (VRRP) state: each instance with its
# configured role, priority and virtual addresses, which of those this
# router holds now, and so whether it is the master. Changes nothing.
#
#   openwrt-vrrp.sh status [--json]
#
# Config (uci keepalived): vrrp_instance sections (name, interface, state,
# priority, virtual_router_id, virtual_ipaddress: names of ipaddress
# sections, whose address and device are used, or addresses themselves).
# Live: whether keepalived runs (its pid file or process), and each virtual
# address held on this router now (ip -o addr). An instance is "master"
# when the router holds all its addresses, "backup" when it holds none and
# keepalived runs, "partial" when it holds some, "stopped" when keepalived
# does not run (and holds none). The role is read from the addresses held,
# the one thing VRRP changes on a router; keepalived's own state names are
# not read.
# Without keepalived (package keepalived) or with no instance configured:
# source absent, exit 0.
#
# Text (default): "instance ..." and "vip ..." lines, "ok: ..." last.
# --json: {"sources":{"keepalived"},"running","instances":[{"name","interface","configured_state",
#   "priority","vrid","role","vips":[{"address","device","held"}]}]}
# --text is accepted and changes nothing.
#
# Root: none needed under OpenWrt's defaults.
# Exit: 0 ok (also absent), 2 usage.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /var/run and /proc.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-vrrp.sh status [--json]   (text by default; --text accepted)" >&2
    exit 2
}

[ "${1:-}" = status ] || usage
shift
JSON=0
while [ $# -gt 0 ]; do
    case "$1" in
        --json) JSON=1; shift ;;
        --text) shift ;;
        *) usage ;;
    esac
done

tmp_init openwrt-vrrp
: > "$TMPD/rows"
command -v uci > /dev/null 2>&1 && uci_rows keepalived > "$TMPD/rows"
running=0
pid="$(cat "$ROOT/var/run/keepalived.pid" 2> /dev/null)"
case "$pid" in ''|*[!0-9]*) ;; *) [ -d "$ROOT/proc/$pid" ] && running=1 ;; esac
[ "$running" = 1 ] || { pidof keepalived > /dev/null 2>&1 && running=1; }
installed=0
{ command -v keepalived > /dev/null 2>&1 || [ -x "$ROOT/etc/init.d/keepalived" ]; } && installed=1
ip -o addr show 2> /dev/null | awk '{ for (k = 1; k < NF; k++) if ($k == "inet" || $k == "inet6") { a = $(k + 1); sub(/\/.*/, "", a); print $2 "\t" a } }' > "$TMPD/held"

awk -F "$TAB" -v json="$JSON" -v running="$running" -v installed="$installed" -v heldf="$TMPD/held" "$AWK_LIB"'
BEGIN { while ((getline l < heldf) > 0) { split(l, h, "\t"); held[h[2]] = h[1] } }
$1 == "S" { t[$2] = $3; n++; sec[n] = $2; next }
{ if (($2 SUBSEP $3) in o) o[$2, $3] = o[$2, $3] " " $4; else o[$2, $3] = $4 }
END {
    for (i = 1; i <= n; i++) if (t[sec[i]] == "ipaddress" && o[sec[i], "name"] != "") ipn[o[sec[i], "name"]] = sec[i]
    for (i = 1; i <= n; i++) if (t[sec[i]] == "vrrp_instance") inst[++m] = sec[i]
    if (m == 0) {
        src = (installed == 1) ? "no instances" : "absent"
        if (json == 1) printf "{\"sources\":{\"keepalived\":%s},\"running\":%s,\"instances\":[]}\n", js(src), (running ? "true" : "false")
        else if (installed == 1) print "ok: keepalived has no VRRP instance configured" (running ? " (running)" : "")
        else print "ok: keepalived absent (package keepalived): no VRRP on this router"
        exit
    }
    if (json == 1) printf "{\"sources\":{\"keepalived\":\"ok\"},\"running\":%s,\"instances\":[", (running ? "true" : "false")
    for (k = 1; k <= m; k++) {
        s = inst[k]; nv = split(o[s, "virtual_ipaddress"], vl, " "); nh = 0
        for (j = 1; j <= nv; j++) {
            x = vl[j]
            if (x in ipn) { va[j] = o[ipn[x], "address"]; vd[j] = o[ipn[x], "device"] } else { va[j] = x; vd[j] = "" }
            a = va[j]; sub(/\/.*/, "", a); vh[j] = (a in held); if (vh[j]) { nh++; if (vd[j] == "") vd[j] = held[a] }
        }
        role = (nv > 0 && nh == nv) ? "master" : (nh > 0 ? "partial" : (running ? "backup" : "stopped"))
        nm = (o[s, "name"] != "") ? o[s, "name"] : s
        if (json != 1) {
            print "instance " nm " interface=" dash(o[s, "interface"]) " configured=" dash(o[s, "state"]) " priority=" dash(o[s, "priority"]) " vrid=" dash(o[s, "virtual_router_id"]) " role=" role
            for (j = 1; j <= nv; j++) print "vip " nm " " va[j] " device=" dash(vd[j]) " held=" (vh[j] ? "yes" : "no")
            continue
        }
        printf "%s{\"name\":%s,\"interface\":%s,\"configured_state\":%s,\"priority\":%s,\"vrid\":%s,\"role\":%s,\"vips\":[", (k > 1 ? "," : ""), js(nm), js(o[s, "interface"]), js(o[s, "state"]), jn(o[s, "priority"]), jn(o[s, "virtual_router_id"]), js(role)
        for (j = 1; j <= nv; j++) printf "%s{\"address\":%s,\"device\":%s,\"held\":%s}", (j > 1 ? "," : ""), js(va[j]), js(vd[j]), (vh[j] ? "true" : "false")
        printf "]}"
    }
    if (json == 1) { printf "]}\n"; exit }
    printf "ok: %d instances, keepalived %s\n", m, (running ? "running" : "not running")
}' "$TMPD/rows"
