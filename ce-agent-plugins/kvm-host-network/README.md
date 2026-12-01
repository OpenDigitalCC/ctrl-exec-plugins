---
title: kvm-host-network
subtitle: Read and change the network of a Debian KVM host through its ctrl-exec agent
brand: odcc
---

# kvm-host-network

## Purpose

A Debian KVM host runs its guests (a router VM, for one) on bridges that
ifupdown builds from files in `/etc/network/interfaces.d/`. When the router
gets a new VLAN, the host needs a VLAN device on the trunk NIC, a bridge on
it, and a NIC of the router VM on that bridge. This plugin does those steps
through the host's ctrl-exec agent, and refuses the ones that could cut the
host off or break a guest.

| Script | What it does | Changes the host |
|---|---|---|
| `kvm-net-show` | interfaces and addresses, bridges and members, VLAN devices and parents, routes, the ifupdown files (credentials left out), libvirt guests and their NICs, as JSON (`--json`) or, by default, text | no |
| `kvm-net-bridge-add` | writes `/etc/network/interfaces.d/<id>` for `br-<id>` on `vlan<id>` on a trunk NIC and runs `ifup br-<id>` | yes |
| `kvm-net-bridge-remove` | `ifdown br-<id>` and deletes `/etc/network/interfaces.d/<id>`, only for a bridge this plugin's pattern made and only when no guest NIC is on it | yes |
| `kvm-net-nic-attach` | adds a virtio NIC on a bridge to a guest, running and saved definition | yes |
| `kvm-net-nic-detach` | removes a guest's NIC by MAC, running and saved definition | yes |

The scripts keep the checks that make a request safe and unambiguous (input
shape, things that already exist, things still in use, only our own pattern
is removed). Who may run what, on which hosts, is ctrl-exec's job: the
allowlist (`scripts.conf`), the auth hook and the profile.

What it never does, and what stays with the owner at the console:

- the LAN bridge, the physical NICs' own stanzas and the host's own address are
  never edited. `kvm-net-bridge-add` only creates the new names `br-<id>` and
  `vlan<id>`; `kvm-net-bridge-remove` only removes a bridge whose file is
  exactly the pattern below, so `br0` and anything hand-written are refused.
- nothing here touches libvirt networks, storage or guest definitions other
  than adding or removing one NIC.

`kvm-net-nic-attach` and `kvm-net-nic-detach` act on any existing bridge, the
LAN bridge included: attaching a NIC there puts a guest on the LAN, and
detaching one there can cut a guest (a router VM, for example) off its LAN.
Limit who may call these two in ctrl-exec - their own allowlist entries, and
the dispatcher's auth hook allowing them only to the callers and hosts that
should have them.

The host's pattern, one file per VLAN named by its id (the example is VLAN
201 on `eno1`; `kvm-net-bridge-add` writes exactly this):

```
iface br-201 inet manual
        pre-up ip link set eno1 up
        pre-up ip link add link eno1 name vlan201 type vlan id 201 || true
        bridge_stp off
        bridge_waitport 0
        bridge_fd 0
        bridge_ports vlan201
        post-down ip link del vlan201 || true

auto br-201
```

The file name is the bare id (`201`, no extension), so ifupdown's
`source /etc/network/interfaces.d/*` reads it (ifupdown skips names with a dot).

Tested on
: Stubbed `ip`, `ifup`, `ifdown` and `virsh` in a temporary `/etc/network`
  (`test/run.sh`). The bench proof on a real Debian 13 host with ifupdown and
  libvirt is described under Tests.

## Dependencies

| What | Package (Debian 13) | Used by |
|---|---|---|
| bash 4.4 or later | `bash` | all scripts, the shared library |
| `ip` | `iproute2` | all scripts except `kvm-net-nic-detach` |
| `ifup`, `ifdown` | `ifupdown` | `kvm-net-bridge-add`, `kvm-net-bridge-remove` |
| `virsh` | `libvirt-clients` | `kvm-net-bridge-remove` (the guest check), `kvm-net-nic-attach`, `kvm-net-nic-detach`, `kvm-net-show` (which reports `"libvirt":"absent"` and still shows the network without it) |
| `awk`, `sed`, `grep`, `cmp` | `mawk` or `gawk`, `sed`, `grep`, `diffutils` | scripts, `install.sh` |
| `brctl` | `bridge-utils` (**required**) | `kvm-net-bridge-add`: ifupdown needs it for `bridge_ports`; without it `ifup` exits 0 and creates no bridge (the script notices, removes its file again and exits 1). `install.sh` warns when `brctl` is missing |
| ctrl-exec agent with the executor, for root | | everything |

The dependencies are declared in `sbom.json`. The scripts source a library,
`kvm-net-lib/kvm-net-lib.sh`, that `install.sh` puts next to them; copy the
folder as a whole if you install by hand.

## Installation

### Packages

The plugins release ships this plugin in the `ctrl-exec-agent-plugins`
`.deb` (read-only, in
`/usr/share/ctrl-exec/plugins/ce-agent-plugins/kvm-host-network/`); nothing is
active until `install.sh` runs. Without the package, copy this folder to the
host.

### install.sh

Run as root on the KVM host, from the plugin folder:

```sh
sh /usr/share/ctrl-exec/plugins/ce-agent-plugins/kvm-host-network/install.sh --dry-run
sh /usr/share/ctrl-exec/plugins/ce-agent-plugins/kvm-host-network/install.sh
```

`install.sh [--script-dir DIR] [--dry-run]` (POSIX sh):

- puts the five scripts and the library `kvm-net-lib/kvm-net-lib.sh` in the
  script directory (default `/opt/ctrl-exec-scripts`, root:root 755), and
  each script's schema sidecar `<script>.sh.schema.json` beside it
  (root:root 644: the agent reads it there for typed discovery and the
  argument hook), replacing only our own files when they differ;
- stops before changing anything if `agent.conf` sets `script_dirs` and the
  script directory is not under it;
- appends `<name> = <dir>/<name>.sh profile=kvm-host-network` to
  `/etc/ctrl-exec-agent/scripts.conf` for each script that has no entry; an
  existing entry for one of our names is never changed, only reported;
- **never edits `agent.conf`**: a missing `[profile kvm-host-network]` is
  reported with the snippet to add, and so is a missing `executor_socket`;
- warns when `ip`, `ifup`, `ifdown` or `virsh` is missing (naming the Debian
  package), when `/etc/network/interfaces.d` does not exist and when
  `/etc/network/interfaces` has no `source /etc/network/interfaces.d/*`;
- checks each installed file with `bash -n`.

`--dry-run` changes nothing and prints what it would do. The agent picks up an
edited `scripts.conf` or `agent.conf` by itself before the next request.

### Root, and the profile

Every script needs root: `ifup`, `ifdown` and `ip link` change the network,
and `virsh` against `qemu:///system` is for root or the libvirt group (the
scripts also read every ifupdown file). The profile `install.sh` prints, to
add to `/etc/ctrl-exec-agent/agent.conf`:

```ini
[profile kvm-host-network]
# no run_as: the scripts run as root (ifup, ifdown, ip and virsh against
# qemu:///system need it)
# caps: the executor drops every capability of a profile that has none, and
# ifup and ip link add then fail with "Operation not permitted";
# CAP_NET_ADMIN is what ifup, ifdown, ip link and virsh attach/detach need
caps = CAP_NET_ADMIN
no_new_privileges = yes
```

`caps = CAP_NET_ADMIN` is needed: without it the executor drops every
capability of a root profile, and `kvm-net-bridge-add` fails with
`RTNETLINK answers: Operation not permitted` (it rolls back and leaves
nothing behind). On the bench host `CAP_NET_ADMIN` alone was enough for add,
remove, attach and detach; `virsh` against `qemu:///system` needs nothing
more. `install.sh` warns when an existing profile has no such line.
Profiles are applied only by the ctrl-exec executor (`executor_socket` in
`agent.conf`). Without it every script runs as the `ctrl-exec-agent` user and
the changes fail; `install.sh` warns when `executor_socket` is not set.

## scripts.conf

What `install.sh` adds (with the default script directory):

```
kvm-net-show = /opt/ctrl-exec-scripts/kvm-net-show.sh profile=kvm-host-network
kvm-net-bridge-add = /opt/ctrl-exec-scripts/kvm-net-bridge-add.sh profile=kvm-host-network
kvm-net-bridge-remove = /opt/ctrl-exec-scripts/kvm-net-bridge-remove.sh profile=kvm-host-network
kvm-net-nic-attach = /opt/ctrl-exec-scripts/kvm-net-nic-attach.sh profile=kvm-host-network
kvm-net-nic-detach = /opt/ctrl-exec-scripts/kvm-net-nic-detach.sh profile=kvm-host-network
```

Leave out the lines for the operations a host should not offer: a caller that
may only read gets `kvm-net-show` alone. Each script has a schema sidecar
(`<script>.sh.schema.json`) giving it typed arguments in `/openapi-live.json`
and the MCP bridge.

## Subcommands

> **Default output changed (0.3.15).** `kvm-net-show.sh show` used to print JSON
> and needed `--text` for a readable listing. It now prints the readable
> listing by default and JSON only with `--json`. `--text` is still accepted and
> does nothing. A caller that parsed the JSON must add `--json`. The four write
> scripts print plain lines (one result line last) and have no JSON output, as
> before.

Every script follows the plugin-wide exit codes: 0 done (or previewed), 1 failed
(the tool it ran, `ifup`, `ifdown` or `virsh`, failed), 2 usage, 3 refused (the
request is not allowed or not valid: a bad id, name or MAC, a thing that
already exists, a bridge in use, a MAC in use, a file not in the plugin's
pattern), 4 not found (an unknown guest, a bridge or trunk NIC that does not
exist, a guest with no NIC with that MAC, no `interfaces.d` file for the id).
`kvm-net-nic-detach` alone also has exit 5, the unplug is pending (below).
Before 0.3.15 refusals and not-found cases were exit 1, and detach's pending
was exit 3. A refusal prints `<script>: refused: <why>` on
stderr, a not-found `<script>: not found: <what>`; both change nothing. The
write scripts take `--preview` first: every check runs, the file or command is
printed, nothing changes.

| Script | 0 | 1 | 2 | 3 | 4 | 5 |
| --- | --- | --- | --- | --- | --- | --- |
| `kvm-net-show` | read | a tool failed | usage | - | - | - |
| `kvm-net-bridge-add` | done, previewed | `ifup` failed | usage | refused | trunk NIC not found | - |
| `kvm-net-bridge-remove` | done, previewed | `ifdown` failed | usage | refused | no file for the id | - |
| `kvm-net-nic-attach` | done, previewed | `virsh` failed | usage | refused | unknown guest, bridge not found | - |
| `kvm-net-nic-detach` | done, previewed | `virsh` failed | usage | refused | unknown guest, no NIC with that MAC | unplug pending |

Every argument is a plain token: letters, digits and `_ . : -` only (a VLAN id
is digits, a name starts with a letter or digit, a MAC is colon-separated
hex). No argument takes a path, a quoted string or a `/`; anything else is
refused with exit 3 before anything is read or changed.

`kvm-net-show.sh show [--json]`
: Changes nothing. Prints a readable text listing; with `--json` it prints JSON `{host, interfaces, bridges, vlans, routes, ifupdown,
  libvirt, guests}`: each interface has `name`, `state`, `mac`, `kind`
  (`bridge`, `vlan` or empty), `master`, `vlan_id` and `parent` for a VLAN
  device, and `addresses`; each bridge its `members`; each route `dst`, `via`,
  `dev`, `src`, `metric`, `proto` (IPv4 and IPv6); `ifupdown` holds
  `/etc/network/interfaces` and each file of `interfaces.d` as `{file,
  content, redacted}`; each guest has `name`, `state` and `nics` with `mac`,
  `model`, `type`, `source` (bridge or libvirt network), `in_config` (in the
  saved definition), `live` and the host `device` of a running NIC. In the
  ifupdown files the value of every option whose name contains `ssid`, `psk`,
  `pass`, `secret`, `key`, `wep`, `token` or `eap` (`wpa-psk`, `wpa-ssid`,
  `wireless-key`, ...) is replaced by `<redacted>` and the option is named in
  `redacted` (text: `values left out: ...`). `--text` is accepted and does
  nothing (text is the default). Without libvirt, `libvirt` is `absent` and `guests` empty.

`kvm-net-bridge-add.sh [--preview] <vlan-id> <trunk-nic>`
: Writes `/etc/network/interfaces.d/<id>` (the pattern above, mode 644,
  written to a temporary name and linked in place so it never overwrites) and
  runs `ifup br-<id>`. If `ifup` fails, or the bridge is not there afterwards,
  the file is removed again together with any `br-<id>` or `vlan<id>` it left,
  and the script exits 1. Not found (exit 4): a trunk that does not exist.
  Refused (exit 3): an id that is not 1-4094; a trunk name that
  is not an interface name; a trunk that is `lo`, a bridge
  or a VLAN device; an id that already has `interfaces.d/<id>`; any ifupdown
  file that already has `iface br-<id>` or `iface vlan<id>`; a device `br-<id>`
  or `vlan<id>` that already exists.

`kvm-net-bridge-remove.sh [--preview] <vlan-id>`
: Runs `ifdown br-<id>` (its `post-down` deletes `vlan<id>`; skipped when the
  bridge is not up) and deletes `interfaces.d/<id>`. If `ifdown` fails the file
  is kept. Not found (exit 4): no file for the id. Refused (exit 3): an id that
  is not 1-4094; a file whose
  every line is not exactly this plugin's pattern (any other line, stanza or
  address; the trunk NIC is the only free part); `br-<id>` that exists but is
  not a bridge; a guest NIC on the bridge, in a saved definition or in a
  running guest, directly or through a libvirt network bridged on it (the
  message names every such NIC: guest, MAC and where); a member of the bridge
  other than `vlan<id>`; an address on the bridge (the kernel's own link-local
  addresses, `scope link` such as `fe80::/64`, do not count; a global or site
  address does).

`kvm-net-nic-attach.sh [--preview] <guest> <bridge> <mac>`
: Runs `virsh -c qemu:///system attach-interface --domain <guest> --type bridge
  --source <bridge> --model virtio --mac <mac> --live --config`; a shut-off
  guest gets `--config` only and the output says so. The MAC is taken in any
  letter case and compared in lower case. Refused: a malformed or multicast
  MAC; a guest or bridge name that is not a plain name; a bridge that does not
  exist or is not a bridge; a guest libvirt does not list; a MAC that any host
  interface already has, or that any guest has in its saved or running
  definition (the guest being changed included).

`kvm-net-nic-detach.sh [--preview] <guest> <mac>`
: Finds the NIC of the guest with that MAC and runs `virsh -c qemu:///system
  detach-interface --domain <guest> --type <its type> --mac <mac>` with
  `--live` when the running guest has it and `--config` when the saved
  definition has it. Refused (exit 3): a malformed MAC. Not found (exit 4): a
  guest libvirt does not list; a guest with no NIC with that MAC in the saved
  definition or the running guest. `virsh` returns 0 once it has asked the running guest to
  release the device, not when the guest has, so the script reads the live and
  saved tables again (waiting up to 3 seconds for the guest). If the NIC is
  gone from both: exit 0, `removed`. If the running guest still has it (a guest
  with no OS, or one that ignores the hot-unplug request): **exit 5**, stderr
  `kvm-net-nic-detach: pending: guest <g>: NIC <mac> is still in the running
  guest: the unplug is pending, the guest did not acknowledge it; the saved
  definition no longer has it.` The saved definition has lost the NIC, the
  live one stays until the guest releases it or restarts. Running the detach
  again asks the guest again (the NIC is still live) and exits 5 while it is
  there. Exit 1 if the saved definition still has the NIC after the detach.

## Examples

Read the host, then add VLAN 201 and put the router's second NIC on it:

```sh
ced run host-01 kvm-net-show -- show
ced run host-01 kvm-net-show -- show --json
ced run host-01 kvm-net-bridge-add -- --preview 201 eno1
ced run host-01 kvm-net-bridge-add -- 201 eno1
ced run host-01 kvm-net-nic-attach -- --preview router-01 br-201 52:54:00:00:02:01
ced run host-01 kvm-net-nic-attach -- router-01 br-201 52:54:00:00:02:01
```

Take it away again (the bridge can only go once its NIC has):

```sh
ced run host-01 kvm-net-bridge-remove -- 201
ced run host-01 kvm-net-nic-detach -- router-01 52:54:00:00:02:01
ced run host-01 kvm-net-bridge-remove -- 201
```

The first remove is refused:

```
kvm-net-bridge-remove: refused: br-201 still has a guest NIC: guest router-01, MAC 52:54:00:00:02:01 (config, bridge br-201)
```

`kvm-net-bridge-add -- --preview 201 eno1`:

```
preview: nothing changed. Would write /etc/network/interfaces.d/201:
iface br-201 inet manual
        pre-up ip link set eno1 up
        pre-up ip link add link eno1 name vlan201 type vlan id 201 || true
        bridge_stp off
        bridge_waitport 0
        bridge_fd 0
        bridge_ports vlan201
        post-down ip link del vlan201 || true

auto br-201
preview: would run: ifup br-201
```

In `kvm-net-show`, a Wi-Fi stanza reads (the file entry's `redacted` lists
`wpa-ssid` and `wpa-psk`):

```
iface wlan0 inet dhcp
        wpa-ssid <redacted>
        wpa-psk <redacted>
```

## Tests

`bash test/run.sh` runs on any Linux host with bash, without root and without
touching the host's network, ifupdown or libvirt: the scripts run against stub
`ip`, `ifup`, `ifdown`, `virsh` and `hostname`, a temporary `/etc/network`
(`KVM_NET_ROOT`) and state files the stubs change as the real tools would. It
covers each script's output, every refusal (and that nothing changed after
each), previews, the failed-`ifup` rollback, the credential redaction, the
sidecars against the scripts and `install.sh` in a temporary root. The last
run is committed as `test/TEST-REPORT.md`.

Bench proof on a Debian 13 VM with ifupdown and libvirt (qemu with TCG, one
small test guest) is the check against the real tools; see
`test/BENCH.md` for the steps and the expected results.

## Limitations

- Every script needs root and so the executor and the profile (see
  Installation).
- Redaction goes by the option name. A credential in a comment, or inside the
  text of an `up` or `pre-up` command, is not recognised and is shown as is.
  `kvm-net-show` is for hosts whose ifupdown files hold no such text.
- `kvm-net-nic-attach` and `kvm-net-nic-detach` act on any bridge and any
  guest NIC; they never edit a bridge itself, but a NIC attached to the LAN
  bridge puts a guest on the LAN. Restrict who may call them in ctrl-exec.
- Only bridge-type and libvirt-network NICs are considered for the "NIC on
  this bridge" check; a NIC of `direct` (macvtap) type is not on a bridge.
- A libvirt network is found to be bridged on `br-<id>` from its `<bridge
  name=...>` element; other ways of reaching the bridge (a guest started
  outside libvirt, a container) are caught only as an unexpected member.
- One trunk NIC per VLAN id: `vlan<id>` is named by the id alone.
- `kvm-net-bridge-add` leaves the VLAN on the bridge and the bridge up; it does
  not touch the router VM or the switch.
- Nothing is changed in `/etc/network/interfaces`; the host must already read
  `interfaces.d` (`source /etc/network/interfaces.d/*`).
