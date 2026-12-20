# Bench proof: kvm-host-network on a Debian 13 VM

The unit tests use stubs. This is the check against the real `ifupdown`,
`iproute2` and `libvirt`, to run once on a throwaway Debian 13 VM (nested
virtualisation is not needed: libvirt runs the test guest under qemu TCG).
Everything below is on the VM; never on a real host.

## Setup

1. Debian 13 VM, two NICs: `eth0` (management, DHCP; keep it out of the test)
   and `eth1` (the trunk, no address). Install `ifupdown`, `bridge-utils`
   (required: without it `ifup` exits 0 and creates no bridge), `libvirt-daemon-system`,
   `libvirt-clients`, `qemu-system-x86`. Make `eth1` ifupdown-managed:
   `/etc/network/interfaces` has `source /etc/network/interfaces.d/*` and a
   `manual` stanza for `eth1`.
2. A LAN bridge `br0` as the host has it (a stanza in
   `/etc/network/interfaces`, `bridge_ports` on a dummy or `eth1`-less port).
3. A small guest `router-01`, TCG, 64 MiB, no disk needed
   (`virt-install --virt-type qemu --import --disk none` or a hand-written XML
   with `<domain type='qemu'>`), one NIC on `br0`, MAC `52:54:00:00:01:01`,
   started (`virsh start router-01`). A second guest `app-01`, defined and
   shut off, one NIC on `br0`, MAC `52:54:00:00:01:02`.
4. The plugin: `install.sh` from this folder, or run the scripts straight from
   the folder as root. Through ctrl-exec the agent profile needs
   `caps = CAP_NET_ADMIN` (the snippet `install.sh` prints has it); without it
   step 3 fails with `RTNETLINK answers: Operation not permitted`. Record the baseline: `ip -d link`, `ip addr`,
   `ip route`, `virsh dumpxml router-01`, and the sha256 of
   `/etc/network/interfaces`.

## Steps and expected results

| # | Command (as root, from the plugin folder) | Expected |
|---|---|---|
| 1 | `kvm-net-show.sh show` (text by default), `show --text` (the same) and `show --json` | exit 0 each; `show` and `show --text` print the readable listing and are identical; `show --json` is valid JSON (`python3 -m json.tool`); every route keeps its fields (a connected route has no `via`: `{"dst":"192.168.250.0/24","dev":"enp1s0","src":"192.168.250.20","proto":"kernel"}`, an IPv6 one `{"dst":"fe80::/64","dev":"enp1s0","metric":"256","proto":"kernel"}`); `br0` as a bridge with its members; guest `router-01` `running` with the MAC above, `in_config` and `live` true; `app-01` `shut off`; add `wpa-ssid x` and `wpa-psk y` to a `wlan9` stanza in `interfaces.d/test` first and check neither `x` nor `y` appears, both named as left out |
| 2 | `kvm-net-bridge-add.sh --preview 201 eth1` | exit 0; prints the file; `/etc/network/interfaces.d/201` does not exist; `ip link show br-201` fails |
| 3 | `kvm-net-bridge-add.sh 201 eth1` | exit 0; the file equals the preview text; `ip -d link show br-201` is a bridge in state UP with `vlan201` as member; `vlan201` is `802.1Q id 201` on `eth1`; `ifquery --list` shows `br-201`; `/etc/network/interfaces` unchanged (sha256) |
| 4 | `kvm-net-bridge-add.sh 201 eth1` again | exit 3, "already exists"; nothing changed |
| 5 | `kvm-net-bridge-add.sh 202 nosuch0` (exit 4, not found), `... 202 br0`, `... 0 eth1` (exit 3 each) | each with its reason; no `interfaces.d/202` |
| 6 | `kvm-net-nic-attach.sh --preview router-01 br-201 52:54:00:00:02:01` | exit 0; command printed; `virsh domiflist router-01` unchanged |
| 7 | `kvm-net-nic-attach.sh router-01 br-201 52:54:00:00:02:01` | exit 0; `virsh domiflist router-01` and `domiflist --inactive router-01` both list a virtio NIC on `br-201`; the tap (`vnetN`) is a member of `br-201` (`bridge link`) |
| 8 | the same attach again; `... router-01 br-201 52:54:00:00:01:02` (app-01's MAC); `... router-01 br-201 <eth1's MAC>`; `... router-01 br-999 52:54:00:00:02:09` | the first three exit 3 (MAC in use by guest / host interface); `br-999` exits 4 (not found: bridge does not exist); `kvm-net-nic-attach.sh nosuch-01 br-201 52:54:00:00:02:09` exits 4 ("not found: guest nosuch-01 does not exist") |
| 9 | `kvm-net-bridge-remove.sh --preview 201` and `kvm-net-bridge-remove.sh 201` | exit 3, names `router-01` and the MAC; file and bridge still there |
| 10 | `kvm-net-nic-attach.sh app-01 br-201 52:54:00:00:02:02` (shut off) then `kvm-net-bridge-remove.sh 201` | attach exit 0 with `--config` only; remove still exit 3 (saved definition) |
| 11 | `kvm-net-nic-detach.sh router-01 52:54:00:00:02:01` and `kvm-net-nic-detach.sh app-01 52:54:00:00:02:02` | exit 0 each when the guest releases the device; the NICs are gone from `domiflist` and `domiflist --inactive`; `kvm-net-nic-detach.sh router-01 52:54:00:00:02:01` again exits 4 (not found: no NIC with that MAC); an unknown guest exits 4 too. A guest with no OS to acknowledge the hot-unplug (the bench guest under TCG) leaves the live NIC: the first detach exits 5 (`pending: ... the guest did not acknowledge it; the saved definition no longer has it`), the saved definition lost the NIC, a second detach exits 5 again; `virsh destroy` and `start` clear it, and then the MAC is in neither table and a detach exits 4 |
| 12 | `kvm-net-bridge-remove.sh --preview 201` then `kvm-net-bridge-remove.sh 201` | preview exit 0 and changes nothing (the bridge has the kernel's `fe80::` address, which does not count); remove exit 0; `br-201` and `vlan201` gone; `interfaces.d/201` deleted; `/etc/network/interfaces` sha256 as at the baseline |
| 13 | hand-write `interfaces.d/300` with a static address on `br-300`, then `kvm-net-bridge-remove.sh 300` (exit 3, not in the pattern); `kvm-net-bridge-remove.sh 0` (exit 3); `kvm-net-bridge-remove.sh 999` with no file (exit 4, not found) | the file stays |
| 14 | optional, the rollback: make `ifup` fail for a new id (for example with a trunk NIC on which `ip link add ... type vlan` fails, or by making `ip` fail with a wrapper earlier on the PATH of a scratch run) and run `kvm-net-bridge-add.sh 203 <trunk>` | exit 1, "the file was removed again"; no `interfaces.d/203`, no `br-203` or `vlan203` left. Skip if no easy failure can be made |
| 15 | after steps 1-13: compare `ip -d link`, `ip addr`, `ip route`, `virsh dumpxml` with the baseline | identical to the baseline apart from the guests' own state; the management NIC and `br0` never changed |

Also: reboot the VM after step 3 with the bridge in place (before step 12) and
check `br-201` comes up from `interfaces.d/201` by itself (`auto br-201`).
Record any step that differs from "Expected" and the stderr of the failing
command.

## Trunk bridge: steps and expected results

On the same VM, with the plugin installed by `install.sh` and libvirtd
restarted once. The trunk NIC is one end of a veth pair made by a file in
`interfaces.d` (its name must sort before the bridge's file, or `ifup -a` at
boot comes to the bridge first); the other end is in a network namespace with a
VLAN device and an address per id, and one address untagged. Set `arp_ignore=1`,
`arp_announce=2` and `rp_filter=1` in the namespace and in the guest: otherwise
Linux answers for any of its addresses on any interface, and a wrong VLAN looks
like a right one. The guests need an OS with a console (the OpenWrt image has).

| # | Step | Expected |
|---|---|---|
| T1 | `kvm-net-trunk-add.sh --preview br-trunk <management NIC> 10`, and with a NIC that is in a bridge | exit 3 each: the address, the bridge is named |
| T2 | `kvm-net-trunk-add.sh br-trunk <veth> 10,20,30` | exit 0; `bridge vlan show`: the NIC has 10, 20, 30 and no VLAN 1, the bridge itself nothing; `vlan_filtering 1 vlan_default_pvid 0` |
| T3 | `kvm-net-nic-attach.sh app-01 br-trunk <mac>` without VLANs (exit 3), then with `--tagged 10,99 --untagged 30`, the guest shut off; start it | the port has 10, 99 and 30 PVID untagged; from the guest, 10 answers tagged and 30 untagged, nothing else; on the wire only frames of VLAN 10 and 30 |
| T4 | attach a NIC to the running `router-01` with `--tagged 20,99` | set at once; only 20 answers; the two guests reach each other on 99, which is not on the wire |
| T5 | `kvm-net-vlan-add.sh` and `kvm-net-vlan-remove.sh` on the trunk NIC and on the running guest NIC, tagged and `--untagged` | what answers follows each change |
| T6 | remove from the trunk NIC an id a guest uses; `kvm-net-bridge-add.sh` for an id the trunk NIC carries; `kvm-net-trunk-remove.sh` with guests on it | exit 3 each, naming the users |
| T7 | change a guest port by hand (`bridge vlan del/add`), then `kvm-net-show.sh show`, then restart libvirtd | `DIFFERS`; after the restart the port is as recorded |
| T8 | move the record of a NIC away, stop and start the guest | the port has no VLAN; nothing answers; broadcasts on every VLAN of the wire put no frame into the tap |
| T9 | put the record back, stop and start the guest | as T3 |
| T10 | restart the host, with a guest set to start with it | bridge and guest port as before, without a call |
| T11 | detach both NICs, `kvm-net-trunk-remove.sh br-trunk` | exit 0; links, addresses, routes, `interfaces.d` and the guests' definitions as at the baseline |

## Bench answers (2026-12-01, Debian 13, ifupdown, libvirt, agent 0.14.11)

The first bench run (T-111, the bench log of 2026-12-01)
answered the formats and found four defects, fixed in this version.

- `ip -o -d link`: one line per link; the detail fields follow a literal `\`
  and spaces (`\    dummy`, `\    bridge forward_delay ...`,
  `\    vlan protocol 802.1Q id 201 <REORDER_HDR>`, `\    tun type tap`,
  `\    bridge_slave ...`). A port shows `master <br>` before `state`; a VLAN is
  `vlan201@enp2s0`. The parser reads all of it.
- `ip -o route` lines: `192.168.250.0/24 dev enp1s0 proto kernel scope link src
  192.168.250.20` (no `via`), `fe80::/64 dev enp1s0 proto kernel metric 256 pref
  medium`, `default via ... dev ...`. A route without a gateway is the usual
  case, so an empty field must keep its place (it did not: fixed, pipe-delimited).
- `virsh domiflist <g>`: a header ` Interface   Type     Source   Model    MAC`, a
  dashed line, rows `vnet1 bridge br-201 virtio 52:54:...`; `--inactive` shows
  `-` as the interface.
- `virsh attach-interface --domain G --type bridge --source BR --model virtio
  --mac M --live --config` and `detach-interface --domain G --type bridge --mac M
  --live --config` work as spelled; a shut-off guest takes `--config` only.
- `ifup br-<id>` from `interfaces.d` works with the `source` line present;
  `ifquery --list` lists `br-201`.
- bridge-utils is required: without it `ifup br0` returns 0, prints nothing and
  creates no bridge; the plugin notices (`not present afterwards`) and rolls back.
- The agent profile needs `caps = CAP_NET_ADMIN`: the executor drops every
  capability of a root profile without `caps`. With it add, remove, attach and
  detach all work on the bench; nothing more was needed for `virsh` against
  `qemu:///system`.
- Every bridge carries the kernel's `fe80::/64` link-local address (scope link);
  remove ignores scope-link addresses and still refuses a global or site one.
- A live detach the guest does not acknowledge leaves the NIC in the running
  guest: `detach-interface` exits 0 while `domiflist` still lists it.

## Trunk bridge: bench answers (2026-12-20, libvirt 11.3.0, kernel 6.12, iproute2 6.15, agent 0.14.18)

- Hook operations: `prepare` carries no target device. `start` and `started`
  both carry `<target dev='vnetN'/>` for every NIC, and so does `reconnect`,
  which libvirtd runs for each running guest when it is restarted. The hook
  acts on `started` and `reconnect`.
- A bridge taken down and up under running guests (`ifdown`, `ifup`) loses
  their ports. A libvirtd restart puts them back in the bridge, and the hook
  sets their VLANs.
- With `vlan_default_pvid 0` a new port has no VLAN at all and is not listed by
  `bridge vlan show`. No frame passes it in either direction.
- `caps = CAP_NET_ADMIN` in the agent profile is enough for all the scripts,
  `bridge vlan` and the records included.
- The guest OS (OpenWrt) goes on resetting its NICs for a while after its
  console answers. Count the guest's addresses in the same test: "no answer"
  from a guest that has lost its address proves nothing.
- Keystrokes sent to the guest's serial console while it boots stop it in GRUB.
- A host restart with two guests running took about seven minutes to go down.
  Check the boot time (`uptime -s`) before reading the state: the host answers
  for a while after the restart is asked for.
- Under TCG a guest start takes 70 to 120 seconds. A call through a second
  dispatcher level is cut off at 60 seconds, so run such steps detached.

Not covered, and not tested: live migration, and guests started outside
libvirt. No hook runs for the latter, so their ports have no VLAN.
