#!/bin/sh
# shellcheck disable=SC2015,SC2034  # A && pass || fail is intended
# Runs INSIDE a booted OpenWrt rootfs container (procd as PID 1, netifd,
# rpcd, dnsmasq: the image's own /sbin/init, with CAP_NET_ADMIN and no
# network), started by test/container.sh:  container-0324-dns.sh <script-dir>
# T-144: openwrt-dns-serve-change waits, after allow, until the serve instance
# runs and holds the zone's address on port 53 (and starts it alone when it
# does not), and after deny until the main instance holds the address again.
# Shown against the image's own dnsmasq init and two real instances: the
# script's "serve instance ...: running" (or "started after the restart race")
# line, an answer from the zone's address in the very next command (no wait of
# the test's own), the restart race itself when this run has it (dnsmasq's
# "Address in use" in the log), and the same for the main instance after deny.
# Not shown: the race on demand (it needs the two instances to reach for the
# address in one order; the container does not decide that), so the start-alone
# path is shown by test/run.sh (stubbed running check and start).
# POSIX sh: this is the router's own shell.
SD="$1"

pass() { echo "  PASS  $1"; }
fail() { echo "  FAIL  $1${2:+ ($2)}"; }
info() { echo "  INFO  $1"; }
check() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "want '$2', got '$3'"; fi; }
has() { case "$2" in *"$3"*) pass "$1" ;; *) fail "$1" "missing '$3'" ;; esac; }
lacks() { case "$2" in *"$3"*) fail "$1" "unexpected '$3'" ;; *) pass "$1" ;; esac; }
r() { s="$1"; shift; OUT="$("$SD/$s.sh" "$@" 2> /tmp/err < /dev/null)"; RC=$?; ERR="$(cat /tmp/err)"; }
snap() { for c in dhcp firewall network; do uci -q export "$c"; done > "/tmp/snap.$1"; }
same() { snap now; if cmp -s "/tmp/snap.$1" /tmp/snap.now; then pass "$2"; else fail "$2" "$(diff "/tmp/snap.$1" /tmp/snap.now | head -n 6 | tr '\n' '|')"; fi; }
waitfor() { n="$1"; shift; while [ "$n" -gt 0 ]; do "$@" > /dev/null 2>&1 && return 0; sleep 1; n=$((n - 1)); done; return 1; }
go() {
    t="$1"; shift
    r "$@"
    check "$1 $2: exits 0" 0 "$RC"
    has "  applied with rollback" "$OUT" "APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm $t"
    r openwrt-network-confirm confirm "$t"
    has "  confirmed" "$OUT" "CONFIRMED"
}
q() { nslookup "$1" "$2" 2>&1 | grep -v '^$'; }
dnsmasqs() { ps | grep -c '[/]usr/sbin/dnsmasq'; }
udp53() { netstat -lnu 2> /dev/null | awk '$4 ~ /:53$/ { print $4 }' | sort | tr '\n' ' '; }

unset OWRT_ROOT CTRL_EXEC_CONTEXT
waitfor 30 ubus -t 1 call network.interface.lan status || info "network.interface.lan not up after 30 s"
waitfor 30 ubus -t 1 list uci || fail "rpcd's uci object"
for d in dmlan dmwan; do ip link add "$d" type dummy 2> /tmp/err || { fail "ip link add $d (CAP_NET_ADMIN, the dummy module)" "$(cat /tmp/err)"; exit 1; }; done
uci -q delete network.lan.type; uci -q delete network.lan.ports
uci set network.lan.device=dmlan
uci set network.lan.proto=static
uci set network.lan.ipaddr=10.77.1.1
uci set network.lan.netmask=255.255.255.0
uci -q delete network.lan.ip6assign
uci -q delete network.wan6
uci -q delete network.wan
uci set network.wan=interface
uci set network.wan.device=dmwan
uci set network.wan.proto=static
uci set network.wan.ipaddr=10.77.2.1
uci set network.wan.netmask=255.255.255.0
uci -q delete network.@device[0]
uci commit network
uci -q delete firewall.@zone[1].network
uci add_list firewall.@zone[1].network=wan
uci commit firewall
uci delete dhcp.@dnsmasq[0].localservice
uci commit dhcp
printf '%s\n' "$(( $(date +%s) + 86400 )) aa:bb:cc:00:00:50 10.77.1.50 leasehost *" > /tmp/dhcp.leases
/etc/init.d/network reload
waitfor 30 sh -c 'ip -4 addr show dev dmwan | grep -q 10.77.2.1' && pass "netifd brought the two interfaces up" || fail "netifd brought the two interfaces up"
# procd would start dnsmasq in a jail (ujail), which needs CAP_SYS_ADMIN the container does not have
mv /sbin/ujail /sbin/ujail.off 2> /dev/null && info "ujail set aside (the container cannot run jails)"
/etc/init.d/firewall restart > /dev/null 2>&1
/etc/init.d/dnsmasq restart > /dev/null 2>&1
waitfor 20 sh -c 'netstat -lnu | grep -q "10.77.2.1:53"' || fail "the main dnsmasq instance listens on the wan address"
info "dnsmasq: $(dnsmasq --version | head -n 1)"
snap base
go dns_domain openwrt-dns-domain-change set --domain lab.hps
waitfor 20 sh -c '[ "$(ps | grep -c "[/]usr/sbin/dnsmasq")" = 1 ]' && pass "one dnsmasq instance before the serve" || fail "one dnsmasq instance before the serve" "$(dnsmasqs)"
waitfor 20 sh -c 'netstat -lnu | grep -q "10.77.2.1:53"' || fail "the main instance holds the wan address"
logger -t ce0324 "mark: allow"

# --- allow: the answer comes with the script's return ------------------------------------------
r openwrt-dns-serve-change allow --zone wan --src-ip 10.77.2.0/24
check "allow: exits 0" 0 "$RC"
case "$OUT" in
    *"serve instance dhcp.ceserve_wan: running"*) pass "allow: 'serve instance dhcp.ceserve_wan: running'" ;;
    *"serve instance dhcp.ceserve_wan: started after the restart race (Address in use)"*) pass "allow: the instance was started alone (the race happened in this run)" ;;
    *) fail "allow: the serve instance line" "$OUT $ERR" ;;
esac
# no wait here: the answer must be there at once
r="$(q leasehost.lab.hps 10.77.2.1)"
has "a lease name asked on the wan address right after the script returned" "$r" "10.77.1.50"
check "two dnsmasq instances run" 2 "$(dnsmasqs)"
has "  the zone's address is held (udp 53)" "$(udp53)" "10.77.2.1:53"
pid="$(cat /var/run/dnsmasq/dnsmasq.ceserve_wan.pid 2> /dev/null)"
slog="$(logread 2> /dev/null | grep "dnsmasq\[$pid\]")"
info "the serve instance's log (pid $pid): $(printf '%s' "$slog" | wc -l) lines"
case "$(logread 2> /dev/null | sed -n '/ce0324.*mark: allow/,$p')" in
    *"Address in use"*) info "this run had the restart race: dnsmasq logged 'Address in use' after allow" ;;
    *) info "this run had no restart race (no 'Address in use' in the log after allow)" ;;
esac
r openwrt-network-confirm confirm dns_serve
has "confirm" "$OUT" "CONFIRMED"
r openwrt-dns-serve-change allow --zone wan --src-ip 10.77.2.0/24
has "the same allow again: NO CHANGE, no wait line" "$OUT" "NO CHANGE"
lacks "  nothing about the instance" "$OUT" "serve instance"

# --- deny: the main instance takes the address back --------------------------------------------
r openwrt-dns-serve-change deny --zone wan
check "deny: exits 0" 0 "$RC"
case "$OUT" in
    *"main instance dhcp."*": running"*) pass "deny: 'main instance dhcp.<name>: running'" ;;
    *"main instance dhcp."*": started after the restart race (Address in use)"*) pass "deny: the main instance was started alone (the race happened in this run)" ;;
    *) fail "deny: the main instance line" "$OUT $ERR" ;;
esac
r="$(q leasehost.lab.hps 10.77.2.1)"
has "the main instance answers on the wan address right after deny returned" "$r" "10.77.1.50"
r openwrt-network-confirm confirm dns_serve
has "confirm" "$OUT" "CONFIRMED"
waitfor 20 sh -c '[ "$(ps | grep -c "[/]usr/sbin/dnsmasq")" = 1 ]' && pass "one dnsmasq instance runs again" || fail "one dnsmasq instance runs again" "$(ps | grep '[d]nsmasq')"
# --- the race provoked: the main instance is stopped (SIGSTOP), so it ignores procd's SIGTERM and keeps
# the zone's address until procd kills it (term_timeout, 5 s); the serve instance reaches for the address meanwhile
mpid="$(cat /var/run/dnsmasq/dnsmasq.*.pid 2> /dev/null | head -n 1)"
kill -STOP "$mpid" 2> /dev/null && info "the main instance (pid $mpid) is stopped: it will not let go of the zone's address when told"
logger -t ce0324 "mark: allow with the main instance stopped"
r openwrt-dns-serve-change allow --zone wan --src-ip 10.77.2.0/24
check "allow with the main instance holding the address: exits 0" 0 "$RC"
case "$OUT" in
    *"serve instance dhcp.ceserve_wan: running"*) pass "  the serve instance line: running (the script waited for it)" ;;
    *"serve instance dhcp.ceserve_wan: started after the restart race (Address in use)"*) pass "  the serve instance line: started alone after the race" ;;
    *) fail "  the serve instance line" "$OUT $ERR" ;;
esac
r="$(q leasehost.lab.hps 10.77.2.1)"
has "  a lease name asked on the wan address right after the script returned" "$r" "10.77.1.50"
case "$(logread 2> /dev/null | sed -n '/ce0324.*mark: allow with the main/,$p')" in
    *"Address in use"*) info "the race happened: dnsmasq logged 'Address in use' and the script still returned with the instance running" ;;
    *) info "no 'Address in use' in the log after this allow" ;;
esac
r openwrt-network-confirm confirm dns_serve
has "  confirm" "$OUT" "CONFIRMED"
r openwrt-dns-serve-change deny --zone wan
check "deny: exits 0" 0 "$RC"
r openwrt-network-confirm confirm dns_serve
has "  confirm" "$OUT" "CONFIRMED"
waitfor 20 sh -c '[ "$(ps | grep -c "[/]usr/sbin/dnsmasq")" = 1 ]' && pass "one dnsmasq instance runs again" || fail "one dnsmasq instance runs again"
go dns_domain openwrt-dns-domain-change clear
same base "the domain and the serve undone: dhcp, firewall and network byte for byte as they were"
mv /sbin/ujail.off /sbin/ujail 2> /dev/null
