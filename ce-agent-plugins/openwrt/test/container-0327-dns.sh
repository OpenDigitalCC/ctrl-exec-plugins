#!/bin/sh
# shellcheck disable=SC2015,SC2034  # A && pass || fail is intended
# Runs INSIDE a booted OpenWrt rootfs container (procd as PID 1, netifd,
# rpcd, dnsmasq: the image's own /sbin/init, with CAP_NET_ADMIN and no
# network), started by test/container.sh:  container-0327-dns.sh <script-dir>
# T-158 (R-072): openwrt-dns-serve-change allow on a router with a second dnsmasq instance (dns_wan, interface
# wan) beside the main one (dns_lan: interface lan, notinterface wan), and the confirm's health check.
# Shown, with the image's own dnsmasq: the configuration 0.3.26's allow wrote leaves dns_lan unable to start
# (both instances bind the wan address) so the LAN address answers nothing; 0.3.27's allow refuses, changing
# nothing (sha256); on one instance allow, confirm and deny work as before; and a confirm that finds dnsmasq
# unable to answer rolls the change back, config byte for byte as before. T-159: the same for openwrt-dns-domain-change
# (a set is kept, a clear followed by dnsmasq stopped is rolled back). T-160: the same for openwrt-dns-host-change (an add
# is kept and the new name answers, a remove followed by dnsmasq unable to start is rolled back, dhcp byte for byte). Not shown: the real router's
# procd crash loop timing (the container's own procd runs it).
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
same() { sums > /tmp/sum.now; if cmp -s "/tmp/sum.$1" /tmp/sum.now; then pass "$2"; else fail "$2" "$(cat "/tmp/sum.$1" /tmp/sum.now | sort | uniq -u | tr '\n' '|')"; fi; }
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
    case "$OUT" in *CONFIRMED*) ;; *) info "the confirm said: $(echo "$OUT" | tr "\n" "|")" ;; esac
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

# --- T-158 (R-072): a second dnsmasq instance already bound to the zone -----------------------------
# edge-router: dhcp.dns_lan (interface lan, notinterface wan) and dhcp.dns_wan (interface wan). 0.3.26's allow
# took wan out of dns_lan's notinterface list and put it in its interface list: both instances then bind the
# wan address, dns_lan dies "failed to create listening socket ... Address in use" and nothing answers on the
# LAN. 0.3.27: allow refuses (nothing changed), and the confirm proves dnsmasq answers before it keeps a change.
uci rename dhcp.@dnsmasq[0]=dns_lan
uci add_list dhcp.dns_lan.interface=lan
uci add_list dhcp.dns_lan.notinterface=wan
uci set dhcp.dns_wan=dnsmasq
uci set dhcp.dns_wan.localuse=0
uci set dhcp.dns_wan.nonwildcard=1
uci add_list dhcp.dns_wan.interface=wan
uci add_list dhcp.dns_wan.notinterface=loopback
uci commit dhcp
restart_dnsmasq
two() { [ "$(dnsmasqs)" = 2 ]; }
waitfor 20 two && pass "two dnsmasq instances run, dns_lan on the LAN address, dns_wan on the wan address" || fail "two dnsmasq instances run" "$(ps | grep '[d]nsmasq')"
answers "dns_lan answers on the LAN address" localhost 10.77.1.1 127.0.0.1
snap two
# the configuration 0.3.26's allow wrote (its plan: notinterface wan out, interface wan in), applied by hand
uci delete dhcp.dns_lan.notinterface
uci add_list dhcp.dns_lan.interface=wan
uci commit dhcp
/etc/init.d/dnsmasq reload > /dev/null 2>&1
sleep 12
info "0.3.26's allow, by hand: generated configs: $(for f in /var/etc/dnsmasq.conf.*; do echo "$f: $(grep -E '^(interface|except-interface|listen-address)=' "$f" | tr '\n' ' ')"; done)"
info "procd: $(ubus call service list '{"name":"dnsmasq"}' 2>&1 | tr -d '\n\t ' | cut -c1-400)"
info "logread: $(logread 2> /dev/null | grep -i 'dnsmasq' | grep -i 'Address in use\|FAILED\|crash' | tail -n 3 | tr '\n' '|')"
r="$(q localhost 10.77.1.1)"
lacks "the same change by hand: the LAN address does not answer (dns_lan cannot bind the wan address dns_wan holds)" "$r" "127.0.0.1"
ubus call service list '{"name":"dnsmasq"}' 2> /dev/null | tr -d '\n\t ' > /tmp/procd.json
lacks "  procd does not show dns_lan running" "$(sed 's/.*"dns_lan":{\([^}]*\)}.*/\1/' /tmp/procd.json)" '"running":true'
cp /dev/null /tmp/err
# back to the two-instance router
uci delete dhcp.dns_lan.interface
uci add_list dhcp.dns_lan.interface=lan
uci add_list dhcp.dns_lan.notinterface=wan
uci commit dhcp
restart_dnsmasq
waitfor 20 two
answers "restored: dns_lan answers again" localhost 10.77.1.1 127.0.0.1
snap two
# the dhcp config as a sorted list of option lines (allow then deny rewrites the interface list, which can
# move it after notinterface in the file: the same configuration)
semsnap() { { uci show dhcp; uci show firewall; uci show network; } 2>&1 | sort > "/tmp/sem.$1"; }
semsame() { semsnap now; if cmp -s "/tmp/sem.$1" /tmp/sem.now; then pass "$2"; else fail "$2" "$(cat "/tmp/sem.$1" /tmp/sem.now | sort | uniq -u | tr '\n' '|')"; fi; }
# 0.3.27: allow refuses and changes nothing
r openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32
check "allow with dns_wan binding wan: refused (exit 3)" 3 "$RC"
has "  names the instance and what it binds" "$ERR" "dhcp.dns_wan (another dnsmasq instance) already binds network wan of zone wan: its interface list names wan"
has "  says why" "$ERR" "fail to start (Address in use)"
same two "  dhcp, firewall and network byte for byte as before (sha256)"
check "  both instances still run" 2 "$(dnsmasqs)"
answers "  and the LAN still answers" localhost 10.77.1.1 127.0.0.1
r openwrt-dns show
has "dns show lists the other instance" "$OUT" "other-instance dhcp.dns_wan interfaces=wan"
# a single-instance router: allow works as before, with the health check at the confirm
uci delete dhcp.dns_wan
uci commit dhcp
restart_dnsmasq
snap one
semsnap one
go dns_serve openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32
has "  allow on one instance: wan out of notinterface, in the interface list" "$GOOUT" "notinterface -wan"
answers "  the LAN answers after the confirm (the health check passed)" localhost 10.77.1.1 127.0.0.1
answers "  and the wan address answers" localhost 10.77.2.1 127.0.0.1
go dns_serve openwrt-dns-serve-change deny --zone wan
semsame one "  deny: dhcp, firewall and network as before (every option and list item; the file order of interface and notinterface may differ)"
# the confirm rolls back a change that leaves dnsmasq unable to answer: allow, then a second instance appears
r openwrt-dns-serve-change allow --zone wan --src-ip 10.125.202.1/32
check "allow (one instance): applied" 0 "$RC"
uci set dhcp.dns_wan=dnsmasq
uci set dhcp.dns_wan.localuse=0
uci set dhcp.dns_wan.nonwildcard=1
uci add_list dhcp.dns_wan.interface=wan
uci add_list dhcp.dns_wan.notinterface=loopback
uci commit dhcp
/etc/init.d/dnsmasq reload > /dev/null 2>&1
sleep 3
r openwrt-network-confirm confirm dns_serve
check "confirm with dnsmasq down: exit 1" 1 "$RC"
has "  rolled back, and why" "$OUT" "ROLLED BACK dns-serve-allow dns_serve: not kept, the health check failed"
lacks "  not CONFIRMED" "$OUT" "CONFIRMED"
waitfor 20 sh -c 'netstat -lnu | grep -q "10.77.1.1:53"' && pass "  dnsmasq answers on the LAN address again" || fail "  dnsmasq answers on the LAN address again"
answers "  a local name answered" localhost 10.77.1.1 127.0.0.1
semsame one "  dhcp, firewall and network as before allow (rpcd put the files back: the by-hand dns_wan went with them)"
check "  notinterface wan is back on the main instance" "wan" "$(uci -q get dhcp.dns_lan.notinterface)"
lacks "  no serve record left" "$(uci -q show dhcp)" "ce_serve"

# --- T-159: the domain script carries the same check ------------------------------------------------
# set with dnsmasq healthy is kept and the LAN still answers; a clear followed by dnsmasq stopped before the confirm
# is rolled back, the domain as it was and dnsmasq answering again.
semsnap one
go dns_domain openwrt-dns-domain-change set --domain site.example.lan
check "domain set: kept, the domain is in the config" "site.example.lan" "$(uci -q get dhcp.dns_lan.domain)"
answers "  the LAN address still answers after the confirm (the health check passed)" localhost 10.77.1.1 127.0.0.1
semsnap domset
r openwrt-dns-domain-change clear
check "domain clear: applied" 0 "$RC"
chmod -x /usr/sbin/dnsmasq
/etc/init.d/dnsmasq stop > /dev/null 2>&1
info "dnsmasq stopped: processes $(dnsmasqs), procd: $(ubus call service list "{\"name\":\"dnsmasq\"}" 2>&1 | tr -d "\n\t " | cut -c1-300)"
sleep 3
r openwrt-network-confirm confirm dns_domain
info "the confirm said: $(echo "$OUT" | tr "\n" "|") (exit $RC); dnsmasq processes: $(dnsmasqs)"
check "confirm with dnsmasq stopped: exit 1" 1 "$RC"
has "  rolled back, and why" "$OUT" "ROLLED BACK dns-domain-clear dns_domain: not kept, the health check failed"
lacks "  not CONFIRMED" "$OUT" "CONFIRMED"
chmod +x /usr/sbin/dnsmasq
/etc/init.d/dnsmasq restart > /dev/null 2>&1
waitfor 20 sh -c 'netstat -lnu | grep -q "10.77.1.1:53"' && pass "  dnsmasq answers on the LAN address again" || fail "  dnsmasq answers on the LAN address again"
answers "  a local name answered" localhost 10.77.1.1 127.0.0.1
semsame domset "  dhcp, firewall and network as before the clear (the domain is still set)"

# --- T-160: the host script carries the same check -----------------------------------------------------
# add is kept (confirm dns_host) and the LAN address answers the new name; a remove followed by dnsmasq unable to start
# is rolled back at the confirm: the record is back and the dhcp config equals the config before the remove.
go dns_host openwrt-dns-host-change add --name box.site.example.lan --address 10.77.1.60
check "host add: kept, the record is in the config" "10.77.1.60" "$(uci -q get dhcp.cedns_box_site_example_lan.ip)"
answers "  the LAN address answers the new name after the confirm (the health check passed)" box.site.example.lan 10.77.1.1 10.77.1.60
snap hostadd
r openwrt-dns-host-change remove --name box.site.example.lan
check "host remove: applied" 0 "$RC"
chmod -x /usr/sbin/dnsmasq
/etc/init.d/dnsmasq stop > /dev/null 2>&1
sleep 3
r openwrt-network-confirm confirm dns_host
info "the confirm said: $(echo "$OUT" | tr "\n" "|") (exit $RC); dnsmasq processes: $(dnsmasqs)"
check "confirm with dnsmasq unable to start: exit 1" 1 "$RC"
has "  rolled back, and why" "$OUT" "ROLLED BACK dns-host-remove dns_host: not kept, the health check failed"
lacks "  not CONFIRMED" "$OUT" "CONFIRMED"
chmod +x /usr/sbin/dnsmasq
/etc/init.d/dnsmasq restart > /dev/null 2>&1
waitfor 20 sh -c 'netstat -lnu | grep -q "10.77.1.1:53"' && pass "  dnsmasq answers on the LAN address again" || fail "  dnsmasq answers on the LAN address again"
answers "  the removed record is back: the name answers" box.site.example.lan 10.77.1.1 10.77.1.60
same hostadd "  dhcp, firewall and network byte for byte as before the remove (sha256)"
