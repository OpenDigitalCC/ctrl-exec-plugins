# Bench proof: kvm-vm phase 1 on a Debian 13 VM

The unit tests (`test/run.sh`) use stubs and a fixture tree. This is the
check against real libvirt, QEMU, sysfs and the ctrl-exec executor, run once
on a throwaway Debian 13 VM that has libvirt (no nested KVM is needed: the
test guests run under QEMU TCG, `--accel tcg`). Everything below is on the
VM, through ctrl-exec, never on a real host.

Until a real host has run the same steps the plugin is "bench-proven (TCG)"
at most. The bench cannot prove the `kvm` accelerator and the
`host-passthrough` CPU (only the refusal without `/dev/kvm`), performance,
huge pages and NUMA placement, PCI passthrough of real hardware to a running
guest, or a whole physical disk under load.

## Setup

1. Debian 13 VM with `libvirt-daemon-system`, `libvirt-clients`,
   `qemu-system-x86`, `ovmf` and `pciutils`; a bridge for test guests
   (`br-test`, made by `kvm-host-network`, MTU 1450 to prove the default
   MTU), and its management NIC with the default route.
2. For the disk steps: extra virtio disks with fixed serials
   (`<serial>bench-disk-1</serial>`), so `/dev/disk/by-id/virtio-bench-disk-1`
   exists and is not the boot disk.
3. For the device steps (optional): an emulated IOMMU
   (`<iommu model='intel'><driver caching_mode='on'/></iommu>`, kernel
   `intel_iommu=on`) and two spare emulated PCI NICs, so IOMMU groups exist.
4. The plugin: `install.sh` from this folder as root, then the two profiles
   it prints added to `agent.conf` (`kvm-vm-read` with `run_as = nobody`,
   `kvm-vm` as root with `writable = /var/lib/ctrl-exec-kvm-vm`, no caps),
   and the agent reloaded. The `scripts.conf` entries it appends include
   `output=confidential` on `kvm-vm-console-log`.
5. Baseline: `virsh list --all`, `virsh pool-list`, the sha256 of each
   `/etc/libvirt/qemu/*.xml`, `lsblk`, `ip -d link`.

## Steps and expected results

Run each through ctrl-exec (`ced run <host> <script> -- ARGS`).

| # | Call | Expected |
|---|---|---|
| 1 | `kvm-vm-host-info show`, then `--json` | exit 0; `kvm: /dev/kvm absent` on a VM without nested virtualisation, or `kvm: /dev/kvm present` (`nested Y`) on one with it; OVMF present; the VM's own boot disk under `reserved disks` (`holds /`), its management NIC under `reserved interfaces` with its PCI function, under `reserved PCI functions` both; JSON valid |
| 2 | `kvm-vm-list list` (profile `kvm-vm-read`, as nobody) | exit 0; the bench's own guests listed `managed no`, `record none` (proves `nobody` on the read-only socket) |
| 3 | `kvm-vm-define define --name bench-vm-01 --memory 256 --vcpus 1 --firmware uefi --accel tcg --watchdog i6300esb,reset nic=br-test,mac=52:54:00:00:09:01 --preview` | exit 10, `PREVIEW - nothing changed`; the record shows `mtu=1450` (the bridge's); nothing in `virsh list --all` |
| 4 | the same without `--preview` | exit 0 `APPLIED`; `virsh dumpxml --inactive bench-vm-01` has the marker, `firmware='efi'`, the serial `<log file=.../bench-vm-01-serial0.log>`; `kvm-vm-list list` shows `managed yes`, `record matches` (proves libvirt keeps the marker and the q35 iTCO watchdog libvirt adds is no difference) |
| 5 | step 4 again | exit 0 `NO CHANGE` |
| 6 | `kvm-vm-define define ... --accel kvm --preview` | without `/dev/kvm`: exit 3 `accel kvm needs /dev/kvm`; with it (nested virtualisation): exit 10, accepted, and the refusal needs a host without it |
| 7 | `kvm-vm-power start bench-vm-01`, then `kvm-vm-console-log tail bench-vm-01` | exit 0; the log fills with OVMF's output (proves virtlogd writes the path and the root profile reads it); the dispatcher's run store keeps no output for the console-log run (`ced status <reqid>`: `output_confidential`) |
| 8 | `kvm-vm-power shutdown bench-vm-01 --timeout 10` (a guest without an OS) | exit 1 `did not stop within 10 s` |
| 9 | `kvm-vm-power poweroff bench-vm-01`, again | exit 0 `APPLIED`, then `NO CHANGE` |
| 10 | `kvm-vm-autostart set bench-vm-01 on`, then `kvm-vm-list list` | exit 0; `autostart on`, `record matches` (the marker followed: `virsh metadata` on the persistent definition) |
| 11 | restart libvirtd, or reboot the VM | `bench-vm-01` running again by itself |
| 12 | `kvm-vm-disk-change attach bench-vm-01 byid:virtio-bench-disk-1` while running | exit 3 `is running: shut it down first` |
| 13 | poweroff, then the attach | exit 0; `virsh domblklist --inactive` has `/dev/disk/by-id/virtio-bench-disk-1`; start and stop the guest once |
| 14 | `kvm-vm-disk-change attach bench-vm-01 byid:<the VM's boot disk>` | exit 3 `is in use on the host: holds /` |
| 15 | `kvm-vm-device-change attach bench-vm-01 <the management NIC's PCI address>` | exit 3 `is reserved: management interface ...` with the IOMMU on; with it off the refusal is `the IOMMU is off ...` first, and `kvm-vm-host-devices list` names the NIC `reserved: management interface ...` |
| 16 | `kvm-vm-host-devices list` (vIOMMU only) | the spare NICs `free: yes`; the management NIC `reserved` |
| 17 | `kvm-vm-disk-change detach bench-vm-01 byid:virtio-bench-disk-1` | exit 0; gone from the definition, the disk's contents unchanged (sha256 of its first MiB before and after) |
| 18 | `virsh edit`-style drift: add a NIC with `kvm-net-nic-attach` to the shut-off guest | `kvm-vm-list list` shows `record differs`; `kvm-vm-disk-change attach` refused naming the NIC |

## Facts from the first bench run (2026-12-01)

- libvirt keeps the marker as `<kv:record xmlns:kv="urn:ctrl-exec:kvm-vm:1" sha256="..."/>` (double quotes), and `virsh metadata --config` updates it.
- libvirt fills in what the generated XML leaves open: the machine version (`pc-q35-10.0`), the NVRAM file (`<name>_VARS.fd`), pcie-root-port controllers, a CPU model under TCG (`qemu64`), and on q35 the chipset's iTCO watchdog (`<watchdog model='itco' action='reset'/>`), also next to a requested `i6300esb`. `record matches` tolerates that implicit watchdog; none of the others is part of the comparison.
- No capabilities are needed: every script ran with `[profile kvm-vm]` (root, `writable = /var/lib/ctrl-exec-kvm-vm`, no caps) and `[profile kvm-vm-read]` (`nobody`, no caps).
- The console log carries OVMF's terminal escape sequences; `kvm-vm-console-log` removes them.

## Clean-up

Phase 1 has no `kvm-vm-undefine` (phase 2). Shut the test guest off and
undefine it by hand (`virsh undefine --nvram bench-vm-01`), delete
`/var/lib/ctrl-exec-kvm-vm/records/bench-vm-01*` and the serial log, then
compare with the baseline: everything outside the test guest equal.
