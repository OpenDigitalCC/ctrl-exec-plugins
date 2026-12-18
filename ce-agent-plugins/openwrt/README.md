---
title: openwrt
subtitle: Manage an OpenWrt router through its ctrl-exec agent
brand: odcc
---

# openwrt

## Purpose

A ctrl-exec agent on an OpenWrt router has nothing OpenWrt-specific to run
out of the box. This plugin adds thirty-three agent scripts, each allowlisted
and profiled on its own, that use the router's own shell and tools (busybox
`ash`, `ubus`, `uci`, `logread`, `rpcd`, `nft`). Reading and changing are
separate scripts, so a grant by script name can allow reading alone:

| Script | What it does | Changes the router |
|---|---|---|
| `openwrt-firewall-reload` | `/etc/init.d/firewall reload` (fw4 or fw3) | yes |
| `openwrt-clients` | connected clients, merged by MAC from the DHCP leases, the Wi-Fi associations and the neighbour table | no |
| `openwrt-service-restart` | restart, reload, start or stop any `/etc/init.d` service | yes |
| `openwrt-log` | the tail of `logread`, optionally filtered by a fixed text | no |
| `openwrt-network-show` | the `network`, `dhcp` and `firewall` configs and the live devices and default routes, secrets left out | no |
| `openwrt-network-add` | add a network (interface, DHCP, zone, forwardings) as one unit, with rollback | yes |
| `openwrt-network-remove` | remove a network `openwrt-network-add` made, with rollback | yes |
| `openwrt-network-confirm` | keep (`confirm`), undo (`rollback`) or look at (`status`) a pending change: a network, a port forward or a firewall rule | yes |
| `openwrt-status` | release, board, uptime, load, memory, free storage, clock and NTP | no |
| `openwrt-interfaces` | logical interfaces (netifd) and devices (link, MAC, MTU, speed, counters), the WAN lease | no |
| `openwrt-routes` | IPv4 and IPv6 routes, default routes, the ARP and NDP table | no |
| `openwrt-ipv6` | outer IPv6 addresses, the delegated prefix, each network's prefix, RA and DHCPv6 settings | no |
| `openwrt-firewall-show` | the firewall as configured and as fw4 loaded it, with packet counters | no |
| `openwrt-dhcp-leases` | the DHCP pools and the current IPv4 and IPv6 leases | no |
| `openwrt-dns` | resolve a name as the router does; the upstream servers and the local records | no |
| `openwrt-reach` | ping, traceroute and a TCP connect test from the router, bounded | no |
| `openwrt-capture` | a bounded packet capture on one interface, filter from a fixed vocabulary | no |
| `openwrt-conntrack` | the connection table: size and limit, one address's entries, the busiest clients | no |
| `openwrt-kernel-log` | the tail of `dmesg`, optionally filtered by a fixed text | no |
| `openwrt-vpn` | WireGuard interfaces and peers: port, keys (public only), endpoints, handshakes, traffic | no |
| `openwrt-wifi` | radios, Wi-Fi networks, channels and each wireless interface's state | no |
| `openwrt-packages` | the installed packages, and the upgradable ones when the lists exist | no |
| `openwrt-dhcp-static-list` | the static DHCP leases (pins), and whether each is held now | no |
| `openwrt-dhcp-static-change` | pin a device to an address (by MAC, or as it holds now), remove a pin | yes |
| `openwrt-dns-host-list` | the local DNS host records | no |
| `openwrt-dns-host-change` | add or remove a local DNS host record (IPv4 or IPv6) | yes |
| `openwrt-port-forward-list` | the port forwards (DNAT) | no |
| `openwrt-port-forward-change` | add or remove a port forward, with rollback | yes |
| `openwrt-firewall-rule-list` | the firewall rules as configured | no |
| `openwrt-firewall-rule-change` | add or remove a named firewall rule (IPv4 and IPv6), with rollback | yes |
| `openwrt-block-list` | the clients blocked from the outward zone | no |
| `openwrt-block-change` | block a client (by MAC or address) from the outward zone, or lift it | yes |
| `openwrt-reboot` | restart the router, the answer sent before the connection drops | yes |
| `openwrt-dns-domain-change` | set or clear the dnsmasq domain and local settings, with rollback | yes |
| `openwrt-dns-address-change` | add, remove or list `address=/name/ip` entries, with rollback | yes |
| `openwrt-dns-serve-change` | let one outside source ask the router's own dnsmasq (the main instance answers on the zone; one firewall rule), with rollback | yes |
| `openwrt-dns-forward-list` | the domains forwarded to another DNS server, and their `rebind_domain` entries | no |
| `openwrt-dns-forward-change` | add or remove a DNS forwarder for a domain, with rollback | yes |
| `openwrt-dns-alias-change` | add, remove or list a DNS alias (dnsmasq `cname`) that follows its target's address, a DHCP lease's too, with rollback | yes |
| `openwrt-route-list` | the static routes of the configuration (not the kernel table: `openwrt-routes`) | no |
| `openwrt-route-change` | add or remove a static IPv4 route, with rollback | yes |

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

The read scripts follow one set of rules:

- Arguments are plain tokens (letters, digits and `_ . , : = @ + -`); a
  capture filter is built from fixed fields, never taken as an expression.
  Anything else is a usage error (exit 2) and runs nothing.
- Secrets (private and pre-shared keys, passwords, Wi-Fi keys) never reach
  the output; each one is named under "left out".
- Exit 0 done, 1 failed, 2 usage, 3 refused, 4 not found.
- Text by default, plain lines with one result line (`ok: ...`, `failed:
  ...`, `not found: ...`, `absent: ...`) last; `--json` gives one object.
- A tool the router lacks is reported absent with the package that has it,
  and is not an error (exit 0).
- Everything is bounded: counts, lines, packets, seconds, with the maxima
  stated per script below.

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
: OpenWrt 24.10.4 r28959-29397011cc, x86/64 (the `.ipk`), and OpenWrt
  25.12.6 r33311-981c978eff, x86/64 (the `.apk`): scripts and installer
  under each image's busybox in a container, see Tests below. Not yet on
  a real 25.12 router.

## Dependencies

| What | Where | Used by |
|---|---|---|
| busybox (`ash`, `awk`, `sed`, `grep`, `tail`, `cmp`, `ip`) | the router (default) | all scripts, `install.sh` |
| `ubus` | the router (default) | `openwrt-clients` (hostapd) |
| `uci` | the router (default) | `openwrt-clients` (lease file path), the network scripts (read) |
| `rpcd` (`ubus` objects `uci`, `session`) | the router (default with LuCI) | every change script: staging, apply with or without rollback, confirm |
| `ucode`, `ucode-mod-ubus`, `ucode-mod-fs` | the router (default with LuCI) | `openwrt-vpn-psk`: stages the key from stdin with rpcd's `uci set` |
| `jsonfilter` | the router (default) | only the container test |
| `logd` (`logread`) | the router (default) | `openwrt-log` |
| procd init scripts, `firewall4` or `firewall` | the router (default) | firewall reload, service restart |
| ctrl-exec agent, with the executor for root | the router | everything |

Used by the read scripts (busybox applets unless named):

| What | Where | Used by |
|---|---|---|
| `nft` (`nftables-json`) | the router (default with `firewall4`) | `openwrt-firewall-show` (the applied ruleset) |
| `ping`, `traceroute`, `nc`, `nslookup`, `dmesg`, `df` | busybox (default) | `openwrt-reach`, `openwrt-dns`, `openwrt-kernel-log`, `openwrt-status` |
| `opkg` (24.10) or `apk` (25.12+) | the router (default) | `openwrt-packages`, `openwrt-package-install` |
| `/proc/net/nf_conntrack` (`kmod-nf-conntrack`) | the router (default with `firewall4`) | `openwrt-conntrack` |
| netifd and odhcpd over `ubus` | the router (default) | `openwrt-interfaces`, `-ipv6`, `-dhcp-leases`, `-wifi`, `--from` in `-reach` and `-capture` |
| `tcpdump-mini` or `tcpdump` | optional, not in the default image | `openwrt-capture`; without it the capture reports it absent |
| `wireguard-tools` (`wg`) | optional | `openwrt-vpn` live state; without it the configuration only |
| `iwinfo` | optional (default on images with Wi-Fi) | `openwrt-wifi` live state |

All of the required ones are in a default OpenWrt release image; nothing
else is installed. No bash and no Perl in the scripts. `ip neigh` and `ip addr` work
with busybox `ip` or `ip-full`. The dependencies are declared in `sbom.json`
(OpenWrt packages, not Debian ones) and in the package's `Depends:` (busybox,
ubus, uci, logd, rpcd).

## Installation

### The package

The plugins release ships an OpenWrt package of this plugin alone:

| Release | Package manager | File |
|---|---|---|
| OpenWrt 24.10 and earlier | opkg | `ctrl-exec-plugin-openwrt_<version>_all.ipk` |
| OpenWrt 25.12 and later | apk (apk-tools 3) | `ctrl-exec-plugin-openwrt_<version>_all.apk` |

Both hold the same files. They are architecture independent (`all`; the
`.apk` says `noarch`), so the same file serves every target. Install the
ctrl-exec agent first: from core 0.14.10 on, it comes as an OpenWrt package
too (`ctrl-exec-agent_<version>_x86_64.ipk`, and from core 0.14.15
`ctrl-exec-agent_<version>_x86_64.apk` for 25.12; see the core `INSTALL.md`,
"OpenWrt package"); an older router may have it from the tarball.

Before either package:

- Run `opkg update` (or, in LuCI, System - Software - "Update lists...";
  on 25.12, `apk update`) first, so the package manager can fetch the agent's
  dependencies from the release's feeds.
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

On OpenWrt 25.12 and later, copy the `.apk` and its `.sha256` the same way,
then:

```sh
cd /tmp
sha256sum -c ctrl-exec-plugin-openwrt_<version>_all.apk.sha256
apk add --allow-untrusted ./ctrl-exec-plugin-openwrt_<version>_all.apk
```

The package is not signed with a key the router trusts, so apk refuses it
(`UNTRUSTED signature`) without `--allow-untrusted`; the `.sha256` check is
what vouches for the file. `apk del ctrl-exec-plugin-openwrt` removes it.

The package only stages this folder, read-only, in
`/usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt/`; nothing is active
until `install.sh` runs. It does not declare a dependency on the
`ctrl-exec-agent` package: an agent installed from the tarball has no
package, and the package manager would then refuse the plugin. `install.sh`
checks for the agent instead (its `scripts.conf`). Without the package, copy
this folder to the router.

A router moved from 24.10 to 25.12 by a sysupgrade that keeps its settings
keeps the installed scripts in `/opt/ctrl-exec-scripts` and their
`scripts.conf` entries (the agent package lists both for sysupgrade), but not
the opkg packages: install the agent's `.apk` (core `INSTALL.md`, "Upgrading
a router from OpenWrt 24.10 to 25.12") and then this `.apk`.

### install.sh

Run as root on the router, from the staged folder:

```sh
sh /usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt/install.sh --dry-run
sh /usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt/install.sh
```

`install.sh [--script-dir DIR] [--dry-run]` (POSIX sh, runs under busybox):

- puts the thirty-three scripts in the script directory (default
  `/opt/ctrl-exec-scripts`, root:root 755) and the libraries
  `openwrt-network.lib` and `openwrt-read.lib` beside them (root:root 644;
  the scripts source them from their own folder, they are never run and have
  no `scripts.conf` entry), and each script's schema sidecar
  `<script>.sh.schema.json` beside it (root:root 644: the agent reads it
  there for typed discovery and the argument hook), replacing only our own
  files when they differ;
- stops before changing anything if `agent.conf` sets `script_dirs` and the
  script directory is not under it;
- appends `<name> = <dir>/<name>.sh profile=openwrt` to
  `/etc/ctrl-exec-agent/scripts.conf` for each script that has no entry; an
  existing entry for one of our names is never changed, only reported;
- **never edits `agent.conf`**: a missing `[profile openwrt]` is reported with
  the snippet to add, and so is a missing `executor_socket`; a profile whose
  `caps` line lacks any of `CAP_NET_ADMIN`, `CAP_NET_RAW`, `CAP_SYSLOG` is
  warned about, naming the missing ones;
- checks each installed script and the library with `sh -n`.

`--dry-run` changes nothing and prints what it would do. The agent picks up
an edited `scripts.conf` or `agent.conf` by itself before the next request.

### Root, and the profile

Under OpenWrt's defaults most scripts need root:

| Script | Why root |
|---|---|
| `openwrt-firewall-reload` | the firewall init script loads nftables or iptables rules |
| `openwrt-service-restart` | init scripts talk to procd and change system state |
| `openwrt-log` | `logread` reads the log over ubus, which refuses users that no `/usr/share/acl.d` file grants |
| `openwrt-clients` | hostapd's `get_clients` is over ubus too; the leases and `ip neigh` alone work as any user, and Wi-Fi is then reported `failed` |
| `openwrt-network-add`, `-remove`, `-confirm` | rpcd sessions and `uci` writes over ubus; `/var/run/openwrt-network.pending` |
| `openwrt-network-show` | none under OpenWrt's defaults (the configs are world-readable); a config it cannot read is reported `failed` |
| `openwrt-firewall-show` | `nft` reads the ruleset as root only; without it the configuration alone is shown |
| `openwrt-reach`, `openwrt-capture` | raw sockets (`ping`, `traceroute`, `tcpdump`) |
| `openwrt-conntrack` | `/proc/net/nf_conntrack` is readable by root only |
| `openwrt-kernel-log` | OpenWrt restricts `dmesg` to root |
| `openwrt-vpn` | `wg show` needs root |
| `openwrt-packages` | `opkg` takes its lock in `/var/lock` |
| `openwrt-status`, `-interfaces`, `-routes`, `-ipv6`, `-dhcp-leases`, `-dns`, `-wifi` | none under OpenWrt's defaults |

The profile `install.sh` prints, to add to `/etc/ctrl-exec-agent/agent.conf`:

```ini
[profile openwrt]
# no run_as: the scripts run as root (firewall reload, init scripts, the
# ubus calls of logread, hostapd and rpcd, nft, dmesg, ping, tcpdump, wg
# and the conntrack table need it under OpenWrt's defaults)
# caps: the executor drops every capability of a profile that has none,
# root's too: nft (firewall-show, the network confirm), ping, traceroute
# and tcpdump (reach, capture) and dmesg (kernel-log) then fail with
# "Operation not permitted". CAP_NET_ADMIN reads and loads the nftables
# ruleset, CAP_NET_RAW opens raw sockets, CAP_SYSLOG reads the kernel log
caps = CAP_NET_ADMIN, CAP_NET_RAW, CAP_SYSLOG
no_new_privileges = yes
```

**A router set up before the caps line was printed must add it.** Without
`caps` the executor runs the scripts as root with no capabilities:
`openwrt-firewall-show` reports "nft could not read the ruleset",
`openwrt-kernel-log` "klogctl: Operation not permitted", `openwrt-reach ping`
"permission denied" and `openwrt-capture` "no permission" (the testbench
router, OpenWrt 24.10.4). Add
`caps = CAP_NET_ADMIN, CAP_NET_RAW, CAP_SYSLOG` under `[profile openwrt]` in
`/etc/ctrl-exec-agent/agent.conf`; `install.sh` warns and names the missing
ones while any of the three is absent.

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
openwrt-status = /opt/ctrl-exec-scripts/openwrt-status.sh profile=openwrt
openwrt-interfaces = /opt/ctrl-exec-scripts/openwrt-interfaces.sh profile=openwrt
openwrt-routes = /opt/ctrl-exec-scripts/openwrt-routes.sh profile=openwrt
openwrt-ipv6 = /opt/ctrl-exec-scripts/openwrt-ipv6.sh profile=openwrt
openwrt-firewall-show = /opt/ctrl-exec-scripts/openwrt-firewall-show.sh profile=openwrt
openwrt-dhcp-leases = /opt/ctrl-exec-scripts/openwrt-dhcp-leases.sh profile=openwrt
openwrt-dns = /opt/ctrl-exec-scripts/openwrt-dns.sh profile=openwrt
openwrt-reach = /opt/ctrl-exec-scripts/openwrt-reach.sh profile=openwrt
openwrt-capture = /opt/ctrl-exec-scripts/openwrt-capture.sh profile=openwrt
openwrt-conntrack = /opt/ctrl-exec-scripts/openwrt-conntrack.sh profile=openwrt
openwrt-kernel-log = /opt/ctrl-exec-scripts/openwrt-kernel-log.sh profile=openwrt
openwrt-vpn = /opt/ctrl-exec-scripts/openwrt-vpn.sh profile=openwrt
openwrt-wifi = /opt/ctrl-exec-scripts/openwrt-wifi.sh profile=openwrt
openwrt-packages = /opt/ctrl-exec-scripts/openwrt-packages.sh profile=openwrt
openwrt-dhcp-static-list = /opt/ctrl-exec-scripts/openwrt-dhcp-static-list.sh profile=openwrt
openwrt-dhcp-static-change = /opt/ctrl-exec-scripts/openwrt-dhcp-static-change.sh profile=openwrt
openwrt-dns-host-list = /opt/ctrl-exec-scripts/openwrt-dns-host-list.sh profile=openwrt
openwrt-dns-host-change = /opt/ctrl-exec-scripts/openwrt-dns-host-change.sh profile=openwrt
openwrt-port-forward-list = /opt/ctrl-exec-scripts/openwrt-port-forward-list.sh profile=openwrt
openwrt-port-forward-change = /opt/ctrl-exec-scripts/openwrt-port-forward-change.sh profile=openwrt
openwrt-firewall-rule-list = /opt/ctrl-exec-scripts/openwrt-firewall-rule-list.sh profile=openwrt
openwrt-firewall-rule-change = /opt/ctrl-exec-scripts/openwrt-firewall-rule-change.sh profile=openwrt
openwrt-block-list = /opt/ctrl-exec-scripts/openwrt-block-list.sh profile=openwrt
openwrt-block-change = /opt/ctrl-exec-scripts/openwrt-block-change.sh profile=openwrt
openwrt-reboot = /opt/ctrl-exec-scripts/openwrt-reboot.sh profile=openwrt
openwrt-vpn-change = /opt/ctrl-exec-scripts/openwrt-vpn-change.sh profile=openwrt
openwrt-vpn-psk = /opt/ctrl-exec-scripts/openwrt-vpn-psk.sh profile=openwrt input=raw
openwrt-interface-config = /opt/ctrl-exec-scripts/openwrt-interface-config.sh profile=openwrt
openwrt-interface-change = /opt/ctrl-exec-scripts/openwrt-interface-change.sh profile=openwrt
openwrt-config-backup = /opt/ctrl-exec-scripts/openwrt-config-backup.sh profile=openwrt output=confidential
openwrt-config-restore = /opt/ctrl-exec-scripts/openwrt-config-restore.sh profile=openwrt input=raw
openwrt-package-install = /opt/ctrl-exec-scripts/openwrt-package-install.sh profile=openwrt
openwrt-egress-list = /opt/ctrl-exec-scripts/openwrt-egress-list.sh profile=openwrt
openwrt-egress-change = /opt/ctrl-exec-scripts/openwrt-egress-change.sh profile=openwrt
openwrt-traffic = /opt/ctrl-exec-scripts/openwrt-traffic.sh profile=openwrt
openwrt-vrrp = /opt/ctrl-exec-scripts/openwrt-vrrp.sh profile=openwrt
openwrt-conntrack-flush = /opt/ctrl-exec-scripts/openwrt-conntrack-flush.sh profile=openwrt
openwrt-dns-domain-change = /opt/ctrl-exec-scripts/openwrt-dns-domain-change.sh profile=openwrt
openwrt-dns-address-change = /opt/ctrl-exec-scripts/openwrt-dns-address-change.sh profile=openwrt
openwrt-dns-serve-change = /opt/ctrl-exec-scripts/openwrt-dns-serve-change.sh profile=openwrt
openwrt-route-list = /opt/ctrl-exec-scripts/openwrt-route-list.sh profile=openwrt
openwrt-route-change = /opt/ctrl-exec-scripts/openwrt-route-change.sh profile=openwrt
openwrt-dns-forward-list = /opt/ctrl-exec-scripts/openwrt-dns-forward-list.sh profile=openwrt
openwrt-dns-forward-change = /opt/ctrl-exec-scripts/openwrt-dns-forward-change.sh profile=openwrt
openwrt-dns-alias-change = /opt/ctrl-exec-scripts/openwrt-dns-alias-change.sh profile=openwrt
```

`input=raw` (the pre-shared key, the backup to restore) and
`output=confidential` (the backup) are part of those entries: without
them the agent refuses to send the input, or the dispatcher stores the
backup. install.sh warns about an existing entry that lacks them.

Leave out the lines for the operations a router should not offer. The
scripts that change nothing are `openwrt-clients`, `openwrt-log`,
`openwrt-network-show` and the fourteen from `openwrt-status` on: a caller
allowed only those can read the router and change nothing; each
`*-list` script of 0.3.16 is a read as well. A caller allowed
`openwrt-network-add`, `-remove`, `openwrt-port-forward-change`,
`openwrt-firewall-rule-change`, `openwrt-interface-change`,
`openwrt-dns-domain-change`, `-address-change`, `-serve-change`,
`-forward-change`, `openwrt-route-change`, `openwrt-vpn-change`, `openwrt-vpn-psk` or `openwrt-config-restore` must
also be allowed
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
  parent (`/proc/net/vlan/config`); the IPv4 and IPv6 default routes; with
  fw4, the stale chains (see "Firewall chains after a change" below; `nft`
  needs `CAP_NET_ADMIN`, else `nft` is `failed` in `sources`). Any
  option whose name contains `key`, `password`, `passwd`, `psk` or `secret`
  (except `public_key`) is left out and its `config.section.option` listed in
  `left_out`. Text (the default): uci-show-like lines, then `device`,
  `route`, `stale chains:` (when there are any), `left out (secret):` and
  `sources:` lines. `--json`:
  `{"config":{..},"left_out":[..],"live":{..,"stale_chains":[..]},"sources":{"uci","ip","nft"}}`. `--text` is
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
  or nothing). One confirm serves every change made with rollback (rpcd
  holds one pending apply at a time): a network added or removed, a port
  forward, a firewall rule. NAME must be the one the pending change is
  about, as its `APPLIED` line names it; `status` names the kind
  (`PENDING port-forward-add web: ...`). When rpcd has
  nothing pending any more, `confirm` reads the config: `ROLLED BACK ... too
  late` (exit 1) or `KEPT` (the change is in place although rpcd had no
  rollback pending, for example after an rpcd restart; exit 0, logged). From 0.3.27 a change that kept `health=KIND` in its state (`openwrt-dns-serve-change allow`: dnsmasq running and answering) is checked first and rolled back, exit 1, when the check fails. One
  line starting `CONFIRMED`, `KEPT`, `ROLLED BACK`, `PENDING` or `NONE`; once
  a change is kept or undone, with fw4, a second line `firewall: reloaded, N
  stale chains deleted` (see "Firewall chains after a change"). Exit 0
  done, 1 too late or nothing pending, 2 usage, 3 the pending change is not
  for NAME or not ours.

`openwrt-status.sh show [--json]`
: Release, revision and target (`/etc/openwrt_release`); model, board name,
  hostname and kernel (`ubus call system board`, else `/tmp/sysinfo` and
  `uname`); uptime, load, memory (`/proc`); size, used and available space of
  `/`, `/overlay` and `/tmp` (`df -kP`, each filesystem once); the clock (UTC
  and epoch) and zone; NTP: enabled, servers, whether `ntpd` runs, and
  `synced_since_boot`, true once busybox `ntpd` has reported a stratum since
  the router started (OpenWrt's ntp hotplug script writes
  `/var/state/dnsmasqsec` then). busybox `ntpd` cannot be asked whether it is
  in sync now. `--json`: `{"release","board","uptime_s","load","memory_kb",
  "storage","clock","ntp"}`. Exit 0, 2 usage.

`openwrt-interfaces.sh show [--json]`
: Each logical interface (`ubus call network.interface dump`): up, proto,
  device, uptime, IPv4 and IPv6 addresses, delegated and assigned IPv6
  prefixes, gateway (IPv4 and IPv6), DNS servers, and the proto's data (for
  DHCP the lease: `leasetime`, `dhcpserver`, ...; netifd keeps no expiry).
  Each network device (`/sys/class/net`): operstate, carrier, MAC, MTU,
  speed and duplex when the driver tells, the bridge it is a port of, and
  rx/tx bytes, packets, errors and dropped. At most 256 of each. Data whose
  name holds key, password, psk or secret is left out and named. `--json`:
  `{"interfaces","devices","left_out","truncated","sources"}`. Exit 0, 2
  usage.

`openwrt-routes.sh routes [--json] [--table main|all|NAME]` and `openwrt-routes.sh neighbours [--json]`
: `routes`: `ip -4|-6 route show table T` (default `main`; `all` adds the
  local and policy tables): family, type, destination, via, dev, proto,
  scope, src, metric, table, and whether it is a default route.
  `neighbours`: `ip -4|-6 neigh show`: address, dev, MAC, router flag,
  state; entries without a MAC (FAILED, INCOMPLETE) are kept. At most 2000.
  Exit 0, 1 `ip` failed, 2 usage.

`openwrt-ipv6.sh show [--json]`
: Per interface its IPv6 addresses, the prefixes delegated to it (from
  upstream) and assigned to it, with preferred and valid lifetimes; the ULA
  prefix; per network `ip6assign`, `ip6hint`, `ip6class`, `ip6ifaceid`,
  `reqaddress`, `reqprefix`; per DHCP section `ra`, `dhcpv6`, `ndp`,
  `ra_flags`, `ra_management`, `ra_default`, `ra_slaac`; odhcpd's `maindhcp`;
  the IPv6 default routes. Whether IPv6 may come in is the firewall's: see
  `openwrt-firewall-show`. Exit 0, 2 usage.

`openwrt-firewall-show.sh show [--json]`
: Configured: every `uci firewall` section in order with all its options.
  Applied (fw4: `nft list table inet fw4`): whether the table is loaded; per
  configured zone whether fw4 loaded it (its chain `input_<zone>`), the
  devices and subnets it matches, its input, output and forward policy as
  loaded, and whether it masquerades; every counter with its fw4 comment (the
  rule, port forward or zone it belongs to), packets and bytes; the stale
  chains (see "Firewall chains after a change"), on a `stale chains:` line
  and counted in the result line. At most
  20000 ruleset lines read and 1000 counters listed. Without `nft` (or not
  root) and on fw3 the configuration only, said so in the result line.
  `--json`: `{"engine","config","applied":{"loaded","zones","counters",
  "truncated","stale_chains"},"sources"}`. Exit 0, 2 usage.

`openwrt-dhcp-leases.sh list [--json] [--network NAME]`
: Each DHCP pool: interface, subnet, the address range its `start` and
  `limit` give, lease time, `ignore`, `dhcpv4`, `dhcpv6`, `ra`. Each IPv4
  lease (dnsmasq's lease file): address, MAC, host name, seconds left
  (`never`, `expired`), and the network whose subnet holds it. Each IPv6
  lease (`ubus call dhcp ipv6leases`, odhcpd): addresses, DUID, IAID, host
  name, seconds valid, device and network. `--network NAME` keeps one pool
  and its leases (exit 4 when there is no such dhcp section). At most 2000
  leases. Exit 0, 2 usage, 4 no such network.

`openwrt-dns.sh resolve NAME [--json] [--type a|aaaa]` and `openwrt-dns.sh show [--json]`
: `resolve`: `nslookup NAME` with the router's own resolver
  (`/etc/resolv.conf`, dnsmasq on 127.0.0.1 by default: the one the clients
  use), A and AAAA unless `--type`; stopped after 15 s; the server, the
  addresses, any CNAME. NAME is a host name or an address. Exit 0 answered, 1
  failed (timeout, no server), 4 not found (NXDOMAIN, or no address of the
  type). `show`: dnsmasq's upstream servers (`server` in uci, with
  `/domain/` forms, and the resolv file unless `noresolv`, each with the
  interface it came from), its `domain` and `local`, and the local records:
  uci `domain`, `host` (with a name), `cname`, `address` entries and
  `/etc/hosts`. At most 1000 records. Exit 0, 2 usage.

`openwrt-reach.sh ping HOST [--json] [--count N] [--from IFACE] [--family 4|6]`
: busybox `ping -c N -W 2 -w N+3`, N 1-10 (default 3), at most 13 s. IFACE is
  a logical interface (its device from netifd) or a device. Sent, received,
  loss, rtt min/avg/max. Exit 0 a reply, 1 none, 2 usage, 4 no such
  interface.

`openwrt-reach.sh trace HOST [--json] [--hops N] [--from IFACE] [--family 4|6]`
: busybox `traceroute -n -q 1 -w 2 -m N`, N 1-30 (default 20), stopped after
  2N+5 s. One line per hop, `*` for a silent one. Exit 0 HOST reached, 1 not.

`openwrt-reach.sh tcp HOST PORT [--json] [--timeout S]`
: busybox `nc HOST PORT` with nothing to send, watched for S s (1-15,
  default 5): `connected` (the socket reached ESTABLISHED, read from
  `/proc/net/tcp` and `tcp6`), `refused`, `unreachable`, or no answer. What
  the server sends is not passed on. busybox `nc` has no source option, so
  there is no `--from`: the routing table picks the way out. Exit 0
  connected, 1 not.

`openwrt-capture.sh capture --interface IFACE [--json] [--host ADDR] [--port N] [--proto tcp|udp|icmp|icmp6|arp] [--family 4|6] [--count N] [--seconds S]`
: `tcpdump -n -l -p -i DEV -c N -s 96 FILTER`: no DNS, not promiscuous, 96
  bytes per packet, one header line per packet, payloads never printed. The
  filter is built by the script from the checked fields (`ip`/`ip6`, the
  protocol, `host ADDR`, `port N`, joined with `and`); a filter expression is
  never accepted. Stops after N packets (1-1000, default 50) or S seconds
  (1-60, default 10), whichever is first. Contradictions (`--port` with
  icmp, `--family 4` with icmp6) are usage errors. Capturing on the
  interface the agent's own connection uses shows that connection too:
  narrow it with `--host` or `--port`. Without `tcpdump` (package
  `tcpdump-mini` or `tcpdump`) it reports it absent and captures nothing.
  Exit 0 done, 1 `tcpdump` failed, 2 usage, 4 no such interface.

`openwrt-conntrack.sh count [--json]`, `host ADDR [--json] [--limit N]`, `top [--json] [--limit N]`
: `count`: `nf_conntrack_count` and `nf_conntrack_max`, and the share in
  use. `host`: the entries of `/proc/net/nf_conntrack` where ADDR is a
  source or destination on either side (original or reply), at most N
  listed (1-500, default 100), all counted; IPv6 addresses are compared in
  the kernel's full form. `top`: the original-side sources with the most
  entries, N of them (1-100, default 10). Each entry: family, protocol,
  seconds left, TCP state, both sides' addresses and ports, packets and
  bytes when accounting is on, flags. Without the table it reports it absent
  (`kmod-nf-conntrack`). Exit 0, 1 not readable, 2 usage.

`openwrt-kernel-log.sh tail [--json] [--lines N] [--grep TEXT]`
: As `openwrt-log`, for `dmesg`: the last N lines (1-1000, default 100),
  `--grep` a fixed string. Exit 0 (also when nothing matches), 1 `dmesg`
  failed, 2 usage.

`openwrt-vpn.sh status [--json] [--interface NAME]`
: Each WireGuard interface (uci `proto wireguard`, and `wg show all dump`):
  state, listening port, public key, addresses; each peer: description,
  public key, endpoint, allowed IPs, last handshake (epoch, seconds ago,
  `never`), rx and tx bytes, keepalive, and whether it is in the config,
  live, or both. The dump's private-key and pre-shared-key columns are cut
  out in the pipe that reads it, and the uci options holding them are
  dropped as they are read; both are named under "left out". Without
  `wireguard-tools` the configuration only. At most 1000 peers per
  interface. Exit 0, 2 usage, 4 no such WireGuard interface.

`openwrt-wifi.sh status [--json]`
: Each radio (`ubus call network.wireless status`): up, disabled, pending,
  and its config (band, channel, htmode, country, ...); each Wi-Fi network on
  it: section, ifname and config (mode, ssid, encryption, network, ...); per
  interface operstate and carrier, and with `iwinfo` the ESSID, the access
  point (for a client: the one it is associated to, or `Not-Associated`),
  mode, channel, signal, link quality and bit rate. Keys and passwords are
  never printed and are named under "left out". A router without Wi-Fi has
  no radios: exit 0, netifd `ok`, whether netifd answers with no radios or
  has no `network.wireless` object at all (25.12 without
  `/etc/config/wireless`). netifd `failed` is any other failure of the
  call. Exit 0, 2 usage.

`openwrt-packages.sh installed [--json]` and `openwrt-packages.sh upgradable [--json]`
: `installed`: `opkg list-installed` (or `apk --no-network list
  --installed` on 25.12+), name and version. `upgradable`: on opkg,
  `opkg list-upgradable` from the lists a previous `opkg update` left (the
  `lists_dir` of `/etc/opkg.conf`, default `/var/opkg-lists`, in RAM); on
  apk, `apk --no-network list --upgradable` from the repository indexes
  apk holds already (a previous `apk update`, or a local repository). It
  never runs `opkg update` or `apk update` and never reaches a feed. With
  no lists or index the answer is "unknown" (`lists` `missing`: "no
  package lists" on opkg, "no package index" on apk), never "none". At
  most 3000. Exit 0, 1 the package manager failed, 2 usage.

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

### Firewall chains after a change

rpcd's apply and its rollback send `config.change`, and procd reloads the
firewall a moment later (`/etc/init.d/firewall reload`, which is `fw4
reload`). fw4 reload loads `table inet fw4`, `flush table inet fw4` and the
chains of the zones configured now in one nft run: the flush empties every
chain but deletes none, so the chains of a zone that is gone (the zone of a
removed network, or of an add that was rolled back: `input_vlan201`,
`forward_vlan201`, `reject_to_vlan201`, ...) stay in the table, empty and
jumped to by nothing, until `fw4 restart` (which deletes the table first).
They carry no traffic, but read like a loaded zone.

So `openwrt-network-confirm`, once our change is kept or undone (confirm,
rollback, or a late confirm after rpcd's own rollback), runs `fw4 reload`
itself (procd's may not have run yet) and then, holding fw4's lock, deletes
each **stale chain**: a chain named `<prefix>_<zone>` as fw4 names zone
chains (`input`, `output`, `forward`, `helper`, `notrack`, `dstnat`,
`srcnat`, `accept|reject|drop_from|to`) whose zone is not configured, that
holds no rule, has no hook and that no rule jumps or goes to. nft itself
refuses to delete a chain that holds a rule or is jumped to; such a chain is
named in the `firewall:` line and left. This needs `CAP_NET_ADMIN` in the
profile; without it the line says the reload failed and the change stands.
No firewall restart is done: the table is never empty, not even for a moment.
`openwrt-network-show` and `openwrt-firewall-show` list stale chains, for
example ones left by a change made with LuCI or by hand.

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

## The change scripts of 0.3.16

DHCP pins (`openwrt-dhcp-static-*`), DNS host records
(`openwrt-dns-host-*`), port forwards (`openwrt-port-forward-*`),
firewall rules (`openwrt-firewall-rule-*`) and client blocks
(`openwrt-block-*`) follow the rules of the network scripts, each with a list script of its own so a grant can allow reading
alone:

- The caller names what to change; the script owns every `uci` change, and
  there is no generic `uci set`. Arguments are plain tokens.
- Checks first: a refusal is exit 3 with every reason on stderr, and nothing
  changes. `--preview` prints the uci changes under `PREVIEW - nothing
  changed` and exits 10; a preview of a refused change is refused too.
- A change is staged in an rpcd session of the script's own and applied as
  one unit, so a change another tool staged in `/tmp/.uci` (and has not
  committed) is neither committed with it nor lost. `APPLIED - ...` heads
  the output, then the uci changes, then the result.
- Repeating a change is safe: a pin, record, forward, rule or block that
  is there already, identical, is `NO CHANGE - ...` (exit 0); a remove of what is not there
  is exit 4.
- Exit 0 done, 1 failed (nothing changed), 2 usage, 3 refused, 4 not found,
  10 preview.
- While an apply with rollback is pending (a network change waiting for its
  confirm, or LuCI's), every change is refused: rpcd drops a pending
  rollback when another apply runs in its window.

Whether a change uses rollback depends on whether it can cut the router
off from its dispatcher. A pin or a host record cannot: neither changes an
address of the router, a route or the firewall, and the dispatcher reaches
the router by address, never by a local name. So they are applied at once,
without rollback and without a confirm, and dnsmasq is reloaded. Nor can a
client block: it rejects only what the client sends on through the router
to the outward zone, never traffic to the router itself; it is applied at
once and the firewall reloaded.

A port forward or a firewall rule can: forwarding the agent's port from
the dispatcher's zone to an inner host, or rejecting the dispatcher's
traffic to the router, takes the router's own access away. So they are
applied as a network is, with rpcd's rollback: `APPLIED - rollback in N s
unless confirmed: openwrt-network-confirm confirm NAME`, and the caller
confirms after checking it can still reach the router. What the plugin
makes in the firewall config carries no marker option (fw4 warns about
options it does not know): it is recognised by its exact section name, and
a remove touches only those sections.

### DHCP pins

`openwrt-dhcp-static-list.sh list [--json]`
: Every `dhcp` `host` section (a static lease, made by this plugin, by LuCI
  or by hand): name, MACs, address, `ours` (made by this plugin: option
  `ce_managed 'openwrt-dhcp-static'`), and `held` when dnsmasq's lease file
  has a lease of one of its MACs on its address now. A lease of the MAC on
  another address (the device has not renewed since it was pinned) is
  shown as `lease_address`. Text: one `pin ...` line each, `ok: N pins`
  last. `--json`: `{"pins":[{"section","name","mac":[..],"address","ours",
  "held","lease_address"}],"leases":"ok|absent|failed"}`. Exit 0, 2 usage.

`openwrt-dhcp-static-change.sh pin --name NAME --mac MAC --address A.B.C.D [--preview]`
: Adds `dhcp.cepin_<NAME>` (`-` in NAME as `_`): `name`, `mac` (lower
  case), `ip`, `ce_managed 'openwrt-dhcp-static'`. NAME is a host name
  (`a-z 0-9 -`, a letter or digit first and last, at most 32). Refused when
  another host section has the name (in any case: a host LuCI stored as
  `Cam-01` has the name `cam-01`), the MAC or the address; when the
  address lies outside every IPv4 network of the router (the configured
  subnets of its interfaces; loopback is none), or is the network address,
  the broadcast address or the router's own address of one. Then dnsmasq
  is reloaded (`dnsmasq: reloaded`, or why not: procd reloads it from the
  committed config anyway). The device gets the address when it next
  renews its lease.

`openwrt-dhcp-static-change.sh pin-current (--mac MAC | --address A.B.C.D) [--name NAME] [--preview]`
: Pins a device to the address it holds now: the lease of MAC, or the lease
  on that address, in dnsmasq's lease file. NAME defaults to the lease's
  host name; a lease without a usable one is refused unless `--name` is
  given. No such lease: exit 4. The rest as `pin`.

`openwrt-dhcp-static-change.sh remove (--name NAME | --mac MAC) [--preview]`
: Removes the pin with that name, or that lists that MAC: any host section,
  also one made by LuCI or by hand (what the request asked: "remove a
  pin"); the output names the removed pin and says whether it was ours.
  NAME matches a stored name in any case (`cam-01` removes a pin LuCI
  stored as `Cam-01`), and the output shows it as stored.
  More than one match is refused; none is exit 4.

### DNS host records

`openwrt-dns-host-list.sh list [--json]`
: Every `dhcp` `domain` section (LuCI's "Hostnames": dnsmasq answers its
  name with its address), made by this plugin, LuCI or by hand: name,
  address, family and `ours` (option `ce_managed 'openwrt-dns-host'`). A
  DHCP pin's name answers only while its device holds the lease (dnsmasq
  names leased hosts; the plugin's pins carry no `dns` option, the bench
  showed NXDOMAIN for a pin with no lease): for a name that always answers,
  add a record.
  Text: one `host ...` line each, `ok: N records` last. `--json`:
  `{"records":[{"section","name","address","family","ours"}]}`. Exit 0, 2
  usage.

`openwrt-dns-host-change.sh add --name NAME --address ADDRESS [--window SECONDS] [--preview]`
: Adds `dhcp.cedns_<NAME>` (`.` and `-` as `_`; `_2`, `_3` ... when taken):
  `name`, `ip`, `ce_managed 'openwrt-dns-host'`. NAME is a DNS name in lower
  case (labels of `a-z 0-9 -`, joined by `.`); ADDRESS is IPv4 or IPv6, so
  a name can have one of each. Refused when the name has an address of the
  same family already (remove it first: dnsmasq would answer both); a name
  stored with capitals (LuCI keeps them) counts as the same name. IPv6
  addresses are compared as written (lower case), not expanded. From 0.3.29
  the change is applied with rollback (confirm token `dns_host`): `APPLIED -
  rollback in 60 s unless confirmed: openwrt-network-confirm confirm dns_host`,
  and the confirm keeps it only while dnsmasq runs and answers.

`openwrt-dns-host-change.sh remove --name NAME [--address ADDRESS] [--window SECONDS] [--preview]`
: Removes every record named NAME, or only the one with ADDRESS: any
  `domain` section, also one made by LuCI or by hand (the request asked for
  "remove a host record"); each removed record is printed with `ours=yes`
  or `ours=no`. NAME may be given in any case and matches the stored name in
  any case, as DNS does: `printer-01` and `Printer-01` both remove a record
  LuCI stored as `Printer-01`. The output shows the name as it was stored.
  None: exit 4. Applied with rollback as `add` is
  (`openwrt-network-confirm confirm dns_host`).

### Port forwards

`openwrt-port-forward-list.sh list [--json]`
: Every `firewall` `redirect` section with target DNAT (or none, fw4's
  default), made by this plugin, LuCI or by hand: name, outer zone (`src`),
  protocol, outer port, inner address and port (`to=A:P`), inner zone
  (`dest`), allowed source (`from`), family, `enabled=no` when disabled, and
  `ours` (the section is `cepf_<NAME>` or `cepf_<NAME>__<N>`). SNAT
  redirects are no port forwards and are left out. Text: one `forward ...`
  line per section (list values joined by `,`), `ok: N forwards` last.
  `--json`: `{"forwards":[{"section","name","ours","src","proto",
  "src_dport","src_ip","dest","dest_ip","dest_port","family","enabled"}]}`.
  Exit 0, 2 usage.

`openwrt-port-forward-change.sh add --name NAME --zone ZONE --proto tcp|udp|tcpudp --port P[-P] --to A.B.C.D [--to-port P] [--from SRC[,SRC..]] [--window SECONDS] [--preview]`
: Forwards the protocol's port P (or a range) arriving from zone ZONE to
  A.B.C.D, port `--to-port` (default the same; not with a range). `--from`
  allows only those sources (IPv4 addresses or CIDRs, at most 8); without
  it any source may use the forward. Makes `firewall.cepf_<NAME>`: `name`,
  `target DNAT`, `src`, `proto` (`tcp udp` for tcpudp), `src_dport`, `dest`
  (the zone listing the network that holds A.B.C.D), `dest_ip`,
  `dest_port`, `family ipv4`, and `src_ip` with `--from`. fw4 takes one
  `src_ip` per redirect, so each further source gets a section of its own,
  `cepf_<NAME>__2`, `__3`, ... NAME: `a-z` first, then `a-z 0-9 _`, at most
  20, no `__` and no `_` at the end. Refused: a NAME that exists made
  otherwise; a ZONE that does not exist; an inner address in no network of
  the router, in a network no zone lists, in ZONE itself, or the network,
  broadcast or router address of its network; an enabled forward from ZONE
  (any, also by hand) sharing the protocol and a port. The same forward
  again is `NO CHANGE` (exit 0). IPv4 only: a forward is DNAT; to let an
  outside host reach an inner IPv6 host, add a firewall rule.

`openwrt-port-forward-change.sh remove --name NAME [--window SECONDS] [--preview]`
: Deletes the sections `add` made for NAME. A forward made by LuCI or by
  hand is never removed (refused, exit 3): it could be one the router's own
  access depends on. No forward of that name: exit 4.

Both apply with rollback; confirm with `openwrt-network-confirm.sh confirm
NAME` within WINDOW seconds (default 60, 10-600).

### Firewall rules

`openwrt-firewall-rule-list.sh list [--json]`
: Every `firewall` `rule` section, made by this plugin, LuCI or by hand:
  name, `src`, `dest` (`router` when there is none: the rule is for traffic
  to the router itself), `src_ip`, `dest_ip`, `src_mac`, `proto`,
  `src_port`, `dest_port`, `family`, `icmp_type`, `target`, `enabled=no`
  when disabled, and `ours=yes` (made by `openwrt-firewall-rule-change`:
  section `cerule_<NAME>`), `ours=block` (made by `openwrt-block-change`)
  or `ours=no`. Text: one `rule ...` line each (list values joined by
  `,`), `ok: N rules` last. `--json`: `{"rules":[..]}`, lists as arrays.
  `openwrt-firewall-show` shows the rules as fw4 loaded them, with
  counters. Exit 0, 2 usage.

`openwrt-firewall-rule-change.sh add --name NAME --src ZONE --dest ZONE|router --target accept|reject|drop [--proto tcp|udp|tcpudp|icmp|any] [--port P[-P][,P[-P]..]] [--src-ip ADDR[,ADDR..]] [--src-mac MAC[,MAC..]] [--dest-ip ADDR[,ADDR..]] [--family 4|6] [--window SECONDS] [--preview]`
: Makes `firewall.cerule_<NAME>`: `name`, `src`, `dest` (none with
  `router`), `src_ip`, `src_mac` and `dest_ip` lists, `proto` (default `all`; `tcp
  udp` for tcpudp), `dest_port` (needs tcp, udp or tcpudp), `family`,
  `target`. NAME: `a-z` first, then `a-z 0-9 _`, at most 20 characters,
  no `__`, no `_` at the end. `--port` is one port or range, or a list of
  them separated by commas (`80,443,2222,7443`, `22,8000-8010`): each a
  port 1-65535 or a range `P1-P2` with P1 <= P2, none named twice or
  inside another, at most 16. The list is one rule with one
  space-separated `dest_port` (`'80 443 2222 7443'`): one preview naming
  every port, one rollback window, one confirm, one remove. A bad entry is
  a usage error (exit 2) that names it. `openwrt-firewall-rule-list`
  prints the list back as given (`dest_port=80,443,2222,7443`; in
  `--json` the uci value, `"80 443 2222 7443"`). ADDR is an IPv4 or IPv6 address or prefix, at most 16 per
  list: an inbound IPv6 rule names the outside hosts allowed in with
  `--src-ip` and the inner host with `--dest-ip`. The family is that of
  the addresses (all IPv4: `ipv4`, all IPv6: `ipv6`, mixed: none, and fw4
  makes the rule for each family its addresses allow), or `--family`. An
  address of another family than `--family`, or a source list of one
  family with a destination list of the other, is a usage error: such a
  rule could never match. `--src-mac` names the source by MAC address (six
  pairs of hex digits joined by `:`, at most 16, none twice, written in
  lower case), so that a rule follows a machine whose address changes with
  its DHCP lease. It is used alone or with `--src-ip` (a packet must then
  match both), and with every other option; a MAC says nothing about the
  family, so a rule by MAC alone covers IPv4 and IPv6. A MAC matches only a
  source on the same layer-2 segment as the router: what another router
  forwards carries that router's MAC, and a tunnel or PPP interface has
  none. A MAC can be set by its owner: it identifies a machine, it does not
  authenticate it. Refused: a zone that does not exist; a NAME made
  otherwise. The same rule again is `NO CHANGE` (exit 0).

`openwrt-firewall-rule-change.sh remove --name NAME [--window SECONDS] [--preview]`
: Deletes `firewall.cerule_<NAME>`. A rule made by LuCI or by hand is never
  removed (refused, exit 3): it may be the one that lets the dispatcher in.
  No such rule: exit 4.

Both apply with rollback, as port forwards do.

### Client blocks

`openwrt-block-list.sh list [--json]`
: The blocks `openwrt-block-change` made (rules `ceblock_<CLIENT>`): the
  client, `by=mac` or `by=address`, the zone, `enabled=no` when disabled.
  A block made by hand is a rule like any other: `openwrt-firewall-rule-list`
  lists it. Text: one `block ...` line each, `ok: N blocks` last. `--json`:
  `{"blocks":[{"section","client","by","zone","enabled"}]}`. Exit 0, 2
  usage.

`openwrt-block-change.sh block (--mac MAC | --address ADDRESS) [--zone ZONE] [--preview]`
: Makes `firewall.ceblock_<CLIENT>` (the MAC's hex digits, or the address
  with `.` and `:` as `_`): a rule named `ce-block-<MAC|ADDRESS>`, `src *`
  (any zone), `dest ZONE` (default `wan`), `src_mac` or `src_ip` (with its
  family), `proto all`, `target REJECT`; then the firewall is reloaded
  (`firewall: reloaded`, or why not). By MAC both IPv4 and IPv6 are
  stopped; by an address only that family. Connections the client has open
  stay up until they end (fw4 accepts established connections before any
  rule); new ones are rejected. Refused: a ZONE that does not exist; the
  client blocked already towards another zone (lift it first). The same
  block again is `NO CHANGE` (exit 0).

`openwrt-block-change.sh lift (--mac MAC | --address ADDRESS) [--preview]`
: Deletes the block `block` made; a client not blocked by it is exit 4.
  A block made by hand is lifted with LuCI or by hand.

### Reboot

`openwrt-reboot.sh reboot [--delay SECONDS] [--preview]`
: Starts a detached job (a session of its own via busybox `setsid`, no
  output held open) that waits SECONDS (default 5, 3-60) and runs `reboot`,
  then prints `REBOOTING in N s (uptime U s); the connection drops then`
  and exits 0 at once: the answer reaches the caller while the router is
  still up. A smaller uptime from `openwrt-status` afterwards shows the
  restart happened, and `ced ping` that the agent is back. Refused (exit
  3) while an apply with rollback is pending, ours or LuCI's: rpcd holds the
  rollback in memory, so a reboot inside the window would keep the change
  unconfirmed. `--preview` prints `PREVIEW - nothing changed: the router
  would reboot in N s (uptime U s)` and exits 10.

## The scripts of 0.3.17

WireGuard changes (`openwrt-vpn-change`, `openwrt-vpn-psk`; `openwrt-vpn`
is their read), interface MTU, address and MAC (`openwrt-interface-config`,
`openwrt-interface-change`), configuration backup and restore
(`openwrt-config-backup`, `openwrt-config-restore`), installing a
transferred package file (`openwrt-package-install`; `openwrt-packages`
is its read), timed egress (`openwrt-egress-list`, `openwrt-egress-change`),
traffic per client (`openwrt-traffic`), the VRRP state (`openwrt-vrrp`) and
flushing one address's connection tracking (`openwrt-conntrack-flush`;
`openwrt-conntrack` is its read). The rules of the 0.3.16 change scripts
hold (checks first, exit 3 with every reason, `--preview` exit 10, `NO
CHANGE` on a repeat, exit 4 for what is not there, one rpcd session of the
script's own).

Two inputs are confidential and never arguments. The pre-shared key of a
WireGuard peer and a backup to restore arrive on stdin as the run's input:
their scripts.conf entries say `input=raw` (install.sh writes it), and the
caller sends the input field (`ced run r1 openwrt-vpn-psk --input-file
./psk.txt -- set --interface vpn --name laptop`). The key is never printed,
logged or put on a command line on the router: `ucode` reads it on stdin
and stages it with rpcd's own `uci set` (over ubus) in the rpcd session
that applies it; rpcd deletes the staged copy with the session, on
success and on failure. The backup's output holds the router's
secrets: its entry says `output=confidential`, so the dispatcher hands it
to the caller and never stores it (it cannot run `--async`).

Where the dispatcher arrives decides the rollback. The run's context
(stdin under `input=context`, `CTRL_EXEC_CONTEXT` under `input=raw`) names
the dispatcher's address; the device the router reaches it by (`ip route
get`) and the interface on that device are the dispatcher's. A run by hand
carries no context: then it cannot be told, and the scripts act as if the
change were on the dispatcher's path.

### WireGuard

`openwrt-vpn-change.sh up|down --interface NAME [--window S] [--preview]`
: Persistent: `down` sets the interface's `disabled 1`, `up` deletes it.

`openwrt-vpn-change.sh peer-add --interface NAME --name PEER --public-key KEY --allowed-ips CIDR[,..] [--endpoint HOST:PORT] [--keepalive S] [--route] [--window S] [--preview]`
: Makes `network.cewg_PEER` (type `wireguard_NAME`, description PEER). KEY
  in the standard or the URL-safe base64 alphabet (for callers whose
  arguments cannot carry `/`). `peer-remove` deletes only `cewg_` peers;
  `psk-clear` deletes a peer's pre-shared key.

`openwrt-vpn-psk.sh set --interface NAME --name PEER [--window S] [--preview]`
: The key on stdin (`input=raw`), one line as `wg genpsk` prints it. The
  same key set already is `NO CHANGE`, compared on the router.

Both are applied with rpcd's rollback (`openwrt-network-confirm confirm
NAME`) when the dispatcher arrives through that WireGuard interface or that
cannot be told; otherwise at once (`APPLIED (the dispatcher ... arrives on
..., not through NAME)`).

netifd's reload compares interface sections only, so a change to a peer
section leaves the live peers as they were. After a peer change (add,
remove, pre-shared key) the script sets the interface up again (`ifup`:
the tunnel drops for a moment) and says so on a `wireguard:` line; so does
`openwrt-network-confirm rollback NAME`. When rpcd rolls such a change back
by itself (no confirm in the window), a detached job started with the
change sets the interface up again just after the window, so the live
peers follow the restored config.

### Interface MTU, address and MAC

`openwrt-interface-config.sh show --interface NAME [--json]`
: MTU, address and MAC as configured and live, and `dispatcher_arrives`
  (yes, no, unknown).

`openwrt-interface-change.sh mtu --interface NAME --mtu N` (68-9000)
`openwrt-interface-change.sh address --interface NAME --static A.B.C.D/P [--gateway G] | --dhcp`
`openwrt-interface-change.sh mac --interface NAME --mac MAC | --reset`
: Each with `[--window S] [--preview]`, each applied with rpcd's rollback
  and confirmed with `openwrt-network-confirm confirm NAME` (which checks
  the value in place when rpcd has nothing pending any more). The MAC is
  set on the interface device's own `config device` section, else on one
  of ours, `cemac_NAME`; `--reset` goes back to the device's own MAC. An
  address change takes a static or dhcp interface only and refuses an
  address that overlaps another network.

The rule for the dispatcher's interface: a change to the interface the
dispatcher arrives on, or to any interface when that cannot be told, is
refused (exit 3) unless `--window` is given. The caller states the window
and must reach the router within it to confirm (at the new address after
an address change); otherwise the change rolls back.

### Configuration backup and restore

`openwrt-config-backup.sh backup [--json]`
: The files `sysupgrade -l` lists, as a gzip tar archive in base64 (76
  characters a line; busybox has no base64, so hexdump and awk encode it),
  with target, board, release, hostname, sha256 and size. The agent's own
  identity and state (`/etc/ctrl-exec-agent`, `/var/lib/ctrl-exec-agent`)
  are left out and named under `left_out`. The list of services disabled at
  boot that `sysupgrade -b` generates is not carried.

`openwrt-config-restore.sh restore [--window S] [--preview]`
: The backup, text or JSON form, on stdin (`input=raw`, at most 8 MiB).
  Refused when the format, target (`DISTRIB_TARGET`) or board
  (`board_name`) differs from this router's, the archive does not match
  its sha256, or it holds an absolute path or `..`; the agent's own files
  are never written. The place for remapping devices between boards is
  marked in the script; today a backup applies to its own kind of router.
  rpcd's rollback covers uci configs only, so a restore has its own: the
  files it replaces are copied to `/var/run`, the files it adds listed, the
  files put in place (one that exists is written over in place and keeps
  its owner and mode) and `reload_config` run; a detached
  timer (default 120 s, 10-600) puts the copies back, deletes the added
  files and reloads again unless `openwrt-network-confirm confirm config`
  runs first (`rollback config` undoes it at once). Every other change
  script refuses while it is pending.

### Packages

`openwrt-package-install.sh install --file NAME [--deps local|feeds] [--preview]`
: NAME is a package file name in the fixed incoming folder
  `/tmp/ctrl-exec-incoming` (a transfer lands it there, for example
  `ce-push-blob --output /tmp/ctrl-exec-incoming/NAME`): an `.ipk` on a
  router with opkg (24.10 and before), an `.apk` (apk-tools 3) on one with
  apk (25.12 and later). Dependencies come from installed packages and the
  package files of that format beside it, followed through; `--deps local`
  (default) refuses with the list when one is missing, `--deps feeds`
  leaves the rest to the package manager and the feeds (opkg's feed lists;
  apk's indexes, which apk fetches when they are stale). One install,
  applied at once without rollback (a package changes no network
  configuration): `opkg install FILES`, or `apk add --allow-untrusted
  --no-network FILES` (`--deps local`; without `--no-network` for `--deps
  feeds`). apk is told to take files without a signature it trusts: a
  file sent to the router is vouched for by its transfer, as the plugin's
  own `.apk` is. A package for another architecture (opkg
  `print-architecture`; apk `/etc/apk/arch`, `noarch` always taken) or a
  file the package manager cannot read is refused (exit 3), the same
  version installed is `NO CHANGE`. The package manager's own lines follow
  the result, as `opkg: ...` or `apk: ...`; with `--deps local` apk's
  `WARNING: opening from cache URL: No such file or directory` (one per
  configured feed, expected offline) is left out. A kernel module package's
  install script needs `CAP_SYS_MODULE`, which the profile does not grant:
  add it only on a router that should load modules this way.

### Timed egress

`openwrt-egress-change.sh add-timed --name NAME --zone ZONE --host ADDR[/P] --minutes M [--to-zone ZONE] [--proto tcp|udp|tcpudp|any] [--port P[-P]] [--preview]`
`openwrt-egress-change.sh remove --name NAME [--preview]`
`openwrt-egress-list.sh list [--json]`
: An entry is a firewall rule `ceeg_NAME` from ZONE to the outer zone
  (default `wan`) for one host, ACCEPT, with fw4's `stop_date`. How expiry
  runs: in the kernel. fw4 writes the end as an nftables `meta time <=`
  match, so from that moment the rule matches nothing, with no timer, cron
  job or process, across firewall reloads and reboots. The end is in the
  router's local time and needs a set clock (add-timed refuses before 2025).
  The expired section stays, listed as expired, until the next add-timed or
  remove deletes every expired entry of ours. A repeat with the same values
  renews it. Applied at once without rollback (it only accepts forwarded
  traffic), then the firewall is reloaded. A zone that forwards to the
  outer zone anyway is noted in the list: its entries open nothing more.

### Traffic, VRRP, connection tracking

`openwrt-traffic.sh clients [--period YYYY-MM-DD] [--limit N] [--json]` and `periods [--json]`
: From nlbwmon (`nlbw -c json -g mac,ip`), busiest first; without nlbwmon
  `absent` (`sources.nlbwmon` in JSON, exit 0).

`openwrt-vrrp.sh status [--json]`
: keepalived's `vrrp_instance` sections with their virtual addresses, which
  of them the router holds now (`ip addr`), and the role read from that:
  master (all held), backup (none, keepalived running), partial, stopped.
  Without keepalived: absent.

`openwrt-conntrack-flush.sh flush-host ADDR [--preview]`
: `conntrack -D` for ADDR as original and reply source and destination
  (package `conntrack`; needs `CAP_NET_ADMIN`, in the profile). Refused for
  an address of the router itself and for the dispatcher's address. No
  rollback: no configuration changes. `--preview` counts the entries.

## The scripts of 0.3.23

Seven scripts for DNS and static routes (0.3.24 adds an eighth, `openwrt-dns-alias-change`, below). Every change script is applied with
rollback like the others (`--window`, default 60 s, 10-600; confirm with
`openwrt-network-confirm confirm TOKEN`; `--preview` prints the uci changes
under `PREVIEW - nothing changed` and exits 10), refuses with exit 3 and
changes nothing, and touches only what it made itself: a section it names
`ce...`, or an item it records in a `ce_dns_...` list of the dnsmasq
section. Anything made by LuCI or by hand is refused, never removed.
The router's own resolver is the first `dnsmasq` section that is not a 0.3.23 serve
instance of `openwrt-dns-serve-change` (0.3.24 makes none); the scripts read its real name with
`uci -X show dhcp` and write it by that name.

| Confirm token | Script |
|---|---|
| `dns_domain` | `openwrt-dns-domain-change` |
| `dns_address` | `openwrt-dns-address-change` |
| `dns_serve` | `openwrt-dns-serve-change` |
| `dns_forward` | `openwrt-dns-forward-change` |
| `dns_alias` | `openwrt-dns-alias-change` |
| `dns_host` | `openwrt-dns-host-change` (from 0.3.29) |
| the route's `NAME` | `openwrt-route-change` |

`openwrt-dns.sh show` reports all of it: `dnsmasq domain=... local=...`, the
address entries (`record address /name/ip`), the forwarders
(`forwarder DOMAIN server=ADDR rebind_domain=yes|no ours=yes|no`), the
rebind state (`rebind protection=on|off domains=...`) and each serve
(`serve zone=... src=... main=dhcp.@dnsmasq[0] ours=yes`; a 0.3.23 serve instance as `instance=dhcp.ceserve_ZONE ...`); `--json`
adds `forwarders`, `rebind`, `serve` and `aliases` (the `cname` sections: `alias NAME target=NAME ours=yes|no`).

### DNS domain and address entries (tenant routers)

`openwrt-dns-domain-change.sh set --domain DOMAIN | clear [--window S] [--preview]`
: Sets `domain` and `local '/DOMAIN/'` on the router's dnsmasq (a lease is
  answered as `<host>.DOMAIN`, the domain is answered locally and never
  forwarded) and our marker `ce_dns_domain`. OpenWrt's stock pair (`domain
  'lan'` and `local '/lan/'`, both present) is taken over: `set` replaces it,
  records it in `ce_dns_prev_domain` and `ce_dns_prev_local`, and prints
  `replaced: domain lan, local /lan/ (OpenWrt's default; clear puts them
  back)`; a later `set` to another domain keeps the record. `clear` removes
  the marker and restores the recorded pair (or, with no record, removes
  `domain` and `local`), only when they are the ones set. Refused: `set` over
  any other domain or local setting that this plugin did not make (another
  domain, only one of the two, `lan` with another local; the same values
  again are `NO CHANGE`), either
  when the values were changed by hand after the set, `clear` while a serve
  instance (0.3.23) exists (deny it first). A domain change moves the serve instances
  with it. `clear` with no domain: exit 4. The stored `domain` and `local`
  are compared with DOMAIN and with the marker without regard to case, as
  DNS compares names: `domain 'Site.example.lan'` with `local '/site.example.lan/'`
  is `NO CHANGE` for `site.example.lan`. The stock pair is `lan` and `/lan/`
  exactly.

`openwrt-dns-address-change.sh add --name NAME --address IPV4 | remove --name NAME | list [--json]`
: `address=/NAME/IPV4`: NAME and every name under it answer IPV4 (no AAAA).
  `list` shows every entry, ours or not. Refused: a NAME outside the
  configured domain (the domain itself or a name ending `.DOMAIN`; with no
  domain set any name goes), a NAME that has an entry (another address, or
  one this plugin did not make), `remove` of an entry this plugin did not
  make, a list item with a space (it cannot be rewritten). The same entry
  of ours again is `NO CHANGE`; `remove` of an unknown name exits 4.
  The `address` and `ce_dns_address` lists are rewritten whole, so a remove
  gives back the lists as they were (an emptied list is deleted). Names are
  compared without regard to case, as DNS compares them (LuCI keeps
  capitals): an entry `/Lab.site.example.lan/...` is an entry for
  `lab.site.example.lan`, and a domain stored as `Site.example.lan` holds
  `x.site.example.lan`. Of two entries for NAME in different case the one
  written exactly as NAME is taken; the output shows an entry as stored.

### Letting an outside zone ask the router's dnsmasq

`openwrt-dns-serve-change.sh allow --zone ZONE --src-ip CIDR | deny --zone ZONE [--window S] [--preview]`
: Lets one source (an address or `A.B.C.D/N`, N 1-32) ask the router's own
  dnsmasq, through one firewall zone (the outside one, `wan`). The router
  answers it as it answers its own clients: lease names, host, domain and
  address records, and names it forwards upstream (recursion). `deny` takes
  it all away again, exactly.

One dnsmasq instance, the router's own (the first `dnsmasq` section). The
control is the firewall rule's source: `firewall.ceserve_ZONE`, a rule from
the zone, `src_ip` the CIDR, `tcp udp`, `dest_port 53`, no `dest` (so it is
input to the router), IPv4, ACCEPT. Nothing restricts the names the source
may ask: whoever the rule lets in gets what the LAN gets.

What `allow` changes on the main section, and why those options alone (from
OpenWrt's `/etc/init.d/dnsmasq`, 24.10.4 and 25.12.6): the init script passes
`list interface` as `--interface`, `list notinterface` as `--except-interface`,
`list listen_address` as `--listen-address` and `option localservice 1` as
`--local-service`, and nothing else decides where dnsmasq listens. With none
of the three lists set (the stock config) dnsmasq listens on every interface,
the zone's included, and the firewall is all that keeps outsiders out.

- `notinterface`: the zone's networks are taken out of the list.
- `interface`: when the list is set, the zone's networks are added to it.
- `localservice`: `--local-service` drops queries from a source that is not
  on a subnet of the router. When CIDR lies inside a subnet of one of the
  zone's networks (static `ipaddr` with `netmask` or `/N` in
  `/etc/config/network`) it stays as it is. Otherwise (a source across a
  router, or a zone network with no static address, such as a DHCP wan) it
  is set to `0` if it is on. The script decides from the configuration and
  only when it is needed; on a stock router an `allow` for a source on the
  wan subnet changes nothing on the main instance but the records.
- `listen_address` is never touched: a main instance that has one is refused.

Every value changed is recorded on the main section, so `deny` puts it back
exactly and then removes the records: `ce_serve_src_ZONE` (the CIDR),
`ce_serve_cut_ZONE` and `ce_serve_nif_ZONE` (the items taken out of
`notinterface`, and the list as it was), `ce_serve_add_ZONE` (the items added
to `interface`), `ce_serve_ls0_ZONE` (this serve needs `localservice 0`) and
`ce_serve_ls_ZONE` (its old value, or `absent`). Two zones served at once
share `localservice`: it goes back when the last serve that needs it off is
denied, the old value being handed on to the one that stays. Allow and deny
make and remove the records and the rule in one apply, in one rollback
window; procd reloads the same instance, so there is no second process to
start and nothing to wait for.

When the script returns, the zone answers the named source. From 0.3.25 the script
itself reloads what the change needs before it returns, in the order that keeps the
door shut until the rest is ready: `allow` reloads dnsmasq, then the firewall (the
rule opens last); `deny` reloads the firewall first (the rule closes first), then
dnsmasq. In 0.3.24 only dnsmasq was reloaded: procd loaded the firewall rule on
`config.change` about a second after the apply, so a query from the named source in
that second was dropped and its client retried (0.5 to 3 s on a real router, one
lost query among them), and the rule outlived a `deny` by the same second. The
container test shows the rule loaded when the script returns on OpenWrt 24.10.4 and
25.12.6. dnsmasq took no part in the gap there: with the same configuration a reload
is a SIGHUP, and when the generated configuration changes (`notinterface`,
`interface`, `localservice`) one restart, by the script's own reload; procd's
later reload then finds nothing to change. procd's own reloads still follow the
apply (and the rollback or confirm), and change nothing that is already loaded. A
reload that fails (a profile without `CAP_NET_ADMIN` cannot run `fw4 reload`) is said in
one line after the changes; the change stands and procd loads it as before.

From 0.3.27: `allow` refuses when another dnsmasq instance already binds one
of the zone's networks. The router of R-072 had a second section,
`dhcp.dns_wan` (`interface wan`), beside the main `dhcp.dns_lan` (`interface
lan`, `notinterface wan`). 0.3.26 took `wan` out of `notinterface` and put it
in the main instance's `interface` list, so both instances bound the wan
address: the main one logged `failed to create listening socket for ...:
Address in use` and `FAILED to start up`, procd gave up after six crashes
(`Instance dnsmasq::dns_lan s in a crash loop`) and nothing answered, the
LAN included, until `deny`. The check reads the other dnsmasq sections the way
OpenWrt's `/etc/init.d/dnsmasq` does: a `listen_address` list binds those
addresses only (compared with the static `ipaddr` of the zone's network);
otherwise `interface` (network name or its device) less `notinterface`; with
no `interface` list every interface less `notinterface`. A section that is
disabled, has port 0 or is one of ours is not counted, and nothing is refused
when `allow` leaves what the main instance binds as it was. The refusal (exit
3, nothing changed, `--preview` too) names the instance and what it binds.
`openwrt-dns show` lists each other instance as `other-instance
dhcp.NAME interfaces=.. notinterfaces=.. listen_address=.. disabled=..
port=..` (`other_instances` in `--json`), so it can be seen before trying.

Also from 0.3.27 `allow` has a health check at the confirm. Its state names
the check (`health=dns`), and `openwrt-network-confirm confirm dns_serve`
runs it before it keeps the change: every dnsmasq instance procd lists is
running and stays the same process for three polls one second apart (a crash
loop shows as not running or as a new pid; procd retries a failed start only
after 5 s, so a single look right after the reload could see a process about
to die; up to 10 polls), then `localhost` or the router's host name is
answered at each address of the networks in the main instance's interface
list (`lan` when it has none) and, when something listens on 127.0.0.1 or on
every address, at 127.0.0.1 (an instance whose interface list leaves
loopback out does not answer there, and is not asked). When it fails the
change is rolled back as an unconfirmed one is, exit 1, with the reason:
`ROLLED BACK dns-serve-allow dns_serve: not kept, the health check failed:
dnsmasq is not running steadily after the change (procd: ...)`. `deny` has
no check. Where procd cannot be asked over ubus (a bare container, no procd) the
check is skipped and a line after `CONFIRMED` says so. The check is `health_run` in `openwrt-network.lib`; another change
script adopts it by setting `CHG_HEALTH=dns` before `chg_finish`
(`openwrt-dns-forward-change`, `-domain-change`, `-address-change` and `-alias-change`
adopt it from 0.3.28, see below; `-host-change` adopts it from 0.3.29).
`test/container-0327-dns.sh` shows it on the image's dnsmasq: the 0.3.26
configuration leaves the LAN address answering nothing (the log line above,
`dns_lan` not running in procd), 0.3.27 refuses it with the files byte for
byte as before, allow, confirm and deny on one instance work as before, and a
confirm after a second instance has appeared rolls back to the files as they
were.

From 0.3.28 the same health check is kept by `openwrt-dns-forward-change`,
`openwrt-dns-domain-change`, `openwrt-dns-address-change` and
`openwrt-dns-alias-change`, for every action (add, remove, set, clear): each
restarts or reloads dnsmasq, and `openwrt-network-confirm confirm` keeps the
change only when dnsmasq runs steadily and answers a local name, else rolls it
back with the reason, exactly as for `allow` above.

From 0.3.29 `openwrt-dns-host-change` keeps it too, for `add` and `remove`:
host changes now roll back unless confirmed within the window (default 60 s,
`--window` 10-600). A caller adds one line after the change:
`openwrt-network-confirm confirm dns_host`.

Output: after the uci commands, one line for the main instance and one for
the rule:

```
main instance (dhcp.@dnsmasq[0]): notinterface -wan; localservice 1 -> 0
firewall rule (firewall.ceserve_wan): tcp udp 53 from zone wan src_ip 10.125.202.0/24 ACCEPT
```

From 0.3.23: that version made a second instance `dhcp.ceserve_ZONE` (it
answered the router's domain only, with no recursion) and put the zone in
the main instance's `notinterface` list (recorded in `ce_main_notif` on it).
`deny` removes it and takes `ce_main_notif` back as 0.3.23 did; `allow` over
it, from the same source, converts it in one change: the instance goes, the
`notinterface` list comes back, the one-instance form is applied, and the
rule is kept. The "domain only, no recursion" condition of 0.3.23 is gone,
and with it the instance that started beside the main one on the same
address, and the DHCP range it inherited. `openwrt-dns show` lists the
serve as `serve zone=... src=... main=dhcp.@dnsmasq[0] ours=yes` (a 0.3.23
instance still as `instance=dhcp.ceserve_ZONE ...`).

What was shown, and where: `test/container-0324-dns.sh` runs the plugin
against the image's own dnsmasq (24.10.4 and 25.12.6) on dummy interfaces: on
a stock router, with wan in `notinterface`, with an interface list and from a
0.3.23 serve. After `allow` a query to the zone's address answers a lease
name, a host record, an address entry and a name that needs the upstream, the
moment the change is confirmed; one dnsmasq process and one generated config
exist; the LAN answers; the generated config loses `--except-interface` and
`--local-service` as the options go and has them back after `deny`; and
`/etc/config/dhcp`, `firewall` and `network` are byte for byte (sha256) as
before `allow`. That the firewall rule admits the named source and nothing
else, and what `--local-service` does to a source across a router, is left
for a real router: the container has one network namespace and no traffic
from outside.

Refused (exit 3): a zone that does not exist, has no network or holds
loopback; a main instance that is disabled, has `port 0` or a
`listen_address` list; a `notinterface` or `interface` list item with a space
(the list would be rewritten); a `ceserve_ZONE` rule that this plugin did not
make, or half a pair (a record without its rule, a rule without its record:
deny the zone first); an allow for a zone served already from another source
(deny first; the same values are `NO CHANGE`). `deny` of a zone with no
serve: exit 4.

### DNS aliases that follow a lease (0.3.24)

`openwrt-dns-alias-change.sh add --name ALIAS --target NAME | remove --name ALIAS | list [--json] [--window S] [--preview]`
: An alias is a name dnsmasq answers as a CNAME of another name it knows, so
  the alias has the address the target has now: a target that is known only
  from a DHCP lease follows the lease, and a lease that changes address moves
  the alias with it, with no change to the alias. The alias may be outside the
  router's domain (`registry.example.internal` for `node1.example.lan`). `add` makes
  `dhcp.cealias_<ALIAS>` (each `.` and `-` as `_`; `_2`, `_3` when that name is
  taken): a `config cname` section with `option cname ALIAS`, `option target
  NAME` and `option ce_managed 'openwrt-dns-alias'`. `remove` deletes the
  section of an alias this plugin made and gives `/etc/config/dhcp` back byte
  for byte. The change is applied with rollback (confirm token `dns_alias`) and
  dnsmasq is reloaded as soon as it is applied, so the alias answers when the
  script returns. `list` shows every `cname` section, ours or not;
  `openwrt-dns show` shows them as `alias NAME target=NAME ours=yes|no` and in
  `--json` as `aliases`.

Refused (exit 3): a wildcard (`*`); an alias that is its target, or whose
target already leads back to it (dnsmasq stops with `CNAME loop`, so the
router would lose its resolver); an alias that has a `cname` already (ours with
another target: remove it first; not ours: refused; the same alias and target
of ours is `NO CHANGE`; dnsmasq stops on a duplicate `cname`, too); an alias
that is a host record, an address entry or a static host of the configuration
(a cname would hide it); `remove` of a `cname` this plugin did not make. An
alias or target that is an address or not a name is a usage error (exit 2),
and so is one in upper case given to `add`. `remove` of an alias with no
section: exit 4.

Names are compared without regard to case, as DNS compares them; LuCI keeps
a name as it was typed. A host record stored as `Printer.lan`, a static host,
an address entry or a `cname` in another case counts as the same name for every
refusal above and for the loop check, and the refusal names it as it is
stored. `remove` takes the alias in any case: `old.lan` and `Old.lan` both
remove an alias of ours stored as `Old.lan`. `add` writes the alias and the
target in lower case, as before.

The mechanism is OpenWrt's own: the dnsmasq init script of both releases turns
each `cname` section (options `cname` and `target`, no `instance` or the
instance's) into `--cname=<cname>,<target>`: `dhcp_cname_add` at lines 765-776
of `/etc/init.d/dnsmasq` on 24.10.4 (called at line 1227: `config_foreach
filter_dnsmasq cname dhcp_cname_add "$cfg"`) and at lines 777-788 on 25.12.6
(line 1242); both end in `xappend "--cname=${cname},${target}"`. No raw
`dnsmasq.conf` line is written.

Wildcards are refused, with the reason in the message. `dnsmasq --help` of
2.90 (24.10.4) and 2.93 (25.12.6) shows `--cname=<alias>,<target>[,<ttl>]`, no
wildcard form. Both versions start with `cname=*.wild.example.internal,T`
without a complaint, and then answer nothing for `a.wild.example.internal` or
`wild.example.internal` (REFUSED; tested with both images' dnsmasq, a lease
name as the target): the `*` is a literal character of
the alias, which only the query for the name `*.wild.example.internal` itself
matches. A wildcard that follows a lease does not exist in dnsmasq; name each
alias. (`openwrt-dns-address-change` answers a wildcard, but with a fixed IPv4
address, so it cannot follow a lease.)

What dnsmasq does with the target is its own rule: the target must be a name
dnsmasq knows itself, from a host record, a DHCP lease (the host name, and
`host.DOMAIN` when a domain is set) or another `cname`. When it knows none by
that name (a lease that has not been issued yet, a client that has gone, the
wrong spelling) the alias still answers, with the CNAME record to the target
and no address record: a lookup gives `registry.example.internal canonical name =
node1.example.lan` and nothing more, and a client cannot connect. The alias
answers with an address from the moment the target has a lease, with no change
to the alias (shown in the container test). The script does not look for the
target: a lease that is not there yet cannot be seen, so a target dnsmasq does
not know yet is not refused. An alias that is the name of a lease is not
refused either (the script cannot see leases): dnsmasq answers the CNAME for
that name and the lease name is hidden, so give an alias a name no machine
has.

What was shown, and where: `test/container-0324-alias.sh` boots the image's
own init (24.10.4 and 25.12.6), makes the router's lan one end of a veth pair
and runs a DHCP client (busybox `udhcpc`, hostname `leasebox`) on the other
end: a real DHCP exchange with the image's own dnsmasq, whose lease file shows
the lease. After `add` the alias resolves to the lease's address in the first
query; the lease is then lost (dnsmasq stopped and its lease file emptied, as
on a reboot that clears `/tmp`) and the client asks for another address and
gets it: the alias follows, `/etc/config/dhcp` untouched; an alias for a
target whose lease comes later answers the CNAME alone until the client gets
its lease, then the address; `remove` leaves `dhcp`, `firewall` and `network`
byte for byte (sha256) as before. A wildcard `cname` written by hand into uci
is shown to start dnsmasq and answer nothing. Left for a real router: a lease
from a client across a switch, a DHCPRELEASE (this container cannot send one:
the client address is not configured on a second host), a client that changes
its host name, and dnsmasq running under `ujail` (set aside in the container).

### DNS forwarders and static routes (the house router)

`openwrt-dns-forward-list.sh list [--json]`
: The `/domain/address` items of dnsmasq's `server` list: domain, server,
  `rebind_domain=yes|no`, `ours`, and the router's rebind protection.

`openwrt-dns-forward-change.sh add --domain DOMAIN --server ADDR [--allow-private] | remove --domain DOMAIN`
: `server=/DOMAIN/ADDR` (IPv4 or IPv6, default port). With rebind
  protection on (the default) dnsmasq drops an upstream answer holding a
  private address, so a forwarder to a lab with private names answers
  nothing. With `--allow-private` the domain goes into `rebind_domain`
  (and into our `ce_dns_rebind`, unless it was there already: what was there
  before is never taken out). Without it, and with protection on, the output
  says `WARNING: rebind protection is on and DOMAIN is not in
  rebind_domain: private (RFC 1918) answers from ADDR will be dropped`.
  The output always says what happened to the rebind handling. `remove`
  undoes exactly what the plugin added, the `rebind_domain` entry too (it
  says when one stays because it was not ours). Refused: a DOMAIN that has a
  forwarder already (another address, or one this plugin did not make),
  `remove` of one this plugin did not make. DOMAIN is compared with the
  stored forwarders and `rebind_domain` without regard to case, as DNS
  compares names (LuCI keeps capitals): `/Lab.example/192.0.2.9` is a
  forwarder for `lab.example`, and `rebind_domain` `Lab.example` holds it
  already (`openwrt-dns-forward-list` and `openwrt-dns show` say
  `rebind_domain=yes` for it).

`openwrt-route-list.sh list [--json]`
: The static routes of the **configuration** (uci `network` `route` and
  `route6` sections): name, target (a target with a netmask is shown as
  `A.B.C.D/N`), gateway, interface, metric, section, `ours`.
  `openwrt-routes` is another thing: the kernel's routing table as it is
  now, including the routes netifd installed for DHCP and connected
  networks. A configured route whose interface is down is listed here and
  absent there.

`openwrt-route-change.sh add --name NAME --target CIDR --gateway ADDR --interface IFACE | remove --name NAME`
: A `network.ceroute_NAME` section (`ce_managed openwrt-route`); netifd
  installs it. Refused: an interface that does not exist or has no static
  address; a gateway outside the interface's network, the router's own
  address on it, or its network or broadcast address; a target that any
  static route (also by hand) names already; a target with host bits set;
  a default route (this plugin sets none); a name that exists otherwise;
  `remove` of a route this plugin did not make. Only the configuration is
  changed: that the route is installed is for `openwrt-routes` and
  `openwrt-reach`.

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
ced run router-01 openwrt-status -- show
ced run router-01 openwrt-interfaces -- show --json
ced run router-01 openwrt-routes -- routes
ced run router-01 openwrt-routes -- neighbours
ced run router-01 openwrt-ipv6 -- show
ced run router-01 openwrt-firewall-show -- show
ced run router-01 openwrt-dhcp-leases -- list --network lan
ced run router-01 openwrt-dns -- resolve www.example.com
ced run router-01 openwrt-dns -- show
ced run router-01 openwrt-reach -- ping 192.0.2.10 --from lan --count 3
ced run router-01 openwrt-reach -- trace 2001:db8::1 --family 6 --hops 10
ced run router-01 openwrt-reach -- tcp 198.51.100.20 443 --timeout 5
ced run router-01 openwrt-capture -- capture --interface wan --family 6 \
    --proto icmp6 --host 2001:db8::1 --count 20 --seconds 30
ced run router-01 openwrt-conntrack -- host 192.0.2.10 --limit 20
ced run router-01 openwrt-conntrack -- top
ced run router-01 openwrt-kernel-log -- tail --grep eth1
ced run router-01 openwrt-vpn -- status
ced run router-01 openwrt-wifi -- status
ced run router-01 openwrt-packages -- upgradable
ced run router-01 openwrt-dhcp-static-list -- list
ced run router-01 openwrt-dhcp-static-change -- pin --name sw-01 --mac aa:bb:cc:00:00:03 \
    --address 192.0.2.50 --preview
ced run router-01 openwrt-dhcp-static-change -- pin-current --mac aa:bb:cc:00:00:03
ced run router-01 openwrt-dhcp-static-change -- remove --name sw-01
ced run router-01 openwrt-dns-host-list -- list
ced run router-01 openwrt-dns-host-change -- add --name nas.lan --address 2001:db8::20
ced run router-01 openwrt-dns-host-change -- remove --name nas.lan --address 2001:db8::20
ced run router-01 openwrt-port-forward-list -- list
ced run router-01 openwrt-port-forward-change -- add --name web --zone wan --proto tcp \
    --port 443 --to 192.0.2.20 --from 203.0.113.5,198.51.100.0/24 --window 90
ced ping router-01
ced run router-01 openwrt-network-confirm -- confirm web
ced run router-01 openwrt-port-forward-change -- remove --name web
ced run router-01 openwrt-network-confirm -- confirm web
ced run router-01 openwrt-firewall-rule-list -- list
ced run router-01 openwrt-firewall-rule-change -- add --name ssh_in --src wan --dest lan \
    --src-ip 2001:db8:5::7,2001:db8:6::/48 --dest-ip 2001:db8::20 --proto tcp --port 22 \
    --target accept --preview
ced run router-01 openwrt-firewall-rule-change -- add --name site_repo --src lan --dest mgmt \
    --src-mac aa:bb:cc:00:00:05 --dest-ip 198.51.100.20 --proto tcp --port 80 --target accept
ced run router-01 openwrt-firewall-rule-change -- remove --name ssh_in
ced run router-01 openwrt-block-change -- block --mac aa:bb:cc:00:00:05
ced run router-01 openwrt-block-list -- list
ced run router-01 openwrt-block-change -- lift --mac aa:bb:cc:00:00:05
ced run router-01 openwrt-reboot -- reboot --preview
ced run router-01 openwrt-reboot -- reboot --delay 5
```

`openwrt-status -- show` on a router:

```
release OpenWrt 24.10.4 r28959-29397011cc target=x86/64
board model=Example Router X1 board_name=example,x1 hostname=router-01 kernel=6.6.110
uptime 3725 s (1h 2m)
load 0.10 0.20 0.30
memory total_kb=245000 available_kb=150000 free_kb=100000
storage / filesystem=/dev/root size_kb=102400 used_kb=20480 available_kb=81920
storage /tmp filesystem=tmpfs size_kb=122500 used_kb=300 available_kb=122200
clock 2026-12-01T12:00:00Z epoch=1796126400 zone=UTC
ntp enabled=yes server=0.openwrt.pool.ntp.org,1.openwrt.pool.ntp.org ntpd=running synced_since_boot=yes
ok: router-01, up 1h 2m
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
scripts and `install.sh` in a temporary root. Under busybox `ash` the
scripts get busybox `awk` too. The read scripts run against stub `nft`,
`nslookup`, `ping`, `traceroute`, `nc`, `tcpdump`, `dmesg`, `wg`, `iwinfo`
and `opkg` and fixture `/proc` and `/sys` trees: every field, the secrets
left out and named, every refusal (no tool runs for one), the time limits,
and each absent tool. For the network scripts the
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
confirmed, another session's pending apply, and rpcd stopped; then
`test/container-changes.sh` runs the 0.3.16 change scripts and their lists
against the same real `uci`, `ubusd` and `rpcd`: previews that change
nothing, refusals, applies read back with `uci` (and fw4's own `print` of
the forwards, rules and blocks, without a new warning), a change another
tool staged and did not commit left alone, repeats (`NO CHANGE`), a forward
and a reject of the agent's port left to roll back (configs byte for byte
as before), confirms, removes, and the reboot's refusal while a change is
pending; then
`test/container-0323.sh` runs the 0.3.23 scripts against the same real
`uci`, `ubusd`, `rpcd` and `fw4`: previews, refusals, applies and confirms read
back with `uci`, fw4's own print of the serve rule, each change undone with
the configs byte for byte as before, and a change left to roll back; then
`test/container-reads.sh` runs the read scripts under the image's busybox,
`uci`, `ip`, `nft` and `opkg` or `apk`: real output shapes read back with
`jsonfilter`, ping and traceroute on loopback, a TCP connect to a real
`dropbear` (the ESTABLISHED check) and to a closed port, and the tools the
image lacks (`tcpdump`, `wg`, `iwinfo`) reported absent. What differs by
release (the release string, the package manager, busybox's version) is
read from the image, never assumed. On an apk variant `test/container.sh`
first makes small test `.apk` packages and a signed repository index
(apk-tools 3's `mkpkg` and `mkndx` in the image `make-release.sh` builds
the `.apk` with, a throwaway key from the host's `openssl`) for
`openwrt-package-install` and `openwrt-packages upgradable`; without them
those checks SKIP. A known container-only failure is still a FAIL, marked
`[KNOWN ...]` with its reason (Limitations). In that container there is no
procd, so nothing reacts to `config.change`. For the DNS scripts
`test/container.sh` therefore boots a second container per variant from the
image's own `/sbin/init` (procd, netifd, rpcd, dnsmasq; `--cap-add NET_ADMIN`,
still `--network none`) and runs `test/container-0323-dns.sh`,
`test/container-0324-dns.sh` and `test/container-0324-alias.sh`, one fresh container each: dummy `wan` and
`lan` interfaces, the plugin's changes, the image's own dnsmasq init script
starting the real instance (with `ujail` set aside: a container cannot run
jails), and `nslookup` against it. The first covers the domain, address,
host and forward scripts: lease, host record, address entry and wildcard
answered, a forwarder whose private answer is dropped and then kept by
`--allow-private`, and the removes leaving the configs byte for byte as
before. The second covers `openwrt-dns-serve-change` (serve section above):
the zone's address answering at once after `allow`, the firewall rule loaded
(`nft`) when `allow` returns and gone when `deny` returns, the first query
answered within 1000 ms of the script returning, the rollback path (`allow` not
confirmed: the rule goes and the zone stops answering after the window, the configs
back byte for byte), one process and one
generated config, `deny` leaving `dhcp`, `firewall` and `network` identical
(sha256), on a stock router, with wan in `notinterface`, with an interface
list, and from a 0.3.23 serve. A third, `test/container-0324-alias.sh`, covers
`openwrt-dns-alias-change` (alias section above; a veth pair and a DHCP client
for a real lease). What a container cannot show (the firewall
rule admitting the named source and no other, `--local-service` against a
source across a router, a route installed by
netifd on a real link) is left to a real router. The image must already
be present (the test never pulls); a missing
image or docker is a SKIP. The tested variants are listed in one place, the
`VARIANTS` list at the top of `test/container.sh`. The last run of each is
committed: `test/TEST-REPORT.md` and `test/CONTAINER-REPORT.md`.

### Adding a variant

A variant is an OpenWrt release, target and package format:

1. Add a line to `VARIANTS` in `test/container.sh`: name, image
   (`openwrt/rootfs:<target>-<release>`), package format.
2. If the format is new, add a builder
   `build_openwrt_<fmt>` to `make-release.sh` (contract in its "OPENWRT
   PACKAGES" section), list it in `OPENWRT_FORMATS` and `OPENWRT_GLOBS`, and
   give `test/container.sh` its install and remove commands.
3. Pull the image, run `bash test/container.sh <name>` and add the release to
   "Tested on" above.

The scripts detect what they need at run time (fw4 or fw3, wifi or none,
busybox or iproute2 `ip`), and the packages are architecture independent, so
a new target needs no code change.

## Limitations

- Most scripts need root under OpenWrt's defaults (see Installation), so the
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
- OpenWrt 25.12 is a variant of the container check (`test/container.sh`,
  an OpenWrt 25.12.6 x86/64 rootfs) beside 24.10.
- While an apply with rollback is pending, rpcd keeps a copy of the staged
  changes (a pre-shared key among them) in its snapshot under
  `/var/run/rpcd` (root only, in RAM) until the confirm, the rollback or
  the window's end.
- The `.apk` for OpenWrt 25.12+ is built only where docker and its builder
  image (`alpine:3.24`, apk-tools 3) are present; without them
  `make-release.sh` skips it with a warning and ships the `.ipk` alone.
- rpcd keeps a pending apply with rollback in memory, and its snapshot in
  `/var/run/rpcd`. The rollback is lost, and the change stays, if within the
  window rpcd restarts, the router reboots, or any other tool runs `uci
  apply` without rollback (rpcd then discards the snapshot; the container
  test shows this). A reboot inside the window keeps a change that cut the
  router off. This is LuCI's rollback with LuCI's limits. Keep other changes
  off the router while a change waits for its confirm: the plugin's own
  changes and `openwrt-reboot` refuse to run then.
- A port forward is IPv4 (DNAT). A client block by address covers that
  address's family only, and connections open at the block stay up until
  they end. DNS host records compare IPv6 addresses as written (lower
  case), not expanded.
- A rollback restores the three configs as they were at the apply: a change
  made to `network`, `dhcp` or `firewall` by anything else during the window
  is lost with it.
- The network scripts handle IPv4 only (no `ip6assign`, no IPv6 prefix on the
  new network) and make no bridge or 802.1q device sections: DEV is a NIC or
  `<nic>.<vid>`.
- A new zone gets the forwardings named in the call and nothing else; DNS and
  DHCP to the router are allowed by two rules when its input is not `accept`.
- `openwrt-status` says whether NTP has synchronised since boot, not
  whether it is in sync now: busybox `ntpd` cannot be asked.
- `openwrt-interfaces` shows a DHCP lease's length, not its expiry: netifd
  keeps none.
- `openwrt-firewall-show` reads the applied ruleset with `nft` as root, on
  fw4 only; on fw3 (before 22.03) it shows the configuration alone. A zone
  counts as loaded when fw4 made its `input_<zone>` chain.
- `openwrt-capture` needs `tcpdump-mini` or `tcpdump`, which the default
  image lacks, and prints headers only, as text: no capture file.
- `openwrt-reach tcp` has no source interface (busybox `nc` has none).
- `openwrt-packages upgradable` reads the lists a previous `opkg update` left
  in RAM, or the indexes apk holds; it does not fetch them.
- `openwrt-vpn` shows WireGuard only, and its live state needs
  `wireguard-tools`; `openwrt-wifi`'s live state needs `iwinfo`.
- DNS and routes (0.3.23, serve changed in 0.3.24): the scripts act on the
  first dnsmasq section that is not a 0.3.23 serve instance, and refuse a
  list item with a space rather than rewrite it. The source restriction of
  `openwrt-dns-serve-change` is the firewall rule alone: the router's one
  dnsmasq answers the named source what it answers its clients, recursion
  included, and nothing in dnsmasq limits the names. `allow` changes the
  main instance's `notinterface`, `interface` and `localservice` as the
  serve section says, and `deny` puts them back. The route scripts check the gateway against static
  addresses only (an interface with DHCP or PPPoE has none to check
  against, and is refused). IPv6 routes are listed, not changed.
- The package depends on `rpcd` (a default package of the release images,
  which LuCI needs). If rpcd is not running, `openwrt-network-add`, `-remove`
  and `-confirm` fail with "cannot ask rpcd" and change nothing.
