#!/bin/bash
# Test suite for the kvm-host-network plugin. Run: bash test/run.sh
#
# Runs the five agent scripts against STUB ip, ifup, ifdown, virsh and
# hostname on PATH and a temp /etc/network (KVM_NET_ROOT). Nothing real is
# touched: not this host's network, ifupdown or libvirt. The stubs keep their
# state in files, so ifup adds the links an ifup would, virsh attach-interface
# adds a NIC to the guest's tables, and a test can read the result back.
# Covers each script's output, every refusal (nothing changes when refused or
# previewed), the credential redaction, the schema sidecars against the
# scripts' argv, and install.sh in a temp root. The same on a real Debian
# host with ifupdown and libvirt: see "Bench proof" in the README.
# Needs bash; python3 for the JSON and schema checks (skipped without it).
# No network, no root.
# shellcheck disable=SC2015,SC2016  # A && pass || fail is intended; literal $ in stub text
set -u
DIR="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPTS="kvm-net-show kvm-net-bridge-add kvm-net-bridge-remove kvm-net-nic-attach kvm-net-nic-detach"

PASS=0 FAIL=0 SKIP=0
T="$(mktemp -d "${TMPDIR:-/tmp}/kvm-host-network-test.XXXXXX")" || exit 2
cleanup() { [ -n "${KEEP_TMP:-}" ] && echo "kept: $T" >&2 || rm -rf "$T"; }
trap cleanup EXIT
trap 'exit 130' INT TERM

pass() { echo "  PASS  $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1${2:+ ($2)}"; FAIL=$((FAIL + 1)); }
skip() { echo "  SKIP  $1"; SKIP=$((SKIP + 1)); }
heading() { echo; echo "## $1"; echo; }
expect_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "want '$2', got '$3'"; fi; }
expect_has() { if grep -qF -- "$3" <<< "$2"; then pass "$1"; else fail "$1" "missing '$3' in: $(head -c 300 <<< "$2" | tr '\n' '|')"; fi; }
expect_lacks() { if grep -qF -- "$3" <<< "$2"; then fail "$1" "unexpected '$3'"; else pass "$1"; fi; }

echo "# Test report: kvm-host-network (ce-agent-plugins)"
echo "Generated: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"

# --- stubs -----------------------------------------------------------------
B="$T/bin"
R="$T/root"
D="$T/data"
mkdir -p "$B" "$R" "$D"
export STUB_LOG="$T/stub.log" STUB_DATA="$D" STUB_ROOT="$R"
export KVM_NET_DETACH_WAIT=0   # no waiting for a hot-unplug the stub never completes

# ip: answers from data/links, data/addr, data/route4, data/route6; `ip link
# del X` drops X from data/links; anything else is only logged.
cat > "$B/ip" <<'EOF'
#!/bin/bash
echo "ip $*" >> "$STUB_LOG"
case "$*" in
    "-o -d link show") cat "$STUB_DATA/links" ;;
    "-o addr show") cat "$STUB_DATA/addr" ;;
    "-o -4 route show") cat "$STUB_DATA/route4" ;;
    "-o -6 route show") cat "$STUB_DATA/route6" ;;
    "link del "*) grep -Ev "^[0-9]+: $3[@:]" "$STUB_DATA/links" > "$STUB_DATA/links.new" || true
                  mv "$STUB_DATA/links.new" "$STUB_DATA/links" ;;
esac
exit 0
EOF
# ifup: refuses without the interfaces.d file (as ifupdown does for an
# unknown interface); fails on data/ifup.fail (data/ifup.half leaves the
# devices behind first); otherwise adds vlanN and br-N to data/links.
cat > "$B/ifup" <<'EOF'
#!/bin/bash
echo "ifup $*" >> "$STUB_LOG"
id="${1#br-}"
f="$STUB_ROOT/etc/network/interfaces.d/$id"
[ -f "$f" ] || { echo "ifup: unknown interface $1" >&2; exit 1; }
cp "$f" "$STUB_DATA/ifup.sawfile"
add() {
    echo "9$id: vlan$id@eno1: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue master br-$id state UP mode DEFAULT\\    link/ether 52:54:00:10:00:01 brd ff:ff:ff:ff:ff:ff promiscuity 1 \\    vlan protocol 802.1Q id $id <REORDER_HDR> bridge_slave state forwarding" >> "$STUB_DATA/links"
    echo "8$id: br-$id: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue state UP mode DEFAULT\\    link/ether 52:54:00:20:$(printf '%02x' $((id % 256))):04 brd ff:ff:ff:ff:ff:ff promiscuity 0 \\    bridge forward_delay 0 hello_time 200" >> "$STUB_DATA/links"
}
if [ -f "$STUB_DATA/ifup.half" ]; then add_half=1; echo "9$id: vlan$id@eno1: <UP> mtu 1500 state UP\\    link/ether 52:54:00:10:00:01 \\    vlan protocol 802.1Q id $id" >> "$STUB_DATA/links"; fi
if [ -f "$STUB_DATA/ifup.fail" ]; then echo "RTNETLINK answers: Operation not supported" >&2; exit 1; fi
add
exit 0
EOF
cat > "$B/ifdown" <<'EOF'
#!/bin/bash
echo "ifdown $*" >> "$STUB_LOG"
[ -f "$STUB_DATA/ifdown.fail" ] && { echo "ifdown: boom" >&2; exit 1; }
id="${1#br-}"
grep -Ev "^[0-9]+: (br-$id|vlan$id)[@:]" "$STUB_DATA/links" > "$STUB_DATA/links.new" || true
mv "$STUB_DATA/links.new" "$STUB_DATA/links"
exit 0
EOF
printf '#!/bin/sh\necho host-01\n' > "$B/hostname"
# virsh: -c URI first. Data under data/virsh: list, state.<dom>, cfg.<dom>
# and live.<dom> (domiflist tables), nets, net.<name> (XML). attach-interface
# and detach-interface change the tables like libvirt would.
cat > "$B/virsh" <<'EOF'
#!/bin/bash
echo "virsh $*" >> "$STUB_LOG"
V="$STUB_DATA/virsh"
[ "$1" = -c ] && shift 2
cmd="$1"; shift
hdr() { printf ' Interface   Type     Source   Model    MAC\n-------------------------------------------------------\n'; }
case "$cmd" in
    list) cat "$V/list" ;;
    domstate) cat "$V/state.$1" ;;
    domiflist)
        if [ "$1" = --inactive ]; then t="cfg.$2"; else t="live.$1"; fi
        [ -f "$V/$t" ] || exit 1
        hdr; cat "$V/$t"; echo ;;
    net-list) cat "$V/nets" ;;
    net-dumpxml) cat "$V/net.$1" ;;
    attach-interface|detach-interface)
        dom='' src='' mac='' live=0 cfgf=0 type=''
        while [ $# -gt 0 ]; do
            case "$1" in
                --domain) dom="$2"; shift ;;
                --source) src="$2"; shift ;;
                --mac) mac="$2"; shift ;;
                --type) type="$2"; shift ;;
                --live) live=1 ;;
                --config) cfgf=1 ;;
            esac
            shift
        done
        [ -f "$STUB_DATA/virsh.fail" ] && { echo "error: operation failed" >&2; exit 1; }
        if [ "$cmd" = attach-interface ]; then
            [ "$cfgf" = 1 ] && echo " -           bridge   $src      virtio   $mac" >> "$V/cfg.$dom"
            [ "$live" = 1 ] && echo " vnet9       bridge   $src      virtio   $mac" >> "$V/live.$dom"
        else
            for t in cfg live; do
                [ -f "$V/$t.$dom" ] || continue
                [ "$t" = live ] && [ -f "$STUB_DATA/virsh.pending" ] && continue   # guest never acknowledges the unplug
                if { [ "$t" = cfg ] && [ "$cfgf" = 1 ]; } || { [ "$t" = live ] && [ "$live" = 1 ]; }; then
                    grep -vi "$mac" "$V/$t.$dom" > "$V/$t.$dom.new" || true
                    mv "$V/$t.$dom.new" "$V/$t.$dom"
                fi
            done
        fi ;;
esac
exit 0
EOF
chmod +x "$B"/*
export PATH="$B:$PATH"
export KVM_NET_ROOT="$R"

# --- the stubbed host ------------------------------------------------------
# lk NAME MAC [extra]: a plain link line as `ip -o -d link show` prints it
lk() { echo "$1: $2: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc mq ${5:+master $5 }state UP mode DEFAULT group default qlen 1000\\    link/ether $3 brd ff:ff:ff:ff:ff:ff promiscuity 0 ${4:-}"; }
# vb ID MEMBER...: br-ID with vlanID on eno1 and the members' taps
vb() {
    local id=$1
    echo "9$id: vlan$id@eno1: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue master br-$id state UP mode DEFAULT group default qlen 1000\\    link/ether 52:54:00:10:00:01 brd ff:ff:ff:ff:ff:ff promiscuity 1 \\    vlan protocol 802.1Q id $id <REORDER_HDR> bridge_slave state forwarding"
    echo "8$id: br-$id: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue state UP mode DEFAULT group default qlen 1000\\    link/ether 52:54:00:20:00:$id brd ff:ff:ff:ff:ff:ff promiscuity 0 \\    bridge forward_delay 0 hello_time 200"
}
pattern_file() { # ID TRUNK
    cat <<EOF
iface br-$1 inet manual
        pre-up ip link set $2 up
        pre-up ip link add link $2 name vlan$1 type vlan id $1 || true
        bridge_stp off
        bridge_waitport 0
        bridge_fd 0
        bridge_ports vlan$1
        post-down ip link del vlan$1 || true

auto br-$1
EOF
}
reset_host() {
    rm -rf "$R" "$D"
    mkdir -p "$R/etc/network/interfaces.d" "$D/virsh"
    : > "$STUB_LOG"
    cat > "$R/etc/network/interfaces" <<'EOF'
auto lo
iface lo inet loopback

auto eno1
iface eno1 inet manual

auto br0
iface br0 inet static
        address 192.0.2.10/24
        gateway 192.0.2.1
        bridge_ports eno2

allow-hotplug wlan0
iface wlan0 inet dhcp
        wpa-ssid example-ssid
        wpa-psk s3cret-passphrase-1
        wireless_key hunter2hunter2

source /etc/network/interfaces.d/*
EOF
    pattern_file 80 eno1 > "$R/etc/network/interfaces.d/80"
    pattern_file 90 eno1 > "$R/etc/network/interfaces.d/90"
    pattern_file 100 eno1 > "$R/etc/network/interfaces.d/100"
    pattern_file 110 eno1 > "$R/etc/network/interfaces.d/110"
    pattern_file 120 eno1 > "$R/etc/network/interfaces.d/120"
    printf 'iface br-400 inet manual\n        bridge_ports none\n' > "$R/etc/network/interfaces.d/legacy"
    # hand-written: a static address on br-130 is not our pattern
    printf 'iface br-130 inet static\n        address 192.0.2.30/24\n        bridge_ports vlan130\n\nauto br-130\n' > "$R/etc/network/interfaces.d/130"
    {
        echo '1: lo: <LOOPBACK,UP,LOWER_UP> mtu 65536 qdisc noqueue state UNKNOWN mode DEFAULT group default qlen 1000\    link/loopback 00:00:00:00:00:00 brd 00:00:00:00:00:00 promiscuity 0'
        lk 2 eno1 52:54:00:10:00:01
        lk 3 eno2 52:54:00:10:00:02 '' br0
        lk 4 br0 52:54:00:10:00:03 '\    bridge forward_delay 1500 hello_time 200'
        lk 5 vnet0 fe:54:00:00:01:01 '\    tun type tap' br0
        lk 6 vnet1 fe:54:00:00:80:01 '\    tun type tap' br-80
        lk 7 tapx fe:54:00:99:99:99 '\    tun type tap' br-110
        vb 80
        vb 90
        vb 100
        vb 110
        vb 120
        echo "4130: br-130: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue state UP mode DEFAULT group default qlen 1000\\    link/ether 52:54:00:20:01:30 brd ff:ff:ff:ff:ff:ff promiscuity 0 \\    bridge forward_delay 0 hello_time 200"
    } > "$D/links"
    cat > "$D/addr" <<'EOF'
1: lo    inet 127.0.0.1/8 scope host lo\       valid_lft forever preferred_lft forever
4: br0    inet 192.0.2.10/24 brd 192.0.2.255 scope global br0\       valid_lft forever preferred_lft forever
4: br0    inet6 fe80::5054:ff:fe10:3/64 scope link \       valid_lft forever preferred_lft forever
EOF
    echo 'default via 192.0.2.1 dev br0 proto static' > "$D/route4"
    echo '192.0.2.0/24 dev br0 proto kernel scope link src 192.0.2.10' >> "$D/route4"
    echo '192.168.250.0/24 dev enp1s0 proto kernel scope link src 192.168.250.20' >> "$D/route4"
    echo 'fe80::/64 dev br0 proto kernel metric 256 pref medium' > "$D/route6"
    V="$D/virsh"
    printf 'router-01\napp-01\n\n' > "$V/list"
    echo running > "$V/state.router-01"
    echo 'shut off' > "$V/state.app-01"
    {
        echo ' -           bridge   br0      virtio   52:54:00:00:01:01'
        echo ' -           bridge   br-80    virtio   52:54:00:00:80:01'
    } > "$V/cfg.router-01"
    {
        echo ' vnet0       bridge   br0      virtio   52:54:00:00:01:01'
        echo ' vnet1       bridge   br-80    virtio   52:54:00:00:80:01'
    } > "$V/live.router-01"
    {
        echo ' -           bridge   br0      virtio   52:54:00:00:01:02'
        echo ' -           bridge   br-90    virtio   52:54:00:00:90:01'
        echo ' -           network  net-100  virtio   52:54:00:00:a0:01'
    } > "$V/cfg.app-01"
    printf 'default\nnet-100\n\n' > "$V/nets"
    echo "<network><name>default</name><forward mode='nat'/><bridge name='virbr0'/></network>" > "$V/net.default"
    echo "<network><name>net-100</name><forward mode='bridge'/><bridge name='br-100'/></network>" > "$V/net.net-100"
}
snapshot() { (cd "$R" && find . -type f | sort | xargs sha256sum) ; cat "$D/links"; cat "$D"/virsh/cfg.* "$D"/virsh/live.*; }
# run SCRIPT ARGS...: OUT (stdout+stderr), RC
run() { local s="$1"; shift; OUT="$(bash "$DIR/$s.sh" "$@" 2>&1)"; RC=$?; }
mutated() { grep -Eq '^(ifup|ifdown) |^virsh .*(attach|detach)-interface|^ip link (add|del|set)' "$STUB_LOG"; }
# refused ARGS...: the script must exit 3, name WHY, and change nothing
refused() { # label script why args...
    local label="$1" s="$2" why="$3"; shift 3
    local before after
    before="$(snapshot)"
    : > "$STUB_LOG"
    run "$s" "$@"
    after="$(snapshot)"
    expect_eq "$label: exit 3" 3 "$RC"
    expect_has "$label: says why" "$OUT" "$why"
    if [ "$before" = "$after" ] && ! mutated; then pass "$label: nothing changed"; else fail "$label: nothing changed" "state or log changed"; fi
}

# notfound LABEL SCRIPT WHY ARGS...: exit 4 (not found), names WHY, changes nothing
notfound() {
    local label="$1" s="$2" why="$3"; shift 3
    local before after
    before="$(snapshot)"
    : > "$STUB_LOG"
    run "$s" "$@"
    after="$(snapshot)"
    expect_eq "$label: exit 4" 4 "$RC"
    expect_has "$label: says not found" "$OUT" "not found: "
    expect_has "$label: says why" "$OUT" "$why"
    if [ "$before" = "$after" ] && ! mutated; then pass "$label: nothing changed"; else fail "$label: nothing changed" "state or log changed"; fi
}

# --- static ------------------------------------------------------------------
heading "Static checks"
for s in $SCRIPTS; do
    bash -n "$DIR/$s.sh" && pass "$s.sh parses (bash -n)" || fail "$s.sh parses (bash -n)"
    [ -x "$DIR/$s.sh" ] && pass "$s.sh is executable" || fail "$s.sh is executable"
done
bash -n "$DIR/kvm-net-lib/kvm-net-lib.sh" && pass "library parses" || fail "library parses"
if command -v shellcheck > /dev/null 2>&1; then
    # run from the plugin folder so the sourced library is found
    if (cd "$DIR" && shellcheck -x -s bash kvm-net-*.sh kvm-net-lib/kvm-net-lib.sh install.sh > "$T/sc" 2>&1); then
        pass "shellcheck clean"
    else
        fail "shellcheck clean" "$(head -n 6 "$T/sc" | tr '\n' ' ')"
    fi
else
    skip "shellcheck (not installed)"
fi

heading "Usage"
reset_host
for s in $SCRIPTS; do
    run "$s"
    expect_eq "$s: no arguments exits 2" 2 "$RC"
    expect_has "$s: no arguments prints usage" "$OUT" "usage:"
done
run kvm-net-show list;            expect_eq "show: unknown subcommand exits 2" 2 "$RC"
run kvm-net-show show --bogus;    expect_eq "show: unknown flag exits 2" 2 "$RC"
run kvm-net-show show --json --text; expect_eq "show: --json with --text exits 2" 2 "$RC"
run kvm-net-show show --json extra;  expect_eq "show: extra argument exits 2" 2 "$RC"
run kvm-net-bridge-add 80;        expect_eq "bridge-add: one argument exits 2" 2 "$RC"
run kvm-net-bridge-add --preview; expect_eq "bridge-add: only the flag exits 2" 2 "$RC"
run kvm-net-nic-attach a b;       expect_eq "nic-attach: two arguments exits 2" 2 "$RC"
run kvm-net-nic-detach a;         expect_eq "nic-detach: one argument exits 2" 2 "$RC"
run kvm-net-bridge-remove 1 2;    expect_eq "bridge-remove: two arguments exits 2" 2 "$RC"

# --- show --------------------------------------------------------------------
heading "kvm-net-show"
reset_host
before="$(snapshot)"
run kvm-net-show show
expect_eq "show (default) exits 0" 0 "$RC"
DEFAULT_OUT="$OUT"
case "$DEFAULT_OUT" in
    '{'*) fail "show prints text by default" "output starts with {" ;;
    *) pass "show prints text by default" ;;
esac
expect_has "default output is the text listing" "$DEFAULT_OUT" "host: host-01"
run kvm-net-show show --json
expect_eq "show --json exits 0" 0 "$RC"
J="$OUT"
if command -v python3 > /dev/null 2>&1; then
    printf '%s' "$J" > "$T/show.json"
    py() { python3 -I -c "import json,sys; d=json.load(open('$T/show.json')); $1" 2>&1; }
    expect_eq "show is valid JSON with the host name" "host-01" "$(py 'print(d["host"])')"
    expect_eq "bridge br-80 members" "vlan80,vnet1" "$(py 'print(",".join(sorted([b for b in d["bridges"] if b["name"]=="br-80"][0]["members"])))')"
    expect_eq "br0 members" "eno2,vnet0" "$(py 'print(",".join(sorted([b for b in d["bridges"] if b["name"]=="br0"][0]["members"])))')"
    expect_eq "vlan80 parent eno1 id 80" "eno1 80" "$(py 'v=[x for x in d["vlans"] if x["name"]=="vlan80"][0]; print(v["parent"], v["vlan_id"])')"
    expect_eq "br0 address" "192.0.2.10/24 fe80::5054:ff:fe10:3/64" "$(py 'print(" ".join([i for i in d["interfaces"] if i["name"]=="br0"][0]["addresses"]))')"
    expect_eq "interface kinds" "bridge vlan ''" "$(py 'k={i["name"]:i["kind"] for i in d["interfaces"]}; print(k["br0"], k["vlan80"], repr(k["eno1"]))')"
    expect_eq "default route" "192.0.2.1 br0" "$(py 'r=[x for x in d["routes"] if x["dst"]=="default"][0]; print(r["via"], r["dev"])')"
    # routes without a gateway keep their fields (bench: an empty via shifted every later field)
    expect_eq "route without via: dst dev src proto in place" "none br0 192.0.2.10 kernel" "$(py 'r=[x for x in d["routes"] if x["dst"]=="192.0.2.0/24"][0]; print(r.get("via","none"), r["dev"], r["src"], r["proto"])')"
    expect_eq "bench route line without via" "none enp1s0 192.168.250.20 kernel" "$(py 'r=[x for x in d["routes"] if x["dst"]=="192.168.250.0/24"][0]; print(r.get("via","none"), r["dev"], r["src"], r["proto"])')"
    expect_eq "IPv6 route without via: dev metric proto" "none br0 256 kernel" "$(py 'r=[x for x in d["routes"] if x["dst"]=="fe80::/64"][0]; print(r.get("via","none"), r["dev"], r["metric"], r["proto"])')"
    expect_eq "ifupdown files listed" "/etc/network/interfaces /etc/network/interfaces.d/100" "$(py 'print(" ".join([f["file"] for f in d["ifupdown"]][:2]))')"
    expect_eq "wpa options named as left out" "wireless-key wpa-psk wpa-ssid" "$(py 'f=[x for x in d["ifupdown"] if x["file"]=="/etc/network/interfaces"][0]; print(" ".join(sorted(f["redacted"])))')"
    expect_eq "libvirt ok" "ok" "$(py 'print(d["libvirt"])')"
    expect_eq "guest router-01 running with two NICs" "running 2" "$(py 'g=[x for x in d["guests"] if x["name"]=="router-01"][0]; print(g["state"], len(g["nics"]))')"
    expect_eq "NIC on br-80 is in config and live on vnet1" "virtio bridge br-80 True True vnet1" "$(py 'n=[x for x in [g for g in d["guests"] if g["name"]=="router-01"][0]["nics"] if x["mac"]=="52:54:00:00:80:01"][0]; print(n["model"], n["type"], n["source"], n["in_config"], n["live"], n["device"])')"
    expect_eq "shut-off guest NIC is config only" "True False" "$(py 'n=[x for x in [g for g in d["guests"] if g["name"]=="app-01"][0]["nics"] if x["mac"]=="52:54:00:00:90:01"][0]; print(n["in_config"], n["live"])')"
else
    skip "show JSON checks (python3 not installed)"
fi
expect_lacks "psk value is not in the JSON" "$J" "s3cret-passphrase-1"
expect_lacks "ssid value is not in the JSON" "$J" "example-ssid"
expect_lacks "wireless key value is not in the JSON" "$J" "hunter2hunter2"
expect_has "redacted line keeps the option name" "$J" "wpa-psk <redacted>"
expect_has "other lines are kept" "$J" "address 192.0.2.10/24"
run kvm-net-show show --text
expect_eq "show --text exits 0" 0 "$RC"
expect_eq "show --text is the same as the default" "$DEFAULT_OUT" "$OUT"
expect_has "text names the bridge members" "$OUT" "br-80  members=vnet1 vlan80"
expect_has "text: route without via" "$OUT" "  192.0.2.0/24 dev br0 src 192.0.2.10 proto kernel"
expect_has "text: bench route without via" "$OUT" "  192.168.250.0/24 dev enp1s0 src 192.168.250.20 proto kernel"
expect_has "text: IPv6 route without via" "$OUT" "  fe80::/64 dev br0 metric 256 proto kernel"
expect_has "text: default route keeps via" "$OUT" "  default via 192.0.2.1 dev br0 proto static"
expect_has "text names the VLAN" "$OUT" "vlan80  id=80  parent=eno1"
expect_has "text names what was left out" "$OUT" "(values left out: wpa-ssid wpa-psk wireless-key)"
expect_lacks "psk value is not in the text" "$OUT" "s3cret-passphrase-1"
expect_lacks "ssid value is not in the text" "$OUT" "example-ssid"
expect_has "text lists the guest NIC" "$OUT" "52:54:00:00:80:01  virtio  bridge br-80  [config live vnet1]"
after="$(snapshot)"
[ "$before" = "$after" ] && ! mutated && pass "show changed nothing" || fail "show changed nothing"
# without libvirt
if command -v virsh > /dev/null 2>&1 && [ "$(command -v virsh)" != "$B/virsh" ]; then
    skip "show without libvirt (a real virsh is installed)"
else
    mv "$B/virsh" "$B/virsh.off"
    run kvm-net-show show --json
    mv "$B/virsh.off" "$B/virsh"
    expect_eq "show without virsh exits 0" 0 "$RC"
    expect_has "libvirt absent is reported" "$OUT" '"libvirt":"absent","guests":[]'
fi

# --- bridge-add -------------------------------------------------------------
heading "kvm-net-bridge-add"
EXPECT_201="$(pattern_file 201 eno1)"
reset_host
lan_before="$(sha256sum "$R/etc/network/interfaces")"
run kvm-net-bridge-add --preview 201 eno1
expect_eq "preview exits 0" 0 "$RC"
expect_has "preview prints the iface line" "$OUT" "iface br-201 inet manual"
expect_has "preview prints the vlan add" "$OUT" "pre-up ip link add link eno1 name vlan201 type vlan id 201 || true"
expect_has "preview prints auto" "$OUT" "auto br-201"
expect_has "preview names the command" "$OUT" "would run: ifup br-201"
[ ! -e "$R/etc/network/interfaces.d/201" ] && pass "preview wrote no file" || fail "preview wrote no file"
mutated && fail "preview ran nothing" || pass "preview ran nothing"

: > "$STUB_LOG"
run kvm-net-bridge-add 201 eno1
expect_eq "add exits 0" 0 "$RC"
expect_has "add says what it did" "$OUT" "bridge br-201 added"
expect_eq "file is exactly the host's pattern" "$EXPECT_201" "$(cat "$R/etc/network/interfaces.d/201")"
expect_eq "file mode 644" 644 "$(stat -c %a "$R/etc/network/interfaces.d/201")"
expect_eq "ifup saw the file already in place" "$EXPECT_201" "$(cat "$D/ifup.sawfile")"
expect_eq "ifup br-201 was run once" 1 "$(grep -c '^ifup br-201$' "$STUB_LOG")"
expect_eq "no stray temp file left" 0 "$(find "$R/etc/network/interfaces.d" -name '.*' | wc -l)"
expect_eq "the LAN interfaces file is untouched" "$lan_before" "$(sha256sum "$R/etc/network/interfaces")"
run kvm-net-bridge-add 201 eno1
expect_eq "second add of the same id is refused" 3 "$RC"
expect_has "second add names the file" "$OUT" "/etc/network/interfaces.d/201 already exists"

reset_host
refused "id with a file" kvm-net-bridge-add "/etc/network/interfaces.d/80 already exists" 80 eno1
rm "$R/etc/network/interfaces.d/130"
refused "id with only a bridge device (no file)" kvm-net-bridge-add "device br-130 already exists" 130 eno1
reset_host
echo '140: vlan140@eno1: <UP> mtu 1500 state UP\    link/ether 52:54:00:10:00:01 \    vlan protocol 802.1Q id 140' >> "$D/links"
refused "id with only a VLAN device" kvm-net-bridge-add "device vlan140 already exists" 140 eno1
printf 'iface br-150 inet manual\n' > "$R/etc/network/interfaces.d/other"
refused "id defined in a differently named ifupdown file" kvm-net-bridge-add "already defines br-150" 150 eno1
printf 'iface vlan160 inet manual\n' >> "$R/etc/network/interfaces"
refused "vlan device defined in /etc/network/interfaces" kvm-net-bridge-add "already defines vlan160" 160 eno1
notfound "trunk does not exist" kvm-net-bridge-add "trunk NIC nosuch0 does not exist" 201 nosuch0
refused "trunk is the LAN bridge" kvm-net-bridge-add "is a bridge, not a NIC" 201 br0
refused "trunk is a VLAN device" kvm-net-bridge-add "is a VLAN device" 201 vlan80
refused "trunk is lo" kvm-net-bridge-add "lo is not a network card" 201 lo
refused "id 0" kvm-net-bridge-add "VLAN id must be" 0 eno1
refused "id 4095" kvm-net-bridge-add "VLAN id must be" 4095 eno1
refused "id with a leading zero" kvm-net-bridge-add "VLAN id must be" 0201 eno1
refused "id not a number" kvm-net-bridge-add "VLAN id must be" 20a eno1
refused "trunk name with a shell character" kvm-net-bridge-add "not a valid interface name" 201 'eno1;id'
refused "trunk name too long" kvm-net-bridge-add "not a valid interface name" 201 aaaaaaaaaaaaaaaa
refused "preview of a refused id still refuses" kvm-net-bridge-add "already exists" --preview 80 eno1
run kvm-net-bridge-add --preview 4094 eth0
expect_eq "preview with a missing trunk is not found (exit 4)" 4 "$RC"

# ifup failure: the file and the half-made devices go again
reset_host
touch "$D/ifup.fail" "$D/ifup.half"
before="$(snapshot)"
run kvm-net-bridge-add 201 eno1
expect_eq "failed ifup exits 1" 1 "$RC"
expect_has "failed ifup says so and why" "$OUT" "ifup br-201: RTNETLINK answers"
expect_has "failed ifup says the file was removed" "$OUT" "the file was removed again"
[ ! -e "$R/etc/network/interfaces.d/201" ] && pass "failed ifup left no file" || fail "failed ifup left no file"
expect_eq "failed ifup left the host as it was" "$before" "$(snapshot)"
expect_has "the half-made vlan device was deleted" "$(cat "$STUB_LOG")" "ip link del vlan201"

# --- nic-attach -------------------------------------------------------------
heading "kvm-net-nic-attach"
reset_host
run kvm-net-nic-attach --preview router-01 br-120 52:54:00:00:12:01
expect_eq "preview exits 0" 0 "$RC"
expect_has "preview prints the command" "$OUT" "virsh -c qemu:///system attach-interface --domain router-01 --type bridge --source br-120 --model virtio --mac 52:54:00:00:12:01 --live --config"
mutated && fail "preview attached nothing" || pass "preview attached nothing"
: > "$STUB_LOG"
run kvm-net-nic-attach router-01 br-120 52:54:00:00:12:01
expect_eq "attach exits 0" 0 "$RC"
expect_has "attach says what it did" "$OUT" "guest router-01: NIC 52:54:00:00:12:01 added on br-120 (virtio), running guest and saved definition"
expect_has "attach ran virsh attach-interface with --live --config" "$(cat "$STUB_LOG")" "attach-interface --domain router-01 --type bridge --source br-120 --model virtio --mac 52:54:00:00:12:01 --live --config"
expect_has "the saved definition has the NIC" "$(cat "$D/virsh/cfg.router-01")" "52:54:00:00:12:01"
expect_has "the running guest has the NIC" "$(cat "$D/virsh/live.router-01")" "52:54:00:00:12:01"
: > "$STUB_LOG"
run kvm-net-nic-attach app-01 br-120 52:54:00:00:12:02
expect_eq "attach to a shut-off guest exits 0" 0 "$RC"
expect_has "shut-off guest gets --config only" "$(cat "$STUB_LOG")" "--mac 52:54:00:00:12:02 --config"
expect_lacks "shut-off guest gets no --live" "$(cat "$STUB_LOG")" "--live"
expect_has "attach says saved definition only" "$OUT" "saved definition only (guest is shut off)"
run kvm-net-nic-attach router-01 br-120 52:54:00:00:12:01
expect_eq "attaching the same MAC again is refused" 3 "$RC"

reset_host
refused "MAC of a host interface" kvm-net-nic-attach "already in use on the host (interface eno1)" router-01 br-120 52:54:00:10:00:01
refused "MAC of a host interface, upper case" kvm-net-nic-attach "already in use on the host" router-01 br-120 52:54:00:10:00:02
refused "MAC of a host tap" kvm-net-nic-attach "already in use on the host (interface vnet1)" router-01 br-120 FE:54:00:00:80:01
refused "MAC in another guest's saved definition" kvm-net-nic-attach "already in use by guest app-01 (config definition)" router-01 br-120 52:54:00:00:90:01
refused "MAC in the same guest's saved definition" kvm-net-nic-attach "already in use by guest router-01" router-01 br-120 52:54:00:00:01:01
# a MAC only in a running guest's live definition
echo ' vnet7       bridge   br-80    virtio   52:54:00:00:77:01' >> "$D/virsh/live.router-01"
refused "MAC only in a running definition" kvm-net-nic-attach "already in use by guest router-01 (live definition)" app-01 br-120 52:54:00:00:77:01
notfound "bridge does not exist" kvm-net-nic-attach "bridge br-999 does not exist" router-01 br-999 52:54:00:00:12:09
refused "bridge is not a bridge" kvm-net-nic-attach "eno1 is not a bridge" router-01 eno1 52:54:00:00:12:09
notfound "guest does not exist" kvm-net-nic-attach "guest nosuch-01 does not exist" nosuch-01 br-120 52:54:00:00:12:09
refused "MAC malformed" kvm-net-nic-attach "is not a MAC address" router-01 br-120 52:54:00:00:12
refused "MAC multicast" kvm-net-nic-attach "multicast" router-01 br-120 53:54:00:00:12:09
refused "guest name with a shell character" kvm-net-nic-attach "not a valid guest name" 'router-01;id' br-120 52:54:00:00:12:09
reset_host
touch "$D/virsh.fail"
run kvm-net-nic-attach router-01 br-120 52:54:00:00:12:09
expect_eq "virsh failure exits 1" 1 "$RC"
expect_has "virsh failure is reported" "$OUT" "virsh attach-interface: error: operation failed"

# --- nic-detach -------------------------------------------------------------
heading "kvm-net-nic-detach"
reset_host
run kvm-net-nic-detach --preview router-01 52:54:00:00:80:01
expect_eq "preview exits 0" 0 "$RC"
expect_has "preview prints the command" "$OUT" "detach-interface --domain router-01 --type bridge --mac 52:54:00:00:80:01 --live --config"
mutated && fail "preview detached nothing" || pass "preview detached nothing"
: > "$STUB_LOG"
run kvm-net-nic-detach router-01 52:54:00:00:80:01
expect_eq "detach exits 0" 0 "$RC"
expect_has "detach says what it did" "$OUT" "guest router-01: NIC 52:54:00:00:80:01 removed (bridge br-80), running guest and saved definition"
expect_lacks "the saved definition lost the NIC" "$(cat "$D/virsh/cfg.router-01")" "52:54:00:00:80:01"
expect_lacks "the running guest lost the NIC" "$(cat "$D/virsh/live.router-01")" "52:54:00:00:80:01"
expect_has "the LAN NIC stays" "$(cat "$D/virsh/cfg.router-01")" "52:54:00:00:01:01"
: > "$STUB_LOG"
run kvm-net-nic-detach app-01 52:54:00:00:90:01
expect_eq "detach from a shut-off guest exits 0" 0 "$RC"
expect_has "shut-off guest: --config only" "$(cat "$STUB_LOG")" "--mac 52:54:00:00:90:01 --config"
expect_lacks "shut-off guest: no --live" "$(cat "$STUB_LOG")" "--live"
reset_host
echo ' vnet7       bridge   br-80    virtio   52:54:00:00:77:01' >> "$D/virsh/live.router-01"
run kvm-net-nic-detach router-01 52:54:00:00:77:01
expect_eq "live-only NIC detaches" 0 "$RC"
expect_has "live-only NIC: --live only" "$OUT" "running guest"
expect_lacks "live-only NIC: not --config" "$(cat "$STUB_LOG")" "--mac 52:54:00:00:77:01 --live --config"
# a live hot-unplug the guest does not acknowledge (bench: the NIC stays in the running guest)
reset_host
touch "$D/virsh.pending"
run kvm-net-nic-detach router-01 52:54:00:00:80:01
expect_eq "unacknowledged unplug exits 5" 5 "$RC"
expect_has "pending: says the unplug is pending" "$OUT" "pending"
expect_has "pending: says the guest did not acknowledge" "$OUT" "the guest did not acknowledge"
expect_has "pending: says the config was removed" "$OUT" "saved definition no longer has it"
expect_lacks "pending: not reported as removed" "$OUT" "removed ("
expect_lacks "pending: the saved definition lost the NIC" "$(cat "$D/virsh/cfg.router-01")" "52:54:00:00:80:01"
expect_has "pending: the live NIC is still there" "$(cat "$D/virsh/live.router-01")" "52:54:00:00:80:01"
run kvm-net-nic-detach router-01 52:54:00:00:80:01
expect_eq "second detach of the pending NIC exits 5 again, not 0" 5 "$RC"
# a shut-off guest has no live NIC: config only still exits 0 with the flag file present
run kvm-net-nic-detach app-01 52:54:00:00:90:01
expect_eq "shut-off guest detach is unaffected" 0 "$RC"
notfound "MAC in neither table (after a pending unplug)" kvm-net-nic-detach "has no NIC with MAC 52:54:00:00:12:09" router-01 52:54:00:00:12:09
reset_host
notfound "guest has no such NIC" kvm-net-nic-detach "has no NIC with MAC 52:54:00:00:12:09" router-01 52:54:00:00:12:09
notfound "other guest's MAC" kvm-net-nic-detach "has no NIC with MAC 52:54:00:00:90:01" router-01 52:54:00:00:90:01
notfound "guest does not exist" kvm-net-nic-detach "guest nosuch-01 does not exist" nosuch-01 52:54:00:00:80:01
refused "MAC malformed" kvm-net-nic-detach "is not a MAC address" router-01 nonsense

# --- bridge-remove ----------------------------------------------------------
heading "kvm-net-bridge-remove"
reset_host
refused "guest NIC live and saved on the bridge" kvm-net-bridge-remove "br-80 still has a guest NIC: guest router-01, MAC 52:54:00:00:80:01" 80
refused "guest NIC only in a saved definition" kvm-net-bridge-remove "guest app-01, MAC 52:54:00:00:90:01 (config" 90
refused "guest NIC through a libvirt network" kvm-net-bridge-remove "libvirt network net-100" 100
refused "member other than the vlan device" kvm-net-bridge-remove "has a member other than vlan110: tapx" 110
refused "hand-written file with an address" kvm-net-bridge-remove "is not in this plugin's pattern (line: iface br-130 inet static)" 130
notfound "id without a file" kvm-net-bridge-remove "does not exist: br-300 was not made by" 300
refused "id outside the range" kvm-net-bridge-remove "VLAN id must be" 4095
refused "id that is the LAN bridge's name" kvm-net-bridge-remove "VLAN id must be" br0
echo 'iface vlan130 inet static' >> "$R/etc/network/interfaces.d/120"
refused "a pattern file with an extra stanza" kvm-net-bridge-remove "is not in this plugin's pattern" 120
pattern_file 120 eno1 > "$R/etc/network/interfaces.d/120"
echo '        address 192.0.2.99/24' >> "$R/etc/network/interfaces.d/120"
refused "a pattern file with an added address line" kvm-net-bridge-remove "is not in this plugin's pattern (line:         address 192.0.2.99/24)" 120
pattern_file 120 eno1 > "$R/etc/network/interfaces.d/120"
echo '        post-up ip addr add 192.0.2.5/24 dev br-120' >> "$R/etc/network/interfaces.d/120"
refused "a pattern file with a post-up" kvm-net-bridge-remove "is not in this plugin's pattern" 120
pattern_file 120 eno1 > "$R/etc/network/interfaces.d/120"
echo '8120: br-120    inet 192.0.2.77/24 scope global br-120' >> "$D/addr"
refused "bridge with an address" kvm-net-bridge-remove "br-120 carries an address (192.0.2.77/24)" 120
# every NIC on the bridge is named, a NIC once however many tables it is in
reset_host
echo ' -           bridge   br-80    virtio   52:54:00:00:80:02' >> "$D/virsh/cfg.app-01"
refused "several guest NICs: the first" kvm-net-bridge-remove "br-80 still has 2 guest NICs: guest router-01, MAC 52:54:00:00:80:01 (config and live, bridge br-80)" 80
expect_has "several guest NICs: the second is named too" "$OUT" "guest app-01, MAC 52:54:00:00:80:02 (config, bridge br-80)"
# the kernel's link-local addresses are not an address of ours (bench: IPv6 host)
reset_host
echo '8120: br-120    inet6 fe80::5054:ff:fe20:78/64 scope link \       valid_lft forever preferred_lft forever' >> "$D/addr"
echo '8120: br-120    inet 169.254.7.8/16 brd 169.254.255.255 scope link br-120\       valid_lft forever preferred_lft forever' >> "$D/addr"
run kvm-net-bridge-remove --preview 120
expect_eq "bridge with only link-local addresses: preview exits 0" 0 "$RC"
run kvm-net-bridge-remove 120
expect_eq "bridge with only link-local addresses: remove exits 0" 0 "$RC"
[ ! -e "$R/etc/network/interfaces.d/120" ] && pass "link-local only: the file is deleted" || fail "link-local only: the file is deleted"
reset_host
echo '8120: br-120    inet6 fe80::5054:ff:fe20:78/64 scope link \       valid_lft forever preferred_lft forever' >> "$D/addr"
echo '8120: br-120    inet6 2001:db8::78/64 scope global \       valid_lft forever preferred_lft forever' >> "$D/addr"
refused "link-local plus a global IPv6 address" kvm-net-bridge-remove "br-120 carries an address (2001:db8::78/64)" 120
expect_lacks "the link-local address is not named" "$OUT" "fe80::"
reset_host
run kvm-net-bridge-remove --preview 120
expect_eq "preview exits 0" 0 "$RC"
expect_has "preview names ifdown" "$OUT" "Would run: ifdown br-120"
expect_has "preview names the file" "$OUT" "would delete /etc/network/interfaces.d/120"
[ -f "$R/etc/network/interfaces.d/120" ] && ! mutated && pass "preview changed nothing" || fail "preview changed nothing"
: > "$STUB_LOG"
run kvm-net-bridge-remove 120
expect_eq "remove exits 0" 0 "$RC"
expect_has "remove says what it did" "$OUT" "bridge br-120 removed"
expect_eq "ifdown br-120 was run" 1 "$(grep -c '^ifdown br-120$' "$STUB_LOG")"
[ ! -e "$R/etc/network/interfaces.d/120" ] && pass "the file is deleted" || fail "the file is deleted"
expect_lacks "the devices are gone" "$(cat "$D/links")" "br-120"
[ -f "$R/etc/network/interfaces.d/80" ] && [ -f "$R/etc/network/interfaces" ] && pass "other files are untouched" || fail "other files are untouched"
run kvm-net-bridge-remove 120
expect_eq "removing again is not found (exit 4)" 4 "$RC"
# ifdown failure keeps the file
reset_host
touch "$D/ifdown.fail"
run kvm-net-bridge-remove 120
expect_eq "failed ifdown exits 1" 1 "$RC"
expect_has "failed ifdown says the file was kept" "$OUT" "the file was kept"
[ -f "$R/etc/network/interfaces.d/120" ] && pass "failed ifdown kept the file" || fail "failed ifdown kept the file"
# a bridge that is not up: file deleted, no ifdown
reset_host
grep -Ev '^(9|8)120: ' "$D/links" > "$D/links.new"; mv "$D/links.new" "$D/links"
: > "$STUB_LOG"
run kvm-net-bridge-remove 120
expect_eq "bridge not up: remove exits 0" 0 "$RC"
expect_eq "bridge not up: no ifdown" 0 "$(grep -c '^ifdown' "$STUB_LOG")"

# --- plain-token arguments -------------------------------------------------
heading "Plain-token arguments"
reset_host
for bad in 'a b' 'a/b' 'a;b' 'a$b' 'a`b' 'a*b' "a'b" 'a"b' 'a|b' 'a\\b' 'a(b'; do
    refused "guest with '$bad'" kvm-net-nic-attach "not a valid guest name" "$bad" br-120 52:54:00:00:12:09
    refused "bridge with '$bad'" kvm-net-nic-attach "not a valid interface name" router-01 "$bad" 52:54:00:00:12:09
    refused "trunk with '$bad'" kvm-net-bridge-add "not a valid interface name" 205 "$bad"
    refused "detach guest with '$bad'" kvm-net-nic-detach "not a valid guest name" "$bad" 52:54:00:00:80:01
    refused "mac with '$bad'" kvm-net-nic-detach "is not a MAC address" router-01 "52:54:00:00:80:$bad"
    refused "id with '$bad'" kvm-net-bridge-remove "VLAN id must be" "$bad"
done
if command -v python3 > /dev/null 2>&1; then
    # every sidecar pattern admits only the plain-token characters
    out="$(python3 -I - "$DIR" <<'PY'
import glob, json, re, sys
allowed = set("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.,:=@+-")
errs = []
for f in glob.glob(sys.argv[1] + "/*.schema.json"):
    props = json.load(open(f))["arguments"].get("properties", {})
    for name, d in props.items():
        pat = d.get("pattern")
        if not pat:
            if d.get("type") == "string": errs.append("%s: %s has no pattern" % (f, name))
            continue
        pe = pat[:-1] + r"\Z" if pat.endswith("$") else pat  # ECMA $ does not match before a newline
        for ch in "/ ;$`*'\"|\\(&<>\n\t":
            if re.search(pe, "a" + ch + "b") or re.search(pe, "a1" + ch):
                errs.append("%s: %s admits %r" % (f, name, ch))
print("; ".join(errs) if errs else "ok")
PY
)"
    expect_eq "sidecar patterns admit plain tokens only" ok "$out"
fi

# --- end to end -------------------------------------------------------------
heading "Add, attach, refuse, detach, remove"
reset_host
run kvm-net-bridge-add 201 eno1;                                     expect_eq "e2e: add br-201" 0 "$RC"
run kvm-net-nic-attach router-01 br-201 52:54:00:00:02:01;           expect_eq "e2e: attach a NIC" 0 "$RC"
run kvm-net-bridge-remove 201;                                       expect_eq "e2e: remove refused while the NIC is there" 3 "$RC"
expect_has "e2e: names the guest" "$OUT" "guest router-01"
[ -f "$R/etc/network/interfaces.d/201" ] && pass "e2e: file still there" || fail "e2e: file still there"
run kvm-net-nic-detach router-01 52:54:00:00:02:01;                  expect_eq "e2e: detach the NIC" 0 "$RC"
run kvm-net-bridge-remove 201;                                       expect_eq "e2e: remove br-201" 0 "$RC"
[ ! -e "$R/etc/network/interfaces.d/201" ] && pass "e2e: file gone" || fail "e2e: file gone"
run kvm-net-bridge-add 201 eno1;                                     expect_eq "e2e: the id can be added again" 0 "$RC"

# --- schema sidecars --------------------------------------------------------
heading "Schema sidecars"
if command -v python3 > /dev/null 2>&1; then
    for s in $SCRIPTS; do
        f="$DIR/$s.sh.schema.json"
        [ -f "$f" ] || { fail "$s.sh.schema.json exists"; continue; }
        out="$(python3 -I - "$f" "$DIR/$s.sh" <<'PY'
import json, re, sys
schema = json.load(open(sys.argv[1]))
script = open(sys.argv[2]).read()
errs = []
for k in ("version", "description", "read_only", "idempotent", "arguments", "argv"):
    if k not in schema: errs.append("missing " + k)
props = schema["arguments"].get("properties", {})
argv = schema["argv"]
used = [a["arg"] for a in argv if isinstance(a, dict)]
for p in props:
    if p not in used: errs.append("property %s not in argv" % p)
for u in used:
    if u not in props: errs.append("argv names unknown %s" % u)
for r in schema["arguments"].get("required", []):
    if r not in props: errs.append("required %s not a property" % r)
for a in argv:
    if isinstance(a, dict) and "flag" in a and a["flag"] not in script:
        errs.append("flag %s not in the script" % a["flag"])
    if isinstance(a, str) and a not in script:
        errs.append("literal %s not in the script" % a)
for p, d in props.items():
    if "pattern" in d: re.compile(d["pattern"])
    if not d.get("description"): errs.append("no description for " + p)
print("; ".join(errs) if errs else "ok")
PY
)"
        expect_eq "$s sidecar is consistent with the script" ok "$out"
    done
    # a call as ctrl-exec would build it from the sidecar runs the script
    reset_host
    run kvm-net-bridge-add --preview 201 eno1
    expect_eq "argv order of bridge-add (preview, vlan_id, trunk) is accepted" 0 "$RC"
    run kvm-net-nic-attach --preview router-01 br-120 52:54:00:00:12:01
    expect_eq "argv order of nic-attach (preview, guest, bridge, mac) is accepted" 0 "$RC"
    run kvm-net-nic-detach --preview router-01 52:54:00:00:80:01
    expect_eq "argv order of nic-detach (preview, guest, mac) is accepted" 0 "$RC"
    run kvm-net-bridge-remove --preview 120
    expect_eq "argv order of bridge-remove (preview, vlan_id) is accepted" 0 "$RC"
    run kvm-net-show show --text
    expect_eq "argv order of show (show, text) is accepted" 0 "$RC"
    run kvm-net-show show --json
    expect_eq "argv order of show (show, json) is accepted" 0 "$RC"
else
    skip "schema checks (python3 not installed)"
fi

# --- install.sh --------------------------------------------------------------
heading "install.sh"
if [ -f "$DIR/install.sh" ]; then
    I="$T/inst"
    inst() { OUT="$(KVMNET_INSTALL_ROOT="$I" KVMNET_ALLOW_NONROOT=1 sh "$DIR/install.sh" "$@" 2>&1)"; RC=$?; }
    mkdir -p "$I/etc/ctrl-exec-agent"
    echo '# allowlist' > "$I/etc/ctrl-exec-agent/scripts.conf"
    printf '[agent]\nexecutor_socket = /run/ctrl-exec-agent/executor.sock\n' > "$I/etc/ctrl-exec-agent/agent.conf"
    cp "$I/etc/ctrl-exec-agent/agent.conf" "$T/agent.conf.orig"
    inst --dry-run
    expect_eq "dry-run exits 0" 0 "$RC"
    [ ! -e "$I/opt" ] && pass "dry-run installs nothing" || fail "dry-run installs nothing"
    expect_eq "dry-run leaves scripts.conf alone" "# allowlist" "$(cat "$I/etc/ctrl-exec-agent/scripts.conf")"
    inst
    expect_eq "install exits 0" 0 "$RC"
    for s in $SCRIPTS; do
        [ -x "$I/opt/ctrl-exec-scripts/$s.sh" ] && cmp -s "$DIR/$s.sh" "$I/opt/ctrl-exec-scripts/$s.sh" && pass "installed $s.sh" || fail "installed $s.sh"
        expect_has "scripts.conf has $s" "$(cat "$I/etc/ctrl-exec-agent/scripts.conf")" "$s = /opt/ctrl-exec-scripts/$s.sh profile=kvm-host-network"
        sc="$I/opt/ctrl-exec-scripts/$s.sh.schema.json"
        [ -f "$sc" ] && [ ! -x "$sc" ] && cmp -s "$DIR/$s.sh.schema.json" "$sc" && pass "installed the sidecar $s.sh.schema.json beside the script, 644" || fail "installed the sidecar $s.sh.schema.json beside the script, 644"
        expect_eq "  its mode" 644 "$(stat -c %a "$sc" 2> /dev/null)"
    done
    expect_lacks "no scripts.conf entry for a sidecar" "$(cat "$I/etc/ctrl-exec-agent/scripts.conf")" "schema.json"
    cmp -s "$DIR/kvm-net-lib/kvm-net-lib.sh" "$I/opt/ctrl-exec-scripts/kvm-net-lib/kvm-net-lib.sh" && pass "installed the library" || fail "installed the library"
    expect_has "the profile snippet is printed" "$OUT" "[profile kvm-host-network]"
    expect_has "the snippet says no run_as" "$OUT" "no run_as"
    expect_has "the snippet has caps = CAP_NET_ADMIN" "$OUT" "  caps = CAP_NET_ADMIN"
    expect_has "the snippet keeps no_new_privileges" "$OUT" "  no_new_privileges = yes"
    expect_eq "agent.conf is never edited" "$(cat "$T/agent.conf.orig")" "$(cat "$I/etc/ctrl-exec-agent/agent.conf")"
    # an installed copy runs (library found next to it)
    OUT2="$(KVM_NET_ROOT="$R" bash "$I/opt/ctrl-exec-scripts/kvm-net-show.sh" show 2>&1)"
    expect_has "an installed script finds its library" "$OUT2" 'host: host-01'
    inst
    expect_eq "second install exits 0" 0 "$RC"
    expect_has "second install changes nothing" "$OUT" "done: 0 changed"
    # an existing entry is never changed
    echo 'kvm-net-show = /somewhere/else.sh' >> "$I/etc/ctrl-exec-agent/scripts.conf"
    sed -i '/^kvm-net-show = \/opt/d' "$I/etc/ctrl-exec-agent/scripts.conf"
    inst
    expect_has "an existing entry is reported, not changed" "$OUT" "scripts.conf has kvm-net-show = /somewhere/else.sh, left as is"
    # a modified installed script is replaced; agent.conf with a profile is not nagged
    echo '# local edit' >> "$I/opt/ctrl-exec-scripts/kvm-net-nic-attach.sh"
    printf '[profile kvm-host-network]\nno_new_privileges = yes\n' >> "$I/etc/ctrl-exec-agent/agent.conf"
    inst
    expect_has "a changed script is replaced" "$OUT" "replaced /opt/ctrl-exec-scripts/kvm-net-nic-attach.sh"
    echo '{}' > "$I/opt/ctrl-exec-scripts/kvm-net-show.sh.schema.json"
    inst
    expect_has "a changed sidecar is replaced" "$OUT" "replaced /opt/ctrl-exec-scripts/kvm-net-show.sh.schema.json"
    cmp -s "$DIR/kvm-net-show.sh.schema.json" "$I/opt/ctrl-exec-scripts/kvm-net-show.sh.schema.json" && pass "  with the plugin's" || fail "  with the plugin's"
    expect_has "  a current sidecar is left alone" "$OUT" "ok /opt/ctrl-exec-scripts/kvm-net-bridge-add.sh.schema.json is current"
    expect_has "a defined profile is recognised" "$OUT" "[profile kvm-host-network] defined"
    expect_has "a defined profile without caps is warned about" "$OUT" "has no caps = CAP_NET_ADMIN"
    sed -i 's/^no_new_privileges = yes$/caps = CAP_NET_ADMIN\nno_new_privileges = yes/' "$I/etc/ctrl-exec-agent/agent.conf"
    inst
    expect_lacks "a profile with caps is not warned about" "$OUT" "has no caps"
    # bridge-utils: without brctl ifup exits 0 and creates no bridge
    TP="$T/toolpath"; mkdir -p "$TP"
    for t in ip ifup ifdown virsh; do printf '#!/bin/sh\nexit 0\n' > "$TP/$t"; chmod +x "$TP/$t"; done
    OUT="$(KVMNET_TOOL_PATH="$TP" KVMNET_INSTALL_ROOT="$I" KVMNET_ALLOW_NONROOT=1 sh "$DIR/install.sh" --dry-run 2>&1)"; RC=$?
    expect_has "missing brctl is warned about" "$OUT" "brctl not found: install the Debian package bridge-utils (REQUIRED"
    printf '#!/bin/sh\nexit 0\n' > "$TP/brctl"; chmod +x "$TP/brctl"
    OUT="$(KVMNET_TOOL_PATH="$TP" KVMNET_INSTALL_ROOT="$I" KVMNET_ALLOW_NONROOT=1 sh "$DIR/install.sh" --dry-run 2>&1)"; RC=$?
    expect_has "brctl found" "$OUT" "ok brctl found"
    expect_lacks "no bridge-utils warning when brctl is there" "$OUT" "bridge-utils"
    # script_dirs that excludes the folder stops before changing anything
    I2="$T/inst2"; mkdir -p "$I2/etc/ctrl-exec-agent"
    echo '# allowlist' > "$I2/etc/ctrl-exec-agent/scripts.conf"
    printf '[agent]\nscript_dirs = /srv/scripts\n' > "$I2/etc/ctrl-exec-agent/agent.conf"
    OUT="$(KVMNET_INSTALL_ROOT="$I2" KVMNET_ALLOW_NONROOT=1 sh "$DIR/install.sh" 2>&1)"; RC=$?
    expect_eq "script_dirs mismatch exits 1" 1 "$RC"
    [ ! -e "$I2/opt" ] && pass "script_dirs mismatch installs nothing" || fail "script_dirs mismatch installs nothing"
    inst2() { OUT="$(KVMNET_INSTALL_ROOT="$I2" KVMNET_ALLOW_NONROOT=1 sh "$DIR/install.sh" "$@" 2>&1)"; RC=$?; }
    inst2 --script-dir /srv/scripts
    expect_eq "--script-dir under script_dirs installs" 0 "$RC"
    [ -x "$I2/srv/scripts/kvm-net-show.sh" ] && pass "installed under the chosen folder" || fail "installed under the chosen folder"
    # not a Debian ifupdown/libvirt host: warned
    expect_has "tool check is reported" "$OUT" "ifupdown"
    OUT="$(KVMNET_INSTALL_ROOT="$T/none" KVMNET_ALLOW_NONROOT=1 sh "$DIR/install.sh" 2>&1)"; RC=$?
    expect_eq "no scripts.conf fails" 1 "$RC"
    expect_has "no scripts.conf explained" "$OUT" "ctrl-exec agent not installed?"
else
    fail "install.sh exists"
fi

echo
echo "Results: $PASS passed, $FAIL failed, $SKIP skipped"
if [ "$FAIL" -eq 0 ]; then echo "VERDICT: PASS"; exit 0; fi
echo "VERDICT: FAIL"
exit 1
