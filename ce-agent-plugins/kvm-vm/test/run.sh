#!/bin/bash
# Test suite for the kvm-vm plugin. Run: bash test/run.sh
#
# Runs the nine agent scripts against STUB virsh, ip and lspci on PATH and a
# fixture tree under KVM_VM_ROOT (/sys, /proc, /dev/disk/by-id, /dev/kvm,
# OVMF, the plugin's state and the console logs). Nothing real is touched:
# not this host's libvirt, disks or network. The virsh stub keeps its guests
# as XML files and normalises a definition the way libvirt does (memory in
# KiB, q35 as pc-q35-<version>, the implicit iTCO watchdog of q35, the
# marker's quotes), refuses a change on the read-only connection, and fails
# on request, so a test can read the result back.
#
# Covers each script's text and --json output, every refusal and not-found
# (each followed by a check that nothing changed), every preview (exit 10,
# nothing changed), repeats (NO CHANGE), the generated XML against a golden
# copy, plain-token handling (exit 2, nothing read), the record round trip
# and a damaged record, the rollbacks, the lock, the sidecars against the
# scripts, and install.sh in a temp root. The same on a real host: test/BENCH.md.
# Needs bash; python3 for the JSON and schema checks (skipped without it).
# No network, no root.
# shellcheck disable=SC2015,SC2016  # A && pass || fail is intended; literal $ in stub text
set -u
DIR="$(cd "$(dirname "$0")/.." && pwd)"
SCRIPTS="kvm-vm-host-info kvm-vm-list kvm-vm-console-log kvm-vm-host-devices kvm-vm-define kvm-vm-power kvm-vm-autostart kvm-vm-disk-change kvm-vm-device-change"

PASS=0 FAIL=0 SKIP=0
T="$(mktemp -d "${TMPDIR:-/tmp}/kvm-vm-test.XXXXXX")" || exit 2
cleanup() {
    chmod -R u+w "$T" 2> /dev/null
    [ -n "${KEEP_TMP:-}" ] && echo "kept: $T" >&2 || rm -rf "$T"
}
trap cleanup EXIT
trap 'exit 130' INT TERM

pass() { echo "  PASS  $1"; PASS=$((PASS + 1)); }
fail() { echo "  FAIL  $1${2:+ ($2)}"; FAIL=$((FAIL + 1)); }
skip() { echo "  SKIP  $1"; SKIP=$((SKIP + 1)); }
heading() { echo; echo "## $1"; echo; }
expect_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "want '$2', got '$3'"; fi; }
expect_has() { if grep -qF -- "$3" <<< "$2"; then pass "$1"; else fail "$1" "missing '$3' in: $(head -c 400 <<< "$2" | tr '\n' '|')"; fi; }
expect_lacks() { if grep -qF -- "$3" <<< "$2"; then fail "$1" "unexpected '$3'"; else pass "$1"; fi; }

echo "# Test report: kvm-vm (ce-agent-plugins)"
echo "Generated: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"

# --- stubs -----------------------------------------------------------------
B="$T/bin"
R="$T/root"
D="$T/data"
mkdir -p "$B"
export STUB_LOG="$T/stub.log" STUB_DATA="$D"
export KVM_VM_ROOT="$R" KVM_VM_TICK=0 KVM_VM_LOCK_WAIT=2

# virsh: [-r] -c URI CMD ... Guests in data/virsh/<name>.{xml,state,auto,msave}
# (live.xml while running). data/fail.<cmd> makes that command fail;
# data/shutdown.ignore makes the guest ignore an ACPI shutdown.
cat > "$B/virsh" <<'EOF'
#!/bin/bash
echo "virsh $*" >> "$STUB_LOG"
V="$STUB_DATA/virsh"
ro=0
[ "$1" = -r ] && { ro=1; shift; }
[ "$1" = -c ] && shift 2
cmd="$1"; shift
case "$cmd" in
    define|undefine|start|shutdown|destroy|reboot|autostart|metadata)
        [ "$ro" = 0 ] || { echo "error: operation forbidden: read only access prevents $cmd" >&2; exit 1; }
        [ -f "$STUB_DATA/fail.$cmd" ] && { echo "error: $cmd failed (stub)" >&2; exit 1; } ;;
esac
need() { [ -f "$V/$1.xml" ] || { echo "error: failed to get domain '$1'" >&2; exit 1; }; }
case "$cmd" in
    list) for f in "$V"/*.xml; do [ -e "$f" ] || continue; n="${f##*/}"; n="${n%.xml}"; case "$n" in *.live) continue ;; esac; echo "$n"; done; echo ;;
    dominfo) need "$1"
        echo "Id:             -"
        echo "Name:           $1"
        echo "State:          $(cat "$V/$1.state")"
        a=disable; [ "$(cat "$V/$1.auto")" = on ] && a=enable
        echo "Autostart:      $a"
        echo "Managed save:   $(cat "$V/$1.msave")" ;;
    domstate) if [ "$1" = --reason ]; then shift; need "$1"; echo "$(cat "$V/$1.state") (stub reason)"; else need "$1"; cat "$V/$1.state"; fi; echo ;;
    dumpxml) inactive=0; [ "$1" = --inactive ] && { inactive=1; shift; }; need "$1"
        if [ "$inactive" = 0 ] && [ -f "$V/$1.live.xml" ]; then cat "$V/$1.live.xml"; else cat "$V/$1.xml"; fi ;;
    define)
        f="$1"
        n="$(sed -n 's:.*<name>\(.*\)</name>.*:\1:p' "$f" | head -n 1)"
        sed -e "s/machine='q35'/machine='pc-q35-10.0'/" -e "s/machine='pc'/machine='pc-i440fx-10.0'/" \
            -e "s/<vcpu>/<vcpu placement='static'>/" \
            -e "/kv:record/ s/'/\"/g" "$f" > "$V/$n.xml.new"
        awk '/<memory unit=.MiB.>/ { match($0, />[0-9]+</); v = substr($0, RSTART + 1, RLENGTH - 2); sub(/>[0-9]+</, ">" v * 1024 "<"); sub(/MiB/, "KiB") } { print }' "$V/$n.xml.new" > "$V/$n.xml.new2"
        if grep -q "pc-q35" "$V/$n.xml.new2" && ! grep -q "<watchdog model='itco'" "$V/$n.xml.new2"; then
            sed -i "s:  </devices>:    <watchdog model='itco' action='reset'/>\n  </devices>:" "$V/$n.xml.new2"
        fi
        mv "$V/$n.xml.new2" "$V/$n.xml"; rm -f "$V/$n.xml.new"
        [ -f "$V/$n.state" ] || echo "shut off" > "$V/$n.state"
        [ -f "$V/$n.auto" ] || echo off > "$V/$n.auto"
        [ -f "$V/$n.msave" ] || echo no > "$V/$n.msave"
        echo "Domain '$n' defined from $f" ;;
    undefine) [ "$1" = --nvram ] && shift; need "$1"; rm -f "$V/$1.xml" "$V/$1.live.xml" "$V/$1.state" "$V/$1.auto" "$V/$1.msave"; echo "Domain '$1' has been undefined" ;;
    start) need "$1"; echo running > "$V/$1.state"; cp "$V/$1.xml" "$V/$1.live.xml"; echo "Domain '$1' started" ;;
    shutdown) need "$1"; [ -f "$STUB_DATA/shutdown.ignore" ] || { echo "shut off" > "$V/$1.state"; rm -f "$V/$1.live.xml"; }; echo "Domain '$1' is being shutdown" ;;
    destroy) need "$1"; echo "shut off" > "$V/$1.state"; rm -f "$V/$1.live.xml"; echo "Domain '$1' destroyed" ;;
    reboot) need "$1"; echo "Domain '$1' is being rebooted" ;;
    autostart) v=on; [ "$1" = --disable ] && { v=off; shift; }; need "$1"; echo "$v" > "$V/$1.auto"; echo "Domain '$1' autostart set" ;;
    metadata) dom=''; set_=''
        while [ $# -gt 0 ]; do case "$1" in --domain) dom="$2"; shift ;; --set) set_="$2"; shift ;; esac; shift; done
        need "$dom"
        sha="$(sed -n "s/.*sha256='\([0-9a-f]*\)'.*/\1/p" <<< "$set_")"
        sed -i "/kv:record/ s/sha256=\"[0-9a-f]*\"/sha256=\"$sha\"/" "$V/$dom.xml" ;;
    version) printf 'Compiled against library: libvirt 11.3.0\nUsing library: libvirt 11.3.0\nUsing API: QEMU 11.3.0\nRunning hypervisor: QEMU 10.0.2\n'
        [ -f "$STUB_DATA/fail.version" ] && exit 1 ;;
    pool-info) [ "$1" = default ] || { echo "error: failed to get pool '$1'" >&2; exit 1; }
        printf 'Name:           default\nState:          running\nCapacity:       100.00 GiB\nAvailable:      80.00 GiB\n' ;;
    pool-dumpxml) [ "$1" = default ] || exit 1
        printf "<pool type='dir'>\n  <name>default</name>\n  <target>\n    <path>/var/lib/libvirt/images</path>\n  </target>\n</pool>\n" ;;
    *) echo "virsh stub: unknown command $cmd" >&2; exit 1 ;;
esac
exit 0
EOF
cat > "$B/ip" <<'EOF'
#!/bin/bash
echo "ip $*" >> "$STUB_LOG"
case "$*" in
    "-o addr show") cat "$STUB_DATA/addr" ;;
    "-o link show") cat "$STUB_DATA/link" ;;
    "-o -4 route show default") cat "$STUB_DATA/route4" ;;
    "-o -6 route show default") cat "$STUB_DATA/route6" ;;
    *) echo "ip stub: $*" >&2; exit 1 ;;
esac
EOF
cat > "$B/lspci" <<'EOF'
#!/bin/bash
echo "lspci $*" >> "$STUB_LOG"
[ "$*" = "-mm -D" ] && cat "$STUB_DATA/lspci"
EOF
chmod +x "$B"/*
export PATH="$B:$PATH"

# --- the fixture host --------------------------------------------------------
# mkblk NAME MAJ:MIN PATH [partition]: a block device under sys/devices/PATH
mkblk() {
    mkdir -p "$R/sys/devices/$3"
    echo "$2" > "$R/sys/devices/$3/dev"
    mkdir -p "$R/sys/devices/$3/holders" "$R/sys/devices/$3/slaves"
    [ "${4:-}" = partition ] && echo 1 > "$R/sys/devices/$3/partition"
    ln -s "../../devices/$3" "$R/sys/class/block/$1"
    : > "$R/dev/$1"   # stands for the device node, so the by-id links resolve
}
holder() { ln -s "../../$2" "$R/sys/class/block/$1/holders/$2"; ln -s "../../$1" "$R/sys/class/block/$2/slaves/$1"; }
# mkpci ADDR CLASS VENDOR DEVICE DRIVER GROUP [boot_vga]
mkpci() {
    local d="$R/sys/devices/pci0000:00/$1"
    mkdir -p "$d"
    echo "$2" > "$d/class"; echo "0x$3" > "$d/vendor"; echo "0x$4" > "$d/device"
    [ -n "$5" ] && ln -s "../../../bus/pci/drivers/$5" "$d/driver"
    mkdir -p "$R/sys/kernel/iommu_groups/$6/devices" "$R/sys/bus/pci/drivers"
    ln -s "../../../kernel/iommu_groups/$6" "$d/iommu_group"
    ln -s "../../../../devices/pci0000:00/$1" "$R/sys/kernel/iommu_groups/$6/devices/$1"
    ln -s "../../../devices/pci0000:00/$1" "$R/sys/bus/pci/devices/$1"
    [ -n "${7:-}" ] && echo "$7" > "$d/boot_vga"
    return 0
}
# mknet NAME [PCI]: an interface; mtu 1500
mknet() {
    mkdir -p "$R/sys/class/net/$1"
    echo 1500 > "$R/sys/class/net/$1/mtu"
    [ -n "${2:-}" ] && ln -s "../../../devices/pci0000:00/$2" "$R/sys/class/net/$1/device"
    return 0
}
guest02_xml() {
    cat <<'XML'
<domain type='kvm'>
  <name>guest-02</name>
  <uuid>00000000-0000-4000-8000-000000000002</uuid>
  <memory unit='KiB'>1048576</memory>
  <vcpu placement='static'>1</vcpu>
  <os>
    <type arch='x86_64' machine='pc-q35-10.0'>hvm</type>
  </os>
  <devices>
    <disk type='block' device='disk'>
      <driver name='qemu' type='raw'/>
      <source dev='/dev/sdc'/>
      <target dev='vda' bus='virtio'/>
    </disk>
    <interface type='bridge'>
      <mac address='52:54:00:00:02:01'/>
      <source bridge='br-lan'/>
      <model type='virtio'/>
    </interface>
    <hostdev mode='subsystem' type='pci' managed='yes'>
      <source>
        <address domain='0x0000' bus='0x0b' slot='0x00' function='0x0'/>
      </source>
      <address type='pci' domain='0x0000' bus='0x07' slot='0x00' function='0x0'/>
    </hostdev>
    <serial type='pty'>
      <target port='0'/>
    </serial>
    <watchdog model='itco' action='reset'/>
  </devices>
</domain>
XML
}
reset_host() {
    chmod -R u+w "$R" "$D" 2> /dev/null
    rm -rf "$R" "$D"
    mkdir -p "$R/sys/class/block" "$R/sys/class/net" "$R/sys/bus/pci/devices" "$R/sys/kernel/iommu_groups" \
        "$R/proc/self" "$R/proc/sys/kernel/random" "$R/dev/disk/by-id" "$R/dev/mapper" "$R/usr/share/OVMF" \
        "$R/etc/ctrl-exec-kvm-vm" "$R/var/log/libvirt/qemu" "$D/virsh"
    # the plugin's state as install.sh leaves it
    mkdir -p -m 755 "$R/var/lib/ctrl-exec-kvm-vm/records"
    mkdir -p -m 700 "$R/var/lib/ctrl-exec-kvm-vm/tmp"
    : > "$R/var/lib/ctrl-exec-kvm-vm/lock"
    : > "$STUB_LOG"
    # CPU, memory, kernel
    for i in 0 1 2 3; do
        printf 'processor\t: %s\nmodel name\t: Example CPU @ 3.00GHz\nphysical id\t: 0\ncpu cores\t: 4\nflags\t\t: fpu vmx sse2 lm\n\n' "$i"
    done > "$R/proc/cpuinfo"
    printf 'MemTotal:       16384000 kB\nMemFree:         4096000 kB\nMemAvailable:    8192000 kB\n' > "$R/proc/meminfo"
    echo host-01 > "$R/proc/sys/kernel/hostname"
    echo 6.12.0-example > "$R/proc/sys/kernel/osrelease"
    echo 6f1c2d3e-0000-4000-8000-000000000001 > "$R/proc/sys/kernel/random/uuid"
    : > "$R/dev/kvm"
    : > "$R/usr/share/OVMF/OVMF_CODE_4M.fd"
    : > "$R/usr/share/OVMF/OVMF_VARS_4M.fd"
    mkdir -p "$R/sys/module/vfio_pci" "$R/sys/module/kvm_intel/parameters" "$R/sys/devices/system/node/node0" \
        "$R/sys/kernel/mm/hugepages/hugepages-2048kB"
    echo N > "$R/sys/module/kvm_intel/parameters/nested"
    echo 0-3 > "$R/sys/devices/system/node/node0/cpulist"
    echo "Node 0 MemTotal:       16384000 kB" > "$R/sys/devices/system/node/node0/meminfo"
    echo 0 > "$R/sys/kernel/mm/hugepages/hugepages-2048kB/nr_hugepages"
    echo 0 > "$R/sys/kernel/mm/hugepages/hugepages-2048kB/free_hugepages"
    # PCI functions and IOMMU groups
    mkpci 0000:00:00.0 0x060000 8086 0001 '' 0
    mkpci 0000:00:01.0 0x060400 8086 0002 pcieport 1
    mkpci 0000:00:01.1 0x060400 8086 0002 pcieport 2
    mkpci 0000:00:1f.2 0x010601 8086 0003 ahci 5
    mkpci 0000:00:1d.0 0x060400 8086 0004 pcieport 14
    mkpci 0000:01:00.0 0x010802 144d 0010 nvme 6
    mkpci 0000:05:00.0 0x010802 144d 0010 nvme 7
    mkpci 0000:02:00.0 0x020000 8086 1521 igb 8
    mkpci 0000:02:00.1 0x020000 8086 1521 igb 8
    mkpci 0000:03:00.0 0x020000 8086 10fb ixgbe 9
    mkpci 0000:03:00.1 0x020000 8086 10fb ixgbe 9
    mkpci 0000:06:00.0 0x010700 1000 0097 mpt3sas 10
    mkpci 0000:07:00.0 0x020000 8086 10d3 e1000e 11
    mkpci 0000:08:00.0 0x030000 10de 1b80 vfio-pci 12
    mkpci 0000:08:00.1 0x040300 10de 10f0 snd_hda_intel 12
    mkpci 0000:09:00.0 0x030000 8086 3e92 i915 13 1
    mkpci 0000:0a:00.0 0x020000 8086 1533 vfio-pci 14
    mkpci 0000:0b:00.0 0x020000 8086 1533 vfio-pci 15
    mkpci 0000:0c:00.0 0x020000 8086 1533 vfio-pci 16
    {
        echo '0000:02:00.0 "Ethernet controller" "Example Vendor" "Example 1G NIC" -r01 "" ""'
        echo '0000:08:00.0 "VGA compatible controller" "Example Vendor" "Example GPU" -ra1 "" ""'
    } > "$D/lspci"
    # block devices: root on md0 over two NVMe disks, the EFI partition, swap,
    # /srv on LVM (dm-0) on a SATA disk, btrfs on a disk (major 0), a disk
    # held by dm-1 (not mounted), free disks, a free partition
    local nv0=pci0000:00/0000:01:00.0/nvme/nvme0/nvme0n1 nv1=pci0000:00/0000:05:00.0/nvme/nvme1/nvme1n1
    local sata=pci0000:00/0000:00:1f.2 sas=pci0000:00/0000:06:00.0/host2
    mkblk nvme0n1 259:0 "$nv0"
    mkblk nvme0n1p1 259:1 "$nv0/nvme0n1p1" partition
    mkblk nvme0n1p2 259:2 "$nv0/nvme0n1p2" partition
    mkblk nvme1n1 259:3 "$nv1"
    mkblk nvme1n1p1 259:4 "$nv1/nvme1n1p1" partition
    mkblk nvme1n1p2 259:5 "$nv1/nvme1n1p2" partition
    mkblk md0 9:0 virtual/block/md0
    holder nvme0n1p2 md0
    holder nvme1n1p2 md0
    mkblk sda 8:0 "$sata/ata1/host0/target0:0:0/0:0:0:0/block/sda"
    mkblk sda1 8:1 "$sata/ata1/host0/target0:0:0/0:0:0:0/block/sda/sda1" partition
    mkblk dm-0 253:0 virtual/block/dm-0
    mkdir -p "$R/sys/devices/virtual/block/dm-0/dm"; echo vg0-srv > "$R/sys/devices/virtual/block/dm-0/dm/name"
    holder sda1 dm-0
    mkblk sdb 8:16 "$sata/ata2/host1/target1:0:0/1:0:0:0/block/sdb"
    mkblk sdc 8:32 "$sas/target2:0:0/2:0:0:0/block/sdc"
    mkblk sdd 8:48 "$sas/target2:0:1/2:0:1:0/block/sdd"
    mkblk sdd1 8:49 "$sas/target2:0:1/2:0:1:0/block/sdd/sdd1" partition
    mkblk sde 8:64 "$sas/target2:0:2/2:0:2:0/block/sde"
    mkblk dm-1 253:1 virtual/block/dm-1
    holder sde dm-1
    mkblk sdf 8:80 "$sata/ata3/host3/target3:0:0/3:0:0:0/block/sdf"
    mkblk sdg 8:96 "$sata/ata4/host4/target4:0:0/4:0:0:0/block/sdg"
    mkblk sdh 8:112 "$sata/ata5/host5/target5:0:0/5:0:0:0/block/sdh"
    ln -s ../dm-0 "$R/dev/mapper/vg0-srv"
    for l in nvme-EXAMPLE_SSD_1:nvme0n1 nvme-EXAMPLE_SSD_1-part1:nvme0n1p1 nvme-EXAMPLE_SSD_2:nvme1n1 \
        ata-EXAMPLE_HDD_SYS:sda dm-name-vg0-srv:dm-0 md-name-host-01:0:md0 ata-EXAMPLE_HDD_1:sdb \
        wwn-0x5000000000000001:sdb ata-EXAMPLE_HDD_2:sdc ata-EXAMPLE_HDD_3:sdd ata-EXAMPLE_HDD_3-part1:sdd1 \
        ata-EXAMPLE_HDD_4:sde ata-EXAMPLE_HDD_5:sdf ata-EXAMPLE_HDD_6:sdg ata-EXAMPLE_HDD_7:sdh; do
        ln -s "../../${l##*:}" "$R/dev/disk/by-id/${l%:*}"
    done
    cat > "$R/proc/self/mountinfo" <<'EOF'
21 1 9:0 / / rw,relatime shared:1 - ext4 /dev/md0 rw
22 21 259:1 / /boot/efi rw,relatime shared:2 - vfat /dev/nvme0n1p1 rw
23 21 253:0 / /srv rw,relatime shared:3 - ext4 /dev/mapper/vg0-srv rw
24 21 0:22 / /proc rw,nosuid shared:4 - proc proc rw
25 21 0:40 / /mnt/data rw,relatime shared:5 - btrfs /dev/sdh rw
EOF
    printf 'Filename\t\t\t\tType\t\tSize\t\tUsed\t\tPriority\n/dev/nvme1n1p1                          partition\t1048572\t\t0\t\t-2\n' > "$R/proc/swaps"
    # network: br0 (address, default route) over eno1; bond0.10 (address) on
    # bond0 over enp3s0f0/enp3s0f1; free eno2 (in eno1's IOMMU group) and
    # enp7s0; guest bridges br-lan (1500) and br-test (1450); dummy0
    mknet lo; mknet eno1 0000:02:00.0; mknet eno2 0000:02:00.1; mknet enp3s0f0 0000:03:00.0
    mknet enp3s0f1 0000:03:00.1; mknet enp7s0 0000:07:00.0; mknet bond0; mknet bond0.10
    mknet br0; mknet br-lan; mknet br-test; mknet dummy0
    mkdir -p "$R/sys/class/net/br0/bridge" "$R/sys/class/net/br0/brif" "$R/sys/class/net/br-lan/bridge" "$R/sys/class/net/br-test/bridge"
    ln -s ../../eno1 "$R/sys/class/net/br0/brif/eno1"
    echo 1450 > "$R/sys/class/net/br-test/mtu"
    ln -s ../enp3s0f0 "$R/sys/class/net/bond0/lower_enp3s0f0"
    ln -s ../enp3s0f1 "$R/sys/class/net/bond0/lower_enp3s0f1"
    ln -s ../bond0 "$R/sys/class/net/bond0.10/lower_bond0"
    {
        echo '1: lo    inet 127.0.0.1/8 scope host lo\       valid_lft forever preferred_lft forever'
        echo '7: br0    inet 192.0.2.10/24 brd 192.0.2.255 scope global br0\       valid_lft forever preferred_lft forever'
        echo '7: br0    inet6 fe80::5054:ff:feaa:1/64 scope link \       valid_lft forever preferred_lft forever'
        echo '9: bond0.10    inet 198.51.100.5/24 brd 198.51.100.255 scope global bond0.10\       valid_lft forever preferred_lft forever'
        echo '10: br-lan    inet6 fe80::5054:ff:feaa:10/64 scope link \       valid_lft forever preferred_lft forever'
    } > "$D/addr"
    lk() { echo "$1: $2: <BROADCAST,MULTICAST,UP,LOWER_UP> mtu 1500 qdisc noqueue state UP mode DEFAULT group default qlen 1000\\    link/ether $3 brd ff:ff:ff:ff:ff:ff"; }
    {
        echo '1: lo: <LOOPBACK,UP,LOWER_UP> mtu 65536 qdisc noqueue state UNKNOWN mode DEFAULT group default qlen 1000\    link/loopback 00:00:00:00:00:00 brd 00:00:00:00:00:00'
        lk 2 eno1 52:54:00:aa:00:01; lk 3 eno2 52:54:00:aa:00:02; lk 4 enp3s0f0 52:54:00:aa:00:03
        lk 5 enp3s0f1 52:54:00:aa:00:03; lk 6 enp7s0 52:54:00:aa:00:07; lk 7 br0 52:54:00:aa:00:01
        lk 8 bond0 52:54:00:aa:00:03; lk 9 bond0.10@bond0 52:54:00:aa:00:03; lk 10 br-lan 52:54:00:aa:00:10
        lk 11 br-test 52:54:00:aa:00:11; lk 12 dummy0 52:54:00:aa:00:12
    } > "$D/link"
    echo 'default via 192.0.2.1 dev br0 proto static' > "$D/route4"
    : > "$D/route6"
    # guests: guest-02 (made by hand, running), guest-03 (by hand, shut off)
    guest02_xml > "$D/virsh/guest-02.xml"
    cp "$D/virsh/guest-02.xml" "$D/virsh/guest-02.live.xml"
    echo running > "$D/virsh/guest-02.state"; echo on > "$D/virsh/guest-02.auto"; echo no > "$D/virsh/guest-02.msave"
    guest02_xml | sed -e 's/guest-02/guest-03/' -e 's/000000000002/000000000003/' -e 's:/dev/sdc:/dev/disk/by-id/ata-EXAMPLE_HDD_6:' \
        -e 's/52:54:00:00:02:01/52:54:00:00:03:01/' -e '/<hostdev/,/<\/hostdev>/d' > "$D/virsh/guest-03.xml"
    echo "shut off" > "$D/virsh/guest-03.state"; echo off > "$D/virsh/guest-03.auto"; echo no > "$D/virsh/guest-03.msave"
}

# run SCRIPT ARG...: OUT (stdout and stderr), RC
run() { local s="$1"; shift; OUT="$(bash "$DIR/$s.sh" "$@" 2>&1)"; RC=$?; }
# runo SCRIPT ARG...: OUT (stdout only), RC
runo() { local s="$1"; shift; OUT="$(bash "$DIR/$s.sh" "$@" 2> "$T/stderr")"; RC=$?; ERR="$(cat "$T/stderr")"; }
# snap: everything a change could alter (the guests, the records, the logs)
snap() { (cd "$T" && find data/virsh root/var -type f -print0 2> /dev/null | sort -z | xargs -0 -r sha256sum; find root/var data/virsh 2> /dev/null | sort) | sha256sum; }
mutating() { grep -Eq '^virsh -c [^ ]+ (define|undefine|start|shutdown|destroy|reboot|autostart|metadata)' "$STUB_LOG"; }
# refused LABEL SCRIPT WANT_RC WHY ARG...: exits WANT_RC, says WHY, changes nothing
refused() {
    local label="$1" s="$2" want="$3" why="$4" before after
    shift 4
    : > "$STUB_LOG"
    before="$(snap)"
    run "$s" "$@"
    after="$(snap)"
    expect_eq "$label: exit $want" "$want" "$RC"
    expect_has "$label: says why" "$OUT" "$why"
    # a failure (exit 1) has tried a change and must have left the state as it was
    if [ "$before" = "$after" ] && { [ "$want" = 1 ] || ! mutating; }; then pass "$label: nothing changed"; else fail "$label: nothing changed" "state or log changed"; fi
}
# usage_err LABEL SCRIPT ARG...: exit 2 and nothing read (no tool run)
usage_err() {
    local label="$1" s="$2"
    shift 2
    : > "$STUB_LOG"
    run "$s" "$@"
    expect_eq "$label: exit 2" 2 "$RC"
    if [ -s "$STUB_LOG" ]; then fail "$label: nothing read" "$(head -n 2 "$STUB_LOG" | tr '\n' '|')"; else pass "$label: nothing read"; fi
}
G1=(define --name guest-01 --memory 2048 --vcpus 2 --firmware uefi --accel tcg --watchdog itco,reset
    disk=byid:ata-EXAMPLE_HDD_1,boot=2 nic=br-test,mac=52:54:00:00:01:01,boot=1)
define_g1() { run kvm-vm-define "${G1[@]}"; }
json_ok() { python3 -I -c 'import json,sys; json.loads(sys.stdin.read())' <<< "$1" 2> /dev/null; }
HAVE_PY=0
command -v python3 > /dev/null 2>&1 && HAVE_PY=1
pyq() { python3 -I -c "import json,sys; d=json.loads(sys.stdin.read()); print($1)" <<< "$2" 2>&1; }

# --- static ------------------------------------------------------------------
heading "Static checks"
for s in $SCRIPTS; do
    bash -n "$DIR/$s.sh" && pass "$s.sh parses (bash -n)" || fail "$s.sh parses (bash -n)"
    [ -x "$DIR/$s.sh" ] && pass "$s.sh is executable" || fail "$s.sh is executable"
done
bash -n "$DIR/kvm-vm-lib/kvm-vm-lib.sh" && pass "library parses" || fail "library parses"
sh -n "$DIR/install.sh" && pass "install.sh parses (sh -n)" || fail "install.sh parses (sh -n)"
if command -v shellcheck > /dev/null 2>&1; then
    if (cd "$DIR" && shellcheck -x -s bash kvm-vm-*.sh kvm-vm-lib/kvm-vm-lib.sh > "$T/sc" 2>&1 && shellcheck -s sh install.sh >> "$T/sc" 2>&1); then
        pass "shellcheck clean"
    else
        fail "shellcheck clean" "$(head -n 6 "$T/sc" | tr '\n' ' ')"
    fi
else
    skip "shellcheck (not installed)"
fi

heading "Usage and plain tokens"
reset_host
for s in $SCRIPTS; do
    run "$s"
    expect_eq "$s: no arguments exits 2" 2 "$RC"
    expect_has "$s: no arguments prints usage" "$OUT" "usage:"
    usage_err "$s: unknown subcommand" "$s" bogus
done
for bad in 'a/b' 'a b' "a'b" 'a"b' 'a<b' 'a$b' $'a\nb' 'a;b' 'a`b' 'a*b' ''; do
    shown="$(printf '%q' "$bad")"
    usage_err "list status $shown" kvm-vm-list status "$bad"
    usage_err "power start $shown" kvm-vm-power start "$bad"
    usage_err "define --name $shown" kvm-vm-define define --name "$bad" --memory 512 --vcpus 1 --firmware bios
    usage_err "define device $shown" kvm-vm-define define --name g --memory 512 --vcpus 1 --firmware bios "disk=byid:$bad"
    usage_err "console-log --grep $shown" kvm-vm-console-log tail guest-02 --grep "$bad"
    usage_err "disk-change disk $shown" kvm-vm-disk-change attach guest-01 "byid:$bad"
    usage_err "device-change address $shown" kvm-vm-device-change attach guest-01 "$bad"
done
usage_err "define: --name missing" kvm-vm-define define --memory 512 --vcpus 1 --firmware bios
usage_err "define: --name twice" kvm-vm-define define --name a --name b --memory 512 --vcpus 1 --firmware bios
usage_err "define: --memory not a number" kvm-vm-define define --name a --memory 2G --vcpus 1 --firmware bios
usage_err "define: firmware other" kvm-vm-define define --name a --memory 512 --vcpus 1 --firmware coreboot
usage_err "define: watchdog bad" kvm-vm-define define --name a --memory 512 --vcpus 1 --firmware bios --watchdog itco,explode
usage_err "define: vol: is phase 2" kvm-vm-define define --name a --memory 512 --vcpus 1 --firmware bios disk=vol:base
usage_err "define: nic without mac" kvm-vm-define define --name a --memory 512 --vcpus 1 --firmware bios nic=br-lan
usage_err "define: unknown device kind" kvm-vm-define define --name a --memory 512 --vcpus 1 --firmware bios cdrom=x
usage_err "define: disk bus other" kvm-vm-define define --name a --memory 512 --vcpus 1 --firmware bios disk=byid:x,bus=ide
usage_err "define: flag without value" kvm-vm-define define --name --memory 512
usage_err "from-record: two names" kvm-vm-define from-record a b
usage_err "power: --timeout on start" kvm-vm-power start guest-02 --timeout 30
usage_err "power: two names" kvm-vm-power start a b
usage_err "autostart: value other" kvm-vm-autostart set guest-02 yes
usage_err "disk-change: detach with bus=" kvm-vm-disk-change detach guest-01 byid:x bus=sata
usage_err "disk-change: boot twice" kvm-vm-disk-change attach guest-01 byid:x boot=1 boot=2
usage_err "device-change: no address" kvm-vm-device-change attach guest-01
usage_err "device-change: same address twice" kvm-vm-device-change attach guest-01 03:00.0 0000:03:00.0
usage_err "host-devices: class other" kvm-vm-host-devices list --class sound
usage_err "list: status without name" kvm-vm-list status
usage_err "list: list with a name" kvm-vm-list list guest-02
usage_err "console-log: --lines not a number" kvm-vm-console-log tail guest-02 --lines many

# --- host-info -----------------------------------------------------------------
heading "kvm-vm-host-info"
reset_host
run kvm-vm-host-info show
expect_eq "show exits 0" 0 "$RC"
expect_has "host name" "$OUT" "host: host-01"
expect_has "/dev/kvm" "$OUT" "kvm: /dev/kvm present"
expect_has "vmx and nested" "$OUT" "virtualisation: vmx, nested N"
expect_has "cpu topology" "$OUT" "cpu: Example CPU @ 3.00GHz; sockets 1, cores 4, threads 4"
expect_has "memory" "$OUT" "memory: total 16000 MiB, available 8000 MiB"
expect_has "huge pages" "$OUT" "2048 KiB: total 0, free 0"
expect_has "numa" "$OUT" "node0: cpus 0-3, memory 16000 MiB"
expect_has "libvirt version" "$OUT" "libvirt: 11.3.0"
expect_has "qemu version" "$OUT" "qemu: 10.0.2"
expect_has "ovmf" "$OUT" "ovmf: /usr/share/OVMF/OVMF_CODE_4M.fd and OVMF_VARS_4M.fd present"
expect_has "iommu" "$OUT" "iommu: on (15 groups)"
expect_has "vfio" "$OUT" "vfio-pci: loaded or built in"
expect_has "pool" "$OUT" "pool default: type dir, path /var/lib/libvirt/images, running"
expect_has "root on md over two NVMe disks: nvme0n1" "$OUT" "nvme0n1 0000:01:00.0: holds / via md0, holds /boot/efi via nvme0n1p1"
expect_has "root on md over two NVMe disks: nvme1n1 (and swap)" "$OUT" "nvme1n1 0000:05:00.0: holds / via md0, holds swap via nvme1n1p1"
expect_has "LVM on a SATA disk" "$OUT" "sda 0000:00:1f.2: holds /srv via dm-0"
expect_has "btrfs (major 0) by its source" "$OUT" "sdh 0000:00:1f.2: holds /mnt/data"
expect_has "a disk with a holder" "$OUT" "sde 0000:06:00.0: has holder dm-1"
expect_lacks "a free disk is not reserved" "$OUT" "sdb 0000"
expect_has "management bridge" "$OUT" "br0: address 192.0.2.10/24, default route"
expect_has "its port, with the PCI function" "$OUT" "eno1 0000:02:00.0: port of br0"
expect_has "VLAN on a bond" "$OUT" "bond0.10: address 198.51.100.5/24"
expect_has "the bond below it" "$OUT" "bond0: lower device of bond0.10"
expect_has "the bond's slaves" "$OUT" "enp3s0f1 0000:03:00.1: lower device of bond0"
expect_lacks "a guest bridge is not reserved" "$OUT" "br-lan:"
expect_has "reserved NIC function" "$OUT" "0000:02:00.0: management interface eno1 (port of br0)"
expect_has "reserved controller" "$OUT" "0000:00:1f.2: controller of disk"
expect_has "boot VGA" "$OUT" "0000:09:00.0: boot VGA"
expect_eq "result line last" "ok: host host-01" "$(tail -n 1 <<< "$OUT")"
if (( HAVE_PY )); then
    runo kvm-vm-host-info show --json
    json_ok "$OUT" && pass "--json is valid JSON" || fail "--json is valid JSON" "$OUT"
    expect_eq "  kvm true" True "$(pyq 'd["kvm"]' "$OUT")"
    expect_eq "  reserved disks" "nvme0n1 nvme1n1 sda sde sdh" "$(pyq '" ".join(x["disk"] for x in d["reserved"]["disks"])' "$OUT")"
    expect_eq "  iommu groups" 15 "$(pyq 'd["iommu"]["groups"]' "$OUT")"
    expect_eq "  pool path" /var/lib/libvirt/images "$(pyq 'd["pool"]["path"]' "$OUT")"
else
    skip "host-info JSON (python3 not installed)"
fi
rm "$R/usr/share/OVMF/OVMF_VARS_4M.fd" "$R/dev/kvm"
rm -rf "$R/sys/kernel/iommu_groups"/*
touch "$D/fail.version"
run kvm-vm-host-info show
expect_eq "missing parts: still exit 0" 0 "$RC"
expect_has "OVMF absent with its package" "$OUT" "ovmf: absent (Debian package ovmf"
expect_has "no /dev/kvm" "$OUT" "kvm: /dev/kvm absent"
expect_has "IOMMU off, with the kernel options" "$OUT" "iommu: off (no IOMMU groups: intel_iommu=on or amd_iommu=on"
expect_has "libvirt unreachable" "$OUT" "libvirt: unreachable"
reset_host
printf '# extra reservations\nreserve_disk=ata-EXAMPLE_HDD_6\nreserve_pci=07:00.0\n' > "$R/etc/ctrl-exec-kvm-vm/kvm-vm.conf"
run kvm-vm-host-info show
expect_has "reserve_disk from kvm-vm.conf" "$OUT" "sdg 0000:00:1f.2: reserve_disk ata-EXAMPLE_HDD_6 in kvm-vm.conf"
expect_has "reserve_pci from kvm-vm.conf" "$OUT" "0000:07:00.0: reserve_pci in kvm-vm.conf"
echo 'unreserve_disk=x' >> "$R/etc/ctrl-exec-kvm-vm/kvm-vm.conf"
run kvm-vm-host-info show
expect_eq "a bad kvm-vm.conf line fails" 1 "$RC"
expect_has "  naming the line" "$OUT" "kvm-vm.conf line 4: unknown setting"
grep -q '^virsh -c' "$STUB_LOG" && fail "reads use only the read-only socket" || pass "reads use only the read-only socket"

# --- host-devices ---------------------------------------------------------------
heading "kvm-vm-host-devices"
reset_host
run kvm-vm-host-devices list
expect_eq "list exits 0" 0 "$RC"
expect_has "a free function" "$OUT" $'0000:0c:00.0  class 0200  8086:1533\n  driver: vfio-pci\n  iommu group: 16 (0000:0c:00.0)\n  free: yes'
expect_has "lspci name" "$OUT" "0000:08:00.0  class 0300  10de:1b80  Example Vendor Example GPU"
expect_has "a group of two: not free alone" "$OUT" "free: no: 0000:08:00.0: IOMMU group 12 also holds 0000:08:00.1 (snd_hda_intel), which is not named"
expect_has "boot VGA reserved" "$OUT" "  reserved: boot VGA"
expect_has "the management NIC's group partner" "$OUT" "free: no: 0000:02:00.1: IOMMU group 8 also holds 0000:02:00.0, which is reserved: management interface eno1"
expect_has "assigned to a guest" "$OUT" "  assigned: guest-02"
expect_has "a group with a bridge: the bridge is ignored" "$OUT" $'0000:0a:00.0  class 0200  8086:1533\n  driver: vfio-pci\n  iommu group: 14 (0000:00:1d.0 0000:0a:00.0)\n  free: yes'
expect_lacks "bridges are not listed on their own" "$OUT" "0000:00:1d.0  class"
expect_eq "result line" "ok: 15 PCI functions (class all), 15 IOMMU groups" "$(tail -n 1 <<< "$OUT")"
run kvm-vm-host-devices list --class storage
expect_eq "--class storage: only storage" "0000:00:1f.2 0000:01:00.0 0000:05:00.0 0000:06:00.0" "$(grep -Eo '^0000:[^ ]+' <<< "$OUT" | tr '\n' ' ' | sed 's/ $//')"
if (( HAVE_PY )); then
    runo kvm-vm-host-devices list --json --class display
    json_ok "$OUT" && pass "--json is valid JSON" || fail "--json is valid JSON" "$OUT"
    expect_eq "  display functions" "0000:08:00.0 0000:09:00.0" "$(pyq '" ".join(x["address"] for x in d["devices"])' "$OUT")"
    expect_eq "  group members" "0000:08:00.0 0000:08:00.1" "$(pyq '" ".join(d["devices"][0]["group_members"])' "$OUT")"
    expect_eq "  free false" False "$(pyq 'd["devices"][0]["free"]' "$OUT")"
fi
rm -rf "$R/sys/kernel/iommu_groups"/*
run kvm-vm-host-devices list --class net
expect_has "IOMMU off: not free, with the kernel options" "$OUT" "free: no: the IOMMU is off"

# --- define ---------------------------------------------------------------------
heading "kvm-vm-define"
reset_host
: > "$STUB_LOG"
before="$(snap)"
run kvm-vm-define "${G1[@]}" --preview
expect_eq "preview exits 10" 10 "$RC"
expect_has "preview heading" "$OUT" "PREVIEW - nothing changed"
expect_has "preview: record lines" "$OUT" "+ nic=br-test,mac=52:54:00:00:01:01,model=virtio,mtu=1450,boot=1"
expect_has "preview: the XML" "$OUT" "<domain type='qemu'>"
expect_eq "preview: nothing changed" "$before" "$(snap)"
mutating && fail "preview: no change run" || pass "preview: no change run"
GOLD_REC='# kvm-vm record: written by kvm-vm; change it only through kvm-vm
format=1
name=guest-01
uuid=6f1c2d3e-0000-4000-8000-000000000001
memory=2048
vcpus=2
firmware=uefi
machine=q35
accel=tcg
autostart=off
watchdog=itco,reset
disk=byid:ata-EXAMPLE_HDD_1,bus=virtio,boot=2
nic=br-test,mac=52:54:00:00:01:01,model=virtio,mtu=1450,boot=1'
GOLD_SHA="$(printf '%s\n' "$GOLD_REC" | sha256sum | cut -d' ' -f1)"
GOLD_XML="<domain type='qemu'>
  <name>guest-01</name>
  <uuid>6f1c2d3e-0000-4000-8000-000000000001</uuid>
  <metadata>
    <kv:record xmlns:kv='urn:ctrl-exec:kvm-vm:1' sha256='$GOLD_SHA'/>
  </metadata>
  <memory unit='MiB'>2048</memory>
  <vcpu>2</vcpu>
  <os firmware='efi'>
    <type arch='x86_64' machine='q35'>hvm</type>
    <firmware>
      <feature enabled='no' name='secure-boot'/>
    </firmware>
  </os>
  <features>
    <acpi/>
    <apic/>
  </features>
  <on_poweroff>destroy</on_poweroff>
  <on_reboot>restart</on_reboot>
  <on_crash>destroy</on_crash>
  <devices>
    <disk type='block' device='disk'>
      <driver name='qemu' type='raw' cache='none' io='native' discard='unmap'/>
      <source dev='/dev/disk/by-id/ata-EXAMPLE_HDD_1'/>
      <target dev='vda' bus='virtio'/>
      <boot order='2'/>
    </disk>
    <interface type='bridge'>
      <mac address='52:54:00:00:01:01'/>
      <source bridge='br-test'/>
      <model type='virtio'/>
      <mtu size='1450'/>
      <boot order='1'/>
    </interface>
    <serial type='pty'>
      <log file='/var/log/libvirt/qemu/guest-01-serial0.log' append='on'/>
      <target port='0'/>
    </serial>
    <console type='pty'>
      <target type='serial' port='0'/>
    </console>
    <watchdog model='itco' action='reset'/>
    <rng model='virtio'>
      <backend model='random'>/dev/urandom</backend>
    </rng>
  </devices>
</domain>"
expect_eq "preview XML is the golden XML" "$GOLD_XML" "$(sed -n '/^xml:$/,/^<\/domain>$/p' <<< "$OUT" | sed 1d)"
if command -v virt-xml-validate > /dev/null 2>&1; then
    printf '%s\n' "$GOLD_XML" > "$T/gold.xml"
    virt-xml-validate "$T/gold.xml" domain > /dev/null 2>&1 && pass "golden XML validates (virt-xml-validate)" || fail "golden XML validates (virt-xml-validate)"
else
    skip "virt-xml-validate (not installed)"
fi
: > "$STUB_LOG"
define_g1
expect_eq "define exits 0" 0 "$RC"
expect_has "applied heading" "$OUT" "APPLIED - guest guest-01 defined"
expect_eq "result line last" "ok: guest guest-01 defined; autostart off" "$(tail -n 1 <<< "$OUT")"
expect_eq "the record is the golden record" "$GOLD_REC" "$(cat "$R/var/lib/ctrl-exec-kvm-vm/records/guest-01")"
expect_eq "  mode 644 (read by the nobody profile)" 644 "$(stat -c %a "$R/var/lib/ctrl-exec-kvm-vm/records/guest-01")"
expect_eq "  tmp/ is 700" 700 "$(stat -c %a "$R/var/lib/ctrl-exec-kvm-vm/tmp")"
expect_eq "  no temporary files left" "" "$(ls "$R/var/lib/ctrl-exec-kvm-vm/tmp")"
expect_has "the definition carries the marker with the record's hash" "$(cat "$D/virsh/guest-01.xml")" "sha256=\"$GOLD_SHA\""
expect_has "autostart applied" "$(cat "$STUB_LOG")" "virsh -c qemu:///system autostart --disable guest-01"
run kvm-vm-list list
expect_has "list: managed, record matches (the q35 iTCO libvirt adds is not a difference)" "$OUT" "guest-01             shut off      2       2048 off       yes     matches"
expect_has "list: the hand-made guest" "$OUT" "guest-02             running       1       1024 on        no      none"
: > "$STUB_LOG"
define_g1
expect_eq "repeat exits 0" 0 "$RC"
expect_has "repeat is NO CHANGE" "$OUT" "NO CHANGE - guest guest-01 already has this definition"
mutating && fail "repeat: no change run" || pass "repeat: no change run"
run kvm-vm-define from-record guest-01
expect_has "from-record of a matching guest is NO CHANGE" "$OUT" "NO CHANGE"
cp "$D/virsh/guest-01.xml" "$T/g1.xml"
rm "$D/virsh/guest-01".*
run kvm-vm-define from-record guest-01
expect_eq "from-record defines a guest libvirt lost" 0 "$RC"
expect_eq "  the same definition (round trip)" "$(cat "$T/g1.xml")" "$(cat "$D/virsh/guest-01.xml")"
run kvm-vm-define from-record guest-09
expect_eq "from-record without a record exits 4" 4 "$RC"

# a change of a shut-off guest
run kvm-vm-define define --name guest-01 --memory 4096 --vcpus 2 --firmware uefi --accel tcg --watchdog itco,reset \
    disk=byid:ata-EXAMPLE_HDD_1,boot=2 nic=br-test,mac=52:54:00:00:01:01,boot=1
expect_eq "a change exits 0" 0 "$RC"
expect_has "  removed line" "$OUT" "- memory=2048"
expect_has "  added line" "$OUT" "+ memory=4096"
expect_has "  the previous record is kept" "$(cat "$R/var/lib/ctrl-exec-kvm-vm/records/guest-01.prev")" "memory=2048"
expect_has "  the UUID is kept" "$(cat "$R/var/lib/ctrl-exec-kvm-vm/records/guest-01")" "uuid=6f1c2d3e-0000-4000-8000-000000000001"
echo running > "$D/virsh/guest-01.state"
refused "change of a running guest" kvm-vm-define 3 "guest guest-01 is running: shut it down first" "${G1[@]}"
echo paused > "$D/virsh/guest-01.state"
refused "change of a paused guest" kvm-vm-define 3 "guest guest-01 is paused: shut it down first" "${G1[@]}"
echo "shut off" > "$D/virsh/guest-01.state"
echo yes > "$D/virsh/guest-01.msave"
refused "change of a guest with a save image" kvm-vm-define 3 "has a managed-save image" "${G1[@]}"
echo no > "$D/virsh/guest-01.msave"

heading "kvm-vm-define: refusals"
reset_host
D0=(--memory 512 --vcpus 1 --firmware bios --accel tcg)
refused "name of a hand-made guest" kvm-vm-define 3 "guest guest-03 was not defined by kvm-vm" define --name guest-03 "${D0[@]}"
refused "memory below 64" kvm-vm-define 3 "memory 32 MiB is outside 64 to 16000" define --name g9 --memory 32 --vcpus 1 --firmware bios --accel tcg
refused "memory above the host's" kvm-vm-define 3 "outside 64 to 16000" define --name g9 --memory 20000 --vcpus 1 --firmware bios --accel tcg
refused "vcpus above the host's" kvm-vm-define 3 "vcpus 8 is more than the host's 4 logical CPUs" define --name g9 --memory 512 --vcpus 8 --firmware bios --accel tcg
refused "itco on pc" kvm-vm-define 3 "watchdog itco needs machine q35" define --name g9 "${D0[@]}" --machine pc --watchdog itco,reset
refused "a partition" kvm-vm-define 3 "disk byid:ata-EXAMPLE_HDD_3-part1 is a partition (sdd1 of sdd)" define --name g9 "${D0[@]}" disk=byid:ata-EXAMPLE_HDD_3-part1
refused "a dm device" kvm-vm-define 3 "is dm-0, not a whole disk" define --name g9 "${D0[@]}" disk=byid:dm-name-vg0-srv
refused "an md device" kvm-vm-define 3 "is md0, not a whole disk" define --name g9 "${D0[@]}" disk=byid:md-name-host-01:0
refused "the host's root disk" kvm-vm-define 3 "disk byid:nvme-EXAMPLE_SSD_1 (nvme0n1) is in use on the host: holds / via md0, holds /boot/efi via nvme0n1p1" define --name g9 "${D0[@]}" disk=byid:nvme-EXAMPLE_SSD_1
refused "an LVM disk" kvm-vm-define 3 "(sda) is in use on the host: holds /srv via dm-0" define --name g9 "${D0[@]}" disk=byid:ata-EXAMPLE_HDD_SYS
refused "a disk with a holder" kvm-vm-define 3 "(sde) is in use on the host: has holder dm-1" define --name g9 "${D0[@]}" disk=byid:ata-EXAMPLE_HDD_4
refused "a disk in another guest under another name" kvm-vm-define 3 "disk byid:ata-EXAMPLE_HDD_2 (sdc) is in the definition of guest guest-02" define --name g9 "${D0[@]}" disk=byid:ata-EXAMPLE_HDD_2
refused "one disk under two names" kvm-vm-define 3 "is sdb, which is named twice under different names" define --name g9 "${D0[@]}" disk=byid:ata-EXAMPLE_HDD_1 disk=byid:wwn-0x5000000000000001
refused "the same by-id twice" kvm-vm-define 3 "disk byid:ata-EXAMPLE_HDD_1 is named twice" define --name g9 "${D0[@]}" disk=byid:ata-EXAMPLE_HDD_1 disk=byid:ata-EXAMPLE_HDD_1
refused "a MAC of a host interface" kvm-vm-define 3 "MAC 52:54:00:aa:00:02 is in use by host interface eno2" define --name g9 "${D0[@]}" nic=br-lan,mac=52:54:00:aa:00:02
refused "a MAC of another guest" kvm-vm-define 3 "MAC 52:54:00:00:02:01 is in use by guest guest-02" define --name g9 "${D0[@]}" nic=br-lan,mac=52:54:00:00:02:01
refused "a multicast MAC" kvm-vm-define 3 "MAC 01:00:5e:00:00:01 is a multicast address" define --name g9 "${D0[@]}" nic=br-lan,mac=01:00:5e:00:00:01
refused "MTU above the bridge's" kvm-vm-define 3 "MTU 1500 is above the MTU of bridge br-test (1450)" define --name g9 "${D0[@]}" nic=br-test,mac=52:54:00:00:09:01,mtu=1500
refused "MTU below 576" kvm-vm-define 3 "MTU 500 is outside 576 to 9216" define --name g9 "${D0[@]}" nic=br-lan,mac=52:54:00:00:09:01,mtu=500
refused "not a bridge" kvm-vm-define 3 "dummy0 is not a bridge" define --name g9 "${D0[@]}" nic=dummy0,mac=52:54:00:00:09:01
refused "boot order twice" kvm-vm-define 3 "boot order 1 is given twice" define --name g9 "${D0[@]}" disk=byid:ata-EXAMPLE_HDD_1,boot=1 nic=br-lan,mac=52:54:00:00:09:01,boot=1
refused "boot order 40" kvm-vm-define 3 "boot order 40 is outside 1 to 32" define --name g9 "${D0[@]}" disk=byid:ata-EXAMPLE_HDD_1,boot=40
nine=()
for i in 1 2 3 4 5 6 7 8 9; do nine+=("nic=br-lan,mac=52:54:00:00:19:0$i"); done
refused "nine NICs" kvm-vm-define 3 "9 NICs: at most 8" define --name g9 "${D0[@]}" "${nine[@]}"
refused "a group of two named alone" kvm-vm-define 3 "0000:08:00.0: IOMMU group 12 also holds 0000:08:00.1 (snd_hda_intel), which is not named" define --name g9 "${D0[@]}" hostdev=08:00.0
refused "the boot VGA" kvm-vm-define 3 "0000:09:00.0 is reserved: boot VGA" define --name g9 "${D0[@]}" hostdev=0000:09:00.0
refused "the management NIC" kvm-vm-define 3 "0000:02:00.0 is reserved: management interface eno1 (port of br0)" define --name g9 "${D0[@]}" hostdev=02:00.0 hostdev=02:00.1
refused "the controller of a disk in use" kvm-vm-define 3 "0000:00:1f.2 is reserved: controller of disk" define --name g9 "${D0[@]}" hostdev=00:1f.2
refused "a bond slave (a management interface below a VLAN)" kvm-vm-define 3 "0000:03:00.0 is reserved: management interface enp3s0f0 (lower device of bond0)" define --name g9 "${D0[@]}" hostdev=03:00.0 hostdev=03:00.1
refused "a device in another guest" kvm-vm-define 3 "0000:0b:00.0 is in the definition of guest guest-02" define --name g9 "${D0[@]}" hostdev=0b:00.0
refused "a PCI bridge" kvm-vm-define 3 "0000:00:01.0 is a host or PCI bridge (class 0604)" define --name g9 "${D0[@]}" hostdev=00:01.0
refused "every reason is named" kvm-vm-define 3 "memory 32 MiB is outside 64 to 16000 (the host's memory); MAC 01:00:5e:00:00:01 is a multicast address" define --name g9 --memory 32 --vcpus 1 --firmware bios --accel tcg nic=br-lan,mac=01:00:5e:00:00:01
refused "a missing by-id name" kvm-vm-define 4 "not found: disk /dev/disk/by-id/ata-NOSUCH" define --name g9 "${D0[@]}" disk=byid:ata-NOSUCH
refused "a missing bridge" kvm-vm-define 4 "not found: bridge br-nosuch" define --name g9 "${D0[@]}" nic=br-nosuch,mac=52:54:00:00:09:01
refused "an unknown PCI address" kvm-vm-define 4 "not found: PCI device 0000:7f:00.0" define --name g9 "${D0[@]}" hostdev=7f:00.0
rm "$R/dev/kvm" "$R/usr/share/OVMF/OVMF_CODE_4M.fd"
refused "kvm without /dev/kvm" kvm-vm-define 3 "accel kvm needs /dev/kvm" define --name g9 --memory 512 --vcpus 1 --firmware bios
refused "uefi without OVMF" kvm-vm-define 3 "firmware uefi needs OVMF" define --name g9 --memory 512 --vcpus 1 --firmware uefi --accel tcg
reset_host
rm -rf "$R/sys/module/vfio_pci"
refused "vfio-pci not available" kvm-vm-define 3 "vfio-pci is not available (not loaded, not built in, and no module for kernel 6.12.0-example)" define --name g9 "${D0[@]}" hostdev=0c:00.0
mkdir -p "$R/lib/modules/6.12.0-example/kernel/drivers/vfio/pci"
: > "$R/lib/modules/6.12.0-example/kernel/drivers/vfio/pci/vfio-pci.ko.xz"
run kvm-vm-define define --name g9 "${D0[@]}" hostdev=0c:00.0 --preview
expect_eq "vfio-pci as a module of the running kernel is enough" 10 "$RC"
rm -rf "$R/sys/kernel/iommu_groups"/*
refused "IOMMU off" kvm-vm-define 3 "the IOMMU is off" define --name g9 "${D0[@]}" hostdev=0c:00.0
reset_host
run kvm-vm-define define --name g9 "${D0[@]}" hostdev=08:00.0 hostdev=08:00.1 nic=br-lan,mac=52:54:00:00:09:01 --preview
expect_eq "a whole group, named together, is accepted" 10 "$RC"
expect_has "  as managed hostdevs" "$OUT" "<address domain='0x0000' bus='0x08' slot='0x00' function='0x1'/>"
expect_has "  the MTU of the bridge" "$OUT" "nic=br-lan,mac=52:54:00:00:09:01,model=virtio,mtu=1500"
expect_lacks "  bios: no firmware attribute" "$OUT" "firmware='efi'"
run kvm-vm-define define --name g9 --memory 512 --vcpus 1 --firmware bios disk=byid:ata-EXAMPLE_HDD_1,bus=scsi disk=byid:ata-EXAMPLE_HDD_5,bus=sata --preview
expect_has "kvm: host-passthrough CPU" "$OUT" "<cpu mode='host-passthrough'/>"
expect_has "kvm: domain type kvm" "$OUT" "<domain type='kvm'>"
expect_has "scsi: a virtio-scsi controller" "$OUT" "<controller type='scsi' index='0' model='virtio-scsi'/>"
expect_has "scsi then sata: sda, sdb" "$OUT" "<target dev='sdb' bus='sata'/>"

heading "kvm-vm-define: rollback and records"
reset_host
touch "$D/fail.define"
refused "virsh define fails (new guest)" kvm-vm-define 1 "virsh define: error: define failed (stub) (libvirt keeps the previous definition; the record is unchanged)" "${G1[@]}"
rm "$D/fail.define"
define_g1
touch "$D/fail.define"
refused "virsh define fails (a change)" kvm-vm-define 1 "the record is unchanged" define --name guest-01 --memory 1024 --vcpus 2 --firmware uefi --accel tcg
rm "$D/fail.define"
cp "$D/virsh/guest-01.xml" "$T/before.xml"
cp "$R/var/lib/ctrl-exec-kvm-vm/records/guest-01" "$T/before.rec"
chmod 555 "$R/var/lib/ctrl-exec-kvm-vm/records"
run kvm-vm-define define --name guest-01 --memory 1024 --vcpus 2 --firmware uefi --accel tcg
chmod 755 "$R/var/lib/ctrl-exec-kvm-vm/records"
expect_eq "record cannot be written: exit 1" 1 "$RC"
expect_has "  says the previous definition was defined again" "$OUT" "the previous definition was defined again"
expect_eq "  the definition is the previous one" "$(cat "$T/before.xml")" "$(cat "$D/virsh/guest-01.xml")"
expect_eq "  the record is unchanged" "$(cat "$T/before.rec")" "$(cat "$R/var/lib/ctrl-exec-kvm-vm/records/guest-01")"
chmod 555 "$R/var/lib/ctrl-exec-kvm-vm/records"
run kvm-vm-define define --name guest-05 "${D0[@]}"
chmod 755 "$R/var/lib/ctrl-exec-kvm-vm/records"
expect_eq "new guest, record cannot be written: exit 1" 1 "$RC"
expect_has "  the new guest was undefined again" "$OUT" "the new guest was undefined again"
[ ! -e "$D/virsh/guest-05.xml" ] && pass "  no guest-05 in libvirt" || fail "  no guest-05 in libvirt"
F="$R/var/lib/ctrl-exec-kvm-vm/records/guest-01"
cp "$F" "$T/good.rec"
sed -i 's/^memory=2048$/memory=lots/' "$F"
refused "a damaged record" kvm-vm-define 3 "record of guest-01, line 5: memory 'lots' is not a whole number of MiB" from-record guest-01
cp "$T/good.rec" "$F"; echo 'colour=blue' >> "$F"
refused "an unknown record key" kvm-vm-define 3 "record of guest-01, line 14: unknown value 'colour'" from-record guest-01
cp "$T/good.rec" "$F"; sed -i '/^vcpus=/d' "$F"
refused "a record without vcpus" kvm-vm-define 3 "record of guest-01: no vcpus= line" from-record guest-01
cp "$T/good.rec" "$F"; sed -i 's/^name=guest-01$/name=guest-07/' "$F"
refused "a record naming another guest" kvm-vm-define 3 "record of guest-01: names guest guest-07" from-record guest-01
cp "$T/good.rec" "$F"; sed -i 's|^disk=.*|disk=byid:ata-EXAMPLE_HDD_SYS,bus=virtio|' "$F"
refused "a record is checked like arguments" kvm-vm-define 3 "(sda) is in use on the host" from-record guest-01
cp "$T/good.rec" "$F"
# the definition changed behind kvm-vm's back (as kvm-net-nic-attach would)
sed -i "s|  </devices>|    <interface type='bridge'>\n      <mac address='52:54:00:00:01:99'/>\n      <source bridge='br-lan'/>\n      <model type='virtio'/>\n    </interface>\n  </devices>|" "$D/virsh/guest-01.xml"
run kvm-vm-list list
expect_has "list: record differs" "$OUT" "guest-01             shut off      2       2048 off       yes     differs"
run kvm-vm-list status guest-01
expect_has "status names the difference" "$OUT" $'  definition: nic=br-lan,mac=52:54:00:00:01:99,model=virtio\n'
expect_lacks "  a NIC without an MTU shows no empty mtu=" "$OUT" "mtu=,"
expect_eq "  nor at the end" 0 "$(grep -c 'mtu=$' <<< "$OUT")"
refused "a change while the definition differs" kvm-vm-define 3 "guest guest-01's definition differs from its record (definition: nic=br-lan,mac=52:54:00:00:01:99" define --name guest-01 --memory 1024 --vcpus 2 --firmware uefi --accel tcg
refused "disk-change while the definition differs" kvm-vm-disk-change 3 "guest guest-01's definition differs from its record (definition: nic=br-lan,mac=52:54:00:00:01:99,model=virtio); define it again" attach guest-01 byid:ata-EXAMPLE_HDD_5
define_g1
expect_eq "define with the record's own values repairs it" 0 "$RC"
run kvm-vm-list list
expect_has "  record matches again" "$OUT" "guest-01             shut off      2       2048 off       yes     matches"

# --- power -----------------------------------------------------------------------
heading "kvm-vm-power"
reset_host
define_g1
: > "$STUB_LOG"; before="$(snap)"
run kvm-vm-power start guest-01 --preview
expect_eq "start --preview exits 10" 10 "$RC"
expect_eq "  nothing changed" "$before" "$(snap)"
run kvm-vm-power start guest-01
expect_eq "start exits 0" 0 "$RC"
expect_has "  applied" "$OUT" "APPLIED - guest guest-01 started"
expect_eq "  running" running "$(cat "$D/virsh/guest-01.state")"
run kvm-vm-power start guest-01
expect_has "start again is NO CHANGE" "$OUT" "NO CHANGE - guest guest-01 is already running"
expect_eq "  exit 0" 0 "$RC"
run kvm-vm-power reboot guest-01
expect_eq "reboot exits 0" 0 "$RC"
expect_has "  the request was sent" "$(cat "$STUB_LOG")" "virsh -c qemu:///system reboot guest-01"
touch "$D/shutdown.ignore"
run kvm-vm-power shutdown guest-01 --timeout 10
expect_eq "a guest that ignores ACPI: exit 1" 1 "$RC"
expect_has "  says it did not stop" "$OUT" "guest guest-01 did not stop within 10 s; still running"
rm "$D/shutdown.ignore"
run kvm-vm-power shutdown guest-01
expect_eq "shutdown exits 0" 0 "$RC"
expect_has "  stopped" "$OUT" "ok: guest guest-01 stopped after 0 s"
run kvm-vm-power shutdown guest-01
expect_has "shutdown again is NO CHANGE" "$OUT" "NO CHANGE - guest guest-01 is already shut off"
run kvm-vm-power poweroff guest-01
expect_has "poweroff of a shut-off guest is NO CHANGE" "$OUT" "NO CHANGE"
refused "reboot of a shut-off guest" kvm-vm-power 3 "guest guest-01 is shut off: only a running guest is rebooted" reboot guest-01
run kvm-vm-power start guest-01
run kvm-vm-power poweroff guest-01
expect_has "poweroff" "$OUT" "APPLIED - guest guest-01 powered off"
expect_eq "  shut off" "shut off" "$(cat "$D/virsh/guest-01.state")"
refused "timeout 5" kvm-vm-power 3 "--timeout 5 is outside 10 to 600 seconds" shutdown guest-01 --timeout 5
refused "an unknown guest" kvm-vm-power 4 "guest guest-09 does not exist" start guest-09
echo paused > "$D/virsh/guest-01.state"
refused "start of a paused guest" kvm-vm-power 3 "guest guest-01 is paused" start guest-01
echo "shut off" > "$D/virsh/guest-01.state"
echo 'reserve_disk=ata-EXAMPLE_HDD_1' > "$R/etc/ctrl-exec-kvm-vm/kvm-vm.conf"
refused "start of a managed guest whose disk became reserved" kvm-vm-power 3 "disk byid:ata-EXAMPLE_HDD_1 (sdb) is in use on the host: reserve_disk ata-EXAMPLE_HDD_1 in kvm-vm.conf" start guest-01
rm "$R/etc/ctrl-exec-kvm-vm/kvm-vm.conf"
run kvm-vm-power poweroff guest-02
expect_eq "an unmanaged guest is acted on" 0 "$RC"
touch "$D/fail.start"
refused "virsh start fails" kvm-vm-power 1 "virsh start guest-01: error: start failed (stub)" start guest-01
rm "$D/fail.start"

# --- autostart --------------------------------------------------------------------
heading "kvm-vm-autostart"
reset_host
define_g1
: > "$STUB_LOG"; before="$(snap)"
run kvm-vm-autostart set guest-01 on --preview
expect_eq "preview exits 10" 10 "$RC"
expect_eq "  nothing changed" "$before" "$(snap)"
run kvm-vm-autostart set guest-01 on
expect_eq "set on exits 0" 0 "$RC"
expect_eq "  libvirt autostart on" on "$(cat "$D/virsh/guest-01.auto")"
expect_has "  the record follows" "$(cat "$R/var/lib/ctrl-exec-kvm-vm/records/guest-01")" "autostart=on"
run kvm-vm-list list
expect_has "  the record still matches (marker updated)" "$OUT" "guest-01             shut off      2       2048 on        yes     matches"
run kvm-vm-autostart set guest-01 on
expect_has "set on again is NO CHANGE" "$OUT" "NO CHANGE - guest guest-01 autostart is already on"
run kvm-vm-define define --name guest-01 --memory 2048 --vcpus 2 --firmware uefi --accel tcg --watchdog itco,reset --autostart on \
    disk=byid:ata-EXAMPLE_HDD_1,boot=2 nic=br-test,mac=52:54:00:00:01:01,boot=1
expect_has "define with autostart on is NO CHANGE after set" "$OUT" "NO CHANGE"
run kvm-vm-autostart set guest-02 off
expect_eq "an unmanaged guest is acted on" 0 "$RC"
[ ! -e "$R/var/lib/ctrl-exec-kvm-vm/records/guest-02" ] && pass "  no record made for it" || fail "  no record made for it"
touch "$D/fail.metadata"
refused "virsh metadata fails" kvm-vm-autostart 1 "autostart set back to on, the record is unchanged" set guest-01 off
rm "$D/fail.metadata"
refused "an unknown guest" kvm-vm-autostart 4 "guest guest-09 does not exist" set guest-09 on

# --- disk-change ------------------------------------------------------------------
heading "kvm-vm-disk-change"
reset_host
define_g1
: > "$STUB_LOG"; before="$(snap)"
run kvm-vm-disk-change attach guest-01 byid:ata-EXAMPLE_HDD_5 bus=sata --preview
expect_eq "preview exits 10" 10 "$RC"
expect_has "  the added record line" "$OUT" "+ disk=byid:ata-EXAMPLE_HDD_5,bus=sata"
expect_eq "  nothing changed" "$before" "$(snap)"
run kvm-vm-disk-change attach guest-01 byid:ata-EXAMPLE_HDD_5 bus=sata
expect_eq "attach exits 0" 0 "$RC"
expect_has "  in the record" "$(cat "$R/var/lib/ctrl-exec-kvm-vm/records/guest-01")" "disk=byid:ata-EXAMPLE_HDD_5,bus=sata"
expect_has "  in the definition" "$(cat "$D/virsh/guest-01.xml")" "<source dev='/dev/disk/by-id/ata-EXAMPLE_HDD_5'/>"
run kvm-vm-disk-change attach guest-01 byid:ata-EXAMPLE_HDD_5 bus=sata
expect_has "attach again is NO CHANGE" "$OUT" "NO CHANGE - guest guest-01 already has disk byid:ata-EXAMPLE_HDD_5"
refused "the same disk with another bus" kvm-vm-disk-change 3 "already has disk byid:ata-EXAMPLE_HDD_5 with bus=sata" attach guest-01 byid:ata-EXAMPLE_HDD_5 bus=virtio
refused "a disk of the host" kvm-vm-disk-change 3 "(sda) is in use on the host" attach guest-01 byid:ata-EXAMPLE_HDD_SYS
refused "a hand-made guest" kvm-vm-disk-change 3 "guest guest-02 was not defined by kvm-vm" attach guest-02 byid:ata-EXAMPLE_HDD_5
refused "an unknown guest" kvm-vm-disk-change 4 "guest guest-09 does not exist" attach guest-09 byid:ata-EXAMPLE_HDD_5
run kvm-vm-power start guest-01
refused "a running guest" kvm-vm-disk-change 3 "guest guest-01 is running: shut it down first" detach guest-01 byid:ata-EXAMPLE_HDD_5
run kvm-vm-power poweroff guest-01
run kvm-vm-disk-change detach guest-01 byid:ata-EXAMPLE_HDD_5
expect_eq "detach exits 0" 0 "$RC"
expect_has "  removed from the record" "$OUT" "- disk=byid:ata-EXAMPLE_HDD_5,bus=sata"
expect_lacks "  gone from the definition" "$(cat "$D/virsh/guest-01.xml")" "ata-EXAMPLE_HDD_5"
refused "detach again" kvm-vm-disk-change 4 "guest guest-01 has no disk byid:ata-EXAMPLE_HDD_5" detach guest-01 byid:ata-EXAMPLE_HDD_5

# --- device-change ---------------------------------------------------------------
heading "kvm-vm-device-change"
reset_host
define_g1
run kvm-vm-device-change attach guest-01 08:00.0 0000:08:00.1
expect_eq "attach a whole group exits 0" 0 "$RC"
expect_has "  both in the record" "$(cat "$R/var/lib/ctrl-exec-kvm-vm/records/guest-01")" $'hostdev=0000:08:00.0\nhostdev=0000:08:00.1'
run kvm-vm-device-change attach guest-01 08:00.1
expect_has "attach of a function it has is NO CHANGE" "$OUT" "NO CHANGE"
refused "detach one function of the group" kvm-vm-device-change 3 "0000:08:00.1: IOMMU group 12 also holds 0000:08:00.0 (vfio-pci), which is not named" detach guest-01 08:00.0
refused "attach a reserved function" kvm-vm-device-change 3 "0000:09:00.0 is reserved: boot VGA" attach guest-01 09:00.0
refused "attach an unknown address" kvm-vm-device-change 4 "PCI device 0000:7e:00.0" attach guest-01 7e:00.0
refused "detach a function it does not have" kvm-vm-device-change 4 "guest guest-01 has no PCI device 0000:0c:00.0" detach guest-01 0c:00.0
run kvm-vm-device-change detach guest-01 08:00.0 08:00.1 --preview
expect_eq "detach --preview exits 10" 10 "$RC"
run kvm-vm-device-change detach guest-01 08:00.0 08:00.1
expect_eq "detach the group exits 0" 0 "$RC"
expect_lacks "  gone from the record" "$(cat "$R/var/lib/ctrl-exec-kvm-vm/records/guest-01")" "hostdev="

# --- list and status --------------------------------------------------------------
heading "kvm-vm-list"
reset_host
define_g1
run kvm-vm-power start guest-01
printf 'boot line one\nkernel: example\x1b[0m colour\r\nlogin: \n' > "$R/var/log/libvirt/qemu/guest-01-serial0.log"
run kvm-vm-list status guest-01
expect_eq "status exits 0" 0 "$RC"
expect_has "state and reason" "$OUT" "state: running (stub reason)"
expect_has "machine as libvirt has it" "$OUT" "machine: pc-q35-10.0"
expect_has "accel" "$OUT" "accel: tcg"
expect_has "firmware" "$OUT" "firmware: uefi"
expect_has "disk" "$OUT" "  vda  bus=virtio  byid:ata-EXAMPLE_HDD_1  boot=2"
expect_has "NIC, saved and live" "$OUT" "  52:54:00:00:01:01  bridge=br-test  model=virtio  mtu=1450  link=up  boot=1  saved,live"
expect_has "watchdog" "$OUT" "watchdog: itco reset"
expect_has "console log with its size" "$OUT" "console log: /var/log/libvirt/qemu/guest-01-serial0.log (50 bytes)"
expect_has "the record" "$OUT" "  disk=byid:ata-EXAMPLE_HDD_1,bus=virtio,boot=2"
run kvm-vm-list status guest-02
expect_has "a hand-made guest: hostdev with its group" "$OUT" "  0000:0b:00.0  iommu group 15"
expect_has "  disk by another name" "$OUT" "other:block:disk:/dev/sdc"
expect_has "  record none" "$OUT" "record: none"
expect_has "  no serial log" "$OUT" "console log: none"
refused "status of an unknown guest" kvm-vm-list 4 "guest guest-09 does not exist" status guest-09
rm "$D/virsh/guest-01".*
refused "status of a guest libvirt lost" kvm-vm-list 4 "kvm-vm-define from-record guest-01 defines it again" status guest-01
if (( HAVE_PY )); then
    reset_host
    define_g1
    runo kvm-vm-list list --json
    json_ok "$OUT" && pass "list --json is valid JSON" || fail "list --json is valid JSON" "$OUT"
    expect_eq "  guests" "guest-01 guest-02 guest-03" "$(pyq '" ".join(g["name"] for g in d["guests"])' "$OUT")"
    expect_eq "  record of guest-01" matches "$(pyq 'd["guests"][0]["record"]' "$OUT")"
    runo kvm-vm-list status guest-01 --json
    json_ok "$OUT" && pass "status --json is valid JSON" || fail "status --json is valid JSON" "$OUT"
    expect_eq "  nic mtu" 1450 "$(pyq 'd["nics"][0]["mtu"]' "$OUT")"
    expect_eq "  disk source" byid:ata-EXAMPLE_HDD_1 "$(pyq 'd["disks"][0]["source"]' "$OUT")"
    expect_eq "  memory" 2048 "$(pyq 'd["memory_mib"]' "$OUT")"
    expect_eq "  record lines" 12 "$(pyq 'len(d["record_lines"])' "$OUT")"
fi
grep -q '^virsh -c' "$STUB_LOG" && grep -E '^virsh -c [^ ]+ (list|dominfo|dumpxml|domstate)' "$STUB_LOG" > /dev/null \
    && fail "the reads of a change are not mixed up: list/status use virsh -r" || pass "list and status use only the read-only socket"

# --- console-log ------------------------------------------------------------------
heading "kvm-vm-console-log"
reset_host
define_g1
printf 'line one\nkernel: started\x1b[0m\r\nline three\tTAB\nlogin: ready\n' > "$R/var/log/libvirt/qemu/guest-01-serial0.log"
runo kvm-vm-console-log tail guest-01
expect_eq "tail exits 0" 0 "$RC"
expect_eq "the lines, escape sequences removed, control characters replaced, tab kept, result last" $'line one\nkernel: started?\nline three\tTAB\nlogin: ready\nok: 4 lines of /var/log/libvirt/qemu/guest-01-serial0.log' "$OUT"
# what OVMF and a guest's console print: CSI (clear, colour, private mode),
# OSC with BEL and with ST, a charset designation, a two-byte ESC sequence,
# a lone ESC and another control character
printf '\x1b[2J\x1b[01;01H>>Start PXE over IPv4.\nred \x1b[0;31mtext\x1b[0m\x1b[?25l\nt\x1b]0;title\x07a\x1b]2;x\x1b\\b\x1b(Bc\x1bcd\nend\x1b\x01\n' > "$R/var/log/libvirt/qemu/guest-01-serial0.log"
runo kvm-vm-console-log tail guest-01
expect_eq "terminal escape sequences are removed entirely" $'>>Start PXE over IPv4.\nred text\ntabcd\nend??\nok: 4 lines of /var/log/libvirt/qemu/guest-01-serial0.log' "$OUT"
expect_lacks "  no ?[ left" "$OUT" "?["
printf 'line one\nkernel: started\x1b[0m\r\nline three\tTAB\nlogin: ready\n' > "$R/var/log/libvirt/qemu/guest-01-serial0.log"
runo kvm-vm-console-log tail guest-01 --lines 2
expect_eq "--lines 2" $'line three\tTAB\nlogin: ready' "$(head -n 2 <<< "$OUT")"
runo kvm-vm-console-log tail guest-01 --grep kernel
expect_eq "--grep is a fixed string" $'kernel: started?\nok: 1 lines of /var/log/libvirt/qemu/guest-01-serial0.log containing "kernel"' "$OUT"
runo kvm-vm-console-log tail guest-01 --grep 'l.ne'
expect_eq "--grep never a pattern" 'ok: 0 lines of /var/log/libvirt/qemu/guest-01-serial0.log containing "l.ne"' "$OUT"
if (( HAVE_PY )); then
    runo kvm-vm-console-log tail guest-01 --json --lines 1
    json_ok "$OUT" && pass "--json is valid JSON" || fail "--json is valid JSON" "$OUT"
    expect_eq "  lines" "['login: ready']" "$(pyq 'd["lines"]' "$OUT")"
fi
refused "an unknown guest" kvm-vm-console-log 4 "guest guest-09 does not exist" tail guest-09
refused "a guest without a log" kvm-vm-console-log 4 "guest guest-02 has no console log (/var/log/libvirt/qemu/guest-02-serial0.log)" tail guest-02
refused "--lines 0" kvm-vm-console-log 3 "--lines 0 is outside 1 to 2000" tail guest-01 --lines 0
refused "--lines 2001" kvm-vm-console-log 3 "--lines 2001 is outside 1 to 2000" tail guest-01 --lines 2001

# --- lock and the read-only socket -------------------------------------------------
heading "Lock and libvirt connections"
reset_host
mkdir -p "$R/var/lib/ctrl-exec-kvm-vm"
( exec 8>> "$R/var/lib/ctrl-exec-kvm-vm/lock"; flock 8; : > "$T/locked"; while [ ! -e "$T/release" ]; do sleep 0.1; done ) &
holder=$!
n=0
while [ ! -e "$T/locked" ] && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n + 1)); done
KVM_VM_LOCK_WAIT=0 run kvm-vm-define "${G1[@]}"
expect_eq "a held lock: exit 1" 1 "$RC"
expect_has "  says busy" "$OUT" "busy: another kvm-vm change holds"
: > "$T/release"
wait "$holder"
define_g1
expect_eq "after the lock is free: defined" 0 "$RC"
: > "$STUB_LOG"
run kvm-vm-list list
run kvm-vm-host-info show
run kvm-vm-host-devices list
run kvm-vm-console-log tail guest-02
grep -q '^virsh -c' "$STUB_LOG" && fail "every read uses virsh -r" "$(grep -m1 '^virsh -c' "$STUB_LOG")" || pass "every read uses virsh -r"
: > "$STUB_LOG"
run kvm-vm-autostart set guest-01 on
run kvm-vm-power start guest-01
run kvm-vm-power poweroff guest-01
run kvm-vm-disk-change attach guest-01 byid:ata-EXAMPLE_HDD_5
grep -Eq '^virsh -r .* (define|start|destroy|autostart|metadata) ' "$STUB_LOG" && fail "no change on the read-only socket" || pass "no change on the read-only socket"

# --- schema sidecars --------------------------------------------------------------
heading "Schema sidecars"
if (( HAVE_PY )); then
    for s in $SCRIPTS; do
        f="$DIR/$s.sh.schema.json"
        [ -f "$f" ] || { fail "$s.sh.schema.json exists"; continue; }
        out="$(python3 -I - "$f" "$DIR/$s.sh" "$DIR/kvm-vm-lib/kvm-vm-lib.sh" <<'PY'
import json, re, sys
schema = json.load(open(sys.argv[1]))
script = open(sys.argv[2]).read()
lib = open(sys.argv[3]).read()
errs = []
for k in ("version", "description", "read_only", "destructive", "idempotent", "arguments", "argv"):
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
    if isinstance(a, dict) and a.get("repeat") and props.get(a["arg"], {}).get("type") != "array":
        errs.append("repeat %s is not an array" % a["arg"])
    if isinstance(a, str) and a not in script:
        errs.append("literal %s not in the script" % a)
for p, d in props.items():
    if "pattern" in d: re.compile(d["pattern"])
    if "items" in d and "pattern" in d["items"]: re.compile(d["items"]["pattern"])
    if not d.get("description"): errs.append("no description for " + p)
    for v in d.get("enum", []):
        if not re.search(r"(^|[\s|(=])" + re.escape(v) + r"([|)]|\s|$)", script + lib): errs.append("enum value %s not dispatched" % v)
print("; ".join(errs) if errs else "ok")
PY
)"
        expect_eq "$s sidecar is consistent with the script" ok "$out"
    done
    out="$(python3 -I - "$DIR" <<'PY'
import glob, json, re, sys
errs = []
for f in glob.glob(sys.argv[1] + "/*.schema.json"):
    props = json.load(open(f))["arguments"].get("properties", {})
    for name, d in props.items():
        d = d.get("items", d) if d.get("type") == "array" else d
        pat = d.get("pattern")
        if not pat:
            if d.get("type") == "string" and "enum" not in d: errs.append("%s: %s has no pattern" % (f, name))
            continue
        pe = pat[:-1] + r"\Z" if pat.endswith("$") else pat
        for ch in "/ ;$`*'\"|\\(&<>\n\t":
            if re.search(pe, "a" + ch + "b") or re.search(pe, "a1" + ch):
                errs.append("%s: %s admits %r" % (f, name, ch))
print("; ".join(errs) if errs else "ok")
PY
)"
    expect_eq "sidecar patterns admit plain tokens only" ok "$out"
    # every call a consumer builds from a sidecar is accepted by the script
    reset_host
    define_g1
    cat > "$T/render.py" <<'PY'
import json, sys
schema = json.load(open(sys.argv[1]))
inp = json.loads(sys.argv[2])
props = schema["arguments"]["properties"]
out = []
for a in schema["argv"]:
    if isinstance(a, str): out.append(a); continue
    v = inp.get(a["arg"])
    if v is None: continue
    if a.get("repeat"): out.extend(str(x) for x in v); continue
    if "flag" in a:
        if props[a["arg"]].get("type") == "boolean":
            if v: out.append(a["flag"])
        else: out.extend([a["flag"], str(v)])
        continue
    out.append(str(v))
print("\0".join(out), end="")
PY
    call() { # SCRIPT JSON: render the argv from the sidecar and run it
        local s="$1"
        mapfile -d '' -t args < <(python3 -I "$T/render.py" "$DIR/$s.sh.schema.json" "$2")
        run "$s" "${args[@]}"
        [ "$RC" != 2 ] && pass "$s from the sidecar: $2 (exit $RC)" || fail "$s from the sidecar: $2" "$OUT"
    }
    call kvm-vm-host-info '{"json": true}'
    call kvm-vm-list '{"action": "list", "json": true}'
    call kvm-vm-list '{"action": "status", "name": "guest-01"}'
    call kvm-vm-console-log '{"name": "guest-02", "lines": 10, "grep": "x", "json": true}'
    call kvm-vm-host-devices '{"json": true, "class": "net"}'
    call kvm-vm-define '{"action": "define", "name": "g7", "memory": 512, "vcpus": 1, "firmware": "bios", "machine": "pc", "accel": "tcg", "autostart": "on", "watchdog": "i6300esb,reset", "preview": true, "devices": ["disk=byid:ata-EXAMPLE_HDD_5,bus=sata", "nic=br-lan,mac=52:54:00:00:07:01"]}'
    call kvm-vm-define '{"action": "from-record", "record_name": "guest-01", "preview": true}'
    for a in start shutdown poweroff reboot; do call kvm-vm-power "{\"action\": \"$a\", \"name\": \"guest-02\", \"preview\": true}"; done
    call kvm-vm-power '{"action": "shutdown", "name": "guest-02", "timeout": 30, "preview": true}'
    call kvm-vm-autostart '{"name": "guest-01", "value": "on", "preview": true}'
    call kvm-vm-disk-change '{"action": "attach", "name": "guest-01", "disk": "byid:ata-EXAMPLE_HDD_5", "options": ["bus=sata", "boot=3"], "preview": true}'
    call kvm-vm-disk-change '{"action": "detach", "name": "guest-01", "disk": "byid:ata-EXAMPLE_HDD_1", "preview": true}'
    call kvm-vm-device-change '{"action": "attach", "name": "guest-01", "addresses": ["08:00.0", "0000:08:00.1"], "preview": true}'
    call kvm-vm-device-change '{"action": "detach", "name": "guest-01", "addresses": ["0c:00.0"], "preview": true}'
else
    skip "schema checks (python3 not installed)"
fi

# --- install.sh --------------------------------------------------------------------
heading "install.sh"
I="$T/inst"
mkdir -p "$I/etc/ctrl-exec-agent"
printf '# allowlist\nother = /opt/ctrl-exec-scripts/other.sh' > "$I/etc/ctrl-exec-agent/scripts.conf"
printf '[agent]\nexecutor_socket = /run/ctrl-exec-executor.sock\n' > "$I/etc/ctrl-exec-agent/agent.conf"
cp "$I/etc/ctrl-exec-agent/agent.conf" "$T/agent.conf.orig"
inst() { OUT="$(KVMVM_INSTALL_ROOT="$I" KVMVM_ALLOW_NONROOT=1 sh "$DIR/install.sh" "$@" 2>&1)"; RC=$?; }
inst --dry-run
expect_eq "dry run exits 0" 0 "$RC"
[ ! -e "$I/opt" ] && [ ! -e "$I/var" ] && pass "dry run installs nothing" || fail "dry run installs nothing"
expect_eq "dry run leaves scripts.conf alone" "$(printf '# allowlist\nother = /opt/ctrl-exec-scripts/other.sh')" "$(cat "$I/etc/ctrl-exec-agent/scripts.conf")"
inst
expect_eq "install exits 0" 0 "$RC"
for s in $SCRIPTS; do
    [ -x "$I/opt/ctrl-exec-scripts/$s.sh" ] && pass "installed $s.sh" || fail "installed $s.sh"
    sc="$I/opt/ctrl-exec-scripts/$s.sh.schema.json"
    cmp -s "$DIR/$s.sh.schema.json" "$sc" && [ "$(stat -c %a "$sc")" = 644 ] && pass "  its sidecar, 644" || fail "  its sidecar, 644"
done
cmp -s "$DIR/kvm-vm-lib/kvm-vm-lib.sh" "$I/opt/ctrl-exec-scripts/kvm-vm-lib/kvm-vm-lib.sh" && pass "installed the library" || fail "installed the library"
C="$(cat "$I/etc/ctrl-exec-agent/scripts.conf")"
expect_has "the earlier last line is kept apart" "$C" $'other = /opt/ctrl-exec-scripts/other.sh\nkvm-vm-host-info'
expect_has "a read runs as kvm-vm-read" "$C" "kvm-vm-list = /opt/ctrl-exec-scripts/kvm-vm-list.sh profile=kvm-vm-read"
expect_has "a change runs as kvm-vm" "$C" "kvm-vm-define = /opt/ctrl-exec-scripts/kvm-vm-define.sh profile=kvm-vm"
expect_has "console-log is output=confidential" "$C" "kvm-vm-console-log = /opt/ctrl-exec-scripts/kvm-vm-console-log.sh profile=kvm-vm output=confidential"
expect_lacks "no entry for a sidecar or the library" "$C" "schema.json"
expect_lacks "  nor the library" "$C" "kvm-vm-lib"
expect_eq "state folder 755" 755 "$(stat -c %a "$I/var/lib/ctrl-exec-kvm-vm")"
expect_eq "records/ 755" 755 "$(stat -c %a "$I/var/lib/ctrl-exec-kvm-vm/records")"
expect_eq "tmp/ 700" 700 "$(stat -c %a "$I/var/lib/ctrl-exec-kvm-vm/tmp")"
expect_eq "snapshots/ and import/ 700" "700 700" "$(stat -c %a "$I/var/lib/ctrl-exec-kvm-vm/snapshots" "$I/var/lib/ctrl-exec-kvm-vm/import" | tr '\n' ' ' | sed 's/ $//')"
expect_has "the profile snippet: read profile" "$OUT" "  [profile kvm-vm-read]"
expect_has "  runs as nobody" "$OUT" "  run_as = nobody"
expect_has "  the root profile" "$OUT" "  [profile kvm-vm]"
expect_has "  writable state" "$OUT" "  writable = /var/lib/ctrl-exec-kvm-vm"
expect_lacks "  no caps" "$OUT" "caps ="
expect_eq "agent.conf is never edited" "$(cat "$T/agent.conf.orig")" "$(cat "$I/etc/ctrl-exec-agent/agent.conf")"
OUT2="$(KVM_VM_ROOT="$R" bash "$I/opt/ctrl-exec-scripts/kvm-vm-host-info.sh" show 2>&1)"
expect_has "an installed script finds its library" "$OUT2" "host: host-01"
inst
expect_has "second install changes nothing" "$OUT" "done: 0 changed"
sed -i 's/ output=confidential//' "$I/etc/ctrl-exec-agent/scripts.conf"
inst
expect_has "console-log without output=confidential is warned about" "$OUT" "has no output=confidential"
echo '# local edit' >> "$I/opt/ctrl-exec-scripts/kvm-vm-power.sh"
inst
expect_has "a changed script is replaced" "$OUT" "replaced /opt/ctrl-exec-scripts/kvm-vm-power.sh"
printf '[profile kvm-vm-read]\nrun_as = nobody\n[profile kvm-vm]\nrun_as = someone\n' >> "$I/etc/ctrl-exec-agent/agent.conf"
inst
expect_has "defined profiles are recognised" "$OUT" "[profile kvm-vm] defined in agent.conf"
expect_lacks "  no snippet then" "$OUT" "  writable ="
expect_has "run_as on the root profile is warned about" "$OUT" "[profile kvm-vm] sets run_as"
sed -i '/^kvm-vm-list = /d' "$I/etc/ctrl-exec-agent/scripts.conf"
echo 'kvm-vm-list = /somewhere/else.sh' >> "$I/etc/ctrl-exec-agent/scripts.conf"
inst
expect_has "an existing entry is reported, not changed" "$OUT" "scripts.conf has kvm-vm-list = /somewhere/else.sh, left as is"
TP="$T/toolpath"; mkdir -p "$TP"
for t in virsh ip flock; do printf '#!/bin/sh\nexit 0\n' > "$TP/$t"; chmod +x "$TP/$t"; done
OUT="$(KVMVM_TOOL_PATH="$TP" KVMVM_INSTALL_ROOT="$I" KVMVM_ALLOW_NONROOT=1 sh "$DIR/install.sh" --dry-run 2>&1)"
expect_has "a missing QEMU is warned about with its package" "$OUT" "qemu-system-x86_64 not found: install the Debian package qemu-system-x86"
expect_has "a missing OVMF is warned about" "$OUT" "install the Debian package ovmf"
expect_has "found tools are reported" "$OUT" "ok virsh found"
I2="$T/inst2"; mkdir -p "$I2/etc/ctrl-exec-agent"
echo '# allowlist' > "$I2/etc/ctrl-exec-agent/scripts.conf"
printf '[agent]\nscript_dirs = /srv/scripts\n' > "$I2/etc/ctrl-exec-agent/agent.conf"
OUT="$(KVMVM_INSTALL_ROOT="$I2" KVMVM_ALLOW_NONROOT=1 sh "$DIR/install.sh" 2>&1)"; RC=$?
expect_eq "script_dirs mismatch exits 1" 1 "$RC"
[ ! -e "$I2/opt" ] && [ ! -e "$I2/var" ] && pass "script_dirs mismatch installs nothing" || fail "script_dirs mismatch installs nothing"
OUT="$(KVMVM_INSTALL_ROOT="$I2" KVMVM_ALLOW_NONROOT=1 sh "$DIR/install.sh" --script-dir /srv/scripts 2>&1)"; RC=$?
expect_eq "--script-dir under script_dirs installs" 0 "$RC"
[ -x "$I2/srv/scripts/kvm-vm-define.sh" ] && pass "installed under the chosen folder" || fail "installed under the chosen folder"
expect_has "  executor_socket missing is warned about" "$OUT" "executor_socket is not set"
OUT="$(KVMVM_INSTALL_ROOT="$T/none" KVMVM_ALLOW_NONROOT=1 sh "$DIR/install.sh" 2>&1)"; RC=$?
expect_eq "no scripts.conf fails" 1 "$RC"
expect_has "  explained" "$OUT" "ctrl-exec agent not installed?"

echo
echo "Results: $PASS passed, $FAIL failed, $SKIP skipped"
if [ "$FAIL" -eq 0 ]; then echo "VERDICT: PASS"; exit 0; fi
echo "VERDICT: FAIL"
exit 1
