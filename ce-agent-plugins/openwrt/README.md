---
title: openwrt
subtitle: Manage an OpenWrt router through its ctrl-exec agent
brand: odcc
---

# openwrt

## Purpose

A ctrl-exec agent on an OpenWrt router has nothing OpenWrt-specific to run
out of the box. This plugin adds eight agent scripts, each allowlisted and
profiled on its own, that use the router's own shell and tools (busybox `ash`,
`ubus`, `uci`, `logread`, `rpcd`):

| Script | What it does | Changes the router |
|---|---|---|
| `openwrt-firewall-reload` | `/etc/init.d/firewall reload` (fw4 or fw3) | yes |
| `openwrt-clients` | connected clients, merged by MAC from the DHCP leases, the Wi-Fi associations and the neighbour table | no |
| `openwrt-service-restart` | restart, reload, start or stop any `/etc/init.d` service | yes |
| `openwrt-log` | the tail of `logread`, optionally filtered by a fixed text | no |
| `openwrt-network-show` | the `network`, `dhcp` and `firewall` configs and the live devices and default routes, secrets left out | no |
| `openwrt-network-add` | add a network (interface, DHCP, zone, forwardings) as one unit, with rollback | yes |
| `openwrt-network-remove` | remove a network `openwrt-network-add` made, with rollback | yes |
| `openwrt-network-confirm` | keep (`confirm`), undo (`rollback`) or look at (`status`) a pending network change | yes |

The scripts keep only the input checks that stop an argument being misread.
Who may run what, on which routers, is ctrl-exec's job: the allowlist
(`scripts.conf`), the auth hook and the profile.

`openwrt-service-restart` is deliberately broad: it acts on any service with
an executable script in `/etc/init.d`, including `network`, `firewall`,
`dropbear` and the ctrl-exec agent itself. Restrict it in ctrl-exec (who may
call it) if that is too much for a caller.

The network scripts are the opposite: narrow. The caller names a network and
its properties; the scripts own every `uci` call, there is no generic `uci set`,
and a network change is applied with OpenWrt's own rollback (see "Network
changes with rollback" below).

## Output: text by default, `--json` for JSON

Every script that reports prints plain text lines by default, for a person
reading them, and one JSON object with `--json`, for a program.

**The default changed in plugins 0.3.15.** Before it, `openwrt-clients list`
and `openwrt-network-show show` printed JSON by default and text with
`--text`. From 0.3.15 they print text by default; a caller that wants JSON
adds `--json`. `--text` is still accepted and changes nothing, so a caller
that passed it sees the same text as before. A caller that relied on JSON
without a flag must add `--json` (in a sidecar call: `"json": true`).
`openwrt-log tail` was text already and gains `--json`.

| Script | Before 0.3.15 | From 0.3.15 |
|---|---|---|
| `openwrt-clients list` | JSON; `--text` for text | text; `--json` for JSON; `--text` a no-op |
| `openwrt-network-show show` | JSON; `--text` for text | text; `--json` for JSON; `--text` a no-op |
| `openwrt-log tail` | text only | text; `--json` for JSON; `--text` a no-op |

The text of each is unchanged: what `--text` printed before is what the
default prints now. The scripts that change the router print one plain
result line, as before.

Tested on
: OpenWrt 24.10.4 r28959-29397011cc, x86/64 (the `.ipk`; scripts and
  installer under the image's busybox, see Tests below).

## Dependencies

| What | Where | Used by |
|---|---|---|
| busybox (`ash`, `awk`, `sed`, `grep`, `tail`, `cmp`, `ip`) | the router (default) | all scripts, `install.sh` |
| `ubus` | the router (default) | `openwrt-clients` (hostapd) |
| `uci` | the router (default) | `openwrt-clients` (lease file path), the network scripts (read) |
| `rpcd` (`ubus` objects `uci`, `session`) | the router (default with LuCI) | `openwrt-network-add`, `-remove`, `-confirm` (staging, apply with rollback) |
| `jsonfilter` | the router (default) | only the container test |
| `logd` (`logread`) | the router (default) | `openwrt-log` |
| procd init scripts, `firewall4` or `firewall` | the router (default) | firewall reload, service restart |
| ctrl-exec agent, with the executor for root | the router | everything |

All of these are in a default OpenWrt release image; nothing else is
installed. No bash and no Perl in the scripts. `ip neigh` and `ip addr` work
with busybox `ip` or `ip-full`. The dependencies are declared in `sbom.json`
(OpenWrt packages, not Debian ones) and in the package's `Depends:` (busybox,
ubus, uci, logd, rpcd).

## Installation

### The package

The plugins release ships an OpenWrt package of this plugin alone:

| Release | Package manager | File |
|---|---|---|
| OpenWrt 24.10 and earlier | opkg | `ctrl-exec-plugin-openwrt_<version>_all.ipk` |

It is architecture independent (`all`), so the same file serves every target.
Install the ctrl-exec agent first: from core 0.14.10 on, it comes as an
OpenWrt package too (`ctrl-exec-agent_<version>_x86_64.ipk`, see the core
`INSTALL.md`, "OpenWrt package"); an older router may have it from the
tarball.

Before either package:

- Run `opkg update` (or, in LuCI, System - Software - "Update lists...")
  first, so opkg can fetch the agent's dependencies from the release's feeds.
- Have about 25 MB free on the root filesystem for the agent and its Perl
  dependencies (`df -h /overlay` or `df -h /`); this plugin itself is small.
- On a VM made from the stock x86/64 image the root partition is small:
  grow the virtual disk and then the root partition and filesystem before
  installing (OpenWrt wiki, "Expanding root partition and filesystem").

Copy the package and its `.sha256` to the router with `scp -O` (OpenWrt's
dropbear has no SFTP server, which a modern `scp` uses by default), check it
and install it:

```sh
scp -O ctrl-exec-plugin-openwrt_0.3.15_all.ipk* root@router-01:/tmp/
# on the router:
cd /tmp
sha256sum -c ctrl-exec-plugin-openwrt_0.3.15_all.ipk.sha256
opkg install ./ctrl-exec-plugin-openwrt_0.3.15_all.ipk
```

The package only stages this folder, read-only, in
`/usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt/`; nothing is active
until `install.sh` runs. It does not declare `Depends: ctrl-exec-agent`: an
agent installed from the tarball has no opkg package, and opkg would then
refuse the plugin. `install.sh` checks for the agent instead (its
`scripts.conf`). Without the package, copy this folder to the router.

An `.apk` for OpenWrt 25.12 and later (apk-tools 3) is planned; see "Adding a
variant" below.

### install.sh

Run as root on the router, from the staged folder:

```sh
sh /usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt/install.sh --dry-run
sh /usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt/install.sh
```

`install.sh [--script-dir DIR] [--dry-run]` (POSIX sh, runs under busybox):

- puts the eight scripts in the script directory (default
  `/opt/ctrl-exec-scripts`, root:root 755) and `openwrt-network.lib` beside
  them (root:root 644; the network scripts source it from their own folder,
  it is never run and has no `scripts.conf` entry), replacing only our own
  files when they differ;
- stops before changing anything if `agent.conf` sets `script_dirs` and the
  script directory is not under it;
- appends `<name> = <dir>/<name>.sh profile=openwrt` to
  `/etc/ctrl-exec-agent/scripts.conf` for each script that has no entry; an
  existing entry for one of our names is never changed, only reported;
- **never edits `agent.conf`**: a missing `[profile openwrt]` is reported with
  the snippet to add, and so is a missing `executor_socket`;
- checks each installed script and the library with `sh -n`.

`--dry-run` changes nothing and prints what it would do. The agent picks up
an edited `scripts.conf` or `agent.conf` by itself before the next request.

### Root, and the profile

Under OpenWrt's defaults every script needs root:

| Script | Why root |
|---|---|
| `openwrt-firewall-reload` | the firewall init script loads nftables or iptables rules |
| `openwrt-service-restart` | init scripts talk to procd and change system state |
| `openwrt-log` | `logread` reads the log over ubus, which refuses users that no `/usr/share/acl.d` file grants |
| `openwrt-clients` | hostapd's `get_clients` is over ubus too; the leases and `ip neigh` alone work as any user, and Wi-Fi is then reported `failed` |
| `openwrt-network-add`, `-remove`, `-confirm` | rpcd sessions and `uci` writes over ubus; `/var/run/openwrt-network.pending` |
| `openwrt-network-show` | none under OpenWrt's defaults (the configs are world-readable); a config it cannot read is reported `failed` |

The profile `install.sh` prints, to add to `/etc/ctrl-exec-agent/agent.conf`:

```ini
[profile openwrt]
# no run_as: the scripts run as root (firewall reload, init scripts and
# the ubus calls of logread, hostapd and rpcd need it under OpenWrt's defaults)
no_new_privileges = yes
```

Profiles are applied only by the ctrl-exec executor (`executor_socket` in
`agent.conf`). Without it every script runs as the `ctrl-exec-agent` user:
the firewall reload, service restart and log then fail, and the clients list
has no Wi-Fi. `install.sh` warns when `executor_socket` is not set.

## scripts.conf

What `install.sh` adds (with the default script directory):

```
openwrt-firewall-reload = /opt/ctrl-exec-scripts/openwrt-firewall-reload.sh profile=openwrt
openwrt-clients = /opt/ctrl-exec-scripts/openwrt-clients.sh profile=openwrt
openwrt-service-restart = /opt/ctrl-exec-scripts/openwrt-service-restart.sh profile=openwrt
openwrt-log = /opt/ctrl-exec-scripts/openwrt-log.sh profile=openwrt
openwrt-network-show = /opt/ctrl-exec-scripts/openwrt-network-show.sh profile=openwrt
openwrt-network-add = /opt/ctrl-exec-scripts/openwrt-network-add.sh profile=openwrt
openwrt-network-remove = /opt/ctrl-exec-scripts/openwrt-network-remove.sh profile=openwrt
openwrt-network-confirm = /opt/ctrl-exec-scripts/openwrt-network-confirm.sh profile=openwrt
```

Leave out the lines for the operations a router should not offer. A caller
allowed `openwrt-network-add` or `-remove` must also be allowed
`openwrt-network-confirm`, or every change it makes rolls back. Each
script has a schema sidecar (`<script>.sh.schema.json`) giving it typed
arguments in `/openapi-live.json` and the MCP bridge.

## Subcommands

`openwrt-firewall-reload.sh reload`
: Runs `/etc/init.d/firewall reload` and prints `firewall reloaded (fw4)` (or
  `fw3`), or `firewall reload failed (fw4, exit N)` with the firewall's own
  messages on stderr. Exit 0 reloaded, 1 failed or no firewall, 2 usage.

`openwrt-clients.sh list [--json]`
: The clients the router sees, keyed by MAC (lower case): `ip` and `hostname`
  from the dnsmasq lease file (its path from
  `uci get dhcp.@dnsmasq[0].leasefile`, default `/tmp/dhcp.leases`),
  `interface` and `ssid` from each `hostapd.*` ubus object (`get_clients`,
  `get_status`), `ip` and `interface` from `ip neigh` (entries without a
  link-layer address are skipped). Fields no source knows are left out; a
  lease hostname `*` counts as unknown. A source the router does not have is
  not an error: `sources` says `ok`, `absent` or `failed` for each (in the
  JSON). Text (the default): one tab-separated line per client (`-` for
  unknown). `--json`: `{"clients":[..],"sources":{..}}`. `--text` is accepted
  and changes nothing. Exit 0, 2 usage.

`openwrt-service-restart.sh <name> [restart|reload|start|stop]`
: Runs `/etc/init.d/<name> <action>` (default `restart`) and prints
  `service <name>: <action> ok` or `... failed (exit N)`. The name must be a
  plain file name (`A-Z a-z 0-9 . _ -`, not starting with `-` or `.`) with an
  executable script in `/etc/init.d`. Stopping or restarting `network` or the
  agent cuts the connection the run came in on, so the result may never
  arrive. Exit 0 ok, 1 failed or no such service, 2 usage.

`openwrt-log.sh tail [--json] [--lines N] [--grep TEXT]`
: The last N lines of `logread` (default 100, 1-1000). `--grep` keeps only the
  lines containing TEXT before the tail is taken; TEXT is a fixed string
  (`grep -F`), so `.`, `*`, `[` and the rest match themselves. Text (the
  default): the lines as `logread` prints them. `--json`:
  `{"lines":[..],"count":N,"lines_max":N,"grep":TEXT}`. Exit 0 (also when
  nothing matches), 1 `logread` failed, 2 usage.

`openwrt-network-show.sh show [--json]`
: The `network`, `dhcp` and `firewall` configs as `uci export` gives them
  (every section in order, anonymous ones named `@type[n]` as uci counts them,
  a list option as an array) and the live state: each device with state, MTU,
  MAC, addresses, `bridge_ports` (a bridge) or `port_of` (a port), VLAN id and
  parent (`/proc/net/vlan/config`); the IPv4 and IPv6 default routes. Any
  option whose name contains `key`, `password`, `passwd`, `psk` or `secret`
  (except `public_key`) is left out and its `config.section.option` listed in
  `left_out`. Text (the default): uci-show-like lines, then `device`,
  `route`, `left out (secret):` and `sources:` lines. `--json`:
  `{"config":{..},"left_out":[..],"live":{..},"sources":{..}}`. `--text` is
  accepted and changes nothing. Changes nothing. Exit 0, 2 usage.

`openwrt-network-add.sh add --name NAME --device DEV --address A.B.C.D/P ( --dhcp-start N --dhcp-limit N [--dhcp-leasetime T] | --no-dhcp ) [--zone ZONE] [--input reject|drop|accept] [--forward ZONE[,ZONE..]] [--window SECONDS] [--preview]`
: Adds, as one unit: `network.NAME` (static, `device` DEV, `ipaddr`
  A.B.C.D/P), `dhcp.NAME` (`start`, `limit`, `leasetime` default `12h`, or
  `ignore 1`), the zone `firewall.ce_NAME_zone` (`name` ZONE, default NAME;
  input `REJECT` by default, output `ACCEPT`, forward `REJECT`), one
  `firewall.ce_NAME_fwd_<Z>` forwarding per zone in `--forward`, and when
  input is not `accept` the rules `ce_NAME_dns` (DNS to the router) and
  `ce_NAME_dhcp` (DHCP, with a pool). Nothing forwards into the new zone.
  `network.NAME` and `dhcp.NAME` carry `option ce_managed 'openwrt-network'`
  (netifd, dnsmasq and odhcpd ignore it; fw4 warns on unknown options, so the
  firewall sections are recognised by their exact names instead). DEV is a
  NIC (`eth2`) or a VLAN of one (`eth0.201`, made by netifd from the name; no
  device section is added). Refused, exit 3, with every reason on stderr: a
  name, zone or section that exists; a DEV used by an interface or device
  section, a bridge port, a live VLAN, a NIC that does not exist; an address
  that is the network or broadcast address or whose subnet overlaps any
  configured or live IPv4 subnet; a DHCP range outside the subnet or over the
  router address; a `--forward` zone that does not exist; a pending apply.
  `--window` 10-600 s, default 60. Exit 0 applied pending confirm, 1 failed
  (nothing changed), 2 usage, 3 refused, 10 preview.

`openwrt-network-remove.sh remove --name NAME [--window SECONDS] [--preview]`
: Removes `network.NAME`, `dhcp.NAME` and the firewall sections the add made
  for it (exact names, forwardings whose `src` is its zone), and nothing
  else. Refused, exit 3: no `network.NAME`, one without the `ce_managed`
  marker (made by hand, by LuCI or anything else), a `dhcp.NAME` without it,
  or any other section still referring to the network or its zone (a
  forwarding or rule from another zone, a zone listing the network, a route
  or DHCP section naming it). Same exits, window and preview as the add.

`openwrt-network-confirm.sh confirm NAME | rollback NAME | status`
: `confirm` keeps the pending change to NAME, `rollback` undoes it now,
  `status` says what is pending (ours with the seconds left, another tool's,
  or nothing). NAME must be the network of the pending change. When rpcd has
  nothing pending any more, `confirm` reads the config: `ROLLED BACK ... too
  late` (exit 1) or `KEPT` (the change is in place although rpcd had no
  rollback pending, for example after an rpcd restart; exit 0, logged). One
  line starting `CONFIRMED`, `KEPT`, `ROLLED BACK`, `PENDING` or `NONE`. Exit 0
  done, 1 too late or nothing pending, 2 usage, 3 the pending change is not
  for NAME or not ours.

## Network changes with rollback

A wrong network change can cut the router off from its dispatcher, so
`openwrt-network-add` and `-remove` use OpenWrt's own apply with rollback, the
one LuCI uses (rpcd's `uci` object), from a root script:

1. Checks (refusal = exit 3) and the plan: the list of uci changes. A preview
   prints that list under `PREVIEW - nothing changed` and exits 10; it makes
   no ubus call at all.
2. `ubus call session create`, then `session grant` with `uci` read and
   write on `network`, `dhcp` and `firewall` only.
3. Each change is staged in that session (`ubus call uci add|set|delete`),
   which touches neither `/etc/config` nor the shared `/tmp/.uci`. A failed
   step destroys the session, and rpcd deletes the staged changes with it:
   exit 1, the router as it was.
4. The state file `/var/run/openwrt-network.pending` (op, name, session id,
   window, start time) is written, then `ubus call uci apply` with
   `rollback: true` and `timeout: <window>`: rpcd snapshots the three
   configs, commits them and sends `config.change`, on which procd reloads
   the network, the firewall and dnsmasq. A failed apply removes the state,
   asks rpcd to roll back with the session (a no-op unless rpcd did apply),
   destroys the session: exit 1. The session is destroyed after a good apply
   too: confirm and rollback match the session id only.
5. The script returns `APPLIED - rollback in N s unless confirmed`, exit 0,
   long before the window closes.
6. The caller checks it can still reach the router (for example
   `ced ping router-01`, or any read) and runs `openwrt-network-confirm --
   confirm NAME`: rpcd cancels the rollback. If the change cut the router
   off, the confirm never arrives: when the window closes rpcd copies the
   snapshot back over `/etc/config/{network,dhcp,firewall}` and sends
   `config.change` again, which reloads the old configuration.

Only one apply with rollback can be pending on a router (rpcd's rule); a
second add or remove, or one while LuCI waits for its own confirm, is refused
(exit 3), and `confirm` and `rollback` never touch an apply that is not ours.

The add for the first example below stages, and the preview prints:

```
uci set network.vlan201=interface
uci set network.vlan201.proto='static'
uci set network.vlan201.device='eth0.201'
uci set network.vlan201.ipaddr='203.0.113.1/24'
uci set network.vlan201.ce_managed='openwrt-network'
uci set dhcp.vlan201=dhcp
uci set dhcp.vlan201.interface='vlan201'
uci set dhcp.vlan201.start='100'
uci set dhcp.vlan201.limit='101'
uci set dhcp.vlan201.leasetime='12h'
uci set dhcp.vlan201.ce_managed='openwrt-network'
uci set firewall.ce_vlan201_zone=zone
uci set firewall.ce_vlan201_zone.name='vlan201'
uci add_list firewall.ce_vlan201_zone.network='vlan201'
uci set firewall.ce_vlan201_zone.input='REJECT'
uci set firewall.ce_vlan201_zone.output='ACCEPT'
uci set firewall.ce_vlan201_zone.forward='REJECT'
uci set firewall.ce_vlan201_fwd_wan=forwarding
uci set firewall.ce_vlan201_fwd_wan.src='vlan201'
uci set firewall.ce_vlan201_fwd_wan.dest='wan'
uci set firewall.ce_vlan201_dns=rule
...
uci set firewall.ce_vlan201_dhcp=rule
...
```

## Examples

```sh
ced run router-01 openwrt-firewall-reload -- reload
ced run router-01 openwrt-clients -- list
ced run router-01 openwrt-clients -- list --json
ced run router-01 openwrt-service-restart -- dnsmasq
ced run router-01 openwrt-service-restart -- uhttpd reload
ced run router-01 openwrt-log -- tail --lines 50 --grep dnsmasq
ced run router-01 openwrt-network-show -- show
ced run router-01 openwrt-network-show -- show --json
ced run router-01 openwrt-network-add -- add --name vlan201 --device eth0.201 \
    --address 203.0.113.1/24 --dhcp-start 100 --dhcp-limit 101 --forward wan --preview
ced run router-01 openwrt-network-add -- add --name vlan201 --device eth0.201 \
    --address 203.0.113.1/24 --dhcp-start 100 --dhcp-limit 101 --forward wan --window 90
ced ping router-01
ced run router-01 openwrt-network-confirm -- confirm vlan201
ced run router-01 openwrt-network-remove -- remove --name vlan201 --preview
ced run router-01 openwrt-network-confirm -- status
```

`openwrt-clients -- list --json` on a router with one wireless and one wired
client:

```json
{"clients":[
  {"mac":"aa:bb:cc:00:00:01","ip":"192.0.2.10","hostname":"laptop-01","interface":"phy0-ap0","ssid":"example-net","sources":["dhcp","wifi","neigh"]},
  {"mac":"aa:bb:cc:00:00:05","ip":"192.0.2.13","interface":"br-lan","sources":["neigh"]}],
 "sources":{"dhcp":"ok","wifi":"ok","neigh":"ok"}}
```

## Tests

`bash test/run.sh` runs on any Linux host with bash: the scripts under the
host's `sh` and under busybox `ash` when busybox is installed, against stub
`ubus`, `uci`, `ip`, `logread` and init scripts. It covers each script's
output, missing sources, argument refusal, the schema sidecars against the
scripts and `install.sh` in a temporary root. For the network scripts the
stub `ubus` answers like rpcd (one pending apply, confirm and rollback by
session id, its exit codes): call order, every refusal, staging and apply
failures, and that the applied changes are the preview's line for line.

`bash test/container.sh [<variant>...]` installs the built package in an
OpenWrt rootfs container (`docker run --rm --cpus 1 --memory 512m`) and runs
the scripts and `install.sh` under the image's own busybox: package files,
argument handling, the clients JSON read back with `jsonfilter`, `install.sh
--dry-run`, a real install and a second run that changes nothing, and package
removal; then `test/container-network.sh` runs the network scripts against
the image's real `uci`, `ubusd` and `rpcd` on a scratch config: show, preview,
refusals (including the mgmt NIC), an add left to roll back (configs byte for
byte as before), an add confirmed, a remove rolled back on request and one
confirmed, another session's pending apply, and rpcd stopped. There is no
procd in the container, so nothing reacts to `config.change`: netifd and the
firewall taking the change up is left to a real router. The image must already
be present (the test never pulls); a missing
image or docker is a SKIP. The tested variants are listed in one place, the
`VARIANTS` list at the top of `test/container.sh`. The last run of each is
committed: `test/TEST-REPORT.md` and `test/CONTAINER-REPORT.md`.

### Adding a variant

A variant is an OpenWrt release, target and package format:

1. Add a line to `VARIANTS` in `test/container.sh`: name, image
   (`openwrt/rootfs:<target>-<release>`), package format.
2. If the format is new (for example `apk` for 25.12+), add a builder
   `build_openwrt_<fmt>` to `make-release.sh` (contract in its "OPENWRT
   PACKAGES" section), list it in `OPENWRT_FORMATS` and `OPENWRT_GLOBS`, and
   give `test/container.sh` its install and remove commands.
3. Pull the image, run `bash test/container.sh <name>` and add the release to
   "Tested on" above.

The scripts detect what they need at run time (fw4 or fw3, wifi or none,
busybox or iproute2 `ip`), and the packages are architecture independent, so
a new target needs no code change.

## Limitations

- Every script needs root under OpenWrt's defaults (see Installation), so the
  agent needs the executor and the `openwrt` profile. A ubus ACL granting a
  dedicated user `log` and `hostapd.*` would let `openwrt-log` and
  `openwrt-clients` run unprivileged; none is shipped.
- `openwrt-clients` reads the SSID from hostapd's `get_status`; a hostapd too
  old to report it gives clients without `ssid`.
- Wi-Fi clients come from hostapd only (access point interfaces); clients of
  other wireless daemons are seen through the leases and `ip neigh` alone.
- `openwrt-log` reads the in-memory log ring (`logread`); a log written to a
  file or a remote syslog server is not read.
- `openwrt-service-restart` cannot report the result of an action that cuts
  the agent's own connection (`network`, the agent itself).
- The `.apk` package for OpenWrt 25.12+ is not built yet.
- rpcd keeps a pending apply with rollback in memory, and its snapshot in
  `/var/run/rpcd`. The rollback is lost, and the change stays, if within the
  window rpcd restarts, the router reboots, or any other tool runs `uci
  apply` without rollback (rpcd then discards the snapshot; the container
  test shows this). A reboot inside the window keeps a change that cut the
  router off. This is LuCI's rollback with LuCI's limits. Keep other changes
  off the router while a network change waits for its confirm.
- A rollback restores the three configs as they were at the apply: a change
  made to `network`, `dhcp` or `firewall` by anything else during the window
  is lost with it.
- The network scripts handle IPv4 only (no `ip6assign`, no IPv6 prefix on the
  new network) and make no bridge or 802.1q device sections: DEV is a NIC or
  `<nic>.<vid>`.
- A new zone gets the forwardings named in the call and nothing else; DNS and
  DHCP to the router are allowed by two rules when its input is not `accept`.
- The package depends on `rpcd` (a default package of the release images,
  which LuCI needs). If rpcd is not running, `openwrt-network-add`, `-remove`
  and `-confirm` fail with "cannot ask rpcd" and change nothing.
