#!/bin/sh
# shellcheck disable=SC2015,SC2034  # A && pass || fail is intended
# Runs INSIDE a booted OpenWrt rootfs container (procd as PID 1, netifd,
# rpcd, dnsmasq: the image's own /sbin/init, with CAP_NET_ADMIN and no
# network), started by test/container.sh:  container-0323-dns.sh <script-dir>
# The serve, domain, address and forward scripts end to end: the plugin makes
# the configuration, the image's own dnsmasq init script turns it into two
# running dnsmasq instances on two dummy interfaces, and nslookup queries
# them. Shown: which sockets each instance holds, the domain's names answered
# by the second instance (a lease, a host record, an address entry and its
# wildcard, private addresses among them), every other name REFUSED, the
# main instance off the zone's interface, a forwarder whose private answers
# are dropped or kept by --allow-private, and every undo leaving the configs
# byte for byte as they were. Not shown (one network namespace, no outside
# traffic): that the firewall rule lets the named source in and nothing
# else, and DHCP on the LAN beside the second instance.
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
# waitfor SECONDS COMMAND...: true when COMMAND succeeds within SECONDS
waitfor() { n="$1"; shift; while [ "$n" -gt 0 ]; do "$@" > /dev/null 2>&1 && return 0; sleep 1; n=$((n - 1)); done; return 1; }
# go TOKEN SCRIPT ARGS...: change, expect APPLIED, confirm
go() {
    t="$1"; shift
    r "$@"
    check "$1 $2: exits 0" 0 "$RC"
    has "  applied with rollback" "$OUT" "APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm $t"
    r openwrt-network-confirm confirm "$t"
    has "  confirmed" "$OUT" "CONFIRMED"
}
# q NAME [SERVER]: nslookup, the answer lines
q() { nslookup "$1" "$2" 2>&1 | grep -v '^$'; }
dnsmasqs() { ps | grep -c '[/]usr/sbin/dnsmasq'; }
udp53() { netstat -lnu 2> /dev/null | awk '$4 ~ /:53$/ { print $4 }' | sort | tr '\n' ' '; }
tcp53() { netstat -lnt 2> /dev/null | awk '$4 ~ /:53$/ { print $4 }' | sort | tr '\n' ' '; }

unset OWRT_ROOT CTRL_EXEC_CONTEXT
waitfor 30 ubus -t 1 call network.interface.lan status || info "network.interface.lan not up after 30 s"
waitfor 30 ubus -t 1 list uci || fail "rpcd's uci object"
# dummy devices: wan 10.77.2.1/24 (the outside), lan 10.77.1.1/24, and an address
# the test's own upstream resolver answers on
for d in dmlan dmwan; do ip link add "$d" type dummy 2> /tmp/err || { fail "ip link add $d (CAP_NET_ADMIN, the dummy module)" "$(cat /tmp/err)"; exit 1; }; done
uci -q delete network.lan.type; uci -q delete network.lan.ports
for c in network dhcp firewall; do cp "/etc/config/$c" "/tmp/image23dns.$c"; done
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
# a stock router has domain lan and local /lan/: the operator clears them (the
# plugin never clears what it did not set); and two names for the main instance to answer
uci delete dhcp.@dnsmasq[0].domain
uci delete dhcp.@dnsmasq[0].local
uci delete dhcp.@dnsmasq[0].localservice
uci commit dhcp
printf '%s\n' "$(( $(date +%s) + 86400 )) aa:bb:cc:00:00:50 10.77.1.50 leasehost *" > /tmp/dhcp.leases
# two stand-in upstream resolvers, on 127.0.0.2 and 127.0.0.3 (the main instance binds 127.0.0.1
# only): .2 answers example.com (the router's ordinary upstream), .3 is the lab's resolver
printf '%s\n' 'listen-address=127.0.0.2' 'bind-interfaces' 'no-resolv' 'no-hosts' 'address=/example.com/93.184.216.34' 'user=root' > /tmp/upstream1.conf
printf '%s\n' 'listen-address=127.0.0.3' 'bind-interfaces' 'no-resolv' 'no-hosts' 'address=/priv.fwd.test/10.1.2.3' 'address=/pub.fwd.test/93.184.216.35' 'user=root' > /tmp/upstream2.conf
dnsmasq -C /tmp/upstream1.conf -x /tmp/upstream1.pid
dnsmasq -C /tmp/upstream2.conf -x /tmp/upstream2.pid
uci set dhcp.@dnsmasq[0].noresolv=1
uci add_list dhcp.@dnsmasq[0].server=127.0.0.2
uci commit dhcp
/etc/init.d/network reload
waitfor 30 ubus -t 1 call network.interface.wan status && waitfor 30 sh -c 'ip -4 addr show dev dmwan | grep -q 10.77.2.1' && pass "netifd brought the two interfaces up" || fail "netifd brought the two interfaces up"
# procd would start dnsmasq in a jail (ujail), which needs CAP_SYS_ADMIN the container
# does not have: the instances crash-loop. Without ujail procd runs them as the init
# script says, which is all this test needs.
mv /sbin/ujail /sbin/ujail.off 2> /dev/null && info "ujail set aside (the container cannot run jails)"
/etc/init.d/firewall restart > /dev/null 2>&1
/etc/init.d/dnsmasq restart > /dev/null 2>&1
waitfor 20 sh -c 'netstat -lnu | grep -q ":53 "' || fail "the main dnsmasq instance listens"
snap base
info "dnsmasq: $(dnsmasq --version | head -n 1)"
check "one dnsmasq instance running" 1 "$(dnsmasqs)"
has "  it holds port 53 on the wan address" "$(udp53)" "10.77.2.1:53"
has "  and the LAN address" "$(udp53)" "10.77.1.1:53"
r="$(q example.com 10.77.2.1)"
info "before the serve: example.com asked on the wan address: $(echo "$r" | tr '\n' ' ')"
has "  the main instance recurses there: its upstream answers" "$r" "93.184.216.34"

# --- the plugin makes the configuration -----------------------------------------------------
go dns_domain openwrt-dns-domain-change set --domain lab.hps
go dns_address openwrt-dns-address-change add --name web.lab.hps --address 192.0.2.50
r openwrt-dns-host-change add --name nas.lab.hps --address 10.20.30.40
check "host record added" 0 "$RC"
snap hostrec
go dns_serve openwrt-dns-serve-change allow --zone wan --src-ip 10.77.2.0/24
waitfor 20 sh -c '[ "$(ps | grep -c "[/]usr/sbin/dnsmasq")" = 2 ]' && pass "a second dnsmasq instance runs" || fail "a second dnsmasq instance runs" "$(ps | grep '[d]nsmasq')"
cf="$(ls /var/etc/dnsmasq.conf.ceserve_wan* 2> /dev/null | head -n 1)"
info "the serve instance's generated config: $cf"
[ -n "$cf" ] && sed 's/^/  INFO    /' "$cf"
has "  bound to the wan device" "$(cat "$cf" 2> /dev/null)" "interface=dmwan"
has "  forwarding the domain to the main instance" "$(cat "$cf" 2> /dev/null)" "server=/lab.hps/127.0.0.1"
has "  with no resolv file" "$(cat "$cf" 2> /dev/null)" "no-resolv"
mc="$(ls /var/etc/dnsmasq.conf.* 2> /dev/null | grep -v ceserve | head -n 1)"
has "the main instance's config leaves the wan device alone" "$(cat "$mc" 2> /dev/null)" "except-interface=dmwan"

# the sockets: the instance on the wan address is the second one, the main
# instance keeps loopback and the LAN (netstat cannot name the owner here)
check "port 53 (udp): loopback, the LAN, the wan address and the two stand-in upstreams, once each" "10.77.1.1:53 10.77.2.1:53 127.0.0.1:53 127.0.0.2:53 127.0.0.3:53" "$(udp53 | tr ' ' '\n' | grep -v ':::\|^\[\|fe80\|^::' | grep . | sort | tr '\n' ' ' | sed 's/ $//')"
check "port 53 (tcp): the same" "10.77.1.1:53 10.77.2.1:53 127.0.0.1:53 127.0.0.2:53 127.0.0.3:53" "$(tcp53 | tr ' ' '\n' | grep -v ':::\|^\[\|fe80\|^::' | grep . | sort | tr '\n' ' ' | sed 's/ $//')"

# --- the second instance answers the domain, and nothing else ---------------------------------
r="$(q leasehost.lab.hps 10.77.2.1)"
has "a lease name, asked on the wan address (forwarded to the main instance)" "$r" "10.77.1.50"
r="$(q web.lab.hps 10.77.2.1)"
has "an address entry" "$r" "192.0.2.50"
r="$(q deep.sub.web.lab.hps 10.77.2.1)"
has "  and its wildcard" "$r" "192.0.2.50"
r="$(q nas.lab.hps 10.77.2.1)"
has "a host record, a private address" "$r" "10.20.30.40"
r="$(q example.com 10.77.2.1)"
has "a name outside the domain: REFUSED (the main instance answers it on its own addresses)" "$r" "REFUSED"
lacks "  and no address" "$r" "93.184.216.34"
r="$(q lab.hps.example.net 10.77.2.1)"
has "  also one that merely holds the domain's letters" "$r" "REFUSED"
r="$(q nosuch.lab.hps 10.77.2.1)"
has "a name in the domain nothing defines: not answered with an address" "$r" "can't find"
lacks "  no address" "$r" "Address: 1"
r="$(q example.com 10.77.1.1)"
has "the main instance, on the LAN address, still recurses" "$r" "93.184.216.34"

# --- a forwarder, rebind protection ------------------------------------------------------------
check "the stand-in upstream answers a private address" 10.1.2.3 "$(nslookup priv.fwd.test 127.0.0.3 2>&1 | awk '/^Address/ && !/#53/ { print $NF }' | tail -n 1)"
r="$(q priv.fwd.test 10.77.1.1)"
lacks "before any forwarder the main instance does not have the answer" "$r" "10.1.2.3"
go dns_forward openwrt-dns-forward-change add --domain fwd.test --server 127.0.0.3
# the reload is procd's, a moment later: wait until the forwarder answers a public name
waitfor 15 sh -c 'nslookup pub.fwd.test 10.77.1.1 2>&1 | grep -q 93.184.216.35' && pass "the forwarder is live (a public answer comes through)" || fail "the forwarder is live"
r="$(q priv.fwd.test 10.77.1.1)"
lacks "forwarder without --allow-private: the private answer is dropped (rebind protection)" "$r" "10.1.2.3"
has "  the plugin warned of it" "$(openwrt_dummy=1; "$SD/openwrt-dns-forward-change.sh" add --domain fwd.test --server 127.0.0.3 --preview 2>&1)" "will be dropped"
go dns_forward openwrt-dns-forward-change remove --domain fwd.test
go dns_forward openwrt-dns-forward-change add --domain fwd.test --server 127.0.0.3 --allow-private
waitfor 15 sh -c 'nslookup priv.fwd.test 10.77.1.1 2>&1 | grep -q 10.1.2.3'
r="$(q priv.fwd.test 10.77.1.1)"
has "forwarder with --allow-private: the private answer is kept" "$r" "10.1.2.3"
go dns_forward openwrt-dns-forward-change remove --domain fwd.test
waitfor 15 sh -c '! nslookup pub.fwd.test 10.77.1.1 2>&1 | grep -q 93.184.216.35'
r="$(q priv.fwd.test 10.77.1.1)"
lacks "forwarder removed: no answer again" "$r" "10.1.2.3"
kill "$(cat /tmp/upstream1.pid)" "$(cat /tmp/upstream2.pid)" 2> /dev/null

# --- deny: the second instance goes, the configs come back ------------------------------------------
go dns_serve openwrt-dns-serve-change deny --zone wan
waitfor 20 sh -c '[ "$(ps | grep -c "[/]usr/sbin/dnsmasq")" = 1 ]' && pass "one dnsmasq instance runs again" || fail "one dnsmasq instance runs again" "$(ps | grep '[d]nsmasq')"
waitfor 10 sh -c 'netstat -lnu | grep -q "10.77.2.1:53"' && pass "  the main instance holds the wan address again" || fail "  the main instance holds the wan address again" "$(udp53)"
r="$(q leasehost.lab.hps 10.77.2.1)"
has "  and answers the lease name there" "$r" "10.77.1.50"
r openwrt-dns-host-change remove --name nas.lab.hps
go dns_address openwrt-dns-address-change remove --name web.lab.hps
go dns_domain openwrt-dns-domain-change clear
same base "the domain, the address entry, the host record, the forwarders and the serve, all undone: dhcp, firewall and network byte for byte as they were"
mv /sbin/ujail.off /sbin/ujail 2> /dev/null
