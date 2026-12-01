---
title: openwrt
subtitle: Manage an OpenWrt router through its ctrl-exec agent
brand: odcc
---

# openwrt

## Purpose

A ctrl-exec agent on an OpenWrt router has nothing OpenWrt-specific to run
out of the box. This plugin adds four agent scripts, each allowlisted and
profiled on its own, that use the router's own shell and tools (busybox `ash`,
`ubus`, `uci`, `logread`):

| Script | What it does | Changes the router |
|---|---|---|
| `openwrt-firewall-reload` | `/etc/init.d/firewall reload` (fw4 or fw3) | yes |
| `openwrt-clients` | connected clients as JSON or text, merged by MAC from the DHCP leases, the Wi-Fi associations and the neighbour table | no |
| `openwrt-service-restart` | restart, reload, start or stop any `/etc/init.d` service | yes |
| `openwrt-log` | the tail of `logread`, optionally filtered by a fixed text | no |

The scripts keep only the input checks that stop an argument being misread.
Who may run what, on which routers, is ctrl-exec's job: the allowlist
(`scripts.conf`), the auth hook and the profile.

`openwrt-service-restart` is deliberately broad: it acts on any service with
an executable script in `/etc/init.d`, including `network`, `firewall`,
`dropbear` and the ctrl-exec agent itself. Restrict it in ctrl-exec (who may
call it) if that is too much for a caller.

Tested on
: OpenWrt 24.10.4 r28959-29397011cc, x86/64 (the `.ipk`; scripts and
  installer under the image's busybox, see Tests below).

## Dependencies

| What | Where | Used by |
|---|---|---|
| busybox (`ash`, `awk`, `sed`, `grep`, `tail`, `cmp`, `ip`) | the router (default) | all scripts, `install.sh` |
| `ubus` | the router (default) | `openwrt-clients` (hostapd) |
| `uci` | the router (default) | `openwrt-clients` (lease file path) |
| `logd` (`logread`) | the router (default) | `openwrt-log` |
| procd init scripts, `firewall4` or `firewall` | the router (default) | firewall reload, service restart |
| ctrl-exec agent, with the executor for root | the router | everything |

All of these are in a default OpenWrt image; nothing else is installed. No
bash and no Perl in the scripts (bash is on the router only because the core
installer needs it). `ip neigh` works with busybox `ip` or `ip-full`. The
dependencies are declared in `sbom.json` (OpenWrt packages, not Debian ones)
and in the package's `Depends:` (busybox, ubus, uci, logd).

## Installation

### The package

The plugins release ships an OpenWrt package of this plugin alone:

| Release | Package manager | File |
|---|---|---|
| OpenWrt 24.10 and earlier | opkg | `ctrl-exec-plugin-openwrt_<version>_all.ipk` |

It is architecture independent (`all`), so the same file serves every target.
Copy it to the router, check it against its `.sha256`, and install it:

```sh
opkg install /tmp/ctrl-exec-plugin-openwrt_0.3.14_all.ipk
```

The package only stages this folder, read-only, in
`/usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt/`; nothing is active
until `install.sh` runs. It does not depend on a ctrl-exec package: the agent
is installed on OpenWrt from the ctrl-exec tarball. Without the package, copy
this folder to the router instead.

An `.apk` for OpenWrt 25.12 and later (apk-tools 3) is planned; see "Adding a
variant" below.

### install.sh

Run as root on the router, from the staged folder:

```sh
sh /usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt/install.sh --dry-run
sh /usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt/install.sh
```

`install.sh [--script-dir DIR] [--dry-run]` (POSIX sh, runs under busybox):

- puts the four scripts in the script directory (default
  `/opt/ctrl-exec-scripts`, root:root 755), replacing only our own scripts
  when they differ;
- stops before changing anything if `agent.conf` sets `script_dirs` and the
  script directory is not under it;
- appends `<name> = <dir>/<name>.sh profile=openwrt` to
  `/etc/ctrl-exec-agent/scripts.conf` for each script that has no entry; an
  existing entry for one of our names is never changed, only reported;
- **never edits `agent.conf`**: a missing `[profile openwrt]` is reported with
  the snippet to add, and so is a missing `executor_socket`;
- checks each installed script with `sh -n`.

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

The profile `install.sh` prints, to add to `/etc/ctrl-exec-agent/agent.conf`:

```ini
[profile openwrt]
# no run_as: the scripts run as root (firewall reload, init scripts and
# the ubus calls of logread and hostapd need it under OpenWrt's defaults)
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
```

Leave out the lines for the operations a router should not offer. Each
script has a schema sidecar (`<script>.sh.schema.json`) giving it typed
arguments in `/openapi-live.json` and the MCP bridge.

## Subcommands

`openwrt-firewall-reload.sh reload`
: Runs `/etc/init.d/firewall reload` and prints `firewall reloaded (fw4)` (or
  `fw3`), or `firewall reload failed (fw4, exit N)` with the firewall's own
  messages on stderr. Exit 0 reloaded, 1 failed or no firewall, 2 usage.

`openwrt-clients.sh list [--text]`
: The clients the router sees, keyed by MAC (lower case): `ip` and `hostname`
  from the dnsmasq lease file (its path from
  `uci get dhcp.@dnsmasq[0].leasefile`, default `/tmp/dhcp.leases`),
  `interface` and `ssid` from each `hostapd.*` ubus object (`get_clients`,
  `get_status`), `ip` and `interface` from `ip neigh` (entries without a
  link-layer address are skipped). Fields no source knows are left out; a
  lease hostname `*` counts as unknown. A source the router does not have is
  not an error: `sources` says `ok`, `absent` or `failed` for each. With
  `--text`, one tab-separated line per client (`-` for unknown). Exit 0, 2
  usage.

`openwrt-service-restart.sh <name> [restart|reload|start|stop]`
: Runs `/etc/init.d/<name> <action>` (default `restart`) and prints
  `service <name>: <action> ok` or `... failed (exit N)`. The name must be a
  plain file name (`A-Z a-z 0-9 . _ -`, not starting with `-` or `.`) with an
  executable script in `/etc/init.d`. Stopping or restarting `network` or the
  agent cuts the connection the run came in on, so the result may never
  arrive. Exit 0 ok, 1 failed or no such service, 2 usage.

`openwrt-log.sh tail [--lines N] [--grep TEXT]`
: The last N lines of `logread` (default 100, 1-1000). `--grep` keeps only the
  lines containing TEXT before the tail is taken; TEXT is a fixed string
  (`grep -F`), so `.`, `*`, `[` and the rest match themselves. Exit 0 (also
  when nothing matches), 1 `logread` failed, 2 usage.

## Examples

```sh
ced run router-01 openwrt-firewall-reload -- reload
ced run router-01 openwrt-clients -- list
ced run router-01 openwrt-clients -- list --text
ced run router-01 openwrt-service-restart -- dnsmasq
ced run router-01 openwrt-service-restart -- uhttpd reload
ced run router-01 openwrt-log -- tail --lines 50 --grep dnsmasq
```

`openwrt-clients -- list` on a router with one wireless and one wired client:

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
scripts and `install.sh` in a temporary root.

`bash test/container.sh [<variant>...]` installs the built package in an
OpenWrt rootfs container (`docker run --rm --cpus 1 --memory 512m`) and runs
the scripts and `install.sh` under the image's own busybox: package files,
argument handling, the clients JSON read back with `jsonfilter`, `install.sh
--dry-run`, a real install and a second run that changes nothing, and package
removal. The image must already be present (the test never pulls); a missing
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
