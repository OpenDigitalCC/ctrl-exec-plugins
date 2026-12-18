---
title: kvm-vm
subtitle: Define, run and equip libvirt KVM guests on a Debian host through its ctrl-exec agent
brand: odcc
---

# kvm-vm

## Purpose

A Debian host runs KVM guests under libvirt (`qemu:///system`). This plugin
reads the host's ability to run guests, defines a guest from checked values,
runs it (start, clean shutdown, power off, reboot, autostart), reads its
serial console, and hands it whole host disks and PCI devices, all through
the host's ctrl-exec agent. It never takes raw domain XML, a path, a shell
fragment or free text: every argument is a plain token, and the domain XML
is generated from checked values.

This is phase 1 of the design in `DESIGN.md`: the bootstrap short list of
R-057 (a small Debian host whose one job is to start one VM with whole disks
and devices) with the detach half of each attach. Volumes, snapshots, NIC
changes, undefine, suspend, stats and confinement are later phases.

| Script | What it does | Changes |
|---|---|---|
| `kvm-vm-host-info` | KVM, CPU, memory, huge pages, NUMA, libvirt and QEMU versions, OVMF, IOMMU, vfio-pci, the storage pool, and what the plugin treats as the host's own (disks in use, management interfaces, their PCI functions, the boot VGA) | no |
| `kvm-vm-list` | every guest (state, vCPUs, memory, autostart, managed, record), or one guest in detail | no |
| `kvm-vm-console-log` | the tail of a guest's serial console log | no |
| `kvm-vm-host-devices` | the host's PCI functions with their IOMMU groups and whether each may be passed through | no |
| `kvm-vm-define` | a guest from checked values, or again from its record | yes |
| `kvm-vm-power` | start, shutdown (with a time limit), poweroff, reboot | yes |
| `kvm-vm-autostart` | start with the host, or not | yes |
| `kvm-vm-disk-change` | a whole host disk, by its `/dev/disk/by-id` name, attached to or detached from a shut-off guest | yes |
| `kvm-vm-device-change` | PCI functions (whole IOMMU groups) attached to or detached from a shut-off guest | yes |

Status
: bench-proven (TCG) is the target; see Tests for what has been proven
  where. A real host (a GPU host for passthrough, or a cluster disk host's
  bootstrap layer) proves the `kvm` accelerator, real passthrough and
  autostart after a power cut.

### Managed guests and the record

A guest `kvm-vm-define` made is *managed*: the plugin keeps its record in
`/var/lib/ctrl-exec-kvm-vm/records/<name>` (one canonical `key=value` line
per value, the devices in call order), and the saved definition carries a
marker with the record's sha256:

```
# kvm-vm record: written by kvm-vm; change it only through kvm-vm
format=1
name=guest-01
uuid=6f1c2d3e-0000-4000-8000-000000000001
memory=2048
vcpus=2
firmware=uefi
machine=q35
accel=kvm
autostart=on
watchdog=itco,reset
disk=byid:ata-EXAMPLE_HDD_1,bus=virtio,boot=2
nic=br0,mac=52:54:00:00:01:01,model=virtio,mtu=1500,boot=1
hostdev=0000:03:00.0
```

The reads compare each managed guest's saved definition with its record
(`record: matches` or `differs`, naming each differing line). A definition
changed behind the plugin's back (`virsh edit`, `kvm-net-nic-attach`) shows
`differs`, and every hardware change of that guest is refused until it is
defined again from the record's own values (`kvm-vm-define` with the same
values, or `from-record`). A guest the plugin did not define is never adopted
or overwritten: power and autostart act on it, the hardware changes refuse it.

Hardware changes (define, disk and device attach and detach) are made only
to a shut-off guest's saved definition. There is no hot-plug.

### Reserved host resources

Recognised on every call from the running host, never cached:

- disks in use: the devices under every mount (`/proc/self/mountinfo`) and
  swap, followed through partitions and `slaves` (md, LVM, dm-crypt) to the
  whole disks; a disk with a holder; `reserve_disk=` lines
- management interfaces: every interface with a global address or the
  default route, and its bridge ports, VLAN parents and bond slaves
- PCI functions: those behind the management interfaces, the controllers of
  the disks in use, the boot VGA, `reserve_pci=` lines

`/etc/ctrl-exec-kvm-vm/kvm-vm.conf` (optional, root-owned, 0644) can only add
reservations, and names the storage pool:

```
pool=default
reserve_disk=ata-EXAMPLE_HDD_6
reserve_pci=0000:07:00.0
```

A line it does not know makes every script fail (exit 1) naming the line,
so a mistyped reservation is never silently ignored.

## Dependencies

| Debian 13 package | For |
|---|---|
| `libvirt-daemon-system`, `libvirt-clients` | libvirtd, `virsh` |
| `qemu-system-x86` | QEMU |
| `ovmf` | `firmware uefi` guests (refused without it) |
| `util-linux` | `flock` (every change takes the plugin's lock) |
| `iproute2`, `bash` (4.4+), `coreutils`, `grep`, `sed`, an `awk` | base |
| `pciutils` (optional) | device names in `kvm-vm-host-devices` |

No compiler, no jq, no Perl module, no xmllint: the bootstrap host has a base
Debian. On the host itself: VT-x or AMD-V for `accel kvm`, and the IOMMU on
the kernel command line (`intel_iommu=on` or `amd_iommu=on`, `iommu=pt`) for
passthrough. The plugin never prepares the host (kernel command line, vfio
modules, huge pages, packages, libvirt configuration); `kvm-vm-host-info`
reports each.

## Installation

### install.sh

As root on the host, from a copy of this folder (the agent-plugins `.deb`
puts one in `/usr/share/ctrl-exec/plugins/ce-agent-plugins/kvm-vm`):

```
sh install.sh --dry-run
sh install.sh
```

It installs the nine scripts, their library (`kvm-vm-lib/`) and each
script's schema sidecar into `/opt/ctrl-exec-scripts` (`--script-dir` for
another folder; it stops when `agent.conf` has a `script_dirs` that does
not contain it), creates `/var/lib/ctrl-exec-kvm-vm` with `records/` (755),
`tmp/`, `snapshots/` and `import/` (700), appends the `scripts.conf` entries
it does not find, warns about each missing package, and checks each
installed file with `bash -n`. An existing `scripts.conf` entry of the same
name is reported, never changed. `agent.conf` is never edited.

### Profiles

Two profiles, applied by the executor (`executor_socket` set). `install.sh`
prints this snippet when they are missing; add it to `agent.conf`:

```ini
[profile kvm-vm-read]
# the reads: libvirt's read-only socket is open to any local user, and
# /sys, /proc and the plugin's records are world-readable; no root, no caps
run_as = nobody
no_new_privileges = yes

[profile kvm-vm]
# no run_as: the changes and the console log run as root (qemu:///system
# read-write, the root-owned console log, the plugin's state); no caps:
# virsh asks libvirtd, which does the work
writable = /var/lib/ctrl-exec-kvm-vm
no_new_privileges = yes
```

| Scripts | Profile | Root | Caps |
|---|---|---|---|
| `kvm-vm-host-info`, `-list`, `-host-devices` | `kvm-vm-read` | no | none |
| `kvm-vm-console-log` | `kvm-vm` (the log is root's, 0600) | yes | none |
| every change script | `kvm-vm` | yes | none |

The records are world-readable (0644 files in a 0755 folder) because the
reads run as `nobody` and compare them with the definitions; they hold no
secret (every value also travels as an argument). Whether these profiles
need a capability on a real host is a bench step: a failing step adds the
one capability it names.

## scripts.conf

As `install.sh` appends them:

```
kvm-vm-host-info = /opt/ctrl-exec-scripts/kvm-vm-host-info.sh profile=kvm-vm-read
kvm-vm-list = /opt/ctrl-exec-scripts/kvm-vm-list.sh profile=kvm-vm-read
kvm-vm-host-devices = /opt/ctrl-exec-scripts/kvm-vm-host-devices.sh profile=kvm-vm-read
kvm-vm-console-log = /opt/ctrl-exec-scripts/kvm-vm-console-log.sh profile=kvm-vm output=confidential
kvm-vm-define = /opt/ctrl-exec-scripts/kvm-vm-define.sh profile=kvm-vm
kvm-vm-power = /opt/ctrl-exec-scripts/kvm-vm-power.sh profile=kvm-vm
kvm-vm-autostart = /opt/ctrl-exec-scripts/kvm-vm-autostart.sh profile=kvm-vm
kvm-vm-disk-change = /opt/ctrl-exec-scripts/kvm-vm-disk-change.sh profile=kvm-vm
kvm-vm-device-change = /opt/ctrl-exec-scripts/kvm-vm-device-change.sh profile=kvm-vm
```

A reads-only grant is the first three. `kvm-vm-console-log` is
`output=confidential`: what a guest prints cannot be redacted, so its output
is never stored by the dispatcher and the script runs synchronously only
(agent 0.13.0 or later); it can be left out of a broad read grant. Who may
call what is ctrl-exec's job: the allowlist, `dispatchers=`, the auth hook,
and the argument hook with the sidecars (`kvm-vm-power`'s action is an
`enum`, so a hook can allow `start` and `shutdown` alone).

## Subcommands

Conventions, all scripts:

- The first argument selects the operation; no arguments or an unknown one
  prints usage on stderr and exits 2.
- Arguments are plain tokens: letters, digits and `_ . , : = @ + -`. Any
  other character (a `/`, a space, a quote, `<`, `$`, a newline) is exit 2
  before anything is read. No script reads stdin.
- Reads print text, one result line last (`ok: ...`); `--json` prints one
  object. Changes print a heading (`APPLIED - ...`, `NO CHANGE - ...` or
  `PREVIEW - nothing changed`), what was or would be done, and one result
  line last. A refusal prints `<script>: refused: <every reason>` on stderr,
  a not-found `<script>: not found: <what>`.
- Every change takes `--preview` (every check runs, the plan is printed,
  nothing changes) and an exclusive lock on
  `/var/lib/ctrl-exec-kvm-vm/lock` (30 s, then exit 1 `busy`). Repeating a
  change that is in place is `NO CHANGE`.

| Exit | Meaning |
|---|---|
| 0 | done, or no change needed |
| 1 | failed (a tool failed; nothing changed unless the output says what was rolled back) |
| 2 | usage |
| 3 | refused |
| 4 | not found |
| 10 | preview |

`kvm-vm-host-info.sh show [--json]`
: The facts listed under Purpose. A missing tool or package is reported
  `absent` with its Debian package (exit 0).

`kvm-vm-list.sh list [--json]`
: Every guest: name, state, vCPUs, memory (MiB), autostart, managed,
  record (`matches`, `differs`, `none`).

`kvm-vm-list.sh status NAME [--json]`
: State and reason, vCPUs, memory, firmware, machine, accel, autostart,
  managed-save image; disks (target, bus, `byid:`/`vol:`/other source,
  boot); NICs (MAC, bridge, model, MTU, link, boot, saved and/or live); PCI
  devices with their IOMMU group; watchdog; the console log file and size;
  the record state with each differing line; the record of a managed guest.
  Unknown guest: exit 4 (with a hint when the plugin still holds its record).

`kvm-vm-console-log.sh tail NAME [--lines N] [--grep TOKEN] [--json]`
: The last N lines (1-2000, default 200) of
  `/var/log/libvirt/qemu/<NAME>-serial0.log`. `--grep` keeps the lines that
  contain TOKEN, a fixed string. Terminal escape sequences are removed;
  other control characters except tab become
  `?`. Unknown guest or no log file: exit 4.

`kvm-vm-host-devices.sh list [--json] [--class net|storage|display|all]`
: Each PCI function (bridges only as group members): address, class, vendor
  and device, name, driver, IOMMU group and its members, `reserved` with the
  reason, `assigned` with the guests, and `free` (yes, or no with every
  reason) by the passthrough rules below for that function alone.

`kvm-vm-define.sh define --name NAME --memory MIB --vcpus N --firmware uefi|bios [--machine q35|pc] [--accel kvm|tcg] [--autostart on|off] [--watchdog MODEL,ACTION] [--preview] DEVICE...`
: DEVICE is `disk=byid:ID[,bus=virtio|scsi|sata][,boot=N]`,
  `nic=BRIDGE,mac=MAC[,model=virtio|e1000e][,mtu=N][,boot=N]` or
  `hostdev=ADDR`. Defaults: `q35`, `kvm`, autostart `off`, bus `virtio`,
  model `virtio`, a NIC's MTU its bridge's (so a card is always told the size
  of its network). Watchdog MODEL `i6300esb` or `itco` (q35 only), ACTION
  `reset`, `poweroff`, `pause` or `none`. Limits: 16 disks, 8 NICs, 8 PCI
  devices, boot orders unique 1-32, no source twice.
: The generated XML: `<domain type='kvm'>` (or `'qemu'` with `tcg`),
  `host-passthrough` CPU under KVM, UEFI as `<os firmware='efi'>` without
  secure boot, one serial console logged to
  `/var/log/libvirt/qemu/<name>-serial0.log`, a virtio RNG, no graphics, no
  guest agent channel, the marker. A by-id disk is `type='block'`, raw,
  `cache='none' io='native' discard='unmap'`; a PCI device is a
  `managed='yes'` hostdev.
: Refused (exit 3, every reason named): a name used by a guest the plugin did
  not define; a guest not shut off (running, paused, or with a managed-save
  image) when the record changes; a managed guest whose definition differs
  from its record unless the values are the record's own; memory outside 64
  MiB to the host's memory; more vCPUs than the host has; `uefi` without
  OVMF; `kvm` without `/dev/kvm`; `itco` on `pc`; a disk that is a partition,
  a dm or md device, in use on the host, or in another guest's saved or
  running definition under any of its names (compared by major:minor); a MAC
  that is multicast, zero, or in use by a host interface or another guest;
  an MTU outside 576-9216 or above the bridge's; a device that is not a
  bridge; the passthrough rules. Not found (exit 4): a by-id name, a bridge,
  a PCI address.
: Applied as: checks, new record, XML, `virsh define`, the record renamed
  into place (the previous one kept as `<name>.prev`), autostart. If
  `virsh define` fails nothing changed; if the record cannot be written the
  previous definition is defined again (or the new guest undefined) and the
  exit is 1. The UUID is made once and kept, so a redefinition keeps the
  guest's identity and NVRAM.

`kvm-vm-define.sh from-record NAME [--preview]`
: Defines the guest from its stored record, every line checked as an
  argument would be (a line that fails is refused by number). The way to
  define a VM "from a record on the host's own disk", and to define a guest
  again after libvirt lost it. No record: exit 4.

`kvm-vm-power.sh start|shutdown|poweroff|reboot NAME [--timeout S] [--preview]`
: `start`: `virsh start` (restores a managed-save image too); a managed
  guest's by-id disks and PCI devices are checked against the reservations
  again first. `shutdown`: ACPI, then waits up to S seconds (10-600, default
  120): exit 0 `stopped after N s`, or exit 1 `did not stop within S s;
  still running`. `poweroff`: `virsh destroy`. `reboot`: ACPI request, only
  for a running guest; exit 0 means it was sent. Running (start) or shut off
  (shutdown, poweroff) already: `NO CHANGE`. Acts on any guest.

`kvm-vm-autostart.sh set NAME on|off [--preview]`
: `virsh autostart [--disable]`. For a managed guest the record's
  `autostart=` and the marker follow (`virsh metadata --config`), so it keeps
  matching; a managed guest whose definition differs is refused. Acts on any
  guest in any state.

`kvm-vm-disk-change.sh attach NAME byid:ID [bus=B] [boot=N] [--preview]`, `detach NAME byid:ID [--preview]`
: A managed, shut-off guest that matches its record: the disk is added to or
  removed from the record and the guest is defined again from it. The checks
  of define apply. The same disk with the same bus and boot is `NO CHANGE`;
  with another bus or boot, refused. Detach of a disk the guest does not have
  is exit 4, and never touches the disk's contents.

`kvm-vm-device-change.sh attach|detach NAME ADDR... [--preview]`
: The same for PCI functions (`0000:03:00.0`, or `03:00.0` for domain
  `0000`). Refused: the IOMMU off (naming `intel_iommu=on`/`amd_iommu=on`
  and `iommu=pt`); vfio-pci not available (not loaded, not built in, no
  module for the running kernel); a host or PCI bridge; a reserved function;
  a function in another guest; an IOMMU group with a non-bridge function that
  is not named in the call (or already on the guest), reserved, or in another
  guest. libvirt binds vfio-pci when the guest starts and gives the device
  back when it stops; the plugin never writes to sysfs. Attach of functions
  the guest has: `NO CHANGE`. Detach of one it does not have: exit 4.

## Examples

The output below is from the unit tests' fixture host (stubbed `virsh`,
`ip` and `lspci`, a fixture `/sys`); see Tests for the bench.

```
$ kvm-vm-define.sh define --name guest-01 --memory 2048 --vcpus 2 --firmware uefi \
    --accel tcg --watchdog itco,reset disk=byid:ata-EXAMPLE_HDD_1,boot=2 \
    nic=br-test,mac=52:54:00:00:01:01,boot=1
APPLIED - guest guest-01 defined
record:
+ format=1
+ name=guest-01
+ uuid=6f1c2d3e-0000-4000-8000-000000000001
+ memory=2048
+ vcpus=2
+ firmware=uefi
+ machine=q35
+ accel=tcg
+ autostart=off
+ watchdog=itco,reset
+ disk=byid:ata-EXAMPLE_HDD_1,bus=virtio,boot=2
+ nic=br-test,mac=52:54:00:00:01:01,model=virtio,mtu=1450,boot=1
ok: guest guest-01 defined; autostart off
```

```
$ kvm-vm-define.sh define --name guest-09 --memory 512 --vcpus 1 --firmware bios \
    --accel tcg disk=byid:ata-EXAMPLE_HDD_SYS hostdev=08:00.0
kvm-vm-define: refused: disk byid:ata-EXAMPLE_HDD_SYS (sda) is in use on the host: holds /srv via dm-0, has holder dm-0 on sda1; 0000:08:00.0: IOMMU group 12 also holds 0000:08:00.1 (snd_hda_intel), which is not named: name every function of the group
```

```
$ kvm-vm-list.sh list
NAME                 STATE     VCPUS MEMORY_MIB AUTOSTART MANAGED RECORD
guest-01             shut off      2       2048 off       yes     matches
guest-02             running       1       1024 on        no      none
guest-03             shut off      1       1024 off       no      none
ok: 3 guests
```

```
$ kvm-vm-power.sh shutdown guest-01 --timeout 10
kvm-vm-power: failed: guest guest-01 did not stop within 10 s; still running
```

## Tests

`bash test/run.sh` runs the nine scripts against stub `virsh`, `ip` and
`lspci` and a fixture tree (`KVM_VM_ROOT`): root on md over two NVMe disks,
the EFI partition, swap, LVM on a SATA disk, btrfs, a disk with a holder,
free disks and a free partition; a management bridge with its port, a VLAN
on a bond; IOMMU groups with two functions, with a bridge, shared with the
management NIC, and the boot VGA; a hand-made running guest and a hand-made
shut-off one. The `virsh` stub normalises a definition as libvirt does
(memory in KiB, `q35` as `pc-q35-<version>`, the implicit iTCO watchdog of
q35) and refuses a change on the read-only connection. Covered: every
subcommand's text and JSON, every refusal and not-found with a check that
nothing changed, every preview, every repeat, the golden XML, plain-token
handling, the record round trip and damaged records, the rollbacks, the
lock, the sidecars against the scripts, and `install.sh` in a temporary
root. `TEST-REPORT.md` is the latest run.

`test/BENCH.md` is the proof on a real Debian 13 host with libvirt under
QEMU TCG.

## Limitations

- Phase 1 only: no undefine, no volumes or snapshots, no NIC changes after
  define, no suspend, stats or confinement (see `DESIGN.md`). A by-id disk
  is the only disk source.
- Hardware changes are made to a shut-off guest only; there is no hot-plug.
- A guest the plugin did not define is never adopted: to manage one, define a
  new guest from checked values on the same disks.
- NICs go on existing bridges only (`kvm-host-network` makes them). No
  libvirt networks, macvtap or SR-IOV VFs (a VF can be passed through as a
  PCI device). No CD-ROM or install medium, no graphics, no secure boot.
- Reservations follow mounts, swaps, holders, addresses and routes. A disk a
  process reads without mounting it, or a NIC only a container uses, must be
  named in `reserve_disk` or `reserve_pci`.
- libvirt adds the q35 chipset's iTCO watchdog to a q35 definition; the
  record comparison treats an `itco,reset` watchdog the record does not name
  as that one.
- The plugin does not look inside a guest (no guest agent channel), does no
  live migration, and is not for the cluster manager's own nodes (their `scripts.conf` does
  not list it).
