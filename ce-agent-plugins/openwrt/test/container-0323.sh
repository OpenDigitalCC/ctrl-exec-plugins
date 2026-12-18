#!/bin/sh
# shellcheck disable=SC2015,SC2034  # A && pass || fail is intended
# Runs INSIDE an OpenWrt rootfs container (busybox ash), from
# test/container-check.sh:  container-0323.sh <script-dir>
# The 0.3.23 scripts (DNS domain, address entries, serve, forwarders; static
# routes) against the image's real uci, ubusd, rpcd and fw4, on the
# container's own /etc (it is thrown away): previews that change nothing,
# applies read back with uci, confirms, removes, the configs byte for byte
# as before after every undo, a change left to roll back (rpcd restores the
# configs when the window closes), and fw4's own print of the serve rule.
# No procd, netifd or dnsmasq runs here: test/container-0323-dns.sh starts
# the real ones (with CAP_NET_ADMIN) and queries them.
# POSIX sh: this is the router's own shell.
SD="$1"

pass() { echo "  PASS  $1"; }
fail() { echo "  FAIL  $1${2:+ ($2)}"; }
info() { echo "  INFO  $1"; }
check() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "want '$2', got '$3'"; fi; }
has() { case "$2" in *"$3"*) pass "$1" ;; *) fail "$1" "missing '$3'" ;; esac; }
lacks() { case "$2" in *"$3"*) fail "$1" "unexpected '$3'" ;; *) pass "$1" ;; esac; }
r() { s="$1"; shift; OUT="$("$SD/$s.sh" "$@" 2> /tmp/err < /dev/null)"; RC=$?; ERR="$(cat /tmp/err)"; }
# snap: the three configs as uci exports them, in /tmp/snap.NAME
snap() { for c in dhcp firewall network; do uci -q export "$c"; done > "/tmp/snap.$1"; }
same() { snap now; if cmp -s "/tmp/snap.$1" /tmp/snap.now; then pass "$2"; else fail "$2" "$(diff "/tmp/snap.$1" /tmp/snap.now | head -n 6 | tr '\n' '|')"; fi; }
# go TOKEN SCRIPT ARGS...: change, expect APPLIED, confirm
go() {
    t="$1"; shift
    r "$@"
    check "$1 $2: exits 0" 0 "$RC"
    has "  applied with rollback" "$OUT" "APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm $t"
    r openwrt-network-confirm confirm "$t"
    has "  confirmed" "$OUT" "CONFIRMED"
}

unset OWRT_ROOT CTRL_EXEC_CONTEXT
for c in network dhcp firewall; do [ -f "/etc/config/$c" ] && cp "/etc/config/$c" "/tmp/image23.$c"; done
cat > /etc/config/network <<'EOF'
config interface 'loopback'
	option device 'lo'
	option proto 'static'
	option ipaddr '127.0.0.1'
	option netmask '255.0.0.0'

config interface 'lan'
	option device 'br-lan'
	option proto 'static'
	option ipaddr '192.0.2.1'
	option netmask '255.255.255.0'

config interface 'wan'
	option device 'eth2'
	option proto 'static'
	option ipaddr '10.125.202.2'
	option netmask '255.255.255.0'

config interface 'extlan'
	option device 'eth1'
	option proto 'static'
	option ipaddr '10.99.1.1'
	option netmask '255.255.255.0'

config route 'byhand'
	option interface 'extlan'
	option target '172.31.0.0/16'
	option gateway '10.99.1.254'
EOF
cat > /etc/config/dhcp <<'EOF'
config dnsmasq
	option domain 'lan'
	option local '/lan/'
	option domainneeded '1'
	option boguspriv '1'
	option filterwin2k '0'
	option localise_queries '1'
	option rebind_protection '1'
	option rebind_localhost '1'
	option expandhosts '1'
	option authoritative '1'
	option readethers '1'
	option leasefile '/tmp/dhcp.leases'
	option resolvfile '/tmp/resolv.conf.d/resolv.conf.auto'

config dhcp 'lan'
	option interface 'lan'
	option start '100'
	option limit '150'
	option leasetime '12h'

config dhcp 'wan'
	option interface 'wan'
	option ignore '1'
EOF
cat > /etc/config/firewall <<'EOF'
config defaults
	option input 'REJECT'
	option output 'ACCEPT'
	option forward 'REJECT'

config zone
	option name 'lan'
	list network 'lan'
	option input 'ACCEPT'
	option output 'ACCEPT'
	option forward 'ACCEPT'

config zone
	option name 'wan'
	list network 'wan'
	option input 'REJECT'
	option output 'ACCEPT'
	option forward 'REJECT'
	option masq '1'
EOF
mkdir -p /var/run /var/lock /tmp/sysinfo
echo 'qemu-standard-pc-q35-ich9-2009' > /tmp/sysinfo/board_name
ubus list > /dev/null 2>&1 || { /sbin/ubusd & sleep 1; }
/sbin/rpcd &
RPCD=$!
sleep 1
snap base

# --- previews change nothing, refusals ------------------------------------------------
r openwrt-dns-domain-change set --domain site.example.lan --preview
check "domain set --preview exits 10" 10 "$RC"
has "  the changes" "$OUT" ".domain='site.example.lan'"
has "  the stock pair it would replace" "$OUT" "replaced: domain lan, local /lan/ (OpenWrt's default; clear puts them back)"
same base "  nothing changed"
r openwrt-route-change add --name tenant --target 192.168.62.0/24 --gateway 10.125.202.13 --interface extlan --preview
check "route add, a gateway outside the interface's network: refused (3)" 3 "$RC"
has "  said" "$ERR" "is outside the network of interface extlan (10.99.1.0/24)"
r openwrt-route-change add --name t2 --target 172.31.0.0/16 --gateway 10.99.1.5 --interface extlan --preview
check "route add, a target a route by hand has: refused (3)" 3 "$RC"
has "  said" "$ERR" "is routed by the static route network.byhand already"
r openwrt-route-change remove --name byhand
check "route remove of a route by hand: refused (3)" 3 "$RC"
same base "  nothing changed by any refusal"

# --- domain ----------------------------------------------------------------------------
go dns_domain openwrt-dns-domain-change set --domain site.example.lan
check "domain, committed (the stock pair taken over and recorded)" "site.example.lan /site.example.lan/ site.example.lan lan /lan/" "$(uci -q get dhcp.@dnsmasq[0].domain) $(uci -q get dhcp.@dnsmasq[0].local) $(uci -q get dhcp.@dnsmasq[0].ce_dns_domain) $(uci -q get dhcp.@dnsmasq[0].ce_dns_prev_domain) $(uci -q get dhcp.@dnsmasq[0].ce_dns_prev_local)"
r openwrt-dns-domain-change set --domain site.example.lan
has "domain set again: NO CHANGE" "$OUT" "NO CHANGE"
r openwrt-dns show
has "dns show: the domain" "$OUT" "dnsmasq domain=site.example.lan local=/site.example.lan/"

# --- address entries -----------------------------------------------------------------------
go dns_address openwrt-dns-address-change add --name web.site.example.lan --address 192.0.2.50
check "address, committed" "/web.site.example.lan/192.0.2.50 web.site.example.lan" "$(uci -q get dhcp.@dnsmasq[0].address) $(uci -q get dhcp.@dnsmasq[0].ce_dns_address)"
r openwrt-dns-address-change add --name web.other.lan --address 192.0.2.51
check "address outside the domain: refused (3)" 3 "$RC"
has "  said" "$ERR" "is outside the domain site.example.lan"
r openwrt-dns-address-change list
has "address list: ours" "$OUT" "address web.site.example.lan address=192.0.2.50 ours=yes"
uci add_list dhcp.@dnsmasq[0].address='/hand.site.example.lan/192.0.2.99'
uci commit dhcp
r openwrt-dns-address-change remove --name hand.site.example.lan
check "address remove of an entry by hand: refused (3)" 3 "$RC"
check "  the entry stays" "/web.site.example.lan/192.0.2.50 /hand.site.example.lan/192.0.2.99" "$(uci -q get dhcp.@dnsmasq[0].address | sed 's#/hand.site.example.lan/192.0.2.99 /web.site.example.lan/192.0.2.50#/web.site.example.lan/192.0.2.50 /hand.site.example.lan/192.0.2.99#')"
uci del_list dhcp.@dnsmasq[0].address='/hand.site.example.lan/192.0.2.99'
uci commit dhcp
go dns_address openwrt-dns-address-change remove --name web.site.example.lan
check "address removed: both lists gone" "1 1" "$(uci -q get dhcp.@dnsmasq[0].address > /dev/null; echo $?) $(uci -q get dhcp.@dnsmasq[0].ce_dns_address > /dev/null; echo $?)"

# --- forwarders -----------------------------------------------------------------------------
r openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.13 --preview
has "forward add without --allow-private: the warning" "$OUT" "WARNING: rebind protection is on and site-lan.example.net is not in rebind_domain: private (RFC 1918) answers from 10.125.202.13 will be dropped"
go dns_forward openwrt-dns-forward-change add --domain site-lan.example.net --server 10.125.202.13 --allow-private
check "forward, committed (server and rebind_domain)" "/site-lan.example.net/10.125.202.13 site-lan.example.net" "$(uci -q get dhcp.@dnsmasq[0].server) $(uci -q get dhcp.@dnsmasq[0].rebind_domain)"
r openwrt-dns-forward-list list
has "forward list" "$OUT" "forward site-lan.example.net server=10.125.202.13 rebind_domain=yes ours=yes"
r openwrt-dns show --json
has "dns show --json: the forwarder" "$OUT" '"forwarders":[{"domain":"site-lan.example.net","server":"10.125.202.13","rebind_domain":true,"ours":true}]'
go dns_forward openwrt-dns-forward-change remove --domain site-lan.example.net
check "forward removed: lists gone" "1 1" "$(uci -q get dhcp.@dnsmasq[0].server > /dev/null; echo $?) $(uci -q get dhcp.@dnsmasq[0].rebind_domain > /dev/null; echo $?)"

# --- serve ----------------------------------------------------------------------------------
r openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24 --preview
check "serve allow --preview exits 10" 10 "$RC"
go dns_serve openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24
check "serve: recorded on the main instance, no second instance" "10.125.202.0/24 1" "$(uci -q get dhcp.@dnsmasq[0].ce_serve_src_wan) $(uci -q get dhcp.ceserve_wan > /dev/null; echo $?)"
check "  the source is inside the wan subnet (10.125.202.2/24): localservice is not touched, nothing is recorded for it" "||" "$(uci -q get dhcp.@dnsmasq[0].ce_serve_ls0_wan)|$(uci -q get dhcp.@dnsmasq[0].localservice)|$(uci -q get dhcp.@dnsmasq[0].ce_serve_ls_wan)"
check "  the rule" "rule wan 10.125.202.0/24 tcp udp 53 ACCEPT" "$(uci -q get firewall.ceserve_wan) $(uci -q get firewall.ceserve_wan.src) $(uci -q get firewall.ceserve_wan.src_ip) $(uci -q get firewall.ceserve_wan.proto) $(uci -q get firewall.ceserve_wan.dest_port) $(uci -q get firewall.ceserve_wan.target)"
fw="$(fw4 print 2> /dev/null | grep -E 'saddr 10.125.202.0/24.*dport 53|dport 53.*saddr 10.125.202.0/24')"
has "  fw4 writes it for the source and the port" "$fw" "10.125.202.0/24"
has "  as accept" "$fw" "accept"
r openwrt-dns show
has "dns show: the serve, on the main instance" "$OUT" "serve zone=wan src=10.125.202.0/24 main=dhcp.@dnsmasq[0] ours=yes"
r openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24
has "serve allow again: NO CHANGE" "$OUT" "NO CHANGE"
go dns_serve openwrt-dns-serve-change deny --zone wan
check "serve denied: the rule and the records gone" "1 1 1 1" "$(uci -q get dhcp.@dnsmasq[0].ce_serve_src_wan > /dev/null; echo $?) $(uci -q get firewall.ceserve_wan > /dev/null; echo $?) $(uci -q get dhcp.@dnsmasq[0].ce_serve_ls0_wan > /dev/null; echo $?) $(uci -q get dhcp.@dnsmasq[0].ce_serve_ls_wan > /dev/null; echo $?)"
go dns_domain openwrt-dns-domain-change clear
check "domain cleared: the stock pair is back, the record gone" "lan /lan/ 1 1 1" "$(uci -q get dhcp.@dnsmasq[0].domain) $(uci -q get dhcp.@dnsmasq[0].local) $(uci -q get dhcp.@dnsmasq[0].ce_dns_domain > /dev/null; echo $?) $(uci -q get dhcp.@dnsmasq[0].ce_dns_prev_domain > /dev/null; echo $?) $(uci -q get dhcp.@dnsmasq[0].ce_dns_prev_local > /dev/null; echo $?)"
same base "domain, address, forward and serve, each done and undone: the configs are byte for byte as they were"

# --- routes ---------------------------------------------------------------------------------
go tenant openwrt-route-change add --name tenant --target 192.168.62.0/24 --gateway 10.99.1.13 --interface extlan
check "route, committed" "route extlan 192.168.62.0/24 10.99.1.13 openwrt-route" "$(uci -q get network.ceroute_tenant) $(uci -q get network.ceroute_tenant.interface) $(uci -q get network.ceroute_tenant.target) $(uci -q get network.ceroute_tenant.gateway) $(uci -q get network.ceroute_tenant.ce_managed)"
r openwrt-route-list list
has "route list: ours" "$OUT" "route tenant target=192.168.62.0/24 gateway=10.99.1.13 interface=extlan section=ceroute_tenant ours=yes"
has "  and the one by hand" "$OUT" "route byhand target=172.31.0.0/16 gateway=10.99.1.254 interface=extlan section=byhand ours=no"
r openwrt-routes
lacks "openwrt-routes is the kernel table: the configured route is not in it (no netifd here)" "$OUT" "192.168.62.0/24"
r openwrt-route-change add --name tenant --target 192.168.62.0/24 --gateway 10.99.1.13 --interface extlan
has "route add again: NO CHANGE" "$OUT" "NO CHANGE"
r openwrt-route-change add --name other --target 192.168.62.0/24 --gateway 10.99.1.14 --interface extlan
check "route add of a routed target: refused (3)" 3 "$RC"
go tenant openwrt-route-change remove --name tenant
same base "route added and removed: the configs are byte for byte as they were"

# --- a change left to roll back: rpcd restores the configs when the window closes ---------------
r openwrt-route-change add --name late --target 192.168.63.0/24 --gateway 10.99.1.13 --interface extlan --window 10
check "route add with a 10 s window exits 0" 0 "$RC"
check "  applied" route "$(uci -q get network.ceroute_late)"
sleep 13
check "  not confirmed: rpcd put the config back" 1 "$(uci -q get network.ceroute_late > /dev/null; echo $?)"
same base "  configs as before"
r openwrt-network-confirm status
has "  status: not pending, rolled back" "$OUT" "was rolled back"
go dns_domain openwrt-dns-domain-change set --domain site.example.lan
r openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24 --window 10
check "serve allow with a 10 s window exits 0" 0 "$RC"
r openwrt-network-confirm rollback dns_serve
has "serve allow, rolled back on request" "$OUT" "ROLLED BACK dns-serve-allow dns_serve"
check "  neither the record nor the rule left" "1 1" "$(uci -q get dhcp.@dnsmasq[0].ce_serve_src_wan > /dev/null; echo $?) $(uci -q get firewall.ceserve_wan > /dev/null; echo $?)"
go dns_domain openwrt-dns-domain-change clear
same base "  and the domain cleared again: configs as before (dhcp and firewall both)"

# --- end -----------------------------------------------------------------------------------------
kill "$RPCD" 2> /dev/null
for c in network dhcp firewall; do [ -f "/tmp/image23.$c" ] && cp "/tmp/image23.$c" "/etc/config/$c"; done
sleep 1
