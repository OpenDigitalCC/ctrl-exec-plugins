#!/bin/sh
# shellcheck disable=SC2015,SC2034  # A && pass || fail is intended
# Runs INSIDE a booted OpenWrt rootfs container (procd as PID 1, netifd,
# rpcd, dnsmasq: the image's own /sbin/init, with CAP_NET_ADMIN and no
# network), started by test/container.sh:  container-0324-alias.sh <script-dir>
# openwrt-dns-alias-change (0.3.24) end to end: the plugin makes the dhcp
# cname section, the image's own dnsmasq init script turns it into
# --cname=ALIAS,TARGET for the running dnsmasq, and nslookup queries it.
# The lease is a real one: the router's lan is one end of a veth pair, the
# other end is a DHCP client (busybox udhcpc, hostname leasebox) that asks the
# image's dnsmasq for an address and gets it (dnsmasq's own lease file,
# /tmp/dhcp.leases, shows it). Shown: the alias answers the lease's address
# straight after add (the plugin reloads dnsmasq itself, no wait); a lease
# that changes address (lost with dnsmasq's lease file, another address asked for) moves the alias
# with it, with no change to the alias; a target whose lease comes later (the
# alias answers a CNAME and no address until then, then the address); remove
# restores /etc/config/dhcp byte for byte (sha256); a wildcard cname made by
# hand (uci, not by the script, which refuses it) is accepted by dnsmasq and
# answers nothing, the evidence for the refusal. Not shown: a real router's
# lease from a client across a switch, a client that changes its hostname.
# POSIX sh: this is the router's own shell.
SD="$1"

pass() { echo "  PASS  $1"; }
fail() { echo "  FAIL  $1${2:+ ($2)}"; }
info() { echo "  INFO  $1"; }
check() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "want '$2', got '$3'"; fi; }
has() { case "$2" in *"$3"*) pass "$1" ;; *) fail "$1" "missing '$3'" ;; esac; }
lacks() { case "$2" in *"$3"*) fail "$1" "unexpected '$3'" ;; *) pass "$1" ;; esac; }
r() { s="$1"; shift; OUT="$("$SD/$s.sh" "$@" 2> /tmp/err < /dev/null)"; RC=$?; ERR="$(cat /tmp/err)"; }
sums() { sha256sum /etc/config/dhcp /etc/config/firewall /etc/config/network 2>&1; }
snap() { sums > "/tmp/sum.$1"; }
same() { sums > /tmp/sum.now; if cmp -s "/tmp/sum.$1" /tmp/sum.now; then pass "$2"; else fail "$2" "$(diff "/tmp/sum.$1" /tmp/sum.now | head -n 6 | tr '\n' '|')"; fi; }
waitfor() { n="$1"; shift; while [ "$n" -gt 0 ]; do "$@" > /dev/null 2>&1 && return 0; sleep 1; n=$((n - 1)); done; return 1; }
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
# q NAME: nslookup against the router's lan address, the answer lines
q() { nslookup "$1" 10.77.1.1 2>&1 | grep -v '^$'; }
restart_dnsmasq() { /etc/init.d/dnsmasq restart > /dev/null 2>&1; waitfor 20 sh -c 'netstat -lnu | grep -q "10.77.1.1:53"'; }
# answers WHAT NAME EXPECT: NAME asked of the router answers EXPECT; at once (the first query), or within
# 5 s with an INFO line saying how long (procd restarts the instance a moment after the reload)
answers() {
    a_w="$1"; a_t=0
    while :; do
        a_r="$(q "$2")"
        case "$a_r" in *"$3"*) break ;; esac
        a_t=$((a_t + 1))
        [ "$a_t" -gt 5 ] && { fail "$a_w" "missing '$3' after 5 s: $a_r"; return; }
        sleep 1
    done
    if [ "$a_t" = 0 ]; then pass "$a_w (the first query)"; else pass "$a_w (after $a_t s: procd was still restarting dnsmasq)"; fi
}
# a DHCP client on the veth peer: lease NAME [ADDRESS-TO-ASK-FOR]; the address it got, or nothing
cat > /tmp/udhcpc.sh << 'EOS'
#!/bin/sh
# the client script: record the lease, configure nothing
case "$1" in bound|renew) echo "$ip" > /tmp/udhcpc.ip ;; esac
exit 0
EOS
chmod +x /tmp/udhcpc.sh
lease() {
    rm -f /tmp/udhcpc.ip
    if [ -n "${2:-}" ]; then
        udhcpc -i veth0 -f -p /tmp/udhcpc.pid -t 5 -T 1 -x "hostname:$1" -r "$2" -s /tmp/udhcpc.sh > /tmp/udhcpc.log 2>&1 &
    else
        udhcpc -i veth0 -f -p /tmp/udhcpc.pid -t 5 -T 1 -x "hostname:$1" -s /tmp/udhcpc.sh > /tmp/udhcpc.log 2>&1 &
    fi
    waitfor 15 test -s /tmp/udhcpc.ip
    cat /tmp/udhcpc.ip 2> /dev/null
}
# forget: the client stops and the router loses the lease (dnsmasq stopped, its lease file emptied, started:
# a reboot with /tmp cleared, as a real router's leases in RAM go). A DHCPRELEASE from this client cannot be
# sent here: the client does not configure the address, one network namespace holds both ends.
forget() {
    kill "$(cat /tmp/udhcpc.pid)" 2> /dev/null
    /etc/init.d/dnsmasq stop > /dev/null 2>&1
    sleep 1
    : > /tmp/dhcp.leases
    restart_dnsmasq
}
leases() { grep -v '^duid' /tmp/dhcp.leases 2> /dev/null | tr '\n' '|'; }

unset OWRT_ROOT CTRL_EXEC_CONTEXT
waitfor 30 ubus -t 1 call network.interface.lan status || info "network.interface.lan not up after 30 s"
waitfor 30 ubus -t 1 list uci || fail "rpcd's uci object"
# the router's lan: one end of a veth pair (10.77.1.1/24), the client the other (busybox ip names the
# peer veth0 whatever is asked)
ip link add celan type veth 2> /tmp/err || { fail "ip link add veth (CAP_NET_ADMIN, the veth module)" "$(cat /tmp/err)"; exit 1; }
ip link set veth0 up
uci -q delete network.lan.type; uci -q delete network.lan.ports
uci set network.lan.device=celan
uci set network.lan.proto=static
uci set network.lan.ipaddr=10.77.1.1
uci set network.lan.netmask=255.255.255.0
uci -q delete network.lan.ip6assign
uci -q delete network.wan6
uci -q delete network.wan
uci -q delete network.@device[0]
uci commit network
uci set dhcp.@dnsmasq[0].noresolv=1
uci -q delete dhcp.lan.dhcpv6; uci -q delete dhcp.lan.ra; uci -q delete dhcp.lan.ra_slaac
uci set dhcp.lan.start=100
uci set dhcp.lan.limit=100
uci commit dhcp
/etc/init.d/network reload
waitfor 30 sh -c 'ip -4 addr show dev celan | grep -q 10.77.1.1' && pass "netifd brought the lan veth up with 10.77.1.1" || fail "netifd brought the lan veth up"
mv /sbin/ujail /sbin/ujail.off 2> /dev/null && info "ujail set aside (the container cannot run jails)"
restart_dnsmasq || fail "dnsmasq listens on the lan address"
info "dnsmasq: $(dnsmasq --version | head -n 1)"
info "init script: $(grep -n 'xappend "--cname' /etc/init.d/dnsmasq | tr -s '\t ' ' ')"
snap base

# --- the lease: a real DHCP exchange with the image's dnsmasq -----------------------------------
go dns_domain openwrt-dns-domain-change set --domain site.example.lan
waitfor 10 sh -c 'netstat -lnu | grep -q "10.77.1.1:53"'
L1="$(lease leasebox)"
if [ -n "$L1" ]; then
    pass "udhcpc got a lease from the image's dnsmasq: $L1 (hostname leasebox)"
else
    fail "udhcpc got a lease from the image's dnsmasq" "$(tr '\n' '|' < /tmp/udhcpc.log)"
    exit 1
fi
info "dnsmasq's lease file: $(leases)"
answers "the lease name answers its address" leasebox.site.example.lan "$L1"
snap leased

# --- add: the alias follows the lease --------------------------------------------------------------
go dns_alias openwrt-dns-alias-change add --name registry.example.internal --target leasebox.site.example.lan
has "  the section" "$GOOUT" "uci set dhcp.cealias_registry_example_internal.cname='registry.example.internal'"
check "  uci holds the cname section, marked" "cname registry.example.internal leasebox.site.example.lan openwrt-dns-alias" "$(uci -q get dhcp.cealias_registry_example_internal) $(uci -q get dhcp.cealias_registry_example_internal.cname) $(uci -q get dhcp.cealias_registry_example_internal.target) $(uci -q get dhcp.cealias_registry_example_internal.ce_managed)"
r="$(q registry.example.internal)"
has "the alias resolves to the lease's address straight after add" "$r" "$L1"
has "  as a CNAME of the lease name" "$r" "canonical name = leasebox.site.example.lan"
info "query registry.example.internal: $(echo "$r" | tr '\n' '|')"
has "the generated dnsmasq config has the cname (from the image's own init script)" "$(cat /var/etc/dnsmasq.conf.* 2> /dev/null)" "cname=registry.example.internal,leasebox.site.example.lan"
check "run it again: NO CHANGE" "0|NO CHANGE" "$(r openwrt-dns-alias-change add --name registry.example.internal --target leasebox.site.example.lan; echo "$RC|$OUT" | cut -c1-11)"
r openwrt-dns-alias-change list
has "list: the alias, ours" "$OUT" "alias registry.example.internal target=leasebox.site.example.lan ours=yes"
r openwrt-dns show
has "show: the alias" "$OUT" "alias registry.example.internal target=leasebox.site.example.lan ours=yes"
r openwrt-dns-alias-change add --name registry.example.internal --target other.site.example.lan
check "another target for the alias: refused (exit 3)" 3 "$RC"
r openwrt-dns-alias-change add --name '*.example.internal' --target leasebox.site.example.lan
check "a wildcard: refused (exit 3)" 3 "$RC"
snap aliased

# --- the lease changes address: the alias follows it -----------------------------------------------
forget
info "after the lease was lost, dnsmasq's lease file: $(leases)"
A2=10.77.1.180
L2="$(lease leasebox "$A2")"
check "the client asked for another address and got it" "$A2" "$L2"
[ -n "$L2" ] || exit 1
info "dnsmasq's lease file: $(leases)"
[ "$L1" != "$L2" ] && pass "the lease address changed ($L1 -> $L2)" || fail "the lease address changed" "still $L1"
answers "the lease name answers the new address" leasebox.site.example.lan "$L2"
r="$(q registry.example.internal)"
has "the alias follows: the new address, nothing re-added" "$r" "$L2"
lacks "  and not the old one" "$r" "Address: $L1"
same aliased "dhcp, firewall and network untouched by the lease change (sha256)"

# --- a target whose lease comes later --------------------------------------------------------------
go dns_alias openwrt-dns-alias-change add --name later.example.internal --target latebox.site.example.lan
r="$(nslookup later.example.internal 10.77.1.1 2>&1 | grep -v '^$')"
info "query later.example.internal before latebox has a lease: $(echo "$r" | tr '\n' '|')"
lacks "no address before the target has a lease" "$r" "Address: 10"
has "  the answer is the CNAME to the target" "$r" "canonical name = latebox.site.example.lan"
forget
ip link set veth0 address 02:00:00:00:00:02
L3="$(lease latebox)"
[ -n "$L3" ] && pass "latebox gets a lease: $L3" || { fail "latebox gets a lease" "$(tr '\n' '|' < /tmp/udhcpc.log)"; exit 1; }
answers "the alias answers with the lease's address as soon as it exists" later.example.internal "$L3"

# --- remove -------------------------------------------------------------------------------------------
go dns_alias openwrt-dns-alias-change remove --name later.example.internal
go dns_alias openwrt-dns-alias-change remove --name registry.example.internal
r="$(q registry.example.internal)"
lacks "the removed alias no longer answers" "$r" "$L2"
same leased "remove: /etc/config/dhcp, firewall and network byte for byte as before the first add (sha256)"
r openwrt-dns-alias-change list
check "list: none" "ok: 0 aliases" "$OUT"
r openwrt-dns-alias-change remove --name registry.example.internal
check "remove again: not found (exit 4)" 4 "$RC"

# --- a wildcard cname made by hand (the script refuses it): accepted, never answers ---------------
uci add dhcp cname > /dev/null
uci set dhcp.@cname[-1].cname='*.wild.example.internal'
uci set dhcp.@cname[-1].target=leasebox.site.example.lan
uci commit dhcp
restart_dnsmasq
has "the generated config holds the wildcard cname (dnsmasq started with it)" "$(cat /var/etc/dnsmasq.conf.* 2> /dev/null)" "cname=*.wild.example.internal,leasebox.site.example.lan"
check "  dnsmasq runs" 1 "$(ps | grep -c '[/]usr/sbin/dnsmasq')"
r="$(q a.wild.example.internal)"
info "query a.wild.example.internal: $(echo "$r" | tr '\n' '|')"
lacks "a name under the wildcard: no CNAME, no address" "$r" "canonical name"
r="$(q '*.wild.example.internal')"
info "query *.wild.example.internal (the literal name): $(echo "$r" | tr '\n' '|')"
uci delete dhcp.@cname[-1]
uci commit dhcp
restart_dnsmasq
same leased "the wildcard cname taken out again: dhcp byte for byte as before (sha256)"

go dns_domain openwrt-dns-domain-change clear
same base "everything undone: dhcp, firewall and network byte for byte as at the start (sha256)"
# ujail back only now: the confirm of the clear checks dnsmasq, which a jailed procd cannot start in this container (T-159)
mv /sbin/ujail.off /sbin/ujail 2> /dev/null
