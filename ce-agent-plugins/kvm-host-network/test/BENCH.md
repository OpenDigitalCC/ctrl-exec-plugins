# Bench proof: kvm-host-network on a Debian 13 VM

The unit tests use stubs. This is the check against the real `ifupdown`,
`iproute2` and `libvirt`, to run once on a throwaway Debian 13 VM (nested
virtualisation is not needed: libvirt runs the test guest under qemu TCG).
Everything below is on the VM; never on a real host.

## Setup

1. Debian 13 VM, two NICs: `eth0` (management, DHCP; keep it out of the test)
   and `eth1` (the trunk, no address). Install `ifupdown`, `bridge-utils` if
   `ifup` needs it for `bridge_ports`, `libvirt-daemon-system`,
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
   the folder as root. Record the baseline: `ip -d link`, `ip addr`,
   `ip route`, `virsh dumpxml router-01`, and the sha256 of
   `/etc/network/interfaces`.

## Steps and expected results

| # | Command (as root, from the plugin folder) | Expected |
|---|---|---|
| 1 | `kvm-net-show.sh show` and `show --text` | exit 0; valid JSON (`python3 -m json.tool`); `br0` as a bridge with its members; guest `router-01` `running` with the MAC above, `in_config` and `live` true; `app-01` `shut off`; add `wpa-ssid x` and `wpa-psk y` to a `wlan9` stanza in `interfaces.d/test` first and check neither `x` nor `y` appears, both named as left out |
| 2 | `kvm-net-bridge-add.sh --preview 201 eth1` | exit 0; prints the file; `/etc/network/interfaces.d/201` does not exist; `ip link show br-201` fails |
| 3 | `kvm-net-bridge-add.sh 201 eth1` | exit 0; the file equals the preview text; `ip -d link show br-201` is a bridge in state UP with `vlan201` as member; `vlan201` is `802.1Q id 201` on `eth1`; `ifquery --list` shows `br-201`; `/etc/network/interfaces` unchanged (sha256) |
| 4 | `kvm-net-bridge-add.sh 201 eth1` again | exit 1, "already exists"; nothing changed |
| 5 | `kvm-net-bridge-add.sh 202 nosuch0`, `... 202 br0`, `... 0 eth1` | each exit 1 with its reason; no `interfaces.d/202` |
| 6 | `kvm-net-nic-attach.sh --preview router-01 br-201 52:54:00:00:02:01` | exit 0; command printed; `virsh domiflist router-01` unchanged |
| 7 | `kvm-net-nic-attach.sh router-01 br-201 52:54:00:00:02:01` | exit 0; `virsh domiflist router-01` and `domiflist --inactive router-01` both list a virtio NIC on `br-201`; the tap (`vnetN`) is a member of `br-201` (`bridge link`) |
| 8 | the same attach again; `... router-01 br-201 52:54:00:00:01:02` (app-01's MAC); `... router-01 br-201 <eth1's MAC>`; `... router-01 br-999 52:54:00:00:02:09` | each exit 1 (MAC in use by guest / host interface; bridge does not exist) |
| 9 | `kvm-net-bridge-remove.sh --preview 201` and `kvm-net-bridge-remove.sh 201` | exit 1, names `router-01` and the MAC; file and bridge still there |
| 10 | `kvm-net-nic-attach.sh app-01 br-201 52:54:00:00:02:02` (shut off) then `kvm-net-bridge-remove.sh 201` | attach exit 0 with `--config` only; remove still exit 1 (saved definition) |
| 11 | `kvm-net-nic-detach.sh router-01 52:54:00:00:02:01` and `kvm-net-nic-detach.sh app-01 52:54:00:00:02:02` | exit 0 each; the NICs are gone from `domiflist` and `domiflist --inactive`; `kvm-net-nic-detach.sh router-01 52:54:00:00:02:01` again exits 1 |
| 12 | `kvm-net-bridge-remove.sh --preview 201` then `kvm-net-bridge-remove.sh 201` | preview exit 0 and changes nothing; remove exit 0; `br-201` and `vlan201` gone; `interfaces.d/201` deleted; `/etc/network/interfaces` sha256 as at the baseline |
| 13 | hand-write `interfaces.d/300` with a static address on `br-300`, then `kvm-net-bridge-remove.sh 300`; `kvm-net-bridge-remove.sh 0` | both exit 1; the file stays |
| 14 | optional, the rollback: make `ifup` fail for a new id (for example with a trunk NIC on which `ip link add ... type vlan` fails, or by making `ip` fail with a wrapper earlier on the PATH of a scratch run) and run `kvm-net-bridge-add.sh 203 <trunk>` | exit 1, "the file was removed again"; no `interfaces.d/203`, no `br-203` or `vlan203` left. Skip if no easy failure can be made |
| 15 | after steps 1-13: compare `ip -d link`, `ip addr`, `ip route`, `virsh dumpxml` with the baseline | identical to the baseline apart from the guests' own state; the management NIC and `br0` never changed |

Also: reboot the VM after step 3 with the bridge in place (before step 12) and
check `br-201` comes up from `interfaces.d/201` by itself (`auto br-201`).
Record any step that differs from "Expected" and the stderr of the failing
command.
