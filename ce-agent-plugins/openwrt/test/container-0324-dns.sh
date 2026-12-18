#!/bin/sh
# shellcheck disable=SC2015,SC2034  # A && pass || fail is intended
# Runs INSIDE a booted OpenWrt rootfs container (procd as PID 1, netifd,
# rpcd, dnsmasq: the image's own /sbin/init, with CAP_NET_ADMIN and no
# network), started by test/container.sh:  container-0324-dns.sh <script-dir>
# openwrt-dns-serve-change (0.3.24, one dnsmasq instance) end to end: the
# plugin makes the configuration, the image's own dnsmasq init script turns it
# into the running instance, and nslookup queries it on the zone's address.
# Shown, with the image's own dnsmasq: the one instance answers on the zone's
# address the moment the change is confirmed (no wait), the names it knows and
# names it forwards (recursion is answered for the source), the LAN keeps
# answering, only one dnsmasq process and one generated config exist, the
# generated config loses and gets back --except-interface and --local-service
# as the options change, deny leaves /etc/config/dhcp, firewall and network
# byte for byte as they were (sha256), for a router that listens everywhere
# (the stock one), one with wan in notinterface, one with an interface list,
# and for a router that carries a 0.3.23 serve (second instance) which allow
# converts and deny removes. Not shown (one network namespace, no outside
# traffic): that the firewall rule lets the named source in and nothing else,
# and what --local-service does to a source across a router.
# POSIX sh: this is the router's own shell.
SD="$1"

pass() { echo "  PASS  $1"; }
fail() { echo "  FAIL  $1${2:+ ($2)}"; }
info() { echo "  INFO  $1"; }
check() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "want '$2', got '$3'"; fi; }
has() { case "$2" in *"$3"*) pass "$1" ;; *) fail "$1" "missing '$3'" ;; esac; }
lacks() { case "$2" in *"$3"*) fail "$1" "unexpected '$3'" ;; *) pass "$1" ;; esac; }
r() { s="$1"; shift; OUT="$("$SD/$s.sh" "$@" 2> /tmp/err < /dev/null)"; RC=$?; ERR="$(cat /tmp/err)"; }
# the three config files as files: sha256 of each, kept as /tmp/sum.NAME
sums() { sha256sum /etc/config/dhcp /etc/config/firewall /etc/config/network 2>&1; }
snap() { sums > "/tmp/sum.$1"; }
same() { sums > /tmp/sum.now; if cmp -s "/tmp/sum.$1" /tmp/sum.now; then pass "$2"; else fail "$2" "$(diff "/tmp/sum.$1" /tmp/sum.now | head -n 6 | tr '\n' '|')"; fi; }
# waitfor SECONDS COMMAND...: true when COMMAND succeeds within SECONDS
waitfor() { n="$1"; shift; while [ "$n" -gt 0 ]; do "$@" > /dev/null 2>&1 && return 0; sleep 1; n=$((n - 1)); done; return 1; }
# go TOKEN SCRIPT ARGS...: change, expect APPLIED, confirm
go() {
    t="$1"; shift
    r "$@"
    check "$1 $2: exits 0" 0 "$RC"
    has "  applied with rollback" "$OUT" "APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm $t"
    GOOUT="$OUT"
    r openwrt-network-confirm confirm "$t"
    has "  confirmed" "$OUT" "CONFIRMED"
    case "$OUT" in *CONFIRMED*) ;; *) info "the confirm said: $(echo "$OUT" | tr "\n" "|"); procd: $(ubus call service list "{\"name\":\"dnsmasq\"}" 2>&1 | tr -d "\n\t " | cut -c1-300); logread: $(logread 2> /dev/null | grep -i dnsmasq | tail -n 4 | tr "\n" "|")" ;; esac
}
# q NAME [SERVER]: nslookup, the answer lines
q() { nslookup "$1" "$2" 2>&1 | grep -v '^$'; }
dnsmasqs() { ps | grep -c '[/]usr/sbin/dnsmasq'; }
confs() { find /var/etc -maxdepth 1 -name "dnsmasq.conf.*" -type f 2> /dev/null | wc -l | tr -d " "; }
conf() { find /var/etc -maxdepth 1 -name "dnsmasq.conf.*" -type f -exec cat {} + 2> /dev/null; }
udp53() { netstat -lnu 2> /dev/null | awk '$4 ~ /:53$/ { print $4 }' | sort | tr '\n' ' '; }
# oneproc WHAT: exactly one dnsmasq process and one generated config, three polls in a row (procd's own trailing reload may still be running)
settled() { [ "$(dnsmasqs)" = 1 ] && [ "$(confs)" = 1 ]; }
oneproc() {
    o_n=0; o_t=0
    while [ "$o_t" -lt 15 ] && [ "$o_n" -lt 3 ]; do
        if settled; then o_n=$((o_n + 1)); else o_n=0; fi
        o_t=$((o_t + 1)); sleep 1
    done
    [ "$(confs)" = 1 ] || info "generated configs: $(find /var/etc -maxdepth 1 -name "dnsmasq.conf.*" | tr "\n" " ")"
    check "$1" "1 1" "$(dnsmasqs) $(confs)"
}
# restart_dnsmasq: the init script's own restart, then wait until the LAN address answers
restart_dnsmasq() { /etc/init.d/dnsmasq restart > /dev/null 2>&1; waitfor 20 sh -c 'netstat -lnu | grep -q "10.77.1.1:53"'; }
# answers WHAT NAME SERVER EXPECT: NAME asked of SERVER answers EXPECT; at once (the first query), or within
# 5 s with an INFO line saying how long (procd restarts the instance a moment after the reload)
answers() {
    a_w="$1"; a_t=0
    while :; do
        a_r="$(q "$2" "$3")"
        case "$a_r" in *"$4"*) break ;; esac
        a_t=$((a_t + 1))
        [ "$a_t" -gt 5 ] && { fail "$a_w" "missing '$4' after 5 s: $a_r"; return; }
        sleep 1
    done
    if [ "$a_t" = 0 ]; then pass "$a_w (the first query)"; else pass "$a_w (after $a_t s: procd was still restarting the instance)"; fi
}

# upms: the uptime in ms (10 ms steps); nftok: fw4 can be read; rule_in: the zone rule for 10.77.2.0/24 is loaded
upms() { read -r u_ _ < /proc/uptime; echo "$(( ${u_%.*} * 1000 + ${u_#*.} * 10 ))"; }
nftok() { command -v nft > /dev/null 2>&1 && nft list chain inet fw4 input_wan > /dev/null 2>&1; }
rule_in() { nft list chain inet fw4 input_wan 2> /dev/null | grep -q "10.77.2.0/24"; }
# lat_ms NAME SERVER EXPECT: sets LAT to the ms one query takes (nslookup, with its start), LATOK=1 when answered
lat_ms() { l0="$(upms)"; l_r="$(q "$1" "$2")"; LAT=$(( $(upms) - l0 )); case "$l_r" in *"$3"*) LATOK=1 ;; *) LATOK=0 ;; esac; }
# the first query after a change must answer within this many ms of the script returning. Measured (T-147, two images,
# a loaded host): 40-260 ms with nslookup's own start; a real router saw 503-3007 ms before the rule was loaded at return.
LAT_MAX=1000
unset OWRT_ROOT CTRL_EXEC_CONTEXT
waitfor 30 ubus -t 1 call network.interface.lan status || info "network.interface.lan not up after 30 s"
waitfor 30 ubus -t 1 list uci || fail "rpcd's uci object"
# dummy devices: wan 10.77.2.1/24 (the outside), lan 10.77.1.1/24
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
printf '%s\n' "$(( $(date +%s) + 86400 )) aa:bb:cc:00:00:50 10.77.1.50 leasehost *" > /tmp/dhcp.leases
# a stand-in upstream resolver on 127.0.0.2 answers example.com (the router's ordinary upstream)
printf '%s\n' 'listen-address=127.0.0.2' 'bind-interfaces' 'no-resolv' 'no-hosts' 'address=/example.com/93.184.216.34' 'user=root' > /tmp/upstream1.conf
dnsmasq -C /tmp/upstream1.conf -x /tmp/upstream1.pid
uci set dhcp.@dnsmasq[0].noresolv=1
uci add_list dhcp.@dnsmasq[0].server=127.0.0.2
uci commit dhcp
/etc/init.d/network reload
waitfor 30 ubus -t 1 call network.interface.wan status && waitfor 30 sh -c 'ip -4 addr show dev dmwan | grep -q 10.77.2.1' && pass "netifd brought the two interfaces up" || fail "netifd brought the two interfaces up"
# procd would start dnsmasq in a jail (ujail), which needs CAP_SYS_ADMIN the container
# does not have. Without ujail procd runs it as the init script says.
mv /sbin/ujail /sbin/ujail.off 2> /dev/null && info "ujail set aside (the container cannot run jails)"
/etc/init.d/firewall restart > /dev/null 2>&1
restart_dnsmasq || fail "the main dnsmasq instance listens"
info "dnsmasq: $(dnsmasq --version | head -n 1)"
snap base
info "the image's dhcp config, main instance: $(uci -q show dhcp.@dnsmasq[0] | grep -v "^dhcp.@dnsmasq\[0\]=" | sed 's/^dhcp.@dnsmasq\[0\]\.//' | tr '\n' ' ')"

# --- the names the router answers ------------------------------------------------------------
go dns_domain openwrt-dns-domain-change set --domain site.example.lan
go dns_address openwrt-dns-address-change add --name web.site.example.lan --address 192.0.2.50
go dns_host openwrt-dns-host-change add --name nas.site.example.lan --address 10.20.30.40
snap names
oneproc "one dnsmasq process, one generated config"
has "  its --local-service (stock localservice 1) is in the generated config" "$(conf)" "local-service"

# --- A: the stock router: dnsmasq listens on every interface already ----------------------------
# The source is on wan's own subnet, so localservice stays as it is.
go dns_serve openwrt-dns-serve-change allow --zone wan --src-ip 10.77.2.0/24
has "allow: the main instance line says nothing changed on it" "$GOOUT" "main instance (dhcp."
has "  localservice untouched, wan answered already" "$GOOUT" "unchanged (it answers on wan already)"
lacks "  no second instance made" "$(uci -q show dhcp | grep ceserve)" "ceserve_wan=dnsmasq"
has "  the rule" "$GOOUT" "firewall rule (firewall.ceserve_wan): tcp udp 53 from zone wan src_ip 10.77.2.0/24 ACCEPT"
answers "a lease name, asked on the wan address" leasehost.site.example.lan 10.77.2.1 10.77.1.50
oneproc "one dnsmasq process, one generated config"
r="$(q web.site.example.lan 10.77.2.1)"
has "an address entry" "$r" "192.0.2.50"
r="$(q deep.sub.web.site.example.lan 10.77.2.1)"
has "  and its wildcard" "$r" "192.0.2.50"
r="$(q nas.site.example.lan 10.77.2.1)"
has "a host record, a private address" "$r" "10.20.30.40"
r="$(q example.com 10.77.2.1)"
has "a name outside the domain is answered too (recursion for the source, the firewall rule is the control)" "$r" "93.184.216.34"
r="$(q leasehost.site.example.lan 10.77.1.1)"
has "the LAN still answers: a lease name" "$r" "10.77.1.50"
r="$(q example.com 10.77.1.1)"
has "  and recurses" "$r" "93.184.216.34"
r openwrt-dns show
has "show: the serve, on the main instance" "$OUT" "serve zone=wan src=10.77.2.0/24 main=dhcp."
if command -v nft > /dev/null 2>&1 && nft list chain inet fw4 input_wan > /tmp/nft.wan 2> /dev/null; then
    has "fw4 holds the rule: udp 53 from the source, accept" "$(cat /tmp/nft.wan)" "10.77.2.0/24"
else
    info "nft cannot be read here: the loaded rule is not shown"
fi
check "run it again: NO CHANGE" "0|NO CHANGE" "$(r openwrt-dns-serve-change allow --zone wan --src-ip 10.77.2.0/24; echo "$RC|$OUT" | cut -c1-11)"
go dns_serve openwrt-dns-serve-change deny --zone wan
same names "deny: dhcp, firewall and network byte for byte as before allow (sha256)"
oneproc "  one dnsmasq process, one generated config"
r="$(q leasehost.site.example.lan 10.77.1.1)"
has "  the LAN answers" "$r" "10.77.1.50"

# --- B: wan in the main instance's notinterface list (it does not answer there) -----------------
uci add_list dhcp.@dnsmasq[0].notinterface=wan
uci commit dhcp
restart_dnsmasq
snap nif
has "the main instance's config keeps dnsmasq off the wan device" "$(conf)" "except-interface=dmwan"
lacks "  it does not hold the wan address" "$(udp53)" "10.77.2.1:53"
r="$(q leasehost.site.example.lan 10.77.2.1)"
lacks "  and a query there is not answered" "$r" "10.77.1.50"
go dns_serve openwrt-dns-serve-change allow --zone wan --src-ip 10.77.2.0/24
has "allow: wan out of notinterface" "$GOOUT" "notinterface -wan"
has "  the uci list is gone" "$(uci -q show dhcp.@dnsmasq[0] | grep notinterface | wc -l | tr -d ' ')" "0"
answers "the lease name answered on the wan address once the change is confirmed (no second instance to start)" leasehost.site.example.lan 10.77.2.1 10.77.1.50
lacks "  the generated config no longer has --except-interface for it" "$(conf)" "except-interface=dmwan"
oneproc "  one dnsmasq process, one generated config"
answers "  recursion answered for the source" example.com 10.77.2.1 93.184.216.34
r="$(q leasehost.site.example.lan 10.77.1.1)"
has "  the LAN answers" "$r" "10.77.1.50"
go dns_serve openwrt-dns-serve-change deny --zone wan
same nif "deny: the three files byte for byte as before allow, wan in notinterface again (sha256)"
waitfor 15 sh -c '! netstat -lnu | grep -q "10.77.2.1:53"' && pass "  and the main instance has left the wan address again" || fail "  the main instance has left the wan address again" "$(udp53)"
# the rollback path: allow, no confirm. Inside the window the zone answers (rule loaded at once); when rpcd rolls the
# change back after the window, the zone stops answering and the files are as they were.
r openwrt-dns-serve-change allow --zone wan --src-ip 10.77.2.0/24 --window 10
has "rollback path: allow, not confirmed" "$OUT" "APPLIED - rollback in 10 s unless confirmed: openwrt-network-confirm confirm dns_serve"
if nftok; then rule_in && pass "  the rule is loaded when the script returns" || fail "  the rule is loaded when the script returns"; fi
lat_ms leasehost.site.example.lan 10.77.2.1 10.77.1.50
[ "$LATOK" = 1 ] && [ "$LAT" -lt "$LAT_MAX" ] && pass "  inside the window the first query answers in $LAT ms (limit $LAT_MAX ms)" || fail "  inside the window the first query answers within $LAT_MAX ms" "answered=$LATOK, $LAT ms"
waitfor 40 sh -c '! netstat -lnu | grep -q "10.77.2.1:53"' && pass "  not confirmed: after the window the zone stops answering (dnsmasq has left the wan address)" || fail "  not confirmed: after the window the zone stops answering" "$(udp53)"
if nftok; then waitfor 20 sh -c '! nft list chain inet fw4 input_wan | grep -q "10.77.2.0/24"' && pass "  and the firewall rule is gone" || fail "  and the firewall rule is gone"; fi
r openwrt-network-confirm status
has "  rpcd rolled it back" "$OUT" "rolled back"
same nif "  the three files byte for byte as before allow (sha256)"
uci del_list dhcp.@dnsmasq[0].notinterface=wan
uci commit dhcp
restart_dnsmasq
snap names2

# --- C: an interface list (lan and loopback only) -----------------------------------------------
uci add_list dhcp.@dnsmasq[0].interface=lan
uci add_list dhcp.@dnsmasq[0].interface=loopback
uci commit dhcp
restart_dnsmasq
snap ifl
lacks "an interface list: the main instance does not hold the wan address" "$(udp53)" "10.77.2.1:53"
go dns_serve openwrt-dns-serve-change allow --zone wan --src-ip 10.77.2.0/24
has "allow: wan added to the list" "$GOOUT" "interface +wan"
answers "the lease name answered on the wan address after the change" leasehost.site.example.lan 10.77.2.1 10.77.1.50
has "  interface=dmwan in the generated config" "$(conf)" "interface=dmwan"
go dns_serve openwrt-dns-serve-change deny --zone wan
same ifl "deny: the three files byte for byte as before allow (sha256)"
uci del_list dhcp.@dnsmasq[0].interface=lan
uci del_list dhcp.@dnsmasq[0].interface=loopback
uci commit dhcp
restart_dnsmasq
snap names3

# --- D: a source that is not on a subnet of the router: localservice -----------------------------
# --local-service answers only sources on a local subnet; the plugin turns it off when the
# source is not inside one of the zone's own subnets, and deny turns it on again.
has "stock: --local-service is in the generated config" "$(conf)" "local-service"
go dns_serve openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.0/24
has "allow from a source across a router: localservice 1 -> 0" "$GOOUT" "localservice 1 -> 0"
lacks "  --local-service is gone from the generated config" "$(conf)" "local-service"
answers "  still answering" leasehost.site.example.lan 10.77.2.1 10.77.1.50
oneproc "  one dnsmasq process, one generated config"
go dns_serve openwrt-dns-serve-change deny --zone wan
same names3 "deny: the three files byte for byte as before allow (sha256)"
has "  --local-service is back in the generated config" "$(conf)" "local-service"

# --- F: the zone answers when the script returns (T-147) --------------------------------------
# The firewall rule is the access control. procd loads it a second after the apply; the script loads it itself
# (and reloads dnsmasq) before it returns, so a first query is not dropped and retried 0.5-3 s later.
# Not asked: allow and then confirm in one go. Everything is read at once after the script returns, no wait.
r openwrt-dns-serve-change allow --zone wan --src-ip 10.77.2.0/24
check "allow (not confirmed yet): exits 0" 0 "$RC"
if nftok; then rule_in && pass "allow: the firewall rule is loaded when the script returns (no wait)" || fail "allow: the firewall rule is loaded when the script returns" "fw4 holds no rule for 10.77.2.0/24"; else info "nft cannot be read here: the loaded rule is not shown"; fi
lat_ms leasehost.site.example.lan 10.77.2.1 10.77.1.50
[ "$LATOK" = 1 ] && [ "$LAT" -lt "$LAT_MAX" ] && pass "  the first query answers in $LAT ms (limit $LAT_MAX ms)" || fail "  the first query answers within $LAT_MAX ms" "answered=$LATOK, $LAT ms"
r openwrt-network-confirm confirm dns_serve
has "  confirmed" "$OUT" "CONFIRMED"
r openwrt-dns-serve-change deny --zone wan
check "deny (not confirmed yet): exits 0" 0 "$RC"
if nftok; then rule_in && fail "deny: the firewall rule is gone when the script returns (no wait)" "fw4 still holds the rule" || pass "deny: the firewall rule is gone when the script returns (no wait)"; fi
r openwrt-network-confirm confirm dns_serve
has "  confirmed" "$OUT" "CONFIRMED"
same names3 "deny: the three files byte for byte as before allow (sha256)"

# --- E: from 0.3.23: a second instance, wan in notinterface ---------------------------------------
# what 0.3.23's allow made: dhcp.ceserve_wan, the rule, wan in the main notinterface list
legacy() {
    uci set dhcp.ceserve_wan=dnsmasq
    uci set dhcp.ceserve_wan.ce_managed=openwrt-dns-serve
    uci set dhcp.ceserve_wan.ce_zone=wan
    uci set dhcp.ceserve_wan.ce_src_ip=10.77.2.0/24
    uci add_list dhcp.ceserve_wan.ce_main_notif=wan
    uci add_list dhcp.ceserve_wan.interface=wan
    uci add_list dhcp.ceserve_wan.notinterface=lo
    uci set dhcp.ceserve_wan.noresolv=1
    uci set dhcp.ceserve_wan.nonwildcard=1
    uci set dhcp.ceserve_wan.localservice=0
    uci set dhcp.ceserve_wan.localuse=0
    uci set dhcp.ceserve_wan.rebind_protection=0
    uci set dhcp.ceserve_wan.boguspriv=0
    uci set dhcp.ceserve_wan.cachesize=0
    uci set dhcp.ceserve_wan.leasefile=/tmp/dhcp.leases.ceserve_wan
    uci add_list dhcp.ceserve_wan.server=/site.example.lan/127.0.0.1
    uci add_list dhcp.@dnsmasq[0].notinterface=wan
    uci commit dhcp
    uci set firewall.ceserve_wan=rule
    uci set firewall.ceserve_wan.name=ceserve_wan
    uci set firewall.ceserve_wan.ce_managed=openwrt-dns-serve
    uci set firewall.ceserve_wan.src=wan
    uci add_list firewall.ceserve_wan.src_ip=10.77.2.0/24
    uci set firewall.ceserve_wan.proto='tcp udp'
    uci set firewall.ceserve_wan.dest_port=53
    uci set firewall.ceserve_wan.family=ipv4
    uci set firewall.ceserve_wan.target=ACCEPT
    uci commit firewall
    /etc/init.d/firewall reload > /dev/null 2>&1
    /etc/init.d/dnsmasq restart > /dev/null 2>&1
    waitfor 20 sh -c '[ "$(ps | grep -c "[/]usr/sbin/dnsmasq")" = 2 ]'
}
snap pre23
legacy
check "a 0.3.23 serve in place: two dnsmasq processes" 2 "$(dnsmasqs)"
r="$(q example.com 10.77.2.1)"
lacks "  the second instance refuses what is not the domain's" "$r" "93.184.216.34"
go dns_serve openwrt-dns-serve-change allow --zone wan --src-ip 10.77.2.0/24
has "allow over it converts it: the instance said removed" "$GOOUT" "the 0.3.23 serve instance dhcp.ceserve_wan removed"
has "  the main instance's notinterface" "$GOOUT" "notinterface -wan"
waitfor 10 sh -c '[ "$(ps | grep -c "[/]usr/sbin/dnsmasq")" = 1 ]' && pass "  one dnsmasq process (the removed instance's generated config stays on disk, nothing runs from it)" || fail "  one dnsmasq process" "$(ps | grep '[d]nsmasq')"
lacks "  no ceserve_wan dnsmasq section" "$(uci -q show dhcp | grep 'ceserve_wan=')" "dnsmasq"
answers "  the lease name answered on the wan address after the conversion" leasehost.site.example.lan 10.77.2.1 10.77.1.50
answers "  and recursion is answered for the source" example.com 10.77.2.1 93.184.216.34
go dns_serve openwrt-dns-serve-change deny --zone wan
same pre23 "deny of the converted serve: byte for byte as before 0.3.23's allow (sha256)"
legacy
go dns_serve openwrt-dns-serve-change deny --zone wan
has "deny of a 0.3.23 serve: the instance removed" "$GOOUT" "the 0.3.23 serve instance dhcp.ceserve_wan removed"
waitfor 20 sh -c '[ "$(ps | grep -c "[/]usr/sbin/dnsmasq")" = 1 ]' && pass "  one dnsmasq process again" || fail "  one dnsmasq process again" "$(ps | grep '[d]nsmasq')"
same pre23 "  byte for byte as before 0.3.23's allow (sha256)"
r="$(q leasehost.site.example.lan 10.77.2.1)"
has "  the main instance answers the wan address again" "$r" "10.77.1.50"

kill "$(cat /tmp/upstream1.pid)" 2> /dev/null
go dns_host openwrt-dns-host-change remove --name nas.site.example.lan
go dns_address openwrt-dns-address-change remove --name web.site.example.lan
go dns_domain openwrt-dns-domain-change clear
same base "everything undone: dhcp, firewall and network byte for byte as at the start (sha256)"
mv /sbin/ujail.off /sbin/ujail 2> /dev/null
