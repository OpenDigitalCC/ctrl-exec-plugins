#!/bin/bash
# Test suite for the kvm-host-network plugin. Run: bash test/run.sh
#
# Runs the agent scripts and the libvirt hook against STUB ip, bridge, ifup,
# ifdown, virsh, logger and hostname on PATH and a temp /etc (KVM_NET_ROOT). Nothing real is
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
SCRIPTS="kvm-net-show kvm-net-bridge-add kvm-net-bridge-remove kvm-net-nic-attach kvm-net-nic-detach kvm-net-trunk-add kvm-net-trunk-remove kvm-net-vlan-add kvm-net-vlan-remove"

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
# del X` drops X from data/links; the link commands of a trunk bridge's file
# change data/links as the kernel would (a port that joins gets the bridge's
# default VLAN). A call that matches the regex in data/ip.fail fails.
cat > "$B/ip" <<'EOF'
#!/bin/bash
echo "ip $*" >> "$STUB_LOG"
L="$STUB_DATA/links"
if [ -f "$STUB_DATA/ip.fail" ] && [[ "$*" =~ $(cat "$STUB_DATA/ip.fail") ]]; then echo "RTNETLINK answers: Operation not permitted" >&2; exit 2; fi
has() { grep -Eq "^[0-9]+: $1[@:]" "$L" || { echo "Cannot find device \"$1\"" >&2; exit 1; }; }
case "$*" in
    "-o -d link show") cat "$STUB_DATA/links" ;;
    "-o addr show") cat "$STUB_DATA/addr" ;;
    "-o -4 route show") cat "$STUB_DATA/route4" ;;
    "-o -6 route show") cat "$STUB_DATA/route6" ;;
    "-o link show dev "*) has "$5"; grep -E "^[0-9]+: $5[@:]" "$L" ;;
    "link add name "*) grep -Eq "^[0-9]+: $4[@:]" "$L" && { echo "RTNETLINK answers: File exists" >&2; exit 2; }
        echo "300: $4: <BROADCAST,MULTICAST> mtu 1500 qdisc noop state DOWN mode DEFAULT\\    link/ether 52:54:00:20:99:99 brd ff:ff:ff:ff:ff:ff promiscuity 0 \\    bridge forward_delay 1500 vlan_filtering 0 vlan_protocol 802.1Q vlan_default_pvid 1 vlan_stats_enabled 0" >> "$L" ;;
    "link set dev "*" type bridge "*) has "$4"
        sed -i -E "/^[0-9]+: $4:/{s/vlan_filtering [01]/vlan_filtering $8/;s/vlan_default_pvid [0-9]+/vlan_default_pvid ${10}/}" "$L" ;;
    "link set dev "*" master "*) has "$4"; has "$6"
        sed -i -E "/^[0-9]+: $4[@:]/s/ state / master $6 state /" "$L"
        pv="$(grep -E "^[0-9]+: $6:" "$L" | grep -oE 'vlan_default_pvid [0-9]+' | cut -d' ' -f2)"
        [ "$pv" = 0 ] || echo "$4 $pv:PU" >> "$STUB_DATA/vlans" ;;
    "link set dev "*) has "$4" ;;
    "link del "*) x="$3"; [ "$x" = dev ] && x="$4"
        for port in $(grep -E " master $x " "$L" | cut -d' ' -f2 | tr -d :); do sed -i "/^$port /d" "$STUB_DATA/vlans"; done
        sed -i -E "/^[0-9]+: $x[@:]/d; s/ master $x / /" "$L" ;;
esac
exit 0
EOF
# bridge vlan: data/vlans holds "port token" lines (20, or 30:PU for the
# untagged id). data/bridge.fail: a regex of calls that fail; data/bridge.noop:
# add does nothing but returns 0.
cat > "$B/bridge" <<'EOF'
#!/bin/bash
echo "bridge $*" >> "$STUB_LOG"
V="$STUB_DATA/vlans"
if [ -f "$STUB_DATA/bridge.fail" ] && [[ "$*" =~ $(cat "$STUB_DATA/bridge.fail") ]]; then echo "RTNETLINK answers: Operation not permitted" >&2; exit 2; fi
[ "$1" = vlan ] && [ "$3" = dev ] || { echo "stub bridge: $*" >&2; exit 255; }
grep -Eq "^[0-9]+: $4[@:].* master " "$STUB_DATA/links" || { echo "Cannot find device \"$4\"" >&2; exit 1; }
case "$2" in
    show) echo "port              vlan-id  "
        awk -v d="$4" '$1 == d { split($2, a, ":"); f = a[2] == "PU" ? " PVID Egress Untagged" : ""; printf "%-18s%s%s\n", n++ ? "" : d, a[1], f }' "$V" ;;
    add) [ -f "$STUB_DATA/bridge.noop" ] && exit 0
        sed -i -E "/^$4 $6(:.*)?$/d" "$V"
        if [ "${7:-} ${8:-}" = "pvid untagged" ]; then echo "$4 $6:PU"; else echo "$4 $6"; fi >> "$V"
        sort -k1,1 -k2,2n -o "$V" "$V" ;;
    del) if [ "$6" = 1-4094 ]; then sed -i "/^$4 /d" "$V"; else sed -i -E "/^$4 $6(:.*)?$/d" "$V"; fi ;;
esac
exit 0
EOF
printf '#!/bin/sh\necho "logger $*" >> "$STUB_LOG"\n' > "$B/logger"
# ifup: refuses without the interfaces.d file (as ifupdown does for an
# unknown interface); fails on data/ifup.fail (data/ifup.half leaves the
# devices behind first); otherwise adds vlanN and br-N to data/links. A trunk
# bridge's file is run line by line, stopping at the first line that fails.
cat > "$B/ifup" <<'EOF'
#!/bin/bash
echo "ifup $*" >> "$STUB_LOG"
id="${1#br-}"
f="$STUB_ROOT/etc/network/interfaces.d/$1"
if [ -f "$f" ]; then
    while read -r when cmd; do
        case "$when" in pre-up|up) bash -c "$cmd" || exit 1 ;; esac
    done < "$f"
    exit 0
fi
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
[ -f "$STUB_DATA/ifdown.fail" ] && { echo "ifdown: oops" >&2; exit 1; }
f="$STUB_ROOT/etc/network/interfaces.d/$1"
if [ -f "$f" ]; then
    while read -r when cmd; do
        case "$when" in down|post-down) bash -c "$cmd" ;; esac
    done < "$f"
    exit 0
fi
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
            if [ "$live" = 1 ]; then
                n=9; while grep -q " vnet$n: " "$STUB_DATA/links"; do n=$((n + 1)); done
                echo " vnet$n       bridge   $src      virtio   $mac" >> "$V/live.$dom"
                echo "40$n: vnet$n: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue master $src state UNKNOWN mode DEFAULT\\    link/ether fe${mac:2} brd ff:ff:ff:ff:ff:ff promiscuity 1 \\    tun type tap" >> "$STUB_DATA/links"
            fi
        else
            for t in cfg live; do
                [ -f "$V/$t.$dom" ] || continue
                [ "$t" = live ] && [ -f "$STUB_DATA/virsh.pending" ] && continue   # guest never acknowledges the unplug
                if { [ "$t" = cfg ] && [ "$cfgf" = 1 ]; } || { [ "$t" = live ] && [ "$live" = 1 ]; }; then
                    if [ "$t" = live ]; then
                        dev="$(grep -i "$mac" "$V/live.$dom" | awk '{ print $1 }')"
                        sed -i "/ $dev: /d" "$STUB_DATA/links"; sed -i "/^$dev /d" "$STUB_DATA/vlans"
                    fi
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
    mkdir -p "$R/etc/network/interfaces.d" "$R/etc/libvirt/hooks/qemu.d" "$R/run" "$D/virsh"
    printf '#!/bin/sh\n' > "$R/etc/libvirt/hooks/qemu.d/kvm-host-network"
    chmod 755 "$R/etc/libvirt/hooks/qemu.d/kvm-host-network"
    : > "$D/vlans"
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
        lk 30 eno3 52:54:00:10:00:05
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
snapshot() { (cd "$R" && find . -type f ! -path './run/*' | sort | xargs sha256sum) ; cat "$D/links" "$D/vlans"; cat "$D"/virsh/cfg.* "$D"/virsh/live.*; }
# run SCRIPT ARGS...: OUT (stdout+stderr), RC
run() { local s="$1"; shift; OUT="$(bash "$DIR/$s.sh" "$@" 2>&1)"; RC=$?; }
mutated() { grep -Eq '^(ifup|ifdown) |^virsh .*(attach|detach)-interface|^ip link (add|del|set)|^bridge vlan (add|del)' "$STUB_LOG"; }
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
for l in kvm-net-lib/kvm-net-lib.sh kvm-net-lib/kvm-net-ports.sh hooks/kvm-host-network; do
    bash -n "$DIR/$l" && pass "$l parses (bash -n)" || fail "$l parses (bash -n)"
done
[ -x "$DIR/hooks/kvm-host-network" ] && pass "the hook is executable" || fail "the hook is executable"
if command -v shellcheck > /dev/null 2>&1; then
    # run from the plugin folder so the sourced library is found
    if (cd "$DIR" && shellcheck -x -s bash kvm-net-*.sh kvm-net-lib/*.sh hooks/kvm-host-network install.sh > "$T/sc" 2>&1); then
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

# --- trunk bridge ------------------------------------------------------------
# reset_trunk: the stubbed host with br-trunk on eno3 (tagged 10,20,30), made by
# the script itself; router-01 running and app-01 shut off.
M1=52:54:00:00:02:01
M2=52:54:00:00:02:02
PD="$R/etc/kvm-host-network/ports.d"
reset_trunk() {
    reset_host
    run kvm-net-trunk-add br-trunk eno3 10,20,30
    [ "$RC" = 0 ] || fail "set-up: trunk-add" "$OUT"
    : > "$STUB_LOG"
}
vl() { awk -v d="$1" '$1 == d { printf "%s%s", s, $2; s = " " } END { print "" }' "$D/vlans"; }
rec() { printf 'guest=%s\nbridge=%s\ntagged=%s\npvid=%s\n' "$2" "$3" "$4" "$5" > "$PD/$1"; }
drop_rec() { rm -f "${PD:?}/${1:?}"; }
drop_flag() { rm -f "${D:?}/${1:?}"; }
no_rec() { if [ -e "$PD/$2" ]; then fail "$1"; else pass "$1"; fi; }
# unchanged LABEL BEFORE: the host is as in the snapshot
unchanged() { if [ "$2" = "$(snapshot)" ]; then pass "$1"; else fail "$1" "$(diff <(echo "$2") <(snapshot) | head -n 5 | tr '\n' '|')"; fi; }
TRUNK_FILE='iface br-trunk inet manual
        pre-up ip link add name br-trunk type bridge || true
        pre-up ip link set dev br-trunk type bridge vlan_filtering 1 vlan_default_pvid 0 stp_state 0 forward_delay 0
        pre-up ip link set dev eno3 master br-trunk
        pre-up bridge vlan add dev eno3 vid 10
        pre-up bridge vlan add dev eno3 vid 20
        pre-up bridge vlan add dev eno3 vid 201
        pre-up ip link set dev eno3 up
        up ip link set dev br-trunk up
        down ip link set dev br-trunk down
        post-down ip link del dev br-trunk || true

auto br-trunk'

heading "kvm-net-trunk-add"
reset_host
before="$(snapshot)"
run kvm-net-trunk-add --preview br-trunk eno3 201,10,20
expect_eq "preview exits 0" 0 "$RC"
expect_has "preview prints the file" "$OUT" "$(sed -n 3p <<< "$TRUNK_FILE")"
expect_has "preview names the command" "$OUT" "would run: ifup br-trunk"
unchanged "preview changed nothing" "$before"
mutated && fail "preview ran nothing" || pass "preview ran nothing"
run kvm-net-trunk-add br-trunk eno3 201,10,20
expect_eq "add exits 0" 0 "$RC"
expect_has "add says what it did" "$OUT" "trunk bridge br-trunk added: /etc/network/interfaces.d/br-trunk, eno3 tagged 10,20,201, new ports carry nothing"
expect_eq "the file is the documented pattern, ids sorted" "$TRUNK_FILE" "$(cat "$R/etc/network/interfaces.d/br-trunk")"
expect_eq "file mode 644" 644 "$(stat -c %a "$R/etc/network/interfaces.d/br-trunk")"
expect_eq "the NIC carries exactly the ids, and no default VLAN" "10 20 201" "$(vl eno3)"
expect_eq "no stray temp file left" 0 "$(find "$R/etc/network/interfaces.d" -name '.*' | wc -l)"

reset_host
refused "NIC in a bridge already" kvm-net-trunk-add "eno2 is already a port of br0" br-trunk eno2 10
refused "NIC is a bridge" kvm-net-trunk-add "br0 is a bridge, not a NIC" br-trunk br0 10
refused "NIC is a VLAN device" kvm-net-trunk-add "vlan80 is a VLAN device" br-trunk vlan80 10
refused "NIC is lo" kvm-net-trunk-add "lo is not a network card" br-trunk lo 10
notfound "NIC does not exist" kvm-net-trunk-add "NIC nosuch0 does not exist" br-trunk nosuch0 10
refused "an id with a VLAN device on the NIC" kvm-net-trunk-add "VLAN 80 has the VLAN device vlan80 on eno1" br-trunk eno1 10,80
pattern_file 210 eno3 > "$R/etc/network/interfaces.d/210"
refused "an id whose VLAN device is in an ifupdown file, not up" kvm-net-trunk-add "VLAN 210 has the VLAN device vlan210 on eno3" br-trunk eno3 210
run kvm-net-trunk-add --preview br-trunk eno3 80
expect_eq "another NIC's VLAN device does not matter" 0 "$RC"
refused "the bridge name exists" kvm-net-trunk-add "device br0 already exists" br0 eno3 10
refused "a file of that name exists" kvm-net-trunk-add "/etc/network/interfaces.d/legacy already exists" legacy eno3 10
refused "a stanza of that name exists" kvm-net-trunk-add "already defines br-400" br-400 eno3 10
refused "bridge name with a dot" kvm-net-trunk-add "has a dot" br.1 eno3 10
for bad in 0 4095 010 10,,20 10, ,10 10-20 a '10 20' '10;id'; do
    refused "ids '$bad'" kvm-net-trunk-add "refused" br-trunk eno3 "$bad"
done
refused "an id twice" kvm-net-trunk-add "VLAN id 10 is in the list twice" br-trunk eno3 10,20,10
echo '30: eno3    inet6 fe80::1/64 scope link ' >> "$D/addr"
run kvm-net-trunk-add --preview br-trunk eno3 10
expect_eq "a link-local address does not count" 0 "$RC"
echo '30: eno3    inet 192.0.2.50/24 scope global eno3' >> "$D/addr"
refused "NIC with an address" kvm-net-trunk-add "eno3 carries an address (192.0.2.50/24)" br-trunk eno3 10
reset_host
echo 'default dev eno3 scope link' >> "$D/route4"
refused "NIC with the default route" kvm-net-trunk-add "the default route goes through eno3" br-trunk eno3 10
reset_host
chmod 644 "$R/etc/libvirt/hooks/qemu.d/kvm-host-network"
refused "libvirt hook not in place" kvm-net-trunk-add "/etc/libvirt/hooks/qemu.d/kvm-host-network is not installed" br-trunk eno3 10
# a failure at each step of ifup, and a result that is not as asked
for step in 'link add name br-trunk' 'vlan_filtering' 'master br-trunk' 'eno3 up' 'br-trunk up'; do
    reset_host; before="$(snapshot)"
    echo "$step" > "$D/ip.fail"
    run kvm-net-trunk-add br-trunk eno3 10,20
    expect_eq "ifup fails at '$step': exit 1" 1 "$RC"
    expect_has "  says so" "$OUT" "the file was removed again"
    unchanged "  the host is as it was" "$before"
done
reset_host; before="$(snapshot)"
echo 'vlan add dev eno3 vid 20' > "$D/bridge.fail"
run kvm-net-trunk-add br-trunk eno3 10,20
expect_eq "a VLAN cannot be added: exit 1" 1 "$RC"
unchanged "  the host is as it was" "$before"
reset_host; before="$(snapshot)"
touch "$D/bridge.noop"
run kvm-net-trunk-add br-trunk eno3 10,20
expect_eq "ifup is happy but the NIC has no VLANs: exit 1" 1 "$RC"
expect_has "  says what is wrong" "$OUT" "eno3 carries '', not '10 20'"
expect_has "  ifdown was run" "$(cat "$STUB_LOG")" "ifdown br-trunk"
unchanged "  the host is as it was" "$before"

heading "kvm-net-bridge-add beside a trunk bridge"
reset_trunk
refused "an id the trunk bridge carries on that NIC" kvm-net-bridge-add "trunk bridge br-trunk carries VLAN 20 on eno3" 20 eno3
echo 'eno3 77' >> "$D/vlans"
refused "an id only the running port carries" kvm-net-bridge-add "trunk bridge br-trunk carries VLAN 77 on eno3" 77 eno3
run kvm-net-bridge-add --preview 40 eno3
expect_eq "another id on that NIC is fine" 0 "$RC"
run kvm-net-bridge-add --preview 20 eno1
expect_eq "the same id on another NIC is fine" 0 "$RC"

heading "kvm-net-nic-attach on a trunk bridge"
reset_trunk
before="$(snapshot)"
run kvm-net-nic-attach --preview --tagged 10,20 --untagged 30 router-01 br-trunk $M1
expect_eq "preview exits 0" 0 "$RC"
expect_has "preview names the record" "$OUT" "would first write /etc/kvm-host-network/ports.d/$M1: tagged 10,20, untagged 30"
unchanged "preview changed nothing" "$before"
run kvm-net-nic-attach --tagged 20,10 --untagged 30 router-01 br-trunk $M1
expect_eq "attach exits 0" 0 "$RC"
expect_has "attach says what it did" "$OUT" "NIC $M1 added on br-trunk (virtio), running guest and saved definition; tagged 10,20, untagged 30, port vnet9 is set"
expect_eq "the running port has the VLANs" "10 20 30:PU" "$(vl vnet9)"
expect_eq "the record" "guest=router-01 bridge=br-trunk tagged=10,20 pvid=30" "$(grep -v '^#' "$PD/$M1" | tr '\n' ' ' | sed 's/ $//')"
expect_eq "the record is mode 644" 644 "$(stat -c %a "$PD/$M1")"
expect_lacks "no note when the trunk NIC carries them" "$OUT" "note:"
run kvm-net-nic-attach --untagged 10 app-01 br-trunk $M2
expect_eq "a shut-off guest: exit 0" 0 "$RC"
expect_has "a shut-off guest: set at the next start" "$OUT" "its VLANs are set at the guest's next start"
expect_has "a shut-off guest has its record" "$(cat "$PD/$M2")" "pvid=10"
run kvm-net-nic-attach --tagged 10,99 router-01 br-trunk 52:54:00:00:02:03
expect_eq "an id the trunk NIC lacks is allowed" 0 "$RC"
expect_has "  and noted" "$OUT" "note: the trunk NIC eno3 does not carry VLAN 99"
reset_trunk
refused "no VLAN options on a trunk bridge" kvm-net-nic-attach "br-trunk filters by VLAN" router-01 br-trunk $M1
refused "VLAN options on a plain bridge" kvm-net-nic-attach "br-120 is a plain bridge" --tagged 10 router-01 br-120 $M1
refused "one id tagged and untagged" kvm-net-nic-attach "VLAN 10 is given both tagged and untagged" --tagged 10,20 --untagged 10 router-01 br-trunk $M1
refused "a bad tagged list" kvm-net-nic-attach "not a comma-separated list" --tagged 10-20 router-01 br-trunk $M1
refused "a bad untagged id" kvm-net-nic-attach "VLAN id must be" --untagged 4095 router-01 br-trunk $M1
run kvm-net-nic-attach --tagged;  expect_eq "an option without its value exits 2" 2 "$RC"
run kvm-net-nic-attach --bogus router-01 br-trunk $M1; expect_eq "an unknown option exits 2" 2 "$RC"
chmod 644 "$R/etc/libvirt/hooks/qemu.d/kvm-host-network"
refused "libvirt hook not in place" kvm-net-nic-attach "is not installed" --tagged 10 router-01 br-trunk $M1
chmod 755 "$R/etc/libvirt/hooks/qemu.d/kvm-host-network"
sed -i 's/vlan_default_pvid 0/vlan_default_pvid 1/' "$D/links"
refused "a bridge that gives new ports a VLAN" kvm-net-nic-attach "gives every new port VLAN 1" --tagged 10 router-01 br-trunk $M1
# failure at each step
reset_trunk
mkdir -p "$R/etc/kvm-host-network"; echo x > "$PD"; before="$(snapshot)"
run kvm-net-nic-attach --tagged 10 router-01 br-trunk $M1
expect_eq "the record cannot be written: exit 1" 1 "$RC"
unchanged "  nothing changed" "$before"
mutated && fail "  nothing was run" || pass "  nothing was run"
reset_trunk; before="$(snapshot)"
touch "$D/virsh.fail"
run kvm-net-nic-attach --tagged 10 router-01 br-trunk $M1
expect_eq "virsh fails: exit 1" 1 "$RC"
expect_has "  says the record was taken back" "$OUT" "the VLAN record was taken back"
unchanged "  nothing changed" "$before"
drop_flag virsh.fail
echo 'vlan add dev vnet9 vid 20' > "$D/bridge.fail"
run kvm-net-nic-attach --tagged 10,20 router-01 br-trunk $M1
expect_eq "the port cannot be set: exit 1" 1 "$RC"
expect_has "  says all was undone" "$OUT" "the NIC was detached and the VLAN record taken back"
unchanged "  nothing changed" "$before"
touch "$D/virsh.pending"
run kvm-net-nic-attach --tagged 10,20 router-01 br-trunk $M1
expect_eq "  and the guest keeps the NIC: exit 1" 1 "$RC"
expect_has "  says the guest still has it" "$OUT" "but the guest still has the NIC (live definition), with no VLAN"
expect_eq "  its port is closed" "" "$(vl vnet9)"
no_rec "  no record is left" $M1

heading "kvm-net-vlan-add"
reset_trunk
run kvm-net-nic-attach --tagged 10 router-01 br-trunk $M1
run kvm-net-nic-attach --tagged 10 app-01 br-trunk $M2
before="$(snapshot)"
run kvm-net-vlan-add --preview br-trunk eno3 40
expect_eq "trunk NIC, preview: exit 0" 0 "$RC"
expect_has "  prints the command" "$OUT" "bridge vlan add dev eno3 vid 40"
run kvm-net-vlan-add --preview br-trunk $M1 20
expect_has "guest NIC, preview prints the record" "$OUT" "guest router-01, br-trunk, tagged 10,20"
unchanged "previews changed nothing" "$before"
run kvm-net-vlan-add br-trunk eno3 25
expect_eq "trunk NIC: exit 0" 0 "$RC"
expect_eq "  the running port" "10 20 25 30" "$(vl eno3)"
expect_eq "  the file, in order" "10 20 25 30" "$(grep -o ' vid [0-9]*' "$R/etc/network/interfaces.d/br-trunk" | cut -c6- | tr '\n' ' ' | sed 's/ $//')"
run kvm-net-vlan-add br-trunk ${M1^^} 20
expect_eq "guest NIC, tagged (MAC in any case): exit 0" 0 "$RC"
run kvm-net-vlan-add --untagged br-trunk $M1 30
expect_eq "guest NIC, untagged: exit 0" 0 "$RC"
expect_has "  says where" "$OUT" "running port vnet9 and its record (now tagged 10,20, untagged 30)"
expect_eq "  the running port" "10 20 30:PU" "$(vl vnet9)"
expect_has "  the record" "$(cat "$PD/$M1")" "pvid=30"
run kvm-net-vlan-add br-trunk $M2 20
expect_eq "shut-off guest: exit 0" 0 "$RC"
expect_has "  set at the next start" "$OUT" "set at the guest's next start"
expect_has "  the record" "$(cat "$PD/$M2")" "tagged=10,20"
run kvm-net-vlan-add br-trunk $M1 99
expect_has "an id the trunk NIC lacks is noted" "$OUT" "does not carry VLAN 99"
refused "a second untagged id" kvm-net-vlan-add "already has the untagged VLAN 30; a port has one at most" --untagged br-trunk $M1 40
refused "an id it carries, tagged" kvm-net-vlan-add "already carries VLAN 10, tagged" br-trunk $M1 10
refused "an id it carries, untagged" kvm-net-vlan-add "already carries VLAN 30, untagged" br-trunk $M1 30
refused "an id the trunk NIC carries" kvm-net-vlan-add "eno3 already carries VLAN 10" br-trunk eno3 10
refused "an untagged id on the trunk NIC" kvm-net-vlan-add "tagged VLANs only" --untagged br-trunk eno3 40
notfound "a NIC that is not the trunk NIC" kvm-net-vlan-add "eno1 is not the trunk NIC of br-trunk (that is eno3)" br-trunk eno1 40
notfound "a MAC no guest has there" kvm-net-vlan-add "no guest has a NIC with MAC 52:54:00:00:01:01 on br-trunk" br-trunk 52:54:00:00:01:01 40
notfound "no such bridge" kvm-net-vlan-add "bridge br-999 does not exist" br-999 eno3 40
refused "a plain bridge" kvm-net-vlan-add "br-120 is a plain bridge" br-120 eno3 40
refused "a bad id" kvm-net-vlan-add "VLAN id must be" br-trunk eno3 0
echo '50: vlan50@eno3: <UP> mtu 1500 state UP\    link/ether 52:54:00:10:00:05 \    vlan protocol 802.1Q id 50' >> "$D/links"
refused "an id with a VLAN device on the NIC" kvm-net-vlan-add "VLAN 50 has the VLAN device vlan50 on eno3" br-trunk eno3 50
echo 'junk' > "$PD/$M2"
refused "a malformed record" kvm-net-vlan-add "is not a valid record" br-trunk $M2 30
reset_trunk
run kvm-net-nic-attach --tagged 10 --untagged 20 router-01 br-trunk $M1
before="$(snapshot)"
echo 'vlan add dev (vnet9|eno3) vid 40' > "$D/bridge.fail"
run kvm-net-vlan-add br-trunk $M1 40
expect_eq "the guest port cannot be set: exit 1" 1 "$RC"
expect_has "  says both were put back" "$OUT" "the record and the port were put back"
unchanged "  nothing changed" "$before"
run kvm-net-vlan-add br-trunk eno3 40
expect_eq "the trunk NIC cannot be set: exit 1" 1 "$RC"
expect_has "  says the file was put back" "$OUT" "interfaces.d/br-trunk was put back"
unchanged "  nothing changed" "$before"
drop_flag bridge.fail
if [ "$(id -u)" != 0 ]; then
    chmod 555 "$PD" "$R/etc/network/interfaces.d"
    run kvm-net-vlan-add br-trunk $M1 40;  expect_eq "the record cannot be written: exit 1" 1 "$RC"
    run kvm-net-vlan-add br-trunk eno3 40; expect_eq "the file cannot be written: exit 1" 1 "$RC"
    chmod 755 "$PD" "$R/etc/network/interfaces.d"
    unchanged "  nothing changed" "$before"
fi
# a NIC defined on the bridge without the plugin can be given its VLANs
echo " -           bridge   br-trunk      virtio   $M2" >> "$D/virsh/cfg.app-01"
run kvm-net-vlan-add --untagged br-trunk $M2 10
expect_eq "a NIC without a record gets one" 0 "$RC"
expect_has "  for its guest" "$(cat "$PD/$M2")" "guest=app-01"

heading "kvm-net-vlan-remove"
reset_trunk
run kvm-net-nic-attach --tagged 10 --untagged 20 router-01 br-trunk $M1
run kvm-net-nic-attach --tagged 10 app-01 br-trunk $M2
before="$(snapshot)"
run kvm-net-vlan-remove --preview br-trunk eno3 30
expect_has "trunk NIC, preview prints the command" "$OUT" "bridge vlan del dev eno3 vid 30"
run kvm-net-vlan-remove --preview br-trunk $M1 10
expect_has "guest NIC, preview prints the record" "$OUT" "router-01, br-trunk, untagged 20"
unchanged "previews changed nothing" "$before"
refused "an id guest ports still use" kvm-net-vlan-remove "VLAN 10 is still used on br-trunk: guest router-01, MAC $M1; guest app-01, MAC $M2" br-trunk eno3 10
refused "an id used untagged" kvm-net-vlan-remove "guest router-01, MAC $M1" br-trunk eno3 20
echo 'vnet9 30' >> "$D/vlans"
refused "an id only the running port uses" kvm-net-vlan-remove "VLAN 30 is still used on br-trunk: guest router-01, MAC $M1" br-trunk eno3 30
sed -i '/^vnet9 30$/d' "$D/vlans"
echo '60: host30@br-trunk: <UP> mtu 1500 state UP\    link/ether 52:54:00:10:00:06 \    vlan protocol 802.1Q id 30' >> "$D/links"
echo '60: host30    inet 192.0.2.70/24 scope global host30' >> "$D/addr"
refused "the VLAN the host has an address on" kvm-net-vlan-remove "the host has an address on VLAN 30 (192.0.2.70/24 on host30)" br-trunk eno3 30
sed -i '/host30/d' "$D/links" "$D/addr"
run kvm-net-vlan-remove br-trunk eno3 30
expect_eq "trunk NIC: exit 0" 0 "$RC"
expect_eq "  the running port" "10 20" "$(vl eno3)"
expect_lacks "  the file" "$(cat "$R/etc/network/interfaces.d/br-trunk")" "vid 30"
notfound "an id the trunk NIC does not carry" kvm-net-vlan-remove "eno3 does not carry VLAN 30" br-trunk eno3 30
notfound "an untagged id asked for as tagged" kvm-net-vlan-remove "does not carry VLAN 20 tagged (it has tagged 10, untagged 20)" br-trunk $M1 20
notfound "a tagged id asked for as untagged" kvm-net-vlan-remove "does not carry VLAN 10 untagged" --untagged br-trunk $M1 10
notfound "a MAC without a record" kvm-net-vlan-remove "has no VLANs set on br-trunk" br-trunk 52:54:00:00:01:01 10
before="$(snapshot)"
echo 'vlan del dev (vnet9|eno3)' > "$D/bridge.fail"
run kvm-net-vlan-remove br-trunk $M1 10
expect_eq "the guest port cannot be changed: exit 1" 1 "$RC"
unchanged "  nothing changed" "$before"
drop_flag bridge.fail
run kvm-net-vlan-remove br-trunk $M1 10
expect_eq "guest NIC, tagged: exit 0" 0 "$RC"
expect_eq "  the running port" "20:PU" "$(vl vnet9)"
run kvm-net-vlan-remove --untagged br-trunk $M1 20
expect_eq "guest NIC, its last: exit 0" 0 "$RC"
expect_has "  says it has none" "$OUT" "now no VLAN"
expect_eq "  the port is closed" "" "$(vl vnet9)"
no_rec "  the record is gone" $M1
run kvm-net-vlan-remove br-trunk $M2 10
run kvm-net-vlan-remove br-trunk eno3 10
refused "the last id of the trunk NIC" kvm-net-vlan-remove "VLAN 20 is the last one on eno3" br-trunk eno3 20
run kvm-net-vlan-add br-trunk eno3 10
before="$(snapshot)"
echo 'vlan del dev eno3' > "$D/bridge.fail"
run kvm-net-vlan-remove br-trunk eno3 10
expect_eq "the trunk NIC cannot be changed: exit 1" 1 "$RC"
unchanged "  nothing changed" "$before"

heading "kvm-net-nic-detach on a trunk bridge"
reset_trunk
run kvm-net-nic-attach --tagged 10 router-01 br-trunk $M1
run kvm-net-nic-detach --preview router-01 $M1
expect_has "preview names the record" "$OUT" "would delete its VLAN record /etc/kvm-host-network/ports.d/$M1 (tagged 10)"
[ -f "$PD/$M1" ] && pass "preview kept it" || fail "preview kept it"
touch "$D/virsh.fail"
run kvm-net-nic-detach router-01 $M1
expect_eq "virsh fails: exit 1" 1 "$RC"
[ -f "$PD/$M1" ] && pass "  the record stays" || fail "  the record stays"
drop_flag virsh.fail
run kvm-net-nic-detach router-01 $M1
expect_eq "detach exits 0" 0 "$RC"
expect_has "  says the record went" "$OUT" "its VLAN record was deleted"
no_rec "  the record is gone" $M1
run kvm-net-nic-attach --tagged 10 router-01 br-trunk $M1
touch "$D/virsh.pending"
run kvm-net-nic-detach router-01 $M1
expect_eq "unplug pending: exit 5" 5 "$RC"
expect_has "  says the port is closed" "$OUT" "its VLAN record was deleted and its port vnet9 closed"
expect_eq "  it is" "" "$(vl vnet9)"
no_rec "  the record is gone" $M1

heading "kvm-net-trunk-remove"
reset_trunk
run kvm-net-nic-attach --tagged 10 router-01 br-trunk $M1
refused "a guest NIC on the bridge" kvm-net-trunk-remove "br-trunk still has a guest NIC: guest router-01, MAC $M1 (config and live, bridge br-trunk)" br-trunk
run kvm-net-nic-detach router-01 $M1
run kvm-net-nic-attach --tagged 10 app-01 br-trunk $M2
refused "a guest NIC in a saved definition only" kvm-net-trunk-remove "guest app-01, MAC $M2 (config" br-trunk
grep -v "$M2" "$D/virsh/cfg.app-01" > "$T/cfg"; cp "$T/cfg" "$D/virsh/cfg.app-01"
refused "a record whose guest NIC is gone" kvm-net-trunk-remove "VLAN records of guest NICs: guest app-01, MAC $M2 (tagged 10)" br-trunk
run kvm-net-vlan-remove br-trunk $M2 10
expect_eq "  kvm-net-vlan-remove clears it" 0 "$RC"
lk 70 tapy fe:54:00:99:99:98 '\    tun type tap' br-trunk >> "$D/links"
refused "another port" kvm-net-trunk-remove "br-trunk has a port other than eno3: tapy" br-trunk
sed -i '/ tapy:/d' "$D/links"
echo '60: host30@br-trunk: <UP> mtu 1500 state UP\    link/ether 52:54:00:10:00:06 \    vlan protocol 802.1Q id 30' >> "$D/links"
refused "a VLAN device on the bridge" kvm-net-trunk-remove "the VLAN device host30 is on br-trunk" br-trunk
sed -i '/ host30@/d' "$D/links"
echo '61: br-trunk    inet 192.0.2.71/24 scope global br-trunk' >> "$D/addr"
refused "an address on the bridge" kvm-net-trunk-remove "br-trunk carries an address (192.0.2.71/24)" br-trunk
sed -i '/br-trunk/d' "$D/addr"
cp "$R/etc/network/interfaces.d/br-trunk" "$T/tf"
echo '        post-up true' >> "$R/etc/network/interfaces.d/br-trunk"
refused "a file with another line" kvm-net-trunk-remove "is not in this plugin's pattern" br-trunk
sed 's/ vlan_default_pvid 0//' "$T/tf" > "$R/etc/network/interfaces.d/br-trunk"
refused "a file with a changed line" kvm-net-trunk-remove "is not in this plugin's pattern" br-trunk
cp "$T/tf" "$R/etc/network/interfaces.d/br-trunk"
refused "a VLAN bridge of kvm-net-bridge-add" kvm-net-trunk-remove "is not in this plugin's pattern" 120
notfound "no file" kvm-net-trunk-remove "does not exist: br0 was not made by" br0
before="$(snapshot)"
run kvm-net-trunk-remove --preview br-trunk
expect_eq "preview exits 0" 0 "$RC"
unchanged "preview changed nothing" "$before"
touch "$D/ifdown.fail"
run kvm-net-trunk-remove br-trunk
expect_eq "ifdown fails: exit 1" 1 "$RC"
unchanged "  the file was kept" "$before"
drop_flag ifdown.fail
run kvm-net-trunk-remove br-trunk
expect_eq "remove exits 0" 0 "$RC"
[ ! -e "$R/etc/network/interfaces.d/br-trunk" ] && pass "the file is deleted" || fail "the file is deleted"
expect_lacks "the bridge is gone and the NIC free" "$(cat "$D/links")" "br-trunk"

heading "The libvirt hook"
HK="$DIR/hooks/kvm-host-network"
# nic_xml MAC BRIDGE DEV, guest_xml NICS: as libvirt formats a running guest
nic_xml() { printf "    <interface type='bridge'>\n      <mac address='%s'/>\n      <source bridge='%s'/>\n      <target dev='%s'/>\n      <model type='virtio'/>\n      <alias name='net1'/>\n    </interface>\n" "$1" "$2" "$3"; }
guest_xml() { printf "<domain type='kvm' id='3'>\n  <name>router-01</name>\n  <devices>\n    <disk type='file' device='disk'>\n      <target dev='vda' bus='virtio'/>\n    </disk>\n%s\n  </devices>\n</domain>\n" "$1"; }
hook() { # XML GUEST OP
    : > "$STUB_LOG"
    OUT="$(printf '%s\n' "$1" | KVM_NET_PORTS_LIB="$DIR/kvm-net-lib/kvm-net-ports.sh" bash "$HK" "$2" "$3" begin - 2>&1)"; RC=$?
    grep -q '^virsh' "$STUB_LOG" && fail "the hook called virsh ($2 $3)"
    [ "$RC" = 0 ] && [ -z "$OUT" ] || fail "the hook exits 0 and prints nothing ($2 $3)" "rc $RC: $OUT"
}
reset_trunk
mkdir -p "$PD"
lk 81 vnet5 fe:54:00:00:02:01 '\    tun type tap' br-trunk >> "$D/links"
lk 82 vnet6 fe:54:00:00:02:02 '\    tun type tap' br-trunk >> "$D/links"
X1="$(guest_xml "$(nic_xml $M1 br-trunk vnet5)")"
rec $M1 router-01 br-trunk 10,20 30
hook "$X1" router-01 started
expect_eq "started: the port gets its VLANs" "10 20 30:PU" "$(vl vnet5)"
expect_lacks "  nothing is logged" "$(cat "$STUB_LOG")" "logger"
hook "$X1" router-01 reconnect
expect_eq "reconnect: still right" "10 20 30:PU" "$(vl vnet5)"
grep -q '^bridge vlan \(add\|del\)' "$STUB_LOG" && fail "  and not touched when already right" || pass "  and not touched when already right"
printf 'vnet5 1:PU\nvnet5 77\n' > "$D/vlans"
hook "$X1" router-01 reconnect
expect_eq "what should not be there goes" "10 20 30:PU" "$(vl vnet5)"
for op in prepare start stopped release migrate restore attach; do
    printf 'vnet5 77\n' > "$D/vlans"
    hook "$X1" router-01 $op
    expect_eq "operation $op: nothing done" 77 "$(vl vnet5)"
done
# quiet LABEL XML GUEST: no VLAN is set on either port
quiet() { : > "$D/vlans"; hook "$2" "$3" started; expect_eq "$1" "/" "$(vl vnet5)/$(vl vnet6)"; }
quiet "another guest's record is ignored" "$X1" app-01
expect_has "  and logged" "$(cat "$STUB_LOG")" "the record of NIC $M1 is for guest router-01"
quiet "a NIC with another MAC gets nothing" "$(guest_xml "$(nic_xml $M2 br-trunk vnet6)")" router-01
rec $M1 router-01 br-other 10 ''
quiet "a record for another bridge is ignored" "$X1" router-01
rec $M1 router-01 br-trunk 10 ''
quiet "a device that is not a port of the bridge is left alone" "$(guest_xml "$(nic_xml $M1 br-trunk vnet0)")" router-01
expect_has "  and logged" "$(cat "$STUB_LOG")" "vnet0 is not a port of br-trunk"
quiet "an interface outside <devices> is not a NIC" "${X1/  <devices>/  <metadata>}" router-01
quiet "a NIC without a target device" "$(grep -v vnet5 <<< "$X1")" router-01
quiet "no XML at all" "" router-01
for badrec in '$(touch '"$T"'/pwned)' 'guest=router-01' $'guest=router-01\nbridge=br-trunk\ntagged=10;20\npvid=' \
    $'guest=router-01\nbridge=br-trunk\ntagged=10\ntagged=20\npvid=' $'guest=router-01\nbridge=br-trunk\ntagged=4095\npvid=' \
    $'guest=router-01\nbridge=br-trunk\ntagged=10\npvid=10' $'guest=router-01\nbridge=br-trunk\ntagged=10\npvid=\nextra=1' ''; do
    printf '%s\n' "$badrec" > "$PD/$M1"
    n=$((${n:-0} + 1))
    quiet "malformed record $n is ignored" "$X1" router-01
    expect_has "  and logged" "$(cat "$STUB_LOG")" "is ignored"
done
[ ! -e "$T/pwned" ] && pass "a record is never run" || fail "a record is never run"
rec $M2 router-01 br-trunk 20 ''
drop_rec $M1; ln -s "$PD/$M2" "$PD/$M1"
quiet "a record that is a symlink is ignored" "$X1" router-01
drop_rec $M1
printf 'guest=router-01\nbridge=br-trunk\ntagged=oops\npvid=\n' > "$PD/$M1"
: > "$D/vlans"
hook "$(guest_xml "$(nic_xml $M1 br-trunk vnet5; nic_xml ${M2^^} br-trunk vnet6)")" router-01 started
expect_eq "one bad record does not stop the next NIC" "/20" "$(vl vnet5)/$(vl vnet6)"
rec $M1 router-01 br-trunk 10,20 ''
: > "$D/vlans"
echo 'vlan add dev vnet5 vid 20' > "$D/bridge.fail"
hook "$X1" router-01 started
expect_eq "a VLAN cannot be set: the port is closed" "" "$(vl vnet5)"
expect_has "  and it is logged" "$(cat "$STUB_LOG")" "its VLANs could not be set: bridge vlan add dev vnet5 vid 20"
expect_has "  as closed" "$(cat "$STUB_LOG")" "the port is closed"
echo . > "$D/bridge.fail"
hook "$X1" router-01 started
expect_has "bridge fails altogether: logged, exit 0" "$(cat "$STUB_LOG")" "could not be closed"
drop_flag bridge.fail
: > "$STUB_LOG"
printf '%s\n' "$X1" | KVM_NET_PORTS_LIB="$T/nolib" bash "$HK" router-01 started begin - > /dev/null 2>&1
expect_eq "no library: exit 0" 0 $?
expect_has "  and logged" "$(cat "$STUB_LOG")" "cannot be read"
expect_lacks "the hook has no call to virsh" "$(cat "$HK" "$DIR/kvm-net-lib/kvm-net-ports.sh" | grep -v '^#')" "virsh"

heading "kvm-net-show on a trunk bridge"
reset_trunk
run kvm-net-nic-attach --tagged 10 --untagged 20 router-01 br-trunk $M1
run kvm-net-nic-attach --tagged 10 app-01 br-trunk $M2
echo junk > "$PD/52:54:00:00:02:09"
run kvm-net-show show
expect_eq "show exits 0" 0 "$RC"
expect_has "filtering is shown" "$OUT" "br-trunk  members=eno3 vnet9  vlan-filtering=on  new-port-vlan=none"
expect_has "the trunk NIC's VLANs" "$OUT" "    eno3  tagged=10,20,30  untagged=-"
expect_has "the guest port's VLANs" "$OUT" "    vnet9  tagged=10  untagged=20  guest=router-01 mac=$M1"
expect_lacks "nothing differs" "$OUT" "DIFFERS"
expect_has "the record of a shut-off guest" "$OUT" "$M2  guest=app-01  bridge=br-trunk  tagged 10"
expect_has "a malformed record is named" "$OUT" "ports.d/52:54:00:00:02:09  IGNORED: "
sed -i 's/^vnet9 10$/vnet9 11/; s/^eno3 30$/eno3 31/' "$D/vlans"
run kvm-net-show show
expect_has "a guest port that differs is marked" "$OUT" "mac=$M1  DIFFERS: recorded tagged 10, untagged 20"
expect_has "a trunk NIC that differs is marked" "$OUT" "untagged=-  DIFFERS: recorded tagged 10,20,30"
if command -v python3 > /dev/null 2>&1; then
    run kvm-net-show show --json
    printf '%s' "$OUT" > "$T/show.json"
    expect_eq "JSON: filtering on and off" "True False" "$(py 'b={x["name"]:x for x in d["bridges"]}; print(b["br-trunk"]["vlan_filtering"], b["br0"]["vlan_filtering"])')"
    expect_eq "JSON: the port" "[11] 20 router-01 [10] True" "$(py 'p=[p for b in d["bridges"] if b["name"]=="br-trunk" for p in b["ports"] if p["name"]=="vnet9"][0]; print(p["tagged"], p["pvid"], p["guest"], p["recorded"]["tagged"], p["differs"])')"
    expect_eq "JSON: the records" "$M1 $M2 error" "$(py 'print(" ".join(r.get("mac","error") for r in d["vlan_records"]))')"
fi
drop_rec $M1
run kvm-net-show show
expect_has "a guest port with VLANs and no record is marked" "$OUT" "DIFFERS: nothing is recorded"

heading "Trunk bridge, end to end"
reset_host
run kvm-net-trunk-add br-trunk eno3 10,20;                           expect_eq "e2e: trunk-add" 0 "$RC"
run kvm-net-nic-attach --tagged 10 router-01 br-trunk $M1;           expect_eq "e2e: attach" 0 "$RC"
run kvm-net-vlan-add br-trunk $M1 20;                                expect_eq "e2e: add a VLAN" 0 "$RC"
sed -i '/^vnet9 /d' "$D/vlans"
hook "$(guest_xml "$(nic_xml $M1 br-trunk vnet9)")" router-01 started
expect_eq "e2e: the hook reads what the scripts wrote" "10 20" "$(vl vnet9)"
run kvm-net-nic-detach router-01 $M1;                                expect_eq "e2e: detach" 0 "$RC"
run kvm-net-trunk-remove br-trunk;                                   expect_eq "e2e: trunk-remove" 0 "$RC"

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
    reset_trunk
    run kvm-net-trunk-add --preview br-tr2 eno1 10,20
    expect_eq "argv order of trunk-add (preview, bridge, nic, vlan_ids) is accepted" 0 "$RC"
    run kvm-net-nic-attach --preview --tagged 10 --untagged 20 router-01 br-trunk 52:54:00:00:12:01
    expect_eq "argv order of nic-attach with tagged and untagged is accepted" 0 "$RC"
    run kvm-net-nic-attach --tagged 10 --untagged 20 router-01 br-trunk 52:54:00:00:12:01
    run kvm-net-vlan-add --preview br-trunk 52:54:00:00:12:01 30
    expect_eq "argv order of vlan-add (preview, bridge, port, vlan_id) is accepted" 0 "$RC"
    run kvm-net-vlan-remove --preview --untagged br-trunk 52:54:00:00:12:01 20
    expect_eq "argv order of vlan-remove (preview, untagged, bridge, port, vlan_id) is accepted" 0 "$RC"
    run kvm-net-nic-detach router-01 52:54:00:00:12:01
    run kvm-net-trunk-remove --preview br-trunk
    expect_eq "argv order of trunk-remove (preview, bridge) is accepted" 0 "$RC"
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
    cmp -s "$DIR/kvm-net-lib/kvm-net-ports.sh" "$I/opt/ctrl-exec-scripts/kvm-net-lib/kvm-net-ports.sh" && pass "installed the ports library" || fail "installed the ports library"
    # the libvirt hook: only where libvirt is, beside what is there
    expect_has "no libvirt: the hook is not installed, and that is said" "$OUT" "warn no /etc/libvirt"
    [ ! -e "$I/etc/libvirt" ] && pass "  nothing was made" || fail "  nothing was made"
    mkdir -p "$I/etc/libvirt/hooks"; echo '# the host own hook' > "$I/etc/libvirt/hooks/qemu"
    inst --dry-run
    [ ! -e "$I/etc/libvirt/hooks/qemu.d" ] && pass "the hook: dry-run installs nothing" || fail "the hook: dry-run installs nothing"
    inst
    H="$I/etc/libvirt/hooks/qemu.d/kvm-host-network"
    expect_eq "the hook is installed, 755" 755 "$(stat -c %a "$H" 2> /dev/null)"
    cmp -s "$DIR/hooks/kvm-host-network" "$H" && pass "  as shipped for the default folder" || fail "  as shipped for the default folder"
    expect_has "  a new hook: says libvirtd must be restarted" "$OUT" "restart it before using a trunk bridge"
    expect_eq "  an existing hooks/qemu is untouched" "# the host own hook" "$(cat "$I/etc/libvirt/hooks/qemu")"
    expect_lacks "  nothing restarts libvirtd" "$(grep -v '^ *warn ' "$DIR/install.sh")" "systemctl"
    expect_lacks "  no scripts.conf entry for it" "$(cat "$I/etc/ctrl-exec-agent/scripts.conf")" "qemu.d"
    echo '# old' >> "$H"
    inst
    expect_has "a changed hook is replaced" "$OUT" "replaced /etc/libvirt/hooks/qemu.d/kvm-host-network"
    expect_lacks "  no restart needed then" "$OUT" "restart it before"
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
    for t in ip bridge ifup ifdown virsh; do printf '#!/bin/sh\nexit 0\n' > "$TP/$t"; chmod +x "$TP/$t"; done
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
    mkdir -p "$I2/etc/libvirt"
    inst2 --script-dir /srv/scripts
    expect_eq "--script-dir under script_dirs installs" 0 "$RC"
    [ -x "$I2/srv/scripts/kvm-net-show.sh" ] && pass "installed under the chosen folder" || fail "installed under the chosen folder"
    expect_has "the hook looks for its library there" "$(cat "$I2/etc/libvirt/hooks/qemu.d/kvm-host-network")" "KP_LIB=/srv/scripts/kvm-net-lib/kvm-net-ports.sh"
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
