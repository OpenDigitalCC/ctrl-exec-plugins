---
title: kvm-vm - design
subtitle: Define, run and equip KVM guests on a Debian host through its ctrl-exec agent
brand: odcc
---

# kvm-vm - design

Design only. Nothing is built yet. The requirements come from R-057 (the
"kvm" section and "What would make any command usable from a cluster manager"). The
conventions are those of `kvm-host-network` and `openwrt`, of `CONTRIBUTING.md`,
of `SCHEMA-SIDECAR.md` and of the agent's `scripts.conf`.

## Scope

The plugin manages libvirt guests (`qemu:///system`) on one Debian host:

- reading the host's ability to run guests
- defining a guest from checked values
- its life (start, clean shutdown, power off, reboot, autostart)
- its serial console log
- whole host disks, volumes, NICs and PCI devices handed to it
- snapshots of its volumes

It serves two kinds of host: a virtualisation host that the cluster manager does not manage
(a VM host, a GPU host), and the bootstrap layer of a cluster disk host, which
starts one cluster VM with whole disks and devices.

The plugin does not:

- look inside a guest. There is no guest agent channel in a generated
  definition, no command run in a guest, and no file read from a guest's
  disk.
- do live migration.
- run on the cluster manager's own nodes, which keep their own scripts. Nothing in the
  plugin detects this. The host's `scripts.conf` simply does not list it.
- prepare the host: kernel command line (IOMMU), vfio modules, huge pages,
  package installation and libvirt configuration. `kvm-vm-host-info` reports
  each of these.
- touch a guest it did not define, except for lifecycle and autostart (see
  "Managed guests").
- take raw domain XML, a path, a shell fragment or free text in any form.

### Relation to kvm-host-network

The rule is: host side there, guest side here.

`kvm-host-network` keeps:

- the host's bridges, VLAN devices and their ifupdown files
- `kvm-net-show`
- R-057's `bridges` (already in `kvm-net-show`)
- `vlan-port` (the VLANs of one port of a VLAN-aware bridge), as a new
  `kvm-net-vlan-port-list` and `kvm-net-vlan-port-change` pair in that plugin

`kvm-vm` owns everything on the guest:

- the guest's NICs, with model, MTU, boot order and link state
- disks and PCI devices

A guest NIC names a bridge that must already exist. `kvm-vm` reads bridges
but never creates or changes them.

`kvm-net-nic-attach` and `kvm-net-nic-detach` stay as they are, released and
in use. For a guest that `kvm-vm` manages, the record is the source of truth.
A NIC that `kvm-net-nic-attach` added to such a guest shows in
`kvm-vm-list status` as `outside the record`. The next `kvm-vm-define` of the
guest refuses until the record and the definition agree again.

The two plugins share no code. Each installs its own library, so either can
be installed alone. The MAC-in-use check is the same rule in both: any host
interface, any guest, saved or running.

## Conventions (all scripts)

Subcommands
: The first argument selects the operation. No arguments, or an unknown
  subcommand, prints usage on stderr and exits 2.

Arguments
: Plain tokens only: letters, digits and `_ . , : = @ + -`. There is no `/`
  anywhere, because no argument is a CIDR.
  - A token outside that set, or outside the subcommand's grammar, is a usage
    error (exit 2) and nothing is read.
  - A well-formed value that is not acceptable is refused (exit 3).
  - A disk is named by its `/dev/disk/by-id` name (`byid:<name>`). A volume
    is named by its name in the plugin's pool (`vol:<name>`). A PCI device is
    named by its address. The console log file, save files, NVRAM and records
    have fixed places derived from the guest name. So no argument is ever a
    path.

Stdin
: No script reads stdin (`exec 0</dev/null`). No input is secret. Defining a
  guest is not secret either. Its values travel as arguments so that the
  agent's argument hook and the run log can see them. A stdin document is
  hidden from both, because hooks get only `input_names`.

Output
: Reads print text by default, with plain lines and one result line last
  (`ok: ...`, `not found: ...`). With `--json` they print one object. Change
  scripts print plain lines:
  - a heading: `APPLIED - ...`, `NO CHANGE - ...` or `PREVIEW - nothing changed`
  - what was or would be done
  - one result line last

  A refusal prints `<script>: refused: <every reason>` on stderr, and a
  not-found prints `<script>: not found: <what>`.

Exit codes

| Code | Meaning |
|---|---|
| 0 | done, or no change needed |
| 1 | failed (a tool failed; nothing changed unless the output says what was rolled back) |
| 2 | usage |
| 3 | refused |
| 4 | not found |
| 10 | preview |

  A preview of a refused change is refused (3). There is no exit 5: every
  change whose effect a guest must acknowledge is made on a shut-off guest
  (below).

Preview and repeat
: Every change script takes `--preview`. Every check runs, the plan is
  printed, and nothing changes. Repeating a change that is already in place
  is `NO CHANGE` (exit 0). Removing something that is not there is exit 4.

Shut-off rule
: A change to a guest's hardware (define, disk, NIC or device attach and
  detach, MTU, snapshot revert, volume resize) is made only while the guest
  is shut off, and only to its saved definition. A running guest is refused
  with `guest <g> is running: shut it down first`. Two changes are live:
  - a NIC's link state (pulling the virtual cable)
  - autostart (libvirt state, not hardware)

  This removes the hot-unplug "pending" state that `kvm-net-nic-detach`
  needs.

Locking
: Every change script takes an exclusive `flock` on
  `/var/lib/ctrl-exec-kvm-vm/lock` (wait up to 30 s, then exit 1 with
  `busy`). Two changes never interleave.

virsh
: Reads use `virsh -r -c qemu:///system`, the read-only socket that any
  local user may open. Changes use `virsh -c qemu:///system`. XML is read with
  `virsh dumpxml --xpath`, available from libvirt 8.9. Debian 13 ships 11.x,
  so no xmllint is needed.

Tools
: bash 4.4+, coreutils, util-linux (`flock`, `lsblk`, `findmnt`), iproute2,
  `virsh`, and `qemu-img` (phase 2). There is no compiler, no jq and no Perl
  module, because the bootstrap host has only a base Debian. `lspci` is used
  for names when present, otherwise the sysfs vendor and device ids are
  shown.

Test-only environment
: `KVM_VM_ROOT=DIR` is a prefix for `/sys`, `/proc`, `/dev/disk/by-id`,
  `/etc/ctrl-exec-kvm-vm` and `/var/lib/ctrl-exec-kvm-vm`. The tools are found
  on `PATH`, so a test puts stubs first.

## Managed guests

A guest is managed when both of these hold:

1. the plugin holds a record for it in `/var/lib/ctrl-exec-kvm-vm/records/<name>`
2. its saved definition carries the plugin's marker:
   `<metadata><kv:record xmlns:kv="urn:ctrl-exec:kvm-vm:1" sha256="..."/></metadata>`,
   where the hash is of the record

Which scripts act on which guests:

| Scripts | Unmanaged guest | Managed guest |
|---|---|---|
| reads, `kvm-vm-power`, `kvm-vm-autostart` | acted on | acted on |
| `kvm-vm-define`, `-undefine`, `-disk-change`, `-nic-change`, `-device-change`, `-snapshot-change` | refused: `guest <g> was not defined by kvm-vm` | acted on |

The hardware changes and `kvm-vm-snapshot-change` never adopt or overwrite a
hand-made guest. A guest whose definition no longer matches its record
(changed with `virsh edit`, or by `kvm-net-nic-attach`) shows `record:
differs` in `status`. Every hardware change to that guest is refused, naming
the differences, until it is undefined or the record is redefined from the
same values.

## Scripts

Phase 1 is R-057's bootstrap short list, together with:

- the detach half of each attach it lists, because an attach needs its undo
- `kvm-vm-host-devices`, because a device attach needs it to choose a device

Phase 2 is what a host that the cluster manager does not manage needs. Phase 3 is the rest.

| Script | Subcommands | Changes | Phase | R-057 |
|---|---|---|---|---|
| `kvm-vm-host-info` | `show [--json]` | no | 1 | host-info |
| `kvm-vm-list` | `list [--json]`, `status NAME [--json]` | no | 1 | vm-list, vm-status, vm-disks, vm-nics, vm-autostart get |
| `kvm-vm-console-log` | `tail NAME [--lines N] [--grep TOKEN] [--json]` | no | 1 | vm-console-log |
| `kvm-vm-host-devices` | `list [--json] [--class net\|storage\|display\|all]` | no | 1 | host-devices |
| `kvm-vm-define` | `define ...`, `from-record NAME` | yes | 1 | vm-define, watchdog |
| `kvm-vm-power` | `start\|shutdown\|poweroff\|reboot NAME` | yes | 1 | vm-start, vm-shutdown, vm-poweroff, vm-reboot |
| `kvm-vm-autostart` | `set NAME on\|off` | yes | 1 | vm-autostart set |
| `kvm-vm-disk-change` | `attach NAME DISK [bus=B] [boot=N]`, `detach NAME DISK` | yes | 1 (`byid:`), 2 (`vol:`) | disk-attach, disk-detach |
| `kvm-vm-device-change` | `attach NAME ADDR...`, `detach NAME ADDR...` | yes | 1 | device-attach, device-detach |
| `kvm-vm-undefine` | `undefine NAME` | yes | 2 | vm-undefine |
| `kvm-vm-nic-change` | `attach NAME nic=...`, `detach NAME MAC`, `link NAME MAC up\|down`, `mtu NAME MAC N` | yes | 2 | nic-attach, nic-detach, nic-link |
| `kvm-vm-volume-list` | `list [--json]` | no | 2 | volume |
| `kvm-vm-volume-change` | `create NAME SIZE`, `clone NAME FROM`, `resize NAME SIZE`, `delete NAME` | yes | 2 | volume |
| `kvm-vm-snapshot-list` | `list NAME [--json]` | no | 2 | snapshot list |
| `kvm-vm-snapshot-change` | `create NAME SNAP`, `revert NAME SNAP`, `delete NAME SNAP` | yes | 2 | snapshot |
| `kvm-vm-suspend` | `pause\|resume\|save\|discard-save NAME` | yes | 3 | vm-pause, vm-resume, vm-save, vm-restore |
| `kvm-vm-stats` | `show NAME [--json] [--seconds N]` | no | 3 | vm-stats |
| `kvm-vm-confinement` | `show NAME [--json]` | no | 3 | vm-confinement |

`--preview` is accepted by every change subcommand. A reads-only grant is the
four `-list`, `-info`, `-devices` and `-console-log` scripts.
`kvm-vm-console-log` is listed `output=confidential` (below), so it can be
left out of a broad read grant.

### Phase 1

`kvm-vm-host-info show [--json]`
: Prints:
  - `/dev/kvm` present
  - virtualisation flags (`vmx` or `svm`) and nested (`/sys/module/kvm_*/parameters/nested`)
  - CPU model, sockets, cores and threads
  - memory total and free
  - huge pages (sizes, total, free)
  - NUMA nodes with their CPUs and memory
  - libvirt and QEMU versions
  - OVMF (`/usr/share/OVMF/OVMF_CODE_4M.fd` and `OVMF_VARS_4M.fd`)
  - IOMMU active (the count of `/sys/kernel/iommu_groups`) and vfio-pci available
  - the plugin's pool (name, path, state, capacity, free)

  It also prints what the plugin treats as reserved: the host's disks in
  use, the management interfaces with their PCI functions, and the boot VGA
  (see "Reserved host resources"). Run it before any passthrough to see the
  recognition the refusals will use. A missing tool or package is reported
  as `absent` with the Debian package name, which is exit 0.

`kvm-vm-list list [--json]`
: Every guest: name, state, vCPUs, memory, autostart, managed (yes or no),
  and record (`matches`, `differs` or `none`).

`kvm-vm-list status NAME [--json]`
: One guest in detail:
  - state and the reason for it
  - vCPUs, memory, firmware, machine, accel
  - autostart, and whether a managed-save image exists
  - disks: target, bus, source (`byid:`, `vol:` or other) and boot order
  - NICs: MAC, bridge, model, MTU, link state, boot order, and saved or live
  - PCI devices: address and IOMMU group
  - watchdog: model and action
  - the console log file and its size
  - record: `matches`, `differs` with the differing lines, or `none`
  - for a managed guest, the record itself

  Not found: an unknown guest (exit 4).

`kvm-vm-console-log tail NAME [--lines N] [--grep TOKEN] [--json]`
: The last N lines of `/var/log/libvirt/qemu/<name>-serial0.log` (N is
  1-2000, default 200). `--grep` is a fixed string, never a pattern. Control
  characters other than tab are replaced. Not found: an unknown guest, or a
  guest with no log file (exit 4). Guest output cannot be redacted, so the
  script is installed `output=confidential`. Its output is never stored, and
  it runs synchronously only.

`kvm-vm-host-devices list [--json] [--class ...]`
: Each PCI function:
  - address, class, vendor and device ids, name (`lspci -mm` when present)
  - bound driver
  - IOMMU group, with every member of the group
  - `reserved` with its reason, or `assigned` with the guest (any guest's
    saved or running definition)
  - `free` (yes or no) with the reason: the group rule below, applied to
    this device alone

  The default class is `all`. PCI bridges are listed as group members only.

`kvm-vm-define define ...` and `kvm-vm-define from-record NAME`
: See "vm-define".

`kvm-vm-power start|shutdown|poweroff|reboot NAME [--timeout S] [--preview]`
: `start`
  : `virsh start`, which also restores a managed-save image. For a managed
    guest, every `byid:` disk and PCI device is checked again against
    "Reserved host resources" before the start. If one has become reserved
    since it was attached, the start is refused (exit 3).
  : A guest that is already running is `NO CHANGE`.

  `shutdown`
  : `virsh shutdown` (ACPI), then waits until the guest is shut off. The
    wait is `--timeout` seconds: 10-600, default 120.
  : Exit 0 `stopped after N s`. Exit 1 `guest <g> did not stop within S s;
    still running`, after which the caller decides on `poweroff`.
  : A guest that is already shut off is `NO CHANGE`.

  `poweroff`
  : `virsh destroy`. A guest that is already shut off is `NO CHANGE`.

  `reboot`
  : `virsh reboot` (ACPI). It is refused for a guest that is not running.
    Exit 0 means the request was sent. Whether the guest acted on it shows
    in its console log.

  Not found: an unknown guest. There is no rollback, because these are
  actions.

`kvm-vm-autostart set NAME on|off [--preview]`
: `virsh autostart [--disable]`. For a managed guest it also sets
  `autostart=` in the record. Setting the value the guest already has is
  `NO CHANGE`.

`kvm-vm-disk-change attach NAME byid:ID [bus=virtio|scsi|sata] [boot=N] [--preview]`, `detach NAME byid:ID [--preview]`
: Managed guest, shut off. Adds the disk to the record, or removes it, then
  regenerates and defines (see "How a change is applied"). Attach checks are
  as in vm-define. An identical disk that is already there is `NO CHANGE`.
  The same disk with another bus or boot is refused, naming the difference.
  Detach of a disk the guest does not have is exit 4. Detach never touches
  the disk's contents. Phase 2 adds `vol:NAME` on the same two subcommands.

`kvm-vm-device-change attach NAME ADDR... [--preview]`, `detach NAME ADDR... [--preview]`
: Managed guest, shut off. `ADDR` is `0000:03:00.0`, and `03:00.0` is read as
  domain `0000`. Every function of a group is named in one call (see "Device
  passthrough"). Attach of devices already on the guest is `NO CHANGE`.
  Detach of an address the guest does not have is exit 4.

### Later phases

`kvm-vm-undefine undefine NAME [--preview]` (2)
: Managed guest, shut off. Runs `virsh undefine --nvram --managed-save`, and
  never `--remove-all-storage`. It moves the record to
  `records/<name>.undefined.<utc>`. Disks and volumes stay. An unknown guest
  is exit 4.

`kvm-vm-nic-change` (2)
: Each change is checked as in vm-define.
  - `attach`, `detach`, `mtu`: managed guest, shut off. Record, regenerate,
    define.
  - `link NAME MAC up|down`: any state. `virsh domif-setlink` on the
    running guest (when it is running) and on the saved definition. For a
    managed guest, `link=` is recorded on the NIC line.

`kvm-vm-volume-list`, `kvm-vm-volume-change` (2)
: See "Volumes and snapshots".

`kvm-vm-snapshot-list`, `kvm-vm-snapshot-change` (2)
: See "Volumes and snapshots".

`kvm-vm-suspend` (3)
: - `pause` and `resume`: `virsh suspend` and `resume`.
  - `save`: `virsh managedsave`. libvirt keeps the image in its own place,
    so there is no path, and the next `kvm-vm-power start` restores it.
  - `discard-save`: `virsh managedsave-remove`.

  R-057's `vm-restore` is `start`. A managed guest with a save image is
  refused for every hardware change.

`kvm-vm-stats` (3)
: `virsh domstats` for one guest (cpu, balloon, block, net counters). With
  `--seconds N` (1-60) it takes two samples and prints rates.

`kvm-vm-confinement` (3)
: The guest's `<seclabel>` (AppArmor profile or SELinux label, as running),
  `seccomp_sandbox` from `/etc/libvirt/qemu.conf`, and the QEMU process's
  `Seccomp` field from `/proc/<pid>/status`.

## vm-define

### Call form

```
kvm-vm-define.sh define --name NAME --memory MIB --vcpus N --firmware uefi|bios
    [--machine q35|pc] [--accel kvm|tcg] [--autostart on|off]
    [--watchdog MODEL,ACTION] [--preview] DEVICE...
kvm-vm-define.sh from-record NAME [--preview]
```

Scalar values are flags. Devices are positional tokens that name their own
kind. Sidecar `argv` can only express a repeated array without a flag before
each element, so this form fits the sidecar contract as it stands.

| Value | Grammar | Default | Checks (refused, exit 3, unless noted) |
|---|---|---|---|
| `--name` | `^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$` | required | a guest of that name that is not managed |
| `--memory` | MiB, digits | required | 64 to the host's MemTotal |
| `--vcpus` | digits | required | 1 to the host's logical CPUs |
| `--firmware` | `uefi` or `bios` | required | `uefi` without OVMF installed |
| `--machine` | `q35` or `pc` | `q35` | - |
| `--accel` | `kvm` or `tcg` | `kvm` | `kvm` without `/dev/kvm`. `tcg` is for a bench and is never chosen silently |
| `--autostart` | `on` or `off` | `off` | - |
| `--watchdog` | `i6300esb` or `itco`, then `reset`, `poweroff`, `pause` or `none` | none | `itco` with `--machine pc` |
| `disk=byid:ID[,bus=B][,boot=N]` | ID `^[A-Za-z0-9][A-Za-z0-9._:+@-]{0,200}$`, B `virtio`, `scsi` or `sata` (default `virtio`) | - | see "Disks" |
| `disk=vol:NAME[,bus=B][,boot=N]` (phase 2) | NAME `^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$` | - | not in the pool (exit 4); in another guest's definition |
| `nic=BRIDGE,mac=MAC[,model=M][,mtu=N][,boot=N]` | M `virtio` or `e1000e` (default `virtio`) | - | see "NICs" |
| `hostdev=ADDR` | PCI address | - | see "Device passthrough" |

Limits:

- at most 16 disks, 8 NICs and 8 PCI devices
- boot orders unique, 1-32
- no source named twice

A token outside the grammar is exit 2.

Disks
: - `/dev/disk/by-id/<ID>` must exist (else exit 4).
  - It must be a whole disk: no `partition` file in its sysfs entry, and not
    a `dm-` or `md` device.
  - It must not be reserved (see "Reserved host resources").
  - It must not be in any other guest's saved or running definition, under
    any of its names (the comparison is by `major:minor`).

NICs
: - The bridge must exist (exit 4) and be a bridge (`ip -d link`).
  - The MAC must be unicast, non-zero and not in use (any host interface,
    any other guest, saved or running).
  - The MTU defaults to the bridge's MTU at define time, and is written into
    the record and the XML. A card is always told the size of its network.
  - An MTU above the bridge's MTU, or outside 576-9216, is refused.

Firmware
: `uefi` generates `<os firmware='efi'>` with `<feature enabled='no'
  name='secure-boot'/>`. libvirt chooses the OVMF build and creates the guest's
  NVRAM from the template. `bios` is SeaBIOS.

### The record

The record is the plugin's own file, root:root 0600. It is written to a
temporary name and renamed into place, with one canonical line per value in
a fixed order. The device order is the order of the call:

```
# kvm-vm record: written by kvm-vm; change it only through kvm-vm
format=1
name=vm-01
uuid=6f1c2d3e-0000-4000-8000-000000000001
memory=8192
vcpus=4
firmware=uefi
machine=q35
accel=kvm
autostart=on
watchdog=itco,reset
disk=byid:nvme-EXAMPLE_SSD_1TB_SERIAL0001,bus=virtio,boot=2
disk=byid:ata-EXAMPLE_HDD_4TB_SERIAL0002,bus=virtio
nic=br0,mac=52:54:00:00:01:01,model=virtio,mtu=1500,boot=1
hostdev=0000:03:00.0
```

The UUID is made once, at the first define (`/proc/sys/kernel/random/uuid`),
and kept, so a redefinition keeps the guest's identity and NVRAM.

Idempotency works like this:

1. `define` builds the canonical record from its arguments, keeping the
   stored UUID.
2. If it equals the stored record, the guest exists, and its marker hash
   matches, the result is `NO CHANGE` (exit 0).
3. If the record differs, the guest must be shut off. The plan prints the
   record lines removed and added.
4. A guest that libvirt no longer has but whose record exists (a reinstalled
   libvirt) is defined again from it.

`from-record NAME` takes the stored record as its input and runs every check
on it exactly as on arguments, then defines. It is the way to define the
cluster VM "from a record on the host's own disk". A record placed by
`config-deploy` or by an image is trusted no more than an argument. A record
file that fails a check is refused, naming the line.

### How the XML is generated

The script writes the XML itself, from the checked record values, with one
fixed template per element in the library. Every value has already passed
its grammar, so none can hold `<`, `&` or a quote. The library still
XML-escapes each value as it inserts it.

The fixed parts are:

- `<domain type='kvm'>`, or `'qemu'` with `accel=tcg`
- `<cpu mode='host-passthrough'>` under KVM, the libvirt default under TCG
- `on_poweroff` destroy, `on_reboot` restart, `on_crash` destroy
- one serial port and console: `<serial type='pty'><log file='/var/log/libvirt/qemu/<name>-serial0.log' append='on'/></serial>`
- no graphics, no USB tablet and no sound
- `<rng model='virtio'>` with `/dev/urandom`
- the default memballoon
- the plugin's `<metadata>` marker
- no `<channel>` (no guest agent)

The variable parts are generated from the record as follows:

| Record value | Generated XML |
|---|---|
| `byid` disk | `<disk type='block' device='disk'>`, driver `raw`, `cache='none' io='native' discard='unmap'`, source `/dev/disk/by-id/<ID>`, target `vdX`, `sdX` or `sdX` by bus. `scsi` adds one `virtio-scsi` controller |
| `vol` disk | `<disk type='volume'>` with `pool` and `volume` |
| NIC | `<interface type='bridge'>` with `<mac>`, `<source bridge>`, `<model>`, `<mtu size>` and `<boot order>` when given |
| PCI device | `<hostdev mode='subsystem' type='pci' managed='yes'>` |
| watchdog | `<watchdog model= action=>` |

The XML goes to a temporary file under `/var/lib/ctrl-exec-kvm-vm/tmp/` and
is defined with `virsh define`. Nothing else ever reaches `virsh define`.
`--preview` prints the record diff and the full XML.

### How a change is applied

Define, and every hardware change (disk, NIC, device), take the same path:

1. checks
2. new record
3. generate the XML
4. `virsh define`
5. on success, rename the record into place, keeping the previous one as
   `records/<name>.prev`
6. apply autostart

If `virsh define` fails (exit 1), libvirt keeps the old definition and the
old record stays. If the record cannot be renamed after a successful define,
the previous XML (saved from `virsh dumpxml --inactive` before step 4) is
defined again, or the new guest is undefined, and the exit is 1. Under the
shut-off rule no change can cut the host off its dispatcher, so there is no
confirm window as in openwrt. The management NIC can never be passed through
(below).

### Refused, always

- any input that is XML, a path or free text (there is no argument for one)
- a guest name already used by an unmanaged guest
- a hardware change while the guest is running, paused or has a save image
- a managed guest whose definition differs from its record
- `accel=kvm` without `/dev/kvm`, and `uefi` without OVMF

## Reserved host resources

These are recognised on every call, from the running host. Nothing about
them is cached.

Disks in use
: The source devices of every mounted filesystem (`/proc/self/mountinfo`)
  and every swap (`/proc/swaps`), followed down through
  `/sys/class/block/*/slaves` (LVM, dm-crypt, md, bcache) to whole disks.
  Every whole disk that holds one of them, or has a partition that does, is
  in use. The host's boot disk, root disk and EFI system partition disk
  are therefore recognised without configuration. A disk with any holder
  (`/sys/class/block/<d>/holders` or a partition's) is also in use.

Management interfaces
: Every interface with a global address or a default route, together with its
  lower devices. Lower devices are bridge ports (`brif`), VLAN parents, bond
  slaves (`lower_*`), and those devices' own lower devices.

Reserved PCI functions
: - the function behind each management interface (`/sys/class/net/<if>/device`)
  - the controller behind each disk in use (the PCI parent in the
    `/sys/class/block/<d>` link)
  - the device with `boot_vga` = 1

Extra reservations
: `/etc/ctrl-exec-kvm-vm/kvm-vm.conf`, root-owned and optional, can add
  `reserve_disk=<by-id name>` and `reserve_pci=<address>` lines. It can only
  add reservations, never remove one that was recognised. The same file names
  the pool (`pool=`, default `default`).

`kvm-vm-host-info` prints every reservation with its reason, for example
`eno1 0000:02:00.0: default route` or `nvme0n1 0000:01:00.0: holds / via
md0`.

## Device passthrough

`kvm-vm-host-devices` lists. `kvm-vm-device-change`, and `hostdev=` in
define, attach.

An attach is refused (exit 3, every reason named) when any of these holds:

- the IOMMU is off: `/sys/kernel/iommu_groups` is empty. The message names
  `intel_iommu=on` or `amd_iommu=on`, and `iommu=pt`.
- vfio-pci is not available (neither loaded, nor built in, nor a module of
  the running kernel)
- the device is a host or PCI bridge (class `0600` or `0604`)
- the device's IOMMU group is not wholly free. A group is wholly free for a
  request when every non-bridge function in it meets all of these:
  - it is named in the same request or is already on the same guest
  - it is not reserved
  - it is in no other guest's saved or running definition
  - it is either unbound or bound to `vfio-pci` (so a host driver in use is
    never pulled away), or it is named in the request
- the device is reserved: a management interface's function, the controller
  of a disk in use, the boot VGA, or `reserve_pci`

An unknown address is exit 4. `managed='yes'` has libvirt bind vfio-pci when
the guest starts and give the device back when it stops. Binding at attach
time is left to libvirt. The plugin never writes to sysfs. The reservations
are checked again by `kvm-vm-power start`.

## Volumes and snapshots

### Storage pool

The plugin uses one libvirt storage pool, named by `pool=` in `kvm-vm.conf`
(default `default`). The pool is of type `dir`, already defined and active.
The plugin never creates, changes or removes a pool. A pool that is missing
is reported by `kvm-vm-host-info` and is exit 4 for the volume and snapshot
scripts. A pool of another type is refused. Volumes are qcow2, named
`<name>.qcow2`, with names as for a guest.

### Volumes

`kvm-vm-volume-change` (phase 2) has four subcommands:

| Subcommand | Effect | Repeat or refusal |
|---|---|---|
| `create NAME SIZE` | `virsh vol-create-as --format qcow2`, `SIZE` in GiB (1-65536) | an existing volume of that size is `NO CHANGE`; of another size, refused |
| `clone NAME FROM` | `virsh vol-clone`, a full, independent copy | refused while `FROM` is on a running guest, and when `NAME` exists |
| `resize NAME SIZE` | `virsh vol-resize`, grow only | shrink refused; refused while the volume is on a guest that is not shut off; the same size is `NO CHANGE` |
| `delete NAME` | `virsh vol-delete` | refused while any guest's saved definition uses the volume; unknown is exit 4 |

There are no backing chains, so deleting a base never breaks a guest. A base
image arrives through `agent-file-transfer` into a fixed import directory
(`/var/lib/ctrl-exec-kvm-vm/import/`). A later `import NAME` subcommand
(phase 3) checks it with `qemu-img info` (qcow2 or raw, no backing file) and
moves it into the pool by name.

### Snapshots

Snapshots are named internal qcow2 snapshots of a shut-off guest's volumes,
made with `qemu-img snapshot` on each volume in turn. The script is
all-or-nothing: on a failure, the snapshots already made in that call are
deleted again, and the exit is 1. For a UEFI guest, the NVRAM file is copied
to `/var/lib/ctrl-exec-kvm-vm/snapshots/<name>/<snap>.nvram`. libvirt's own
snapshot API is not used: it refuses internal snapshots of pflash (UEFI)
guests, and external ones leave overlay chains.

| Subcommand | Effect | Repeat or refusal |
|---|---|---|
| `create NAME SNAP` | snapshot of every volume | a snapshot of that name on every volume is `NO CHANGE`; on only some volumes, refused as inconsistent |
| `revert NAME SNAP` | applies it to every volume and restores the NVRAM copy | refused unless the snapshot is on every volume |
| `delete NAME SNAP` | removes it from every volume and deletes the NVRAM copy | missing everywhere is exit 4 |
| `list NAME` (in `kvm-vm-snapshot-list`) | the snapshots on each volume, with time and size | - |

Every snapshot subcommand is refused when:

- the guest is not shut off, or has a save image
- the guest has any `byid:` disk (a whole host disk cannot be snapshotted)
- a volume is outside the plugin's pool, or is not qcow2

Snapshots are for the reset between test runs that R-057 asks for. They are
not backups.

## Privilege and profiles

Two profiles are used, both applied by the ctrl-exec executor
(`executor_socket` set). `install.sh` prints them and never edits
`agent.conf`, as in `kvm-host-network`.

```ini
[profile kvm-vm-read]
# libvirt's read-only socket is open to any local user; /sys and /proc
# are world-readable. No capabilities.
run_as = nobody
no_new_privileges = yes

[profile kvm-vm]
# root for qemu:///system read-write, the console log (root-owned, 0600),
# the plugin's state and the pool's volumes; virsh needs no capability
# (bench finding of kvm-host-network), qemu-img on shut-off volumes owned
# by root needs none either
writable = /var/lib/ctrl-exec-kvm-vm:/var/lib/libvirt/images
no_new_privileges = yes
```

| Scripts | Profile | Root | Caps |
|---|---|---|---|
| `kvm-vm-host-info`, `-list`, `-host-devices`, `-volume-list`, `-snapshot-list`, `-stats`, `-confinement` | `kvm-vm-read` | no | none |
| `kvm-vm-console-log` | `kvm-vm` (reads a root-owned file) | yes | none |
| every change script | `kvm-vm` | yes | none |

The `writable` paths are the plugin's state and the pool's directory. libvirt
itself writes the NVRAM, the logs and its own definitions. Passing a
`writable` path is not needed for a socket connect. Each assumption in this
section is a bench step: the profiles without caps, `nobody` on the read-only
socket, and `writable` together with virsh and qemu-img. A failing step adds
the one capability it names, as `CAP_NET_ADMIN` was added for
`kvm-host-network`.

`scripts.conf`, as `install.sh` appends it:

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

Who may call what is ctrl-exec's job: the allowlist, `dispatchers=`, the auth
hook and the argument hook with the sidecars. The scripts keep only the checks
that make a request safe and unambiguous. Each script has a schema sidecar:

- `read_only` set on reads
- `idempotent` set on every change
- `destructive` set on `poweroff`, `undefine`, `volume-change` and
  `snapshot-change`
- `kvm-vm-power`'s action as an `enum`, so a hook can allow `start` and
  `shutdown` alone
- define's `devices` as a repeated array, each item with the pattern
  `^(disk|nic|hostdev)=[A-Za-z0-9_.,:=@+-]{1,256}$`

The host needs these packages:

| Debian 13 package | For |
|---|---|
| `libvirt-daemon-system`, `libvirt-clients` | libvirtd or virtqemud, `virsh` |
| `qemu-system-x86` | QEMU |
| `ovmf` | UEFI guests |
| `qemu-utils` | volumes and snapshots (phase 2) |
| `util-linux`, `iproute2`, `bash`, `coreutils` | base |
| `pciutils` (optional) | device names |

On the host itself: VT-x or AMD-V enabled, and for passthrough the IOMMU on
the kernel command line. `install.sh` creates `/var/lib/ctrl-exec-kvm-vm`
(root 0700) with `records/`, `tmp/`, `snapshots/` and `import/`. It warns
about each missing package, and checks each installed file with `bash -n`.

## Testing

### Unit tests (`test/run.sh`, no root, no libvirt)

Stubs on `PATH`: `virsh`, `qemu-img`, `ip`, `lspci`, `flock` (the real one
when present). `virsh` keeps its state in files in a temporary directory:

- domains as XML files
- state, autostart and managed-save flags
- volumes
- `dumpxml --xpath` answered from the stored XML with fixed expressions

`KVM_VM_ROOT` points at a fixture tree:

| Fixture | Contents |
|---|---|
| `sys/class/block` | disks with partitions, holders and slaves: root on md over two NVMe disks; LVM on one SATA disk; a free disk; a partition named in a `byid:` link |
| `sys/class/net` | bridge, bond and VLAN chains; the management NIC with an address and the default route |
| `sys/bus/pci/devices`, `sys/kernel/iommu_groups` | a group of two functions; a group with a bridge; a group shared with the management NIC; the boot VGA |
| `proc` | `mountinfo` and `swaps` |
| `dev/disk/by-id` | symlinks |

What the tests cover:

- every subcommand's output, text and `--json`
- every refusal and not-found, each followed by a check that nothing
  changed (state files, records and domain XML compared before and after)
- every preview: exit 10, nothing changed
- repeats: `NO CHANGE`, exit 0
- the generated XML against golden files per fixture, and against
  `virt-xml-validate domain` when it is installed (SKIP otherwise)
- plain-token handling: `/`, spaces, quotes, `<`, `$` and newlines give exit
  2 with nothing read
- the record round trip (`define` then `from-record` gives the same XML),
  and a damaged record refused by line
- rollback when `virsh define` fails and when the record rename fails
- the sidecars against the scripts (argv and enum against dispatch)
- `install.sh` in a temporary root

### Bench (testbench KVM host VM)

The testbench KVM host is a Debian 13 VM. It has no nested KVM, so
guests run under QEMU TCG (`--accel tcg`), as in the `kvm-host-network`
bench. The steps go in `test/BENCH.md`, run through ctrl-exec with the two
profiles, starting from a recorded baseline:

- `virsh list --all`
- `virsh pool-list`
- the sha256 of each `/etc/libvirt/qemu/*.xml`
- `lsblk`
- `ip -d link`

The bench VM is given:

- four extra virtio disks with fixed serials, so `/dev/disk/by-id` has stable
  names that are not the boot disk
- one extra NIC
- a bridge `br-test` made by `kvm-host-network`
- an emulated Intel IOMMU (`<iommu model='intel'>` with `caching_mode='on'`,
  `intel_iommu=on`)
- two spare emulated PCI NICs, so that IOMMU groups exist

The bench can prove:

- libvirt accepts every generated definition, `uefi` and `bios`, `q35` and
  `pc`
- OVMF starts and the serial log fills (a small Debian cloud image volume
  under TCG)
- start; clean shutdown of a guest with an OS; the timeout path with a guest
  without one (`did not stop`); poweroff; reboot
- autostart across a restart of libvirtd and a reboot of the bench VM
- `byid:` attach and detach
- the reservation of the bench VM's own boot disk and management NIC,
  recognised from the real `/sys`
- MAC, bridge and MTU checks, including the default MTU taken from a 1450
  bridge
- the watchdog element accepted, and its firing: a guest that opens
  `/dev/watchdog` and stops feeding it
- volumes and snapshots with real `qemu-img`, including the NVRAM copy
- the profiles: `nobody` on the read-only socket, root without caps,
  `writable`, `output=confidential`
- the IOMMU group listing and every group refusal, against real sysfs from
  the vIOMMU
- at the end, everything outside the test guests equal to the baseline

The bench cannot prove:

- the `kvm` accelerator and `host-passthrough` CPU (only the refusal without
  `/dev/kvm` is proved)
- performance and the cost of the VM layer
- real huge pages and NUMA placement
- PCI passthrough of real hardware to a running guest: vfio under a vIOMMU
  with TCG is not representative
- a whole physical disk under load

These are proved on the first real host: a GPU host for passthrough, or an
a cluster disk host's bootstrap layer for `byid:` disks, a passed-through
controller and NIC, autostart after a power cut, and the watchdog reset. The
plugin is marked "bench-proven (TCG)" until then.

## Limitations (by design)

- The plugin covers one pool, of type `dir`, with qcow2 volumes. LVM, ZFS and
  Ceph pools are out of scope.
- NICs go on bridges only. There are no libvirt networks, macvtap or SR-IOV
  VFs (a VF can be passed through as a PCI device).
- There is no CD-ROM or install medium. A guest boots from a volume prepared
  from a base image, or from the network (`boot=` on a NIC).
- There is no secure boot. UEFI uses OVMF without Microsoft keys.
- Hardware changes happen on a shut-off guest only, with no hot-plug.
- An unmanaged guest is never adopted. To manage one, define a new guest from
  checked values on the same disks.
- Reservation recognition follows mounts, swaps, holders and addresses.
  Something the host uses some other way (a disk read by a process without
  mounting it, a NIC used only by a container) must be named in
  `reserve_disk` or `reserve_pci`.
