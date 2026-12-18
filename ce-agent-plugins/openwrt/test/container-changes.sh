#!/bin/sh
# shellcheck disable=SC2015,SC2034  # A && pass || fail is intended
# Runs INSIDE an OpenWrt rootfs container (busybox ash), from
# test/container-check.sh:  container-changes.sh <script-dir>
# The 0.3.16 change scripts and their lists (dhcp-static, dns-host,
# port-forward, firewall-rule, block, reboot) against the image's real uci,
# ubusd and rpcd on a scratch config: lists, previews, refusals, applies
# (committed configs read back with uci), repeats, removes, rollback and
# confirm, and fw4 reading what they wrote. No procd here, so nothing reacts
# to config.change: dnsmasq and the firewall taking a change up is the bench.
# POSIX sh: this is the router's own shell.
SD="$1"

pass() { echo "  PASS  $1"; }
fail() { echo "  FAIL  $1${2:+ ($2)}"; }
info() { echo "  INFO  $1"; }
check() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "want '$2', got '$3'"; fi; }
has() { case "$2" in *"$3"*) pass "$1" ;; *) fail "$1" "missing '$3'" ;; esac; }
lacks() { case "$2" in *"$3"*) fail "$1" "unexpected '$3'" ;; *) pass "$1" ;; esac; }
# r SCRIPT ARGS...: OUT, ERR, RC
r() {
    s="$1"
    shift
    OUT="$("$SD/$s.sh" "$@" 2> /tmp/err)"
    RC=$?
    ERR="$(cat /tmp/err)"
}
snap() { for c in network dhcp firewall; do uci -q export "$c"; done > "/tmp/csnap.$1"; }
same() { snap now; cmp -s "/tmp/csnap.$1" /tmp/csnap.now && pass "$2" || fail "$2" "configs differ from $1"; }
# fw4_warns: fw4's warnings about the configuration ("[!] ..." lines), but
# for reflection: with no live interfaces here fw4 cannot find the router's
# inner address and turns reflection off, which a router does not see
fw4_warns() { fw4 print 2>&1 | grep '^\[!\]' | grep -v 'disabling reflection'; }

# the image's own configs, put back at the end for the tests that follow
for c in network dhcp firewall; do cp "/etc/config/$c" "/tmp/image.$c"; done

# --- a router: lan on br-lan, mgmt on eth1, wan on eth2 ----------------------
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

config interface 'mgmt'
	option device 'eth1'
	option proto 'static'
	option ipaddr '198.51.100.10/24'

config interface 'wan'
	option device 'eth2'
	option proto 'dhcp'
EOF
cat > /etc/config/dhcp <<'EOF'
config dnsmasq
	option leasefile '/tmp/dhcp.leases'

config dhcp 'lan'
	option interface 'lan'
	option start '100'
	option limit '150'

config host
	option name 'nas-01'
	option mac 'aa:bb:cc:00:00:01'
	option ip '192.0.2.20'

config domain
	option name 'printer'
	option ip '192.0.2.30'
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
	option name 'mgmt'
	list network 'mgmt'
	option input 'ACCEPT'
	option output 'ACCEPT'
	option forward 'REJECT'

config zone
	option name 'wan'
	list network 'wan'
	option input 'REJECT'
	option output 'ACCEPT'
	option forward 'REJECT'
	option masq '1'

config forwarding
	option src 'lan'
	option dest 'wan'

config rule
	option name 'Allow-agent'
	option src 'mgmt'
	option proto 'tcp'
	option dest_port '7443'
	option target 'ACCEPT'
EOF
printf '%s\n' \
    '1764590000 aa:bb:cc:00:00:03 192.0.2.233 sw-01 *' \
    '1764590000 aa:bb:cc:00:00:01 192.0.2.20 nas-01 *' > /tmp/dhcp.leases
export OWRT_ROOT=/tmp/cr
rm -rf "$OWRT_ROOT"
mkdir -p /var/run /var/lock "$OWRT_ROOT/var/run" "$OWRT_ROOT/tmp"
cp /tmp/dhcp.leases "$OWRT_ROOT/tmp/dhcp.leases"
ubus list > /dev/null 2>&1 || { /sbin/ubusd & sleep 1; }
/sbin/rpcd &
RPCD=$!
sleep 1
snap base
fw4_warns > /tmp/fw4.base

cp /etc/config/dhcp /tmp/dhcp.base

# --- dhcp-static ------------------------------------------------------------------
r openwrt-dhcp-static-list list
check "dhcp-static list exits 0" 0 "$RC"
check "dhcp-static list: the hand-made pin, held now" "pin nas-01 mac=aa:bb:cc:00:00:01 address=192.0.2.20 held=yes section=@host[0] ours=no" "$(printf '%s\n' "$OUT" | head -n 1)"
r openwrt-dhcp-static-list list --json
check "dhcp-static list --json parses (jsonfilter)" nas-01 "$(jsonfilter -s "$OUT" -e '@.pins[0].name')"
r openwrt-dhcp-static-change pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50 --preview
check "pin --preview exits 10" 10 "$RC"
same base "pin --preview changed nothing"
r openwrt-dhcp-static-change pin --name sw-01 --mac aa:bb:cc:00:00:01 --address 192.0.2.50
check "pin of a pinned MAC refused" 3 "$RC"
r openwrt-dhcp-static-change pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 203.0.113.9
check "pin outside every network refused" 3 "$RC"
same base "no refusal changed a config"
r openwrt-dhcp-static-change pin-current --mac aa:bb:cc:00:00:03
check "pin-current exits 0" 0 "$RC"
check "pin-current heading" "APPLIED - dhcp-static pin-current sw-01" "$(printf '%s\n' "$OUT" | head -n 1)"
has "the dnsmasq reload is reported" "$(printf '%s\n' "$OUT" | tail -n 1)" "dnsmasq: reload"
info "dnsmasq without procd: $(printf '%s\n' "$OUT" | tail -n 1)"
check "committed: the pin's address" 192.0.2.233 "$(uci -q get dhcp.cepin_sw_01.ip)"
check "committed: the MAC" aa:bb:cc:00:00:03 "$(uci -q get dhcp.cepin_sw_01.mac)"
check "committed: the marker" openwrt-dhcp-static "$(uci -q get dhcp.cepin_sw_01.ce_managed)"
check "nothing left staged in /tmp/.uci" "" "$(uci changes)"
r openwrt-network-confirm status
check "no apply with rollback pending after a pin" "NONE pending" "$OUT"
r openwrt-dhcp-static-change pin-current --mac aa:bb:cc:00:00:03
check "pin-current again: no change, exit 0" "0 NO CHANGE - sw-01 is pinned already: mac=aa:bb:cc:00:00:03 address=192.0.2.233 (section cepin_sw_01)" "$RC $OUT"
r openwrt-dhcp-static-list list
has "the list shows our pin" "$OUT" "pin sw-01 mac=aa:bb:cc:00:00:03 address=192.0.2.233 held=yes section=cepin_sw_01 ours=yes"
# another tool's change staged (not committed) in /tmp/.uci
uci set dhcp.lan.leasetime=6h
r openwrt-dhcp-static-change remove --name nas-01
check "remove the hand-made pin by name exits 0" 0 "$RC"
check "the anonymous host section is gone" "" "$(uci -q show dhcp | grep "name='nas-01'")"
check "another tool's staged change is still staged" "dhcp.lan.leasetime='6h'" "$(uci changes dhcp)"
uci revert dhcp
check "  and was not committed with ours" "" "$(uci -q get dhcp.lan.leasetime)"
r openwrt-dhcp-static-change remove --mac aa:bb:cc:00:00:03
check "remove ours by MAC exits 0" 0 "$RC"
r openwrt-dhcp-static-change remove --mac aa:bb:cc:00:00:03
check "remove again: not found (exit 4)" 4 "$RC"
cp /tmp/dhcp.base /etc/config/dhcp
same base "dhcp-static: back to the base config"

# --- dns-host -----------------------------------------------------------------------
r openwrt-dns-host-list list
check "dns-host list: the hand-made record" "host printer address=192.0.2.30 section=@domain[0] ours=no|ok: 1 records|" "$(printf '%s\n' "$OUT" | tr '\n' '|')"
r openwrt-dns-host-change add --name nas.lan --address 2001:db8::20 --preview
check "dns-host add --preview exits 10" 10 "$RC"
same base "dns-host add --preview changed nothing"
r openwrt-dns-host-change add --name nas.lan --address 2001:db8::20
check "dns-host add (IPv6) exits 0" 0 "$RC"
has "  applied with rollback, confirm dns_host" "$OUT" "APPLIED - rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_host"
r openwrt-network-confirm confirm dns_host
check "  confirmed" "CONFIRMED" "$(printf '%s\n' "$OUT" | head -n 1 | cut -c1-9)"
check "committed: name and address" "nas.lan 2001:db8::20 openwrt-dns-host" "$(uci -q get dhcp.cedns_nas_lan.name) $(uci -q get dhcp.cedns_nas_lan.ip) $(uci -q get dhcp.cedns_nas_lan.ce_managed)"
r openwrt-dns-host-change add --name nas.lan --address 192.0.2.20
check "an IPv4 record beside it exits 0" 0 "$RC"
r openwrt-network-confirm confirm dns_host
check "  confirmed" "CONFIRMED" "$(printf '%s\n' "$OUT" | head -n 1 | cut -c1-9)"
check "  in the next free section" 192.0.2.20 "$(uci -q get dhcp.cedns_nas_lan_2.ip)"
r openwrt-dns-host-change add --name nas.lan --address 192.0.2.20
check "the same again: NO CHANGE" "0 NO CHANGE - nas.lan has address 192.0.2.20 already (section cedns_nas_lan_2)" "$RC $OUT"
r openwrt-dns-host-change add --name nas.lan --address 192.0.2.21
check "another IPv4 address for it refused" 3 "$RC"
r openwrt-dns-host-list list --json
check "dns-host list --json parses: three records" 3 "$(jsonfilter -s "$OUT" -e '@.records[*].section' | wc -l)"
r openwrt-dns-host-change remove --name printer
check "remove the hand-made record exits 0" 0 "$RC"
r openwrt-network-confirm confirm dns_host
check "  confirmed" "CONFIRMED" "$(printf '%s\n' "$OUT" | head -n 1 | cut -c1-9)"
check "  it is gone" "" "$(uci -q show dhcp | grep "name='printer'")"
r openwrt-dns-host-change remove --name nas.lan
check "remove both of ours exits 0" 0 "$RC"
r openwrt-network-confirm confirm dns_host
check "  confirmed" "CONFIRMED" "$(printf '%s\n' "$OUT" | head -n 1 | cut -c1-9)"
check "  both gone" "" "$(uci -q show dhcp | grep cedns_)"
r openwrt-dns-host-change remove --name nas.lan
check "remove again: not found (exit 4)" 4 "$RC"
check "nothing left staged in /tmp/.uci" "" "$(uci changes)"
cp /tmp/dhcp.base /etc/config/dhcp
same base "dns-host: back to the base config"
# names stored with capitals, as LuCI keeps them: removed by either spelling, with and without the address (T-169)
for dn in Grandstream-cordless:grandstream-cordless:192.0.2.103 archer-MR600:archer-mr600:192.0.2.2; do
    stored="${dn%%:*}" addr="${dn##*:}" low="${dn#*:}"
    low="${low%%:*}"
    cp /tmp/dhcp.base /etc/config/dhcp
    printf "\nconfig domain\n\toption name '%s'\n\toption ip '%s'\n" "$stored" "$addr" >> /etc/config/dhcp
    cp /etc/config/dhcp /tmp/dhcp.caps
    r openwrt-dns-host-change add --name "$low" --address "$addr"
    check "add --name $low: NO CHANGE, $stored is there" "0 NO CHANGE - $stored has address $addr already (section @domain[1])" "$RC $OUT"
    r openwrt-network-confirm rollback dns_host
    r openwrt-dns-host-change add --name "$low" --address 192.0.2.77
    check "add --name $low with another address: refused, naming $stored" "3 yes" "$RC $(printf '%s\n' "$ERR" | grep -q "$stored has IPv4 address $addr already" && echo yes || echo no)"
    r openwrt-network-confirm rollback dns_host
    for given in "$stored" "$low" "$stored --address $addr" "$low --address $addr"; do
        cp /tmp/dhcp.caps /etc/config/dhcp
        # shellcheck disable=SC2086  # name and address split into words on purpose
        r openwrt-dns-host-change remove --name $given
        check "remove --name $given: exit 0" 0 "$RC"
        has "  the name as stored" "$OUT" "removed: host $stored address=$addr section="
        r openwrt-network-confirm confirm dns_host
        check "  confirmed" "CONFIRMED" "$(printf '%s\n' "$OUT" | head -n 1 | cut -c1-9)"
        check "  it is gone, the other record is still there" "printer" "$(uci -q show dhcp | sed -n "s/^dhcp\.@domain\[[0-9]*\]\.name='\(.*\)'$/\1/p" | tr '\n' ' ' | sed 's/ $//')"
    done
done
cp /tmp/dhcp.base /etc/config/dhcp
same base "dns-host, names with capitals: back to the base config"
# names stored with capitals in the alias, address, forward, domain and dhcp-static scripts (T-173)
# refused WHAT WHY SCRIPT ARGS...: exit 3, WHY on stderr
refused() {
    rw="$1" ry="$2"
    shift 2
    r "$@"
    check "$rw: refused, naming it as stored" "3 yes" "$RC $(printf '%s\n' "$ERR" | grep -qF -- "$ry" && echo yes || echo no)"
}
cp /tmp/dhcp.base /etc/config/dhcp
cat >> /etc/config/dhcp <<'EOF'

config domain
	option name 'Printer.lan'
	option ip '192.0.2.31'

config host
	option name 'Cam-01'
	option mac 'aa:bb:cc:00:00:09'
	option ip '192.0.2.40'

config cname
	option cname 'ByHand.example'
	option target 'nas-01'

config cname 'cealias_old_example'
	option cname 'Old.example'
	option target 'Node1.lan'
	option ce_managed 'openwrt-dns-alias'

config cname
	option cname 'Loop.example'
	option target 'Back.example'
EOF
uci set 'dhcp.@dnsmasq[0].domain=Lan'
uci set 'dhcp.@dnsmasq[0].local=/lan/'
uci add_list 'dhcp.@dnsmasq[0].address=/Hand.lan/192.0.2.99'
uci add_list 'dhcp.@dnsmasq[0].address=/Mine.lan/192.0.2.97'
uci add_list 'dhcp.@dnsmasq[0].ce_dns_address=mine.lan'
uci add_list 'dhcp.@dnsmasq[0].server=/Lab.example/192.0.2.9'
uci add_list 'dhcp.@dnsmasq[0].rebind_domain=LAB.example'
uci add_list 'dhcp.@dnsmasq[0].rebind_domain=Other.example'
uci commit dhcp
cp /etc/config/dhcp /tmp/dhcp.caps173
snap caps173
refused "alias add beside a host record Printer.lan" "Printer.lan is a host record already (dhcp.@domain[1], 192.0.2.31)" openwrt-dns-alias-change add --name printer.lan --target node1.lan --preview
refused "alias add beside a static host Cam-01" "Cam-01 is the name of a static host already (dhcp.@host[1])" openwrt-dns-alias-change add --name cam-01 --target node1.lan --preview
refused "alias add beside a static host Cam-01 in the domain Lan" "Cam-01.Lan is the name of a static host already (dhcp.@host[1])" openwrt-dns-alias-change add --name cam-01.lan --target node1.lan --preview
refused "alias add beside an address entry /Hand.lan/" "Hand.lan has an address entry already (dhcp.@dnsmasq[0], /Hand.lan/192.0.2.99)" openwrt-dns-alias-change add --name hand.lan --target node1.lan --preview
refused "alias add beside a cname by hand ByHand.example" "a cname for ByHand.example exists already: ByHand.example -> nas-01 (dhcp.@cname[0], not made by openwrt-dns-alias-change)" openwrt-dns-alias-change add --name byhand.example --target node1.lan --preview
refused "alias add beside our Old.example, another target" "an alias Old.example exists already: Old.example -> Node1.lan (dhcp.cealias_old_example, made by this plugin); remove it first" openwrt-dns-alias-change add --name old.example --target node2.lan --preview
refused "alias add closing a loop through Loop.example" "loop.example already leads to back.example through the cnames Loop.example -> Back.example" openwrt-dns-alias-change add --name back.example --target loop.example --preview
r openwrt-dns-alias-change add --name old.example --target node1.lan
check "alias add of our Old.example, the same target: NO CHANGE, as stored" "0 NO CHANGE - alias Old.example -> Node1.lan is there already (dhcp.cealias_old_example)" "$RC $OUT"
r openwrt-network-confirm rollback dns_alias
refused "alias remove of the cname by hand ByHand.example" "the alias ByHand.example -> nas-01 (dhcp.@cname[0]) was not made by openwrt-dns-alias-change: not removed" openwrt-dns-alias-change remove --name byhand.example
same caps173 "alias: the refusals changed nothing"
for given in old.example Old.example OLD.EXAMPLE; do
    cp /tmp/dhcp.caps173 /etc/config/dhcp
    r openwrt-dns-alias-change remove --name "$given"
    check "alias remove --name $given: exit 0" 0 "$RC"
    has "  the alias as stored" "$OUT" "removed: alias Old.example -> Node1.lan (dhcp.cealias_old_example) ours=yes"
    r openwrt-network-confirm confirm dns_alias
    check "  confirmed" "CONFIRMED" "$(printf '%s\n' "$OUT" | head -n 1 | cut -c1-9)"
    check "  it is gone, the other cnames are still there" "|ByHand.example Loop.example" "$(uci -q get dhcp.cealias_old_example)|$(uci -q show dhcp | sed -n "s/^dhcp\.@cname\[[0-9]*\]\.cname='\(.*\)'$/\1/p" | tr '\n' ' ' | sed 's/ $//')"
done
cp /tmp/dhcp.caps173 /etc/config/dhcp
refused "address add of a name with an entry /Hand.lan/" "an address entry for hand.lan exists already: /Hand.lan/192.0.2.99 (dhcp.@dnsmasq[0], not made by openwrt-dns-address-change)" openwrt-dns-address-change add --name hand.lan --address 192.0.2.98 --preview
r openwrt-dns-address-change add --name x.lan --address 192.0.2.61 --preview
check "address add under the domain stored as Lan: not outside it" 10 "$RC"
r openwrt-dns-address-change add --name mine.lan --address 192.0.2.97
check "address add of our entry stored as /Mine.lan/: NO CHANGE, as stored" "0 NO CHANGE - address /Mine.lan/192.0.2.97 is there already" "$RC $OUT"
r openwrt-network-confirm rollback dns_address
r openwrt-dns-address-change remove --name mine.lan
check "address remove of our entry stored as /Mine.lan/: exit 0" "0 yes" "$RC $(printf '%s\n' "$OUT" | grep -qF 'removed: address /Mine.lan/192.0.2.97 from dhcp.@dnsmasq[0] ours=yes' && echo yes || echo no)"
r openwrt-network-confirm confirm dns_address
check "  confirmed" "CONFIRMED" "$(printf '%s\n' "$OUT" | head -n 1 | cut -c1-9)"
check "  the entry and our record are gone, the entry by hand stays" "/Hand.lan/192.0.2.99|" "$(uci -q get 'dhcp.@dnsmasq[0].address')|$(uci -q get 'dhcp.@dnsmasq[0].ce_dns_address')"
cp /tmp/dhcp.caps173 /etc/config/dhcp
refused "forward add of a domain with a forwarder /Lab.example/" "a forwarder for lab.example exists already: /Lab.example/192.0.2.9 (dhcp.@dnsmasq[0], not made by openwrt-dns-forward-change)" openwrt-dns-forward-change add --domain lab.example --server 192.0.2.10 --preview
r openwrt-dns-forward-list list
check "forward-list: the forwarder Lab.example is in rebind_domain as LAB.example" "forward Lab.example server=192.0.2.9 rebind_domain=yes ours=no" "$(printf '%s\n' "$OUT" | head -n 1)"
r openwrt-dns show
has "openwrt-dns show: the same" "$OUT" "forwarder Lab.example server=192.0.2.9 rebind_domain=yes ours=no"
r openwrt-dns-forward-change add --domain other.example --server 192.0.2.11 --allow-private --preview
check "forward add --allow-private, rebind_domain holds Other.example: not added twice" "10 yes no" "$RC $(printf '%s\n' "$OUT" | grep -qF 'rebind: other.example is in rebind_domain already (not added by this plugin)' && echo yes || echo no) $(printf '%s\n' "$OUT" | grep -q 'rebind_domain=' && echo yes || echo no)"
r openwrt-dns-domain-change set --domain lan
check "domain set lan over domain Lan, local /lan/: NO CHANGE, as stored" "0 NO CHANGE - domain Lan and local /lan/ are set already (not by this plugin: clear will refuse them)" "$RC $OUT"
r openwrt-network-confirm rollback dns_domain
r openwrt-dhcp-static-change pin --name cam-01 --mac aa:bb:cc:00:00:09 --address 192.0.2.40
check "dhcp-static pin of Cam-01 as it is: NO CHANGE, as stored" "0 NO CHANGE - Cam-01 is pinned already: mac=aa:bb:cc:00:00:09 address=192.0.2.40 (section @host[1])" "$RC $OUT"
refused "dhcp-static pin of the name Cam-01" "the name Cam-01 is pinned already (dhcp.@host[1])" openwrt-dhcp-static-change pin --name cam-01 --mac aa:bb:cc:00:00:0a --address 192.0.2.41 --preview
same caps173 "the refusals and NO CHANGE answers changed nothing"
r openwrt-dhcp-static-change remove --name cam-01
check "dhcp-static remove of the pin Cam-01 by its lower-case name: exit 0" "0 yes" "$RC $(printf '%s\n' "$OUT" | grep -qF 'removed: pin Cam-01 mac=aa:bb:cc:00:00:09 address=192.0.2.40' && echo yes || echo no)"
check "  committed: it is gone" "" "$(uci -q show dhcp | grep "name='Cam-01'")"
# our domain, edited to capitals by hand
cp /tmp/dhcp.caps173 /etc/config/dhcp
uci set 'dhcp.@dnsmasq[0].ce_dns_domain=lan'
uci commit dhcp
r openwrt-dns-domain-change set --domain lan
check "domain set lan, ours, stored as Lan: NO CHANGE, as stored" "0 NO CHANGE - domain Lan and local /lan/ are set already" "$RC $OUT"
r openwrt-network-confirm rollback dns_domain
r openwrt-dns-domain-change clear --preview
check "domain clear of ours, stored as Lan: not refused" "10 yes" "$RC $(printf '%s\n' "$OUT" | grep -q '^uci delete dhcp\.[A-Za-z0-9_]*\.ce_dns_domain$' && echo yes || echo no)"
check "nothing left staged in /tmp/.uci" "" "$(uci changes)"
cp /tmp/dhcp.base /etc/config/dhcp
same base "names with capitals (T-173): back to the base config"

# --- port-forward (rollback) --------------------------------------------------------
PF="add --name web --zone wan --proto tcp --port 8080 --to 192.0.2.20 --to-port 80 --from 203.0.113.5,198.51.100.0/24"
# shellcheck disable=SC2086  # word splitting of $PF is intended
r openwrt-port-forward-change $PF --preview
check "port-forward add --preview exits 10" 10 "$RC"
same base "port-forward --preview changed nothing"
# shellcheck disable=SC2086
r openwrt-port-forward-change $PF --window 10
check "port-forward add exits 0" 0 "$RC"
check "port-forward heading" "APPLIED - rollback in 10 s unless confirmed: openwrt-network-confirm confirm web" "$(printf '%s\n' "$OUT" | head -n 1)"
check "committed: the forward and its second source" "DNAT wan 192.0.2.20 80 203.0.113.5 198.51.100.0/24 lan" "$(uci -q get firewall.cepf_web.target) $(uci -q get firewall.cepf_web.src) $(uci -q get firewall.cepf_web.dest_ip) $(uci -q get firewall.cepf_web.dest_port) $(uci -q get firewall.cepf_web.src_ip) $(uci -q get firewall.cepf_web__2.src_ip) $(uci -q get firewall.cepf_web.dest)"
fw4_warns > /tmp/fw4.now
cmp -s /tmp/fw4.base /tmp/fw4.now && pass "fw4 has no new warning about our forward" || fail "fw4 has no new warning about our forward" "$(cat /tmp/fw4.now)"
fwp="$(fw4 print 2>/dev/null)"
has "fw4 makes the DNAT of the first source" "$fwp" "ip saddr 203.0.113.5 tcp dport 8080 counter dnat 192.0.2.20:80 comment \"!fw4: web\""
has "fw4 makes the DNAT of the second source" "$fwp" "ip saddr 198.51.100.0/24 tcp dport 8080 counter dnat 192.0.2.20:80 comment \"!fw4: web\""
r openwrt-network-confirm status
has "status: the forward is pending" "$OUT" "PENDING port-forward-add web: rollback in"
r openwrt-dhcp-static-change pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50
check "a pin while the forward is pending: refused" 3 "$RC"
sleep 13
same base "port-forward, no confirm: after the window the configs are as before (byte for byte)"
r openwrt-network-confirm confirm web
has "a late confirm says rolled back" "$OUT" "ROLLED BACK port-forward-add web: too late"
# shellcheck disable=SC2086
r openwrt-port-forward-change $PF --window 10
r openwrt-network-confirm confirm web
check "confirm the forward" "CONFIRMED port-forward-add web: kept" "$(printf '%s\n' "$OUT" | head -n 1)"
snap pf
sleep 12
same pf "confirmed: the forward is still there after the window"
# shellcheck disable=SC2086
r openwrt-port-forward-change $PF
check "the same forward again: NO CHANGE" "0 NO CHANGE - port forward web is there already" "$RC $(printf '%s\n' "$OUT" | head -n 1)"
r openwrt-port-forward-list list --json
check "port-forward list --json: ours, two sections" "true true" "$(jsonfilter -s "$OUT" -e '@.forwards[@.name="web"].ours' | tr '\n' ' ' | sed 's/ $//')"
r openwrt-port-forward-change remove --name web --window 10
check "remove the forward exits 0" 0 "$RC"
check "  both sections gone" "" "$(uci -q show firewall | grep cepf_web)"
r openwrt-network-confirm confirm web
check "confirm the remove" "CONFIRMED port-forward-remove web: kept" "$(printf '%s\n' "$OUT" | head -n 1)"
same base "port-forward: add then remove, both confirmed: configs as at the start"

# --- firewall-rule (rollback) -------------------------------------------------------
r openwrt-firewall-rule-change add --name ssh_in --src wan --dest lan --src-ip 2001:db8:5::7,2001:db8:6::/48 --dest-ip 2001:db8::20 --proto tcp --port 22 --target accept --window 10
check "rule add (inbound IPv6) exits 0" 0 "$RC"
check "committed: the lists and the family" "2001:db8:5::7 2001:db8:6::/48|2001:db8::20|ipv6|ACCEPT" "$(uci -q get firewall.cerule_ssh_in.src_ip)|$(uci -q get firewall.cerule_ssh_in.dest_ip)|$(uci -q get firewall.cerule_ssh_in.family)|$(uci -q get firewall.cerule_ssh_in.target)"
fw4_warns > /tmp/fw4.now
cmp -s /tmp/fw4.base /tmp/fw4.now && pass "fw4 has no new warning about our rule" || fail "fw4 has no new warning about our rule" "$(cat /tmp/fw4.now)"
fwp="$(fw4 print 2>/dev/null | grep 'fw4: ssh_in')"
info "fw4 print, the rule: $(printf '%s\n' "$fwp" | tr '\t' ' ')"
has "fw4 makes the IPv6 rule: to the inner host's port" "$fwp" 'ip6 daddr 2001:db8::20 tcp dport 22 counter jump accept_to_lan comment "!fw4: ssh_in"'
has "  from the named outside host" "$fwp" '2001:db8:5::7'
has "  and the outside prefix" "$fwp" '2001:db8:6::/48'
r openwrt-network-confirm confirm ssh_in
check "confirm the rule" "CONFIRMED rule-add ssh_in: kept" "$(printf '%s\n' "$OUT" | head -n 1)"
r openwrt-firewall-rule-change add --name ssh_in --src wan --dest lan --src-ip 2001:db8:5::7,2001:db8:6::/48 --dest-ip 2001:db8::20 --proto tcp --port 22 --target accept
check "the same rule again: NO CHANGE" "0 NO CHANGE - firewall rule ssh_in is there already" "$RC $(printf '%s\n' "$OUT" | head -n 1)"
r openwrt-firewall-rule-list list
has "rule list: ours" "$OUT" "rule ssh_in src=wan dest=lan src_ip=2001:db8:5::7,2001:db8:6::/48 dest_ip=2001:db8::20 proto=tcp dest_port=22 family=ipv6 target=ACCEPT section=cerule_ssh_in ours=yes"
has "rule list: the one by hand, to the router" "$OUT" "rule Allow-agent src=mgmt dest=router proto=tcp dest_port=7443 target=ACCEPT section=@rule[0] ours=no"
r openwrt-firewall-rule-change remove --name ssh_in --window 10
r openwrt-network-confirm confirm ssh_in
check "remove and confirm" "CONFIRMED rule-remove ssh_in: kept" "$(printf '%s\n' "$OUT" | head -n 1)"
same base "rule: add then remove, both confirmed: configs as at the start"
# a rule that would cut the dispatcher off, left unconfirmed
r openwrt-firewall-rule-change add --name no_agent --src mgmt --dest router --proto tcp --port 7443 --target reject --window 10
check "a reject of the agent's port from mgmt: applied, pending" 0 "$RC"
has "fw4 would reject it" "$(fw4 print 2>/dev/null)" 'comment "!fw4: no_agent"'
sleep 13
same base "never confirmed: rpcd restored the firewall config after the window"
r openwrt-network-confirm status
has "status: rolled back" "$OUT" "the last change (rule-add no_agent) was rolled back"
r openwrt-firewall-rule-change remove --name Allow-agent
check "the hand-made rule's name is no name of ours (usage)" 2 "$RC"
# a list of ports: one rule
r openwrt-firewall-rule-change add --name web_list --src wan --dest lan --dest-ip 192.0.2.30 --proto tcp --port 80,443,2222,7443,8000-8010 --target accept --preview
has "rule with a port list: the preview names every port" "$OUT" "uci set firewall.cerule_web_list.dest_port='80 443 2222 7443 8000-8010'"
r openwrt-firewall-rule-change add --name web_list --src wan --dest lan --dest-ip 192.0.2.30 --proto tcp --port 80,443,2222,7443,8000-8010 --target accept --window 10
check "rule with a port list exits 0" 0 "$RC"
check "  committed as one dest_port" "80 443 2222 7443 8000-8010" "$(uci -q get firewall.cerule_web_list.dest_port)"
fwp="$(fw4 print 2>/dev/null | grep 'fw4: web_list')"
info "fw4 print, the list rule: $(printf '%s\n' "$fwp" | tr '\t' ' ')"
has "  fw4 makes one rule for every port" "$fwp" 'tcp dport { 80, 443, 2222, 7443, 8000-8010 }'
check "  fw4 makes it once" 1 "$(printf '%s\n' "$fwp" | grep -c .)"
r openwrt-network-confirm confirm web_list
check "  confirmed" "CONFIRMED rule-add web_list: kept" "$(printf '%s\n' "$OUT" | head -n 1)"
r openwrt-firewall-rule-list list
has "  listed back as given" "$OUT" "rule web_list src=wan dest=lan dest_ip=192.0.2.30 proto=tcp dest_port=80,443,2222,7443,8000-8010 family=ipv4 target=ACCEPT section=cerule_web_list ours=yes"
r openwrt-firewall-rule-change add --name web_list --src wan --dest lan --dest-ip 192.0.2.30 --proto tcp --port 80,443,2222,7443,8000-8010 --target accept
check "  the same list again: NO CHANGE" "0 NO CHANGE - firewall rule web_list is there already" "$RC $(printf '%s\n' "$OUT" | head -n 1)"
r openwrt-firewall-rule-change add --name web_bad --src wan --dest lan --proto tcp --port 80,443,70000 --target accept
check "  a bad entry: usage, named" "2 yes" "$RC $(printf '%s\n' "$ERR" | grep -q '70000 is not a port' && echo yes || echo no)"
r openwrt-firewall-rule-change remove --name web_list --window 10
r openwrt-network-confirm confirm web_list
check "  removed as one" "CONFIRMED rule-remove web_list: kept|" "$(printf '%s\n' "$OUT" | head -n 1)|$(uci -q get firewall.cerule_web_list)"
same base "rule with a port list: add then remove, both confirmed: configs as at the start"
# a rule by source MAC (T-170): one MAC, then several with every other match option
# mac_rule NAME ARGS...: preview, apply left to roll back, apply and confirm, the same again
mac_rule() {
    mn="$1"
    shift
    r openwrt-firewall-rule-change add --name "$mn" "$@" --preview
    check "rule $mn: preview exits 10" 10 "$RC"
    mprev="$(printf '%s\n' "$OUT" | tail -n +2)"
    same base "  the preview changed nothing"
    r openwrt-firewall-rule-change add --name "$mn" "$@" --window 10
    check "rule $mn: exits 0" 0 "$RC"
    check "  the applied changes are the preview's" "$mprev" "$(printf '%s\n' "$OUT" | tail -n +2)"
    r openwrt-network-confirm status
    has "  pending" "$OUT" "PENDING rule-add $mn: rollback in"
    sleep 13
    same base "  not confirmed: after the window the configs are as before (byte for byte)"
    r openwrt-firewall-rule-change add --name "$mn" "$@" --window 10
    r openwrt-network-confirm confirm "$mn"
    check "  confirmed" "CONFIRMED rule-add $mn: kept" "$(printf '%s\n' "$OUT" | head -n 1)"
    snap "$mn"
    sleep 12
    same "$mn" "  still there after the window"
    fw4_warns > /tmp/fw4.now
    cmp -s /tmp/fw4.base /tmp/fw4.now && pass "  fw4 has no new warning about it" || fail "  fw4 has no new warning about it" "$(cat /tmp/fw4.now)"
    fwp="$(fw4 print 2>/dev/null | grep "fw4: $mn\"")"
    info "fw4 print, $mn: $(printf '%s\n' "$fwp" | tr '\t\n' ' |')"
    r openwrt-firewall-rule-change add --name "$mn" "$@"
    check "  the same rule again: NO CHANGE" "0 NO CHANGE - firewall rule $mn is there already" "$RC $(printf '%s\n' "$OUT" | head -n 1)"
    same "$mn" "  and nothing changed"
}
mac_gone() {
    r openwrt-firewall-rule-change remove --name "$1" --window 10
    r openwrt-network-confirm confirm "$1"
    check "  $1 removed and confirmed" "CONFIRMED rule-remove $1: kept|" "$(printf '%s\n' "$OUT" | head -n 1)|$(uci -q get "firewall.cerule_$1")"
    same base "  configs as at the start"
}
mac_rule by_mac --src lan --dest router --src-mac AA:BB:CC:00:00:05 --target accept
check "  committed: a src_mac list, lower case" "list src_mac 'aa:bb:cc:00:00:05'" "$(uci -q export firewall | sed -n 's/^[[:space:]]*\(.*src_mac.*\)$/\1/p')"
check "  fw4 makes one rule of it, for both families" 'ether saddr aa:bb:cc:00:00:05 counter accept comment "!fw4: by_mac"' "$(printf '%s\n' "$fwp" | sed 's/^[[:space:]]*//')"
r openwrt-firewall-rule-list list
has "  listed" "$OUT" "rule by_mac src=lan dest=router src_mac=aa:bb:cc:00:00:05 proto=all target=ACCEPT section=cerule_by_mac ours=yes"
r openwrt-firewall-rule-list list --json
check "  listed in --json: an array of one" "aa:bb:cc:00:00:05" "$(jsonfilter -s "$OUT" -e '@.rules[@.name="by_mac"].src_mac[*]')"
r openwrt-firewall-rule-change add --name by_mac --src lan --dest router --src-mac aa:bb:cc:00:00:06 --target accept
check "  the same name with another MAC: refused" 3 "$RC"
r openwrt-firewall-rule-change remove --name by_mac --src-mac aa:bb:cc:00:00:05
check "  remove takes no --src-mac (usage)" 2 "$RC"
mac_gone by_mac
mac_rule by_macs --src lan --dest wan --src-mac aa:bb:cc:00:00:06,AA:BB:CC:00:00:05 --src-ip 192.0.2.10,192.0.2.64/26 --dest-ip 203.0.113.7 --proto tcpudp --port 22,8000-8010 --family 4 --target reject
check "  committed: both MACs, in the order given" "aa:bb:cc:00:00:06 aa:bb:cc:00:00:05" "$(uci -q get firewall.cerule_by_macs.src_mac)"
check "  fw4 makes the tcp and the udp rule, each with the addresses, the ports and the MACs" 2 "$(printf '%s\n' "$fwp" | grep 'ip saddr { 192.0.2.10, 192.0.2.64/26 } ip daddr 203.0.113.7' | grep 'dport { 22, 8000-8010 }' | grep 'ether saddr { aa:bb:cc:00:00:0[56], aa:bb:cc:00:00:0[56] }' | grep -c 'jump reject_to_wan')"
r openwrt-firewall-rule-list list
has "  listed, every MAC" "$OUT" "rule by_macs src=lan dest=wan src_ip=192.0.2.10,192.0.2.64/26 dest_ip=203.0.113.7 src_mac=aa:bb:cc:00:00:06,aa:bb:cc:00:00:05 proto=tcp,udp dest_port=22,8000-8010 family=ipv4 target=REJECT section=cerule_by_macs ours=yes"
r openwrt-firewall-rule-list list --json
check "  listed in --json: an array of two" "aa:bb:cc:00:00:06 aa:bb:cc:00:00:05" "$(jsonfilter -s "$OUT" -e '@.rules[@.name="by_macs"].src_mac[*]' | tr '\n' ' ' | sed 's/ $//')"
mac_gone by_macs
# fw4 keeps the MAC match whatever the protocol, the family and the direction
for mo in "--dest router --proto icmp:1" "--dest router --family 6:1" "--dest lan --proto udp --port 53:1" "--dest wan --src-ip 192.0.2.10,2001:db8::5:2"; do
    # shellcheck disable=SC2086  # the options split into words on purpose
    r openwrt-firewall-rule-change add --name mac_opt --src lan --src-mac aa:bb:cc:00:00:05 ${mo%:*} --target drop --window 30
    fwp="$(fw4 print 2>/dev/null | grep 'fw4: mac_opt"')"
    check "a MAC with ${mo%:*}: ${mo##*:} fw4 rule(s), each matching the MAC" "0 ${mo##*:} ${mo##*:}" "$RC $(printf '%s\n' "$fwp" | grep -c .) $(printf '%s\n' "$fwp" | grep -c 'ether saddr aa:bb:cc:00:00:05')"
    info "fw4 print: $(printf '%s\n' "$fwp" | tr '\t\n' ' |')"
    r openwrt-network-confirm rollback mac_opt
done
same base "rule by MAC: configs as at the start"

# --- block (no rollback) ---------------------------------------------------------------
r openwrt-block-change block --mac aa:bb:cc:00:00:05 --preview
check "block --preview exits 10" 10 "$RC"
same base "block --preview changed nothing"
r openwrt-block-change block --mac AA:BB:CC:00:00:05
check "block by MAC exits 0" 0 "$RC"
check "committed at once: the block rule" "* wan aa:bb:cc:00:00:05 REJECT" "$(uci -q get firewall.ceblock_aabbcc000005.src) $(uci -q get firewall.ceblock_aabbcc000005.dest) $(uci -q get firewall.ceblock_aabbcc000005.src_mac) $(uci -q get firewall.ceblock_aabbcc000005.target)"
r openwrt-network-confirm status
check "no apply with rollback pending after a block" "NONE pending" "$(printf '%s\n' "$OUT" | cut -c 1-12)"
fw4_warns > /tmp/fw4.now
cmp -s /tmp/fw4.base /tmp/fw4.now && pass "fw4 has no new warning about the block" || fail "fw4 has no new warning about the block" "$(cat /tmp/fw4.now)"
has "fw4 rejects the client's traffic to wan" "$(fw4 print 2>/dev/null)" 'ether saddr aa:bb:cc:00:00:05 counter jump reject_to_wan comment "!fw4: ce-block-aa:bb:cc:00:00:05"'
r openwrt-block-change block --address 192.0.2.10
check "block by address exits 0" 0 "$RC"
has "fw4 rejects the address's IPv4 to wan" "$(fw4 print 2>/dev/null)" 'ip saddr 192.0.2.10 counter jump reject_to_wan comment "!fw4: ce-block-192.0.2.10"'
r openwrt-block-change block --address 192.0.2.10
check "the same block again: NO CHANGE" "0 NO CHANGE - 192.0.2.10 is blocked from wan already (section ceblock_192_0_2_10)" "$RC $OUT"
r openwrt-block-list list --json
check "block list --json: two" "aa:bb:cc:00:00:05 192.0.2.10" "$(jsonfilter -s "$OUT" -e '@.blocks[*].client' | tr '\n' ' ' | sed 's/ $//')"
r openwrt-block-change lift --mac aa:bb:cc:00:00:05
check "lift exits 0" 0 "$RC"
r openwrt-block-change lift --address 192.0.2.10
check "lift the other" 0 "$RC"
r openwrt-block-change lift --address 192.0.2.10
check "lift again: not found (exit 4)" 4 "$RC"
same base "block: blocked and lifted: configs as at the start"

# --- reboot (no reboot in a container: preview and the refusal) -----------------------
r openwrt-reboot reboot --preview
check "reboot --preview exits 10" 10 "$RC"
has "  says what would happen, with the uptime" "$OUT" "PREVIEW - nothing changed: the router would reboot in 5 s (uptime "
r openwrt-firewall-rule-change add --name pend --src lan --dest router --proto icmp --target accept --window 30
r openwrt-reboot reboot --delay 3
check "reboot while a rule waits for its confirm: refused (exit 3)" 3 "$RC"
has "  naming it" "$ERR" "rule-add pend is waiting for its confirm; a reboot now would keep it unconfirmed"
r openwrt-network-confirm rollback pend
has "rolled back" "$OUT" "ROLLED BACK rule-add pend"
same base "reboot: configs as at the start"

# --- end -------------------------------------------------------------------------
kill "$RPCD" 2> /dev/null
for c in network dhcp firewall; do cp "/tmp/image.$c" "/etc/config/$c"; done
sleep 1
