# Test report: kvm-vm (ce-agent-plugins)
Generated: 2026-12-01T18:23:55Z

## Static checks

  PASS  kvm-vm-host-info.sh parses (bash -n)
  PASS  kvm-vm-host-info.sh is executable
  PASS  kvm-vm-list.sh parses (bash -n)
  PASS  kvm-vm-list.sh is executable
  PASS  kvm-vm-console-log.sh parses (bash -n)
  PASS  kvm-vm-console-log.sh is executable
  PASS  kvm-vm-host-devices.sh parses (bash -n)
  PASS  kvm-vm-host-devices.sh is executable
  PASS  kvm-vm-define.sh parses (bash -n)
  PASS  kvm-vm-define.sh is executable
  PASS  kvm-vm-power.sh parses (bash -n)
  PASS  kvm-vm-power.sh is executable
  PASS  kvm-vm-autostart.sh parses (bash -n)
  PASS  kvm-vm-autostart.sh is executable
  PASS  kvm-vm-disk-change.sh parses (bash -n)
  PASS  kvm-vm-disk-change.sh is executable
  PASS  kvm-vm-device-change.sh parses (bash -n)
  PASS  kvm-vm-device-change.sh is executable
  PASS  library parses
  PASS  install.sh parses (sh -n)
  PASS  shellcheck clean

## Usage and plain tokens

  PASS  kvm-vm-host-info: no arguments exits 2
  PASS  kvm-vm-host-info: no arguments prints usage
  PASS  kvm-vm-host-info: unknown subcommand: exit 2
  PASS  kvm-vm-host-info: unknown subcommand: nothing read
  PASS  kvm-vm-list: no arguments exits 2
  PASS  kvm-vm-list: no arguments prints usage
  PASS  kvm-vm-list: unknown subcommand: exit 2
  PASS  kvm-vm-list: unknown subcommand: nothing read
  PASS  kvm-vm-console-log: no arguments exits 2
  PASS  kvm-vm-console-log: no arguments prints usage
  PASS  kvm-vm-console-log: unknown subcommand: exit 2
  PASS  kvm-vm-console-log: unknown subcommand: nothing read
  PASS  kvm-vm-host-devices: no arguments exits 2
  PASS  kvm-vm-host-devices: no arguments prints usage
  PASS  kvm-vm-host-devices: unknown subcommand: exit 2
  PASS  kvm-vm-host-devices: unknown subcommand: nothing read
  PASS  kvm-vm-define: no arguments exits 2
  PASS  kvm-vm-define: no arguments prints usage
  PASS  kvm-vm-define: unknown subcommand: exit 2
  PASS  kvm-vm-define: unknown subcommand: nothing read
  PASS  kvm-vm-power: no arguments exits 2
  PASS  kvm-vm-power: no arguments prints usage
  PASS  kvm-vm-power: unknown subcommand: exit 2
  PASS  kvm-vm-power: unknown subcommand: nothing read
  PASS  kvm-vm-autostart: no arguments exits 2
  PASS  kvm-vm-autostart: no arguments prints usage
  PASS  kvm-vm-autostart: unknown subcommand: exit 2
  PASS  kvm-vm-autostart: unknown subcommand: nothing read
  PASS  kvm-vm-disk-change: no arguments exits 2
  PASS  kvm-vm-disk-change: no arguments prints usage
  PASS  kvm-vm-disk-change: unknown subcommand: exit 2
  PASS  kvm-vm-disk-change: unknown subcommand: nothing read
  PASS  kvm-vm-device-change: no arguments exits 2
  PASS  kvm-vm-device-change: no arguments prints usage
  PASS  kvm-vm-device-change: unknown subcommand: exit 2
  PASS  kvm-vm-device-change: unknown subcommand: nothing read
  PASS  list status a/b: exit 2
  PASS  list status a/b: nothing read
  PASS  power start a/b: exit 2
  PASS  power start a/b: nothing read
  PASS  define --name a/b: exit 2
  PASS  define --name a/b: nothing read
  PASS  define device a/b: exit 2
  PASS  define device a/b: nothing read
  PASS  console-log --grep a/b: exit 2
  PASS  console-log --grep a/b: nothing read
  PASS  disk-change disk a/b: exit 2
  PASS  disk-change disk a/b: nothing read
  PASS  device-change address a/b: exit 2
  PASS  device-change address a/b: nothing read
  PASS  list status a\ b: exit 2
  PASS  list status a\ b: nothing read
  PASS  power start a\ b: exit 2
  PASS  power start a\ b: nothing read
  PASS  define --name a\ b: exit 2
  PASS  define --name a\ b: nothing read
  PASS  define device a\ b: exit 2
  PASS  define device a\ b: nothing read
  PASS  console-log --grep a\ b: exit 2
  PASS  console-log --grep a\ b: nothing read
  PASS  disk-change disk a\ b: exit 2
  PASS  disk-change disk a\ b: nothing read
  PASS  device-change address a\ b: exit 2
  PASS  device-change address a\ b: nothing read
  PASS  list status a\'b: exit 2
  PASS  list status a\'b: nothing read
  PASS  power start a\'b: exit 2
  PASS  power start a\'b: nothing read
  PASS  define --name a\'b: exit 2
  PASS  define --name a\'b: nothing read
  PASS  define device a\'b: exit 2
  PASS  define device a\'b: nothing read
  PASS  console-log --grep a\'b: exit 2
  PASS  console-log --grep a\'b: nothing read
  PASS  disk-change disk a\'b: exit 2
  PASS  disk-change disk a\'b: nothing read
  PASS  device-change address a\'b: exit 2
  PASS  device-change address a\'b: nothing read
  PASS  list status a\"b: exit 2
  PASS  list status a\"b: nothing read
  PASS  power start a\"b: exit 2
  PASS  power start a\"b: nothing read
  PASS  define --name a\"b: exit 2
  PASS  define --name a\"b: nothing read
  PASS  define device a\"b: exit 2
  PASS  define device a\"b: nothing read
  PASS  console-log --grep a\"b: exit 2
  PASS  console-log --grep a\"b: nothing read
  PASS  disk-change disk a\"b: exit 2
  PASS  disk-change disk a\"b: nothing read
  PASS  device-change address a\"b: exit 2
  PASS  device-change address a\"b: nothing read
  PASS  list status a\<b: exit 2
  PASS  list status a\<b: nothing read
  PASS  power start a\<b: exit 2
  PASS  power start a\<b: nothing read
  PASS  define --name a\<b: exit 2
  PASS  define --name a\<b: nothing read
  PASS  define device a\<b: exit 2
  PASS  define device a\<b: nothing read
  PASS  console-log --grep a\<b: exit 2
  PASS  console-log --grep a\<b: nothing read
  PASS  disk-change disk a\<b: exit 2
  PASS  disk-change disk a\<b: nothing read
  PASS  device-change address a\<b: exit 2
  PASS  device-change address a\<b: nothing read
  PASS  list status a\$b: exit 2
  PASS  list status a\$b: nothing read
  PASS  power start a\$b: exit 2
  PASS  power start a\$b: nothing read
  PASS  define --name a\$b: exit 2
  PASS  define --name a\$b: nothing read
  PASS  define device a\$b: exit 2
  PASS  define device a\$b: nothing read
  PASS  console-log --grep a\$b: exit 2
  PASS  console-log --grep a\$b: nothing read
  PASS  disk-change disk a\$b: exit 2
  PASS  disk-change disk a\$b: nothing read
  PASS  device-change address a\$b: exit 2
  PASS  device-change address a\$b: nothing read
  PASS  list status $'a\nb': exit 2
  PASS  list status $'a\nb': nothing read
  PASS  power start $'a\nb': exit 2
  PASS  power start $'a\nb': nothing read
  PASS  define --name $'a\nb': exit 2
  PASS  define --name $'a\nb': nothing read
  PASS  define device $'a\nb': exit 2
  PASS  define device $'a\nb': nothing read
  PASS  console-log --grep $'a\nb': exit 2
  PASS  console-log --grep $'a\nb': nothing read
  PASS  disk-change disk $'a\nb': exit 2
  PASS  disk-change disk $'a\nb': nothing read
  PASS  device-change address $'a\nb': exit 2
  PASS  device-change address $'a\nb': nothing read
  PASS  list status a\;b: exit 2
  PASS  list status a\;b: nothing read
  PASS  power start a\;b: exit 2
  PASS  power start a\;b: nothing read
  PASS  define --name a\;b: exit 2
  PASS  define --name a\;b: nothing read
  PASS  define device a\;b: exit 2
  PASS  define device a\;b: nothing read
  PASS  console-log --grep a\;b: exit 2
  PASS  console-log --grep a\;b: nothing read
  PASS  disk-change disk a\;b: exit 2
  PASS  disk-change disk a\;b: nothing read
  PASS  device-change address a\;b: exit 2
  PASS  device-change address a\;b: nothing read
  PASS  list status a\`b: exit 2
  PASS  list status a\`b: nothing read
  PASS  power start a\`b: exit 2
  PASS  power start a\`b: nothing read
  PASS  define --name a\`b: exit 2
  PASS  define --name a\`b: nothing read
  PASS  define device a\`b: exit 2
  PASS  define device a\`b: nothing read
  PASS  console-log --grep a\`b: exit 2
  PASS  console-log --grep a\`b: nothing read
  PASS  disk-change disk a\`b: exit 2
  PASS  disk-change disk a\`b: nothing read
  PASS  device-change address a\`b: exit 2
  PASS  device-change address a\`b: nothing read
  PASS  list status a\*b: exit 2
  PASS  list status a\*b: nothing read
  PASS  power start a\*b: exit 2
  PASS  power start a\*b: nothing read
  PASS  define --name a\*b: exit 2
  PASS  define --name a\*b: nothing read
  PASS  define device a\*b: exit 2
  PASS  define device a\*b: nothing read
  PASS  console-log --grep a\*b: exit 2
  PASS  console-log --grep a\*b: nothing read
  PASS  disk-change disk a\*b: exit 2
  PASS  disk-change disk a\*b: nothing read
  PASS  device-change address a\*b: exit 2
  PASS  device-change address a\*b: nothing read
  PASS  list status '': exit 2
  PASS  list status '': nothing read
  PASS  power start '': exit 2
  PASS  power start '': nothing read
  PASS  define --name '': exit 2
  PASS  define --name '': nothing read
  PASS  define device '': exit 2
  PASS  define device '': nothing read
  PASS  console-log --grep '': exit 2
  PASS  console-log --grep '': nothing read
  PASS  disk-change disk '': exit 2
  PASS  disk-change disk '': nothing read
  PASS  device-change address '': exit 2
  PASS  device-change address '': nothing read
  PASS  define: --name missing: exit 2
  PASS  define: --name missing: nothing read
  PASS  define: --name twice: exit 2
  PASS  define: --name twice: nothing read
  PASS  define: --memory not a number: exit 2
  PASS  define: --memory not a number: nothing read
  PASS  define: firmware other: exit 2
  PASS  define: firmware other: nothing read
  PASS  define: watchdog bad: exit 2
  PASS  define: watchdog bad: nothing read
  PASS  define: vol: is phase 2: exit 2
  PASS  define: vol: is phase 2: nothing read
  PASS  define: nic without mac: exit 2
  PASS  define: nic without mac: nothing read
  PASS  define: unknown device kind: exit 2
  PASS  define: unknown device kind: nothing read
  PASS  define: disk bus other: exit 2
  PASS  define: disk bus other: nothing read
  PASS  define: flag without value: exit 2
  PASS  define: flag without value: nothing read
  PASS  from-record: two names: exit 2
  PASS  from-record: two names: nothing read
  PASS  power: --timeout on start: exit 2
  PASS  power: --timeout on start: nothing read
  PASS  power: two names: exit 2
  PASS  power: two names: nothing read
  PASS  autostart: value other: exit 2
  PASS  autostart: value other: nothing read
  PASS  disk-change: detach with bus=: exit 2
  PASS  disk-change: detach with bus=: nothing read
  PASS  disk-change: boot twice: exit 2
  PASS  disk-change: boot twice: nothing read
  PASS  device-change: no address: exit 2
  PASS  device-change: no address: nothing read
  PASS  device-change: same address twice: exit 2
  PASS  device-change: same address twice: nothing read
  PASS  host-devices: class other: exit 2
  PASS  host-devices: class other: nothing read
  PASS  list: status without name: exit 2
  PASS  list: status without name: nothing read
  PASS  list: list with a name: exit 2
  PASS  list: list with a name: nothing read
  PASS  console-log: --lines not a number: exit 2
  PASS  console-log: --lines not a number: nothing read

## kvm-vm-host-info

  PASS  show exits 0
  PASS  host name
  PASS  /dev/kvm
  PASS  vmx and nested
  PASS  cpu topology
  PASS  memory
  PASS  huge pages
  PASS  numa
  PASS  libvirt version
  PASS  qemu version
  PASS  ovmf
  PASS  iommu
  PASS  vfio
  PASS  pool
  PASS  root on md over two NVMe disks: nvme0n1
  PASS  root on md over two NVMe disks: nvme1n1 (and swap)
  PASS  LVM on a SATA disk
  PASS  btrfs (major 0) by its source
  PASS  a disk with a holder
  PASS  a free disk is not reserved
  PASS  management bridge
  PASS  its port, with the PCI function
  PASS  VLAN on a bond
  PASS  the bond below it
  PASS  the bond's slaves
  PASS  a guest bridge is not reserved
  PASS  reserved NIC function
  PASS  reserved controller
  PASS  boot VGA
  PASS  result line last
  PASS  --json is valid JSON
  PASS    kvm true
  PASS    reserved disks
  PASS    iommu groups
  PASS    pool path
  PASS  missing parts: still exit 0
  PASS  OVMF absent with its package
  PASS  no /dev/kvm
  PASS  IOMMU off, with the kernel options
  PASS  libvirt unreachable
  PASS  reserve_disk from kvm-vm.conf
  PASS  reserve_pci from kvm-vm.conf
  PASS  a bad kvm-vm.conf line fails
  PASS    naming the line
  PASS  reads use only the read-only socket

## kvm-vm-host-devices

  PASS  list exits 0
  PASS  a free function
  PASS  lspci name
  PASS  a group of two: not free alone
  PASS  boot VGA reserved
  PASS  the management NIC's group partner
  PASS  assigned to a guest
  PASS  a group with a bridge: the bridge is ignored
  PASS  bridges are not listed on their own
  PASS  result line
  PASS  --class storage: only storage
  PASS  --json is valid JSON
  PASS    display functions
  PASS    group members
  PASS    free false
  PASS  IOMMU off: not free, with the kernel options

## kvm-vm-define

  PASS  preview exits 10
  PASS  preview heading
  PASS  preview: record lines
  PASS  preview: the XML
  PASS  preview: nothing changed
  PASS  preview: no change run
  PASS  preview XML is the golden XML
  SKIP  virt-xml-validate (not installed)
  PASS  define exits 0
  PASS  applied heading
  PASS  result line last
  PASS  the record is the golden record
  PASS    mode 644 (read by the nobody profile)
  PASS    tmp/ is 700
  PASS    no temporary files left
  PASS  the definition carries the marker with the record's hash
  PASS  autostart applied
  PASS  list: managed, record matches (the q35 iTCO libvirt adds is not a difference)
  PASS  list: the hand-made guest
  PASS  repeat exits 0
  PASS  repeat is NO CHANGE
  PASS  repeat: no change run
  PASS  from-record of a matching guest is NO CHANGE
  PASS  from-record defines a guest libvirt lost
  PASS    the same definition (round trip)
  PASS  from-record without a record exits 4
  PASS  a change exits 0
  PASS    removed line
  PASS    added line
  PASS    the previous record is kept
  PASS    the UUID is kept
  PASS  change of a running guest: exit 3
  PASS  change of a running guest: says why
  PASS  change of a running guest: nothing changed
  PASS  change of a paused guest: exit 3
  PASS  change of a paused guest: says why
  PASS  change of a paused guest: nothing changed
  PASS  change of a guest with a save image: exit 3
  PASS  change of a guest with a save image: says why
  PASS  change of a guest with a save image: nothing changed

## kvm-vm-define: refusals

  PASS  name of a hand-made guest: exit 3
  PASS  name of a hand-made guest: says why
  PASS  name of a hand-made guest: nothing changed
  PASS  memory below 64: exit 3
  PASS  memory below 64: says why
  PASS  memory below 64: nothing changed
  PASS  memory above the host's: exit 3
  PASS  memory above the host's: says why
  PASS  memory above the host's: nothing changed
  PASS  vcpus above the host's: exit 3
  PASS  vcpus above the host's: says why
  PASS  vcpus above the host's: nothing changed
  PASS  itco on pc: exit 3
  PASS  itco on pc: says why
  PASS  itco on pc: nothing changed
  PASS  a partition: exit 3
  PASS  a partition: says why
  PASS  a partition: nothing changed
  PASS  a dm device: exit 3
  PASS  a dm device: says why
  PASS  a dm device: nothing changed
  PASS  an md device: exit 3
  PASS  an md device: says why
  PASS  an md device: nothing changed
  PASS  the host's root disk: exit 3
  PASS  the host's root disk: says why
  PASS  the host's root disk: nothing changed
  PASS  an LVM disk: exit 3
  PASS  an LVM disk: says why
  PASS  an LVM disk: nothing changed
  PASS  a disk with a holder: exit 3
  PASS  a disk with a holder: says why
  PASS  a disk with a holder: nothing changed
  PASS  a disk in another guest under another name: exit 3
  PASS  a disk in another guest under another name: says why
  PASS  a disk in another guest under another name: nothing changed
  PASS  one disk under two names: exit 3
  PASS  one disk under two names: says why
  PASS  one disk under two names: nothing changed
  PASS  the same by-id twice: exit 3
  PASS  the same by-id twice: says why
  PASS  the same by-id twice: nothing changed
  PASS  a MAC of a host interface: exit 3
  PASS  a MAC of a host interface: says why
  PASS  a MAC of a host interface: nothing changed
  PASS  a MAC of another guest: exit 3
  PASS  a MAC of another guest: says why
  PASS  a MAC of another guest: nothing changed
  PASS  a multicast MAC: exit 3
  PASS  a multicast MAC: says why
  PASS  a multicast MAC: nothing changed
  PASS  MTU above the bridge's: exit 3
  PASS  MTU above the bridge's: says why
  PASS  MTU above the bridge's: nothing changed
  PASS  MTU below 576: exit 3
  PASS  MTU below 576: says why
  PASS  MTU below 576: nothing changed
  PASS  not a bridge: exit 3
  PASS  not a bridge: says why
  PASS  not a bridge: nothing changed
  PASS  boot order twice: exit 3
  PASS  boot order twice: says why
  PASS  boot order twice: nothing changed
  PASS  boot order 40: exit 3
  PASS  boot order 40: says why
  PASS  boot order 40: nothing changed
  PASS  nine NICs: exit 3
  PASS  nine NICs: says why
  PASS  nine NICs: nothing changed
  PASS  a group of two named alone: exit 3
  PASS  a group of two named alone: says why
  PASS  a group of two named alone: nothing changed
  PASS  the boot VGA: exit 3
  PASS  the boot VGA: says why
  PASS  the boot VGA: nothing changed
  PASS  the management NIC: exit 3
  PASS  the management NIC: says why
  PASS  the management NIC: nothing changed
  PASS  the controller of a disk in use: exit 3
  PASS  the controller of a disk in use: says why
  PASS  the controller of a disk in use: nothing changed
  PASS  a bond slave (a management interface below a VLAN): exit 3
  PASS  a bond slave (a management interface below a VLAN): says why
  PASS  a bond slave (a management interface below a VLAN): nothing changed
  PASS  a device in another guest: exit 3
  PASS  a device in another guest: says why
  PASS  a device in another guest: nothing changed
  PASS  a PCI bridge: exit 3
  PASS  a PCI bridge: says why
  PASS  a PCI bridge: nothing changed
  PASS  every reason is named: exit 3
  PASS  every reason is named: says why
  PASS  every reason is named: nothing changed
  PASS  a missing by-id name: exit 4
  PASS  a missing by-id name: says why
  PASS  a missing by-id name: nothing changed
  PASS  a missing bridge: exit 4
  PASS  a missing bridge: says why
  PASS  a missing bridge: nothing changed
  PASS  an unknown PCI address: exit 4
  PASS  an unknown PCI address: says why
  PASS  an unknown PCI address: nothing changed
  PASS  kvm without /dev/kvm: exit 3
  PASS  kvm without /dev/kvm: says why
  PASS  kvm without /dev/kvm: nothing changed
  PASS  uefi without OVMF: exit 3
  PASS  uefi without OVMF: says why
  PASS  uefi without OVMF: nothing changed
  PASS  vfio-pci not available: exit 3
  PASS  vfio-pci not available: says why
  PASS  vfio-pci not available: nothing changed
  PASS  vfio-pci as a module of the running kernel is enough
  PASS  IOMMU off: exit 3
  PASS  IOMMU off: says why
  PASS  IOMMU off: nothing changed
  PASS  a whole group, named together, is accepted
  PASS    as managed hostdevs
  PASS    the MTU of the bridge
  PASS    bios: no firmware attribute
  PASS  kvm: host-passthrough CPU
  PASS  kvm: domain type kvm
  PASS  scsi: a virtio-scsi controller
  PASS  scsi then sata: sda, sdb

## kvm-vm-define: rollback and records

  PASS  virsh define fails (new guest): exit 1
  PASS  virsh define fails (new guest): says why
  PASS  virsh define fails (new guest): nothing changed
  PASS  virsh define fails (a change): exit 1
  PASS  virsh define fails (a change): says why
  PASS  virsh define fails (a change): nothing changed
  PASS  record cannot be written: exit 1
  PASS    says the previous definition was defined again
  PASS    the definition is the previous one
  PASS    the record is unchanged
  PASS  new guest, record cannot be written: exit 1
  PASS    the new guest was undefined again
  PASS    no guest-05 in libvirt
  PASS  a damaged record: exit 3
  PASS  a damaged record: says why
  PASS  a damaged record: nothing changed
  PASS  an unknown record key: exit 3
  PASS  an unknown record key: says why
  PASS  an unknown record key: nothing changed
  PASS  a record without vcpus: exit 3
  PASS  a record without vcpus: says why
  PASS  a record without vcpus: nothing changed
  PASS  a record naming another guest: exit 3
  PASS  a record naming another guest: says why
  PASS  a record naming another guest: nothing changed
  PASS  a record is checked like arguments: exit 3
  PASS  a record is checked like arguments: says why
  PASS  a record is checked like arguments: nothing changed
  PASS  list: record differs
  PASS  status names the difference
  PASS    a NIC without an MTU shows no empty mtu=
  PASS    nor at the end
  PASS  a change while the definition differs: exit 3
  PASS  a change while the definition differs: says why
  PASS  a change while the definition differs: nothing changed
  PASS  disk-change while the definition differs: exit 3
  PASS  disk-change while the definition differs: says why
  PASS  disk-change while the definition differs: nothing changed
  PASS  define with the record's own values repairs it
  PASS    record matches again

## kvm-vm-power

  PASS  start --preview exits 10
  PASS    nothing changed
  PASS  start exits 0
  PASS    applied
  PASS    running
  PASS  start again is NO CHANGE
  PASS    exit 0
  PASS  reboot exits 0
  PASS    the request was sent
  PASS  a guest that ignores ACPI: exit 1
  PASS    says it did not stop
  PASS  shutdown exits 0
  PASS    stopped
  PASS  shutdown again is NO CHANGE
  PASS  poweroff of a shut-off guest is NO CHANGE
  PASS  reboot of a shut-off guest: exit 3
  PASS  reboot of a shut-off guest: says why
  PASS  reboot of a shut-off guest: nothing changed
  PASS  poweroff
  PASS    shut off
  PASS  timeout 5: exit 3
  PASS  timeout 5: says why
  PASS  timeout 5: nothing changed
  PASS  an unknown guest: exit 4
  PASS  an unknown guest: says why
  PASS  an unknown guest: nothing changed
  PASS  start of a paused guest: exit 3
  PASS  start of a paused guest: says why
  PASS  start of a paused guest: nothing changed
  PASS  start of a managed guest whose disk became reserved: exit 3
  PASS  start of a managed guest whose disk became reserved: says why
  PASS  start of a managed guest whose disk became reserved: nothing changed
  PASS  an unmanaged guest is acted on
  PASS  virsh start fails: exit 1
  PASS  virsh start fails: says why
  PASS  virsh start fails: nothing changed

## kvm-vm-autostart

  PASS  preview exits 10
  PASS    nothing changed
  PASS  set on exits 0
  PASS    libvirt autostart on
  PASS    the record follows
  PASS    the record still matches (marker updated)
  PASS  set on again is NO CHANGE
  PASS  define with autostart on is NO CHANGE after set
  PASS  an unmanaged guest is acted on
  PASS    no record made for it
  PASS  virsh metadata fails: exit 1
  PASS  virsh metadata fails: says why
  PASS  virsh metadata fails: nothing changed
  PASS  an unknown guest: exit 4
  PASS  an unknown guest: says why
  PASS  an unknown guest: nothing changed

## kvm-vm-disk-change

  PASS  preview exits 10
  PASS    the added record line
  PASS    nothing changed
  PASS  attach exits 0
  PASS    in the record
  PASS    in the definition
  PASS  attach again is NO CHANGE
  PASS  the same disk with another bus: exit 3
  PASS  the same disk with another bus: says why
  PASS  the same disk with another bus: nothing changed
  PASS  a disk of the host: exit 3
  PASS  a disk of the host: says why
  PASS  a disk of the host: nothing changed
  PASS  a hand-made guest: exit 3
  PASS  a hand-made guest: says why
  PASS  a hand-made guest: nothing changed
  PASS  an unknown guest: exit 4
  PASS  an unknown guest: says why
  PASS  an unknown guest: nothing changed
  PASS  a running guest: exit 3
  PASS  a running guest: says why
  PASS  a running guest: nothing changed
  PASS  detach exits 0
  PASS    removed from the record
  PASS    gone from the definition
  PASS  detach again: exit 4
  PASS  detach again: says why
  PASS  detach again: nothing changed

## kvm-vm-device-change

  PASS  attach a whole group exits 0
  PASS    both in the record
  PASS  attach of a function it has is NO CHANGE
  PASS  detach one function of the group: exit 3
  PASS  detach one function of the group: says why
  PASS  detach one function of the group: nothing changed
  PASS  attach a reserved function: exit 3
  PASS  attach a reserved function: says why
  PASS  attach a reserved function: nothing changed
  PASS  attach an unknown address: exit 4
  PASS  attach an unknown address: says why
  PASS  attach an unknown address: nothing changed
  PASS  detach a function it does not have: exit 4
  PASS  detach a function it does not have: says why
  PASS  detach a function it does not have: nothing changed
  PASS  detach --preview exits 10
  PASS  detach the group exits 0
  PASS    gone from the record

## kvm-vm-list

  PASS  status exits 0
  PASS  state and reason
  PASS  machine as libvirt has it
  PASS  accel
  PASS  firmware
  PASS  disk
  PASS  NIC, saved and live
  PASS  watchdog
  PASS  console log with its size
  PASS  the record
  PASS  a hand-made guest: hostdev with its group
  PASS    disk by another name
  PASS    record none
  PASS    no serial log
  PASS  status of an unknown guest: exit 4
  PASS  status of an unknown guest: says why
  PASS  status of an unknown guest: nothing changed
  PASS  status of a guest libvirt lost: exit 4
  PASS  status of a guest libvirt lost: says why
  PASS  status of a guest libvirt lost: nothing changed
  PASS  list --json is valid JSON
  PASS    guests
  PASS    record of guest-01
  PASS  status --json is valid JSON
  PASS    nic mtu
  PASS    disk source
  PASS    memory
  PASS    record lines
  PASS  list and status use only the read-only socket

## kvm-vm-console-log

  PASS  tail exits 0
  PASS  the lines, escape sequences removed, control characters replaced, tab kept, result last
  PASS  terminal escape sequences are removed entirely
  PASS    no ?[ left
  PASS  --lines 2
  PASS  --grep is a fixed string
  PASS  --grep never a pattern
  PASS  --json is valid JSON
  PASS    lines
  PASS  an unknown guest: exit 4
  PASS  an unknown guest: says why
  PASS  an unknown guest: nothing changed
  PASS  a guest without a log: exit 4
  PASS  a guest without a log: says why
  PASS  a guest without a log: nothing changed
  PASS  --lines 0: exit 3
  PASS  --lines 0: says why
  PASS  --lines 0: nothing changed
  PASS  --lines 2001: exit 3
  PASS  --lines 2001: says why
  PASS  --lines 2001: nothing changed

## Lock and libvirt connections

  PASS  a held lock: exit 1
  PASS    says busy
  PASS  after the lock is free: defined
  PASS  every read uses virsh -r
  PASS  no change on the read-only socket

## Schema sidecars

  PASS  kvm-vm-host-info sidecar is consistent with the script
  PASS  kvm-vm-list sidecar is consistent with the script
  PASS  kvm-vm-console-log sidecar is consistent with the script
  PASS  kvm-vm-host-devices sidecar is consistent with the script
  PASS  kvm-vm-define sidecar is consistent with the script
  PASS  kvm-vm-power sidecar is consistent with the script
  PASS  kvm-vm-autostart sidecar is consistent with the script
  PASS  kvm-vm-disk-change sidecar is consistent with the script
  PASS  kvm-vm-device-change sidecar is consistent with the script
  PASS  sidecar patterns admit plain tokens only
  PASS  kvm-vm-host-info from the sidecar: {"json": true} (exit 0)
  PASS  kvm-vm-list from the sidecar: {"action": "list", "json": true} (exit 0)
  PASS  kvm-vm-list from the sidecar: {"action": "status", "name": "guest-01"} (exit 0)
  PASS  kvm-vm-console-log from the sidecar: {"name": "guest-02", "lines": 10, "grep": "x", "json": true} (exit 4)
  PASS  kvm-vm-host-devices from the sidecar: {"json": true, "class": "net"} (exit 0)
  PASS  kvm-vm-define from the sidecar: {"action": "define", "name": "g7", "memory": 512, "vcpus": 1, "firmware": "bios", "machine": "pc", "accel": "tcg", "autostart": "on", "watchdog": "i6300esb,reset", "preview": true, "devices": ["disk=byid:ata-EXAMPLE_HDD_5,bus=sata", "nic=br-lan,mac=52:54:00:00:07:01"]} (exit 10)
  PASS  kvm-vm-define from the sidecar: {"action": "from-record", "record_name": "guest-01", "preview": true} (exit 0)
  PASS  kvm-vm-power from the sidecar: {"action": "start", "name": "guest-02", "preview": true} (exit 0)
  PASS  kvm-vm-power from the sidecar: {"action": "shutdown", "name": "guest-02", "preview": true} (exit 10)
  PASS  kvm-vm-power from the sidecar: {"action": "poweroff", "name": "guest-02", "preview": true} (exit 10)
  PASS  kvm-vm-power from the sidecar: {"action": "reboot", "name": "guest-02", "preview": true} (exit 10)
  PASS  kvm-vm-power from the sidecar: {"action": "shutdown", "name": "guest-02", "timeout": 30, "preview": true} (exit 10)
  PASS  kvm-vm-autostart from the sidecar: {"name": "guest-01", "value": "on", "preview": true} (exit 10)
  PASS  kvm-vm-disk-change from the sidecar: {"action": "attach", "name": "guest-01", "disk": "byid:ata-EXAMPLE_HDD_5", "options": ["bus=sata", "boot=3"], "preview": true} (exit 10)
  PASS  kvm-vm-disk-change from the sidecar: {"action": "detach", "name": "guest-01", "disk": "byid:ata-EXAMPLE_HDD_1", "preview": true} (exit 10)
  PASS  kvm-vm-device-change from the sidecar: {"action": "attach", "name": "guest-01", "addresses": ["08:00.0", "0000:08:00.1"], "preview": true} (exit 10)
  PASS  kvm-vm-device-change from the sidecar: {"action": "detach", "name": "guest-01", "addresses": ["0c:00.0"], "preview": true} (exit 4)

## install.sh

  PASS  dry run exits 0
  PASS  dry run installs nothing
  PASS  dry run leaves scripts.conf alone
  PASS  install exits 0
  PASS  installed kvm-vm-host-info.sh
  PASS    its sidecar, 644
  PASS  installed kvm-vm-list.sh
  PASS    its sidecar, 644
  PASS  installed kvm-vm-console-log.sh
  PASS    its sidecar, 644
  PASS  installed kvm-vm-host-devices.sh
  PASS    its sidecar, 644
  PASS  installed kvm-vm-define.sh
  PASS    its sidecar, 644
  PASS  installed kvm-vm-power.sh
  PASS    its sidecar, 644
  PASS  installed kvm-vm-autostart.sh
  PASS    its sidecar, 644
  PASS  installed kvm-vm-disk-change.sh
  PASS    its sidecar, 644
  PASS  installed kvm-vm-device-change.sh
  PASS    its sidecar, 644
  PASS  installed the library
  PASS  the earlier last line is kept apart
  PASS  a read runs as kvm-vm-read
  PASS  a change runs as kvm-vm
  PASS  console-log is output=confidential
  PASS  no entry for a sidecar or the library
  PASS    nor the library
  PASS  state folder 755
  PASS  records/ 755
  PASS  tmp/ 700
  PASS  snapshots/ and import/ 700
  PASS  the profile snippet: read profile
  PASS    runs as nobody
  PASS    the root profile
  PASS    writable state
  PASS    no caps
  PASS  agent.conf is never edited
  PASS  an installed script finds its library
  PASS  second install changes nothing
  PASS  console-log without output=confidential is warned about
  PASS  a changed script is replaced
  PASS  defined profiles are recognised
  PASS    no snippet then
  PASS  run_as on the root profile is warned about
  PASS  an existing entry is reported, not changed
  PASS  a missing QEMU is warned about with its package
  PASS  a missing OVMF is warned about
  PASS  found tools are reported
  PASS  script_dirs mismatch exits 1
  PASS  script_dirs mismatch installs nothing
  PASS  --script-dir under script_dirs installs
  PASS  installed under the chosen folder
  PASS    executor_socket missing is warned about
  PASS  no scripts.conf fails
  PASS    explained

Results: 755 passed, 0 failed, 1 skipped
VERDICT: PASS
