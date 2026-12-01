# Test report: openwrt (ce-agent-plugins)
Generated: 2026-12-01T13:31:34Z

## Static checks

  PASS  openwrt-firewall-reload.sh is executable
  PASS  openwrt-firewall-reload.sh shebang is #!/bin/sh
  PASS  openwrt-firewall-reload.sh parses (sh -n)
  PASS  openwrt-firewall-reload.sh has no bashisms
  PASS  openwrt-firewall-reload.sh shellcheck -s sh clean
  PASS  openwrt-clients.sh is executable
  PASS  openwrt-clients.sh shebang is #!/bin/sh
  PASS  openwrt-clients.sh parses (sh -n)
  PASS  openwrt-clients.sh has no bashisms
  PASS  openwrt-clients.sh shellcheck -s sh clean
  PASS  openwrt-service-restart.sh is executable
  PASS  openwrt-service-restart.sh shebang is #!/bin/sh
  PASS  openwrt-service-restart.sh parses (sh -n)
  PASS  openwrt-service-restart.sh has no bashisms
  PASS  openwrt-service-restart.sh shellcheck -s sh clean
  PASS  openwrt-log.sh is executable
  PASS  openwrt-log.sh shebang is #!/bin/sh
  PASS  openwrt-log.sh parses (sh -n)
  PASS  openwrt-log.sh has no bashisms
  PASS  openwrt-log.sh shellcheck -s sh clean
  PASS  openwrt-network-show.sh is executable
  PASS  openwrt-network-show.sh shebang is #!/bin/sh
  PASS  openwrt-network-show.sh parses (sh -n)
  PASS  openwrt-network-show.sh has no bashisms
  PASS  openwrt-network-show.sh shellcheck -s sh clean
  PASS  openwrt-network-add.sh is executable
  PASS  openwrt-network-add.sh shebang is #!/bin/sh
  PASS  openwrt-network-add.sh parses (sh -n)
  PASS  openwrt-network-add.sh has no bashisms
  PASS  openwrt-network-add.sh shellcheck -s sh clean
  PASS  openwrt-network-remove.sh is executable
  PASS  openwrt-network-remove.sh shebang is #!/bin/sh
  PASS  openwrt-network-remove.sh parses (sh -n)
  PASS  openwrt-network-remove.sh has no bashisms
  PASS  openwrt-network-remove.sh shellcheck -s sh clean
  PASS  openwrt-network-confirm.sh is executable
  PASS  openwrt-network-confirm.sh shebang is #!/bin/sh
  PASS  openwrt-network-confirm.sh parses (sh -n)
  PASS  openwrt-network-confirm.sh has no bashisms
  PASS  openwrt-network-confirm.sh shellcheck -s sh clean
  PASS  openwrt-status.sh is executable
  PASS  openwrt-status.sh shebang is #!/bin/sh
  PASS  openwrt-status.sh parses (sh -n)
  PASS  openwrt-status.sh has no bashisms
  PASS  openwrt-status.sh shellcheck -s sh clean
  PASS  openwrt-interfaces.sh is executable
  PASS  openwrt-interfaces.sh shebang is #!/bin/sh
  PASS  openwrt-interfaces.sh parses (sh -n)
  PASS  openwrt-interfaces.sh has no bashisms
  PASS  openwrt-interfaces.sh shellcheck -s sh clean
  PASS  openwrt-routes.sh is executable
  PASS  openwrt-routes.sh shebang is #!/bin/sh
  PASS  openwrt-routes.sh parses (sh -n)
  PASS  openwrt-routes.sh has no bashisms
  PASS  openwrt-routes.sh shellcheck -s sh clean
  PASS  openwrt-ipv6.sh is executable
  PASS  openwrt-ipv6.sh shebang is #!/bin/sh
  PASS  openwrt-ipv6.sh parses (sh -n)
  PASS  openwrt-ipv6.sh has no bashisms
  PASS  openwrt-ipv6.sh shellcheck -s sh clean
  PASS  openwrt-firewall-show.sh is executable
  PASS  openwrt-firewall-show.sh shebang is #!/bin/sh
  PASS  openwrt-firewall-show.sh parses (sh -n)
  PASS  openwrt-firewall-show.sh has no bashisms
  PASS  openwrt-firewall-show.sh shellcheck -s sh clean
  PASS  openwrt-dhcp-leases.sh is executable
  PASS  openwrt-dhcp-leases.sh shebang is #!/bin/sh
  PASS  openwrt-dhcp-leases.sh parses (sh -n)
  PASS  openwrt-dhcp-leases.sh has no bashisms
  PASS  openwrt-dhcp-leases.sh shellcheck -s sh clean
  PASS  openwrt-dns.sh is executable
  PASS  openwrt-dns.sh shebang is #!/bin/sh
  PASS  openwrt-dns.sh parses (sh -n)
  PASS  openwrt-dns.sh has no bashisms
  PASS  openwrt-dns.sh shellcheck -s sh clean
  PASS  openwrt-reach.sh is executable
  PASS  openwrt-reach.sh shebang is #!/bin/sh
  PASS  openwrt-reach.sh parses (sh -n)
  PASS  openwrt-reach.sh has no bashisms
  PASS  openwrt-reach.sh shellcheck -s sh clean
  PASS  openwrt-capture.sh is executable
  PASS  openwrt-capture.sh shebang is #!/bin/sh
  PASS  openwrt-capture.sh parses (sh -n)
  PASS  openwrt-capture.sh has no bashisms
  PASS  openwrt-capture.sh shellcheck -s sh clean
  PASS  openwrt-conntrack.sh is executable
  PASS  openwrt-conntrack.sh shebang is #!/bin/sh
  PASS  openwrt-conntrack.sh parses (sh -n)
  PASS  openwrt-conntrack.sh has no bashisms
  PASS  openwrt-conntrack.sh shellcheck -s sh clean
  PASS  openwrt-kernel-log.sh is executable
  PASS  openwrt-kernel-log.sh shebang is #!/bin/sh
  PASS  openwrt-kernel-log.sh parses (sh -n)
  PASS  openwrt-kernel-log.sh has no bashisms
  PASS  openwrt-kernel-log.sh shellcheck -s sh clean
  PASS  openwrt-vpn.sh is executable
  PASS  openwrt-vpn.sh shebang is #!/bin/sh
  PASS  openwrt-vpn.sh parses (sh -n)
  PASS  openwrt-vpn.sh has no bashisms
  PASS  openwrt-vpn.sh shellcheck -s sh clean
  PASS  openwrt-wifi.sh is executable
  PASS  openwrt-wifi.sh shebang is #!/bin/sh
  PASS  openwrt-wifi.sh parses (sh -n)
  PASS  openwrt-wifi.sh has no bashisms
  PASS  openwrt-wifi.sh shellcheck -s sh clean
  PASS  openwrt-packages.sh is executable
  PASS  openwrt-packages.sh shebang is #!/bin/sh
  PASS  openwrt-packages.sh parses (sh -n)
  PASS  openwrt-packages.sh has no bashisms
  PASS  openwrt-packages.sh shellcheck -s sh clean
  PASS  openwrt-network.lib parses (sh -n)
  PASS  openwrt-network.lib shellcheck -s sh clean
  PASS  openwrt-read.lib parses (sh -n)
  PASS  openwrt-read.lib shellcheck -s sh clean
  PASS  openwrt-read.lib is not executable (sourced, never run)
  PASS  openwrt-network.lib is not executable (sourced, never run)
  PASS  install.sh parses (sh -n)
  PASS  install.sh shellcheck -s sh clean

## Usage refusals (sh)

  PASS  openwrt-firewall-reload: no args exits 2
  PASS  openwrt-firewall-reload: no args prints usage on stderr
  PASS  openwrt-firewall-reload: unknown subcommand refused
  PASS  openwrt-clients: no args exits 2
  PASS  openwrt-clients: no args prints usage on stderr
  PASS  openwrt-clients: unknown subcommand refused
  PASS  openwrt-service-restart: no args exits 2
  PASS  openwrt-service-restart: no args prints usage on stderr
  PASS  openwrt-service-restart: unknown subcommand refused
  PASS  openwrt-log: no args exits 2
  PASS  openwrt-log: no args prints usage on stderr
  PASS  openwrt-log: unknown subcommand refused
  PASS  openwrt-network-show: no args exits 2
  PASS  openwrt-network-show: no args prints usage on stderr
  PASS  openwrt-network-show: unknown subcommand refused
  PASS  openwrt-network-add: no args exits 2
  PASS  openwrt-network-add: no args prints usage on stderr
  PASS  openwrt-network-add: unknown subcommand refused
  PASS  openwrt-network-remove: no args exits 2
  PASS  openwrt-network-remove: no args prints usage on stderr
  PASS  openwrt-network-remove: unknown subcommand refused
  PASS  openwrt-network-confirm: no args exits 2
  PASS  openwrt-network-confirm: no args prints usage on stderr
  PASS  openwrt-network-confirm: unknown subcommand refused
  PASS  openwrt-status: no args exits 2
  PASS  openwrt-status: no args prints usage on stderr
  PASS  openwrt-status: unknown subcommand refused
  PASS  openwrt-interfaces: no args exits 2
  PASS  openwrt-interfaces: no args prints usage on stderr
  PASS  openwrt-interfaces: unknown subcommand refused
  PASS  openwrt-routes: no args exits 2
  PASS  openwrt-routes: no args prints usage on stderr
  PASS  openwrt-routes: unknown subcommand refused
  PASS  openwrt-ipv6: no args exits 2
  PASS  openwrt-ipv6: no args prints usage on stderr
  PASS  openwrt-ipv6: unknown subcommand refused
  PASS  openwrt-firewall-show: no args exits 2
  PASS  openwrt-firewall-show: no args prints usage on stderr
  PASS  openwrt-firewall-show: unknown subcommand refused
  PASS  openwrt-dhcp-leases: no args exits 2
  PASS  openwrt-dhcp-leases: no args prints usage on stderr
  PASS  openwrt-dhcp-leases: unknown subcommand refused
  PASS  openwrt-dns: no args exits 2
  PASS  openwrt-dns: no args prints usage on stderr
  PASS  openwrt-dns: unknown subcommand refused
  PASS  openwrt-reach: no args exits 2
  PASS  openwrt-reach: no args prints usage on stderr
  PASS  openwrt-reach: unknown subcommand refused
  PASS  openwrt-capture: no args exits 2
  PASS  openwrt-capture: no args prints usage on stderr
  PASS  openwrt-capture: unknown subcommand refused
  PASS  openwrt-conntrack: no args exits 2
  PASS  openwrt-conntrack: no args prints usage on stderr
  PASS  openwrt-conntrack: unknown subcommand refused
  PASS  openwrt-kernel-log: no args exits 2
  PASS  openwrt-kernel-log: no args prints usage on stderr
  PASS  openwrt-kernel-log: unknown subcommand refused
  PASS  openwrt-vpn: no args exits 2
  PASS  openwrt-vpn: no args prints usage on stderr
  PASS  openwrt-vpn: unknown subcommand refused
  PASS  openwrt-wifi: no args exits 2
  PASS  openwrt-wifi: no args prints usage on stderr
  PASS  openwrt-wifi: unknown subcommand refused
  PASS  openwrt-packages: no args exits 2
  PASS  openwrt-packages: no args prints usage on stderr
  PASS  openwrt-packages: unknown subcommand refused

## openwrt-firewall-reload (sh)

  PASS  reload exits 0
  PASS  reload names fw4
  PASS  init script called once with reload
  PASS  extra argument refused
  PASS  failed reload exits 1
  PASS  failed reload says so
  PASS  failed reload passes the firewall's message on
  PASS  missing firewall exits 1
  PASS  missing firewall named
  PASS  without fw4 it reports fw3

## openwrt-service-restart (sh)

  PASS  default action is restart
  PASS  init script got restart
  PASS  action reload
  PASS  action start
  PASS  action stop
  PASS  name '-x' refused (exit 2)
  PASS  name '.hidden' refused (exit 2)
  PASS  name '..' refused (exit 2)
  PASS  name '../network' refused (exit 2)
  PASS  name 'a/b' refused (exit 2)
  PASS  name 'a b' refused (exit 2)
  PASS  name 'dns*' refused (exit 2)
  PASS  name '$(id)' refused (exit 2)
  PASS  name 'x;id' refused (exit 2)
  PASS  name '' refused (exit 2)
  PASS  action 'enable' refused (exit 2)
  PASS  action 'disable' refused (exit 2)
  PASS  action 'status' refused (exit 2)
  PASS  action '' refused (exit 2)
  PASS  action 'restart;id' refused (exit 2)
  PASS  action '--force' refused (exit 2)
  PASS  no init script ran for any refused argument
  PASS  a third argument is refused
  PASS  unknown service exits 1
  PASS  unknown service named
  PASS  non-executable init script exits 1
  PASS  a name with . _ - passes the shape check (then not found)
  PASS  failing init script exits 1
  PASS  failure reported

## openwrt-log (sh)

  PASS  default 100 lines
  PASS  the tail is the newest line
  PASS  --lines 1000 gives 1000
  PASS  --lines 1 gives 1
  PASS  --lines '0' refused (exit 2)
  PASS  --lines '1001' refused (exit 2)
  PASS  --lines '-5' refused (exit 2)
  PASS  --lines 'abc' refused (exit 2)
  PASS  --lines '1e3' refused (exit 2)
  PASS  --lines ' 5' refused (exit 2)
  PASS  --lines '0100' refused (exit 2)
  PASS  --lines '99999' refused (exit 2)
  PASS  --lines without a value refused
  PASS  empty --grep refused
  PASS  --grep regex characters are literal (one line)
  PASS  --grep (^$) is literal
  PASS  --grep -v is a text, not an option
  PASS  --grep -v exits 0
  PASS  --grep then tail: last 3 matches
  PASS  no match: exit 0
  PASS  no match: no output
  PASS  --text is accepted and changes nothing
  PASS  --json: one object, grep text kept
  PASS  --json parses: three lines, newest last
  PASS  --json escapes quote and backslash (also in grep)
  PASS  --json, no match: an empty list, exit 0
  PASS  unknown option refused
  PASS  logread failure exits 1
  PASS  logread failure explained

## openwrt-clients (sh)

  PASS  no sources: exit 0
  PASS  no sources: empty list, all absent but neigh
  PASS  clients exit 0
  PASS  merged by MAC: lease + wifi + neigh
  PASS  lease hostname '*' left out; neigh adds the interface
  PASS  quote and backslash in a hostname survive JSON
  PASS  wifi-only client
  PASS  neigh-only client; FAILED entry without lladdr skipped
  PASS  five clients (and the sources line)
  PASS  a hostapd object that cannot answer marks wifi failed
  PASS  default lease file read when uci has none
  PASS  --text first line
  PASS  --text unknown fields are -
  PASS  default output is text (0.3.15): the same as --text
  PASS  default output: exit 0
  PASS  --json wins over the no-op --text
  PASS  --json wins in either order
  PASS  unknown option refused
  PASS  extra argument refused
  PASS  usage names --json
  PASS  lease file path taken from uci
  PASS  no lease file, no wifi, ip failing: still exit 0
  PASS  sources reported

## Usage refusals (busybox ash)

  PASS  openwrt-firewall-reload: no args exits 2
  PASS  openwrt-firewall-reload: no args prints usage on stderr
  PASS  openwrt-firewall-reload: unknown subcommand refused
  PASS  openwrt-clients: no args exits 2
  PASS  openwrt-clients: no args prints usage on stderr
  PASS  openwrt-clients: unknown subcommand refused
  PASS  openwrt-service-restart: no args exits 2
  PASS  openwrt-service-restart: no args prints usage on stderr
  PASS  openwrt-service-restart: unknown subcommand refused
  PASS  openwrt-log: no args exits 2
  PASS  openwrt-log: no args prints usage on stderr
  PASS  openwrt-log: unknown subcommand refused
  PASS  openwrt-network-show: no args exits 2
  PASS  openwrt-network-show: no args prints usage on stderr
  PASS  openwrt-network-show: unknown subcommand refused
  PASS  openwrt-network-add: no args exits 2
  PASS  openwrt-network-add: no args prints usage on stderr
  PASS  openwrt-network-add: unknown subcommand refused
  PASS  openwrt-network-remove: no args exits 2
  PASS  openwrt-network-remove: no args prints usage on stderr
  PASS  openwrt-network-remove: unknown subcommand refused
  PASS  openwrt-network-confirm: no args exits 2
  PASS  openwrt-network-confirm: no args prints usage on stderr
  PASS  openwrt-network-confirm: unknown subcommand refused
  PASS  openwrt-status: no args exits 2
  PASS  openwrt-status: no args prints usage on stderr
  PASS  openwrt-status: unknown subcommand refused
  PASS  openwrt-interfaces: no args exits 2
  PASS  openwrt-interfaces: no args prints usage on stderr
  PASS  openwrt-interfaces: unknown subcommand refused
  PASS  openwrt-routes: no args exits 2
  PASS  openwrt-routes: no args prints usage on stderr
  PASS  openwrt-routes: unknown subcommand refused
  PASS  openwrt-ipv6: no args exits 2
  PASS  openwrt-ipv6: no args prints usage on stderr
  PASS  openwrt-ipv6: unknown subcommand refused
  PASS  openwrt-firewall-show: no args exits 2
  PASS  openwrt-firewall-show: no args prints usage on stderr
  PASS  openwrt-firewall-show: unknown subcommand refused
  PASS  openwrt-dhcp-leases: no args exits 2
  PASS  openwrt-dhcp-leases: no args prints usage on stderr
  PASS  openwrt-dhcp-leases: unknown subcommand refused
  PASS  openwrt-dns: no args exits 2
  PASS  openwrt-dns: no args prints usage on stderr
  PASS  openwrt-dns: unknown subcommand refused
  PASS  openwrt-reach: no args exits 2
  PASS  openwrt-reach: no args prints usage on stderr
  PASS  openwrt-reach: unknown subcommand refused
  PASS  openwrt-capture: no args exits 2
  PASS  openwrt-capture: no args prints usage on stderr
  PASS  openwrt-capture: unknown subcommand refused
  PASS  openwrt-conntrack: no args exits 2
  PASS  openwrt-conntrack: no args prints usage on stderr
  PASS  openwrt-conntrack: unknown subcommand refused
  PASS  openwrt-kernel-log: no args exits 2
  PASS  openwrt-kernel-log: no args prints usage on stderr
  PASS  openwrt-kernel-log: unknown subcommand refused
  PASS  openwrt-vpn: no args exits 2
  PASS  openwrt-vpn: no args prints usage on stderr
  PASS  openwrt-vpn: unknown subcommand refused
  PASS  openwrt-wifi: no args exits 2
  PASS  openwrt-wifi: no args prints usage on stderr
  PASS  openwrt-wifi: unknown subcommand refused
  PASS  openwrt-packages: no args exits 2
  PASS  openwrt-packages: no args prints usage on stderr
  PASS  openwrt-packages: unknown subcommand refused

## openwrt-firewall-reload (busybox ash)

  PASS  reload exits 0
  PASS  reload names fw4
  PASS  init script called once with reload
  PASS  extra argument refused
  PASS  failed reload exits 1
  PASS  failed reload says so
  PASS  failed reload passes the firewall's message on
  PASS  missing firewall exits 1
  PASS  missing firewall named
  PASS  without fw4 it reports fw3

## openwrt-service-restart (busybox ash)

  PASS  default action is restart
  PASS  init script got restart
  PASS  action reload
  PASS  action start
  PASS  action stop
  PASS  name '-x' refused (exit 2)
  PASS  name '.hidden' refused (exit 2)
  PASS  name '..' refused (exit 2)
  PASS  name '../network' refused (exit 2)
  PASS  name 'a/b' refused (exit 2)
  PASS  name 'a b' refused (exit 2)
  PASS  name 'dns*' refused (exit 2)
  PASS  name '$(id)' refused (exit 2)
  PASS  name 'x;id' refused (exit 2)
  PASS  name '' refused (exit 2)
  PASS  action 'enable' refused (exit 2)
  PASS  action 'disable' refused (exit 2)
  PASS  action 'status' refused (exit 2)
  PASS  action '' refused (exit 2)
  PASS  action 'restart;id' refused (exit 2)
  PASS  action '--force' refused (exit 2)
  PASS  no init script ran for any refused argument
  PASS  a third argument is refused
  PASS  unknown service exits 1
  PASS  unknown service named
  PASS  non-executable init script exits 1
  PASS  a name with . _ - passes the shape check (then not found)
  PASS  failing init script exits 1
  PASS  failure reported

## openwrt-log (busybox ash)

  PASS  default 100 lines
  PASS  the tail is the newest line
  PASS  --lines 1000 gives 1000
  PASS  --lines 1 gives 1
  PASS  --lines '0' refused (exit 2)
  PASS  --lines '1001' refused (exit 2)
  PASS  --lines '-5' refused (exit 2)
  PASS  --lines 'abc' refused (exit 2)
  PASS  --lines '1e3' refused (exit 2)
  PASS  --lines ' 5' refused (exit 2)
  PASS  --lines '0100' refused (exit 2)
  PASS  --lines '99999' refused (exit 2)
  PASS  --lines without a value refused
  PASS  empty --grep refused
  PASS  --grep regex characters are literal (one line)
  PASS  --grep (^$) is literal
  PASS  --grep -v is a text, not an option
  PASS  --grep -v exits 0
  PASS  --grep then tail: last 3 matches
  PASS  no match: exit 0
  PASS  no match: no output
  PASS  --text is accepted and changes nothing
  PASS  --json: one object, grep text kept
  PASS  --json parses: three lines, newest last
  PASS  --json escapes quote and backslash (also in grep)
  PASS  --json, no match: an empty list, exit 0
  PASS  unknown option refused
  PASS  logread failure exits 1
  PASS  logread failure explained

## openwrt-clients (busybox ash)

  PASS  no sources: exit 0
  PASS  no sources: empty list, all absent but neigh
  PASS  clients exit 0
  PASS  merged by MAC: lease + wifi + neigh
  PASS  lease hostname '*' left out; neigh adds the interface
  PASS  quote and backslash in a hostname survive JSON
  PASS  wifi-only client
  PASS  neigh-only client; FAILED entry without lladdr skipped
  PASS  five clients (and the sources line)
  PASS  a hostapd object that cannot answer marks wifi failed
  PASS  default lease file read when uci has none
  PASS  --text first line
  PASS  --text unknown fields are -
  PASS  default output is text (0.3.15): the same as --text
  PASS  default output: exit 0
  PASS  --json wins over the no-op --text
  PASS  --json wins in either order
  PASS  unknown option refused
  PASS  extra argument refused
  PASS  usage names --json
  PASS  lease file path taken from uci
  PASS  no lease file, no wifi, ip failing: still exit 0
  PASS  sources reported

## openwrt-network-show (sh)

  PASS  show exits 0
  PASS  no secret value printed (WireGuard key)
  PASS  no secret value printed (PPPoE password)
  PASS  no secret value printed (preshared key)
  PASS  lan interface read
  PASS  a one-item list is a list; anonymous section named @device[0]
  PASS  wg0: list kept, private_key left out
  PASS  a quote in a value survives
  PASS  secrets named as left out (public_key is not one)
  PASS  firewall and dhcp read
  PASS  bridge ports, addresses, port_of
  PASS  VLAN device (from /proc/net/vlan/config), mac, mtu, state
  PASS  default routes, both families
  PASS  sources ok
  PASS  --text: uci-like option
  PASS  --text: list items
  PASS  --text: device line
  PASS  --text: VLAN line
  PASS  --text: route line
  PASS  --text: secret named
  PASS  --text: no secret value
  PASS  default output is text (0.3.15): the same as --text
  PASS  --json wins over the no-op --text
  PASS  unknown option refused
  PASS  a config uci cannot export: uci failed, the rest still shown
  PASS    and network still read

## openwrt-network-add: arguments (sh)

  PASS  add --name 1abc refused (exit 2)
  PASS  add --name Vlan refused (exit 2)
  PASS  add --name abcdefghijklm refused (exit 2)
  PASS  add --name a-b refused (exit 2)
  PASS  add --device -x refused (exit 2)
  PASS  add --device eth0.0 refused (exit 2)
  PASS  add --device eth0.4095 refused (exit 2)
  PASS  add --device eth0.1.2 refused (exit 2)
  PASS  add --device eth0. refused (exit 2)
  PASS  add --device a;b refused (exit 2)
  PASS  add --address 203.0.113.1 refused (exit 2)
  PASS  add --address 203.0.113.1/31 refused (exit 2)
  PASS  add --address 203.0.113.1/7 refused (exit 2)
  PASS  add --address 203.0.113.256/24 refused (exit 2)
  PASS  add --address 203.0.113.01/24 refused (exit 2)
  PASS  add --address 203.0.113/24 refused (exit 2)
  PASS  add --dhcp-start 0 refused (exit 2)
  PASS  add --dhcp-start x refused (exit 2)
  PASS  add --dhcp-leasetime 12x refused (exit 2)
  PASS  add --dhcp-leasetime 0h refused (exit 2)
  PASS  add --zone abcdefghijkl refused (exit 2)
  PASS  add --input allow refused (exit 2)
  PASS  add --forward wan,wan refused (exit 2)
  PASS  add --forward wan, refused (exit 2)
  PASS  add --forward vlan201 refused (exit 2)
  PASS  add --window 9 refused (exit 2)
  PASS  add --window 601 refused (exit 2)
  PASS  add --window 060 refused (exit 2)
  PASS  add --bogus x refused (exit 2)
  PASS  neither --dhcp-* nor --no-dhcp refused
  PASS  --no-dhcp with --dhcp-* refused
  PASS  a 12-character name needs --zone
  PASS  --forward twice refused
  PASS  no ubus call for any usage error

## openwrt-network-add: preview and refusals (sh)

  PASS  preview exits 10
  PASS  preview heading
  PASS  preview: interface
  PASS  preview: marker
  PASS  preview: DHCP
  PASS  preview: zone lists the network
  PASS  preview: zone input reject by default
  PASS  preview: forwarding to wan
  PASS  preview: DNS rule (input is not accept)
  PASS  preview: DHCP rule
  PASS  preview: no forwarding into the new zone
  PASS  preview made no ubus call at all
  PASS  preview wrote no state
  PASS  --no-dhcp --input accept preview exits 10
  PASS  --no-dhcp: ignore 1
  PASS  --input accept: no DNS/DHCP rules
  PASS  --zone names the zone
  PASS  no --forward: no forwarding
  PASS  --input drop: DNS rule, no DHCP rule
  PASS  --input drop --no-dhcp: no DHCP rule
  PASS  device of mgmt (eth1): refused (exit 3)
  PASS  device of mgmt (eth1): reason given
  PASS  a bridge port (eth0): refused (exit 3)
  PASS  a bridge port (eth0): reason given
  PASS  a bridge (br-lan): refused (exit 3)
  PASS  a bridge (br-lan): reason given
  PASS  a live VLAN (eth2.300): refused (exit 3)
  PASS  a live VLAN (eth2.300): reason given
  PASS  a missing NIC: refused (exit 3)
  PASS  a missing NIC: reason given
  PASS  overlap with mgmt (CIDR ipaddr): refused (exit 3)
  PASS  overlap with mgmt (CIDR ipaddr): reason given
  PASS  overlap with lan (ipaddr + netmask): refused (exit 3)
  PASS  overlap with lan (ipaddr + netmask): reason given
  PASS  a supernet of lan: refused (exit 3)
  PASS  a supernet of lan: reason given
  PASS  overlap with a live address only (pppoe): refused (exit 3)
  PASS  overlap with a live address only (pppoe): reason given
  PASS  an existing network name: refused (exit 3)
  PASS  an existing network name: reason given
  PASS  an existing zone: refused (exit 3)
  PASS  an existing zone: reason given
  PASS  a missing forward zone: refused (exit 3)
  PASS  a missing forward zone: reason given
  PASS  the network address: refused (exit 3)
  PASS  the network address: reason given
  PASS  the broadcast address: refused (exit 3)
  PASS  the broadcast address: reason given
  PASS  a DHCP range past the subnet: refused (exit 3)
  PASS  a DHCP range past the subnet: reason given
  PASS  a DHCP range over the router: refused (exit 3)
  PASS  a DHCP range over the router: reason given
  PASS  the largest DHCP range that fits (.100-.126 of /25) passes
  PASS  several reasons at once: refused (exit 3)
  PASS  several reasons at once: reason given
  PASS    all of them listed
  PASS  no change staged for any refusal
  PASS  no apply for any refusal

## openwrt-network-add: apply (sh)

  PASS  add exits 0
  PASS  add heading
  PASS  the applied changes are the preview's, line for line
  PASS  one staged ubus change per printed uci change
  PASS  call order: pending probe, session create, grant, stage..., apply, destroy
  PASS  apply with rollback and the window
  PASS  the session may write only network, dhcp, firewall
  PASS  a list option is staged as an array
  PASS  state file
  PASS  logged
  PASS  a second add while ours is pending: refused
  PASS    naming ours
  PASS  another tool's pending apply (no state of ours): refused
  PASS    saying so
  PASS  a preview is not blocked by a pending apply
  PASS  a staging failure: exit 1
  PASS    says nothing changed
  PASS    no apply
  PASS    the session (and its staged changes) destroyed
  PASS    no state left
  PASS  an apply failure: exit 1
  PASS    says nothing changed
  PASS    a rollback with our session is tried (in case rpcd applied after all)
  PASS    no state left
  PASS  no session: exit 1
  PASS  rpcd not answering: exit 1
  PASS    says so
  PASS    nothing staged

## openwrt-network-confirm (sh)

  PASS  status, idle
  PASS  confirm with nothing pending: exit 1
  PASS  confirm 'confirm' refused (exit 2)
  PASS  confirm 'rollback' refused (exit 2)
  PASS  confirm 'status x' refused (exit 2)
  PASS  confirm 'confirm Vlan' refused (exit 2)
  PASS  confirm 'confirm a b' refused (exit 2)
  PASS  confirm 'keep vlan201' refused (exit 2)
  PASS  status, ours pending
  PASS  confirm for another name: exit 3
  PASS    and the pending apply is untouched
  PASS  confirm: exit 0
  PASS  confirm: says so, then the firewall
  PASS  confirm cleared rpcd and our state
  PASS  rollback: exit 0
  PASS  rollback: says so
  PASS  rollback went to rpcd
  PASS  status after the window: rolled back
  PASS  a late confirm: exit 1
  PASS    ROLLED BACK, too late
  PASS  rpcd lost it, change in place: exit 0
  PASS    says KEPT
  PASS    and logs it
  PASS  status, another tool's apply
  PASS  rollback leaves another tool's apply alone (exit 3)
  PASS    untouched

## openwrt-network-remove (sh)

  PASS  remove preview exits 10
  PASS  remove preview: exactly our sections, rules and forwardings first
  PASS  remove preview made no ubus call
  PASS  a network made by hand: refused
  PASS    saying why
  PASS  even a preview of removing mgmt: refused
  PASS  no such network: refused
  PASS  remove --window 5: usage
  PASS  a hand-made forwarding into the zone: refused
  PASS    naming it
  PASS  a dhcp.vlan201 without the marker: refused
  PASS    saying so
  PASS  remove exits 0
  PASS  remove heading
  PASS  five deletes staged
  PASS  the look-alike ce_vlan2_fwd_wan is not touched
  PASS  state: op remove

## fw4 chains left behind: confirm deletes them, the shows report them (sh)

  PASS  network-show names the stale chains
  PASS    nft ok in sources
  PASS  network-show --json: stale_chains
  PASS  network-show: nft refused (no CAP_NET_ADMIN): failed, the rest shown
  PASS  network-show: no fw4 table: notloaded
  PASS  firewall-show names the stale chains
  PASS    and counts them
  PASS  firewall-show --json: stale_chains
  PASS  confirm: exit 0
  PASS  confirm: the result line, then the firewall line
  PASS    fw4 reloaded once, after the confirm
  PASS    exactly the stale chains deleted
  PASS    nothing else deleted
  PASS    helper_lan kept
  PASS    logged
  PASS  rollback: exit 0
  PASS  rollback: a chain nft would not delete is named
  PASS  late confirm: exit 1, rolled back, firewall tidied
  PASS  fw4 reload fails: still confirmed, exit 0
  PASS    says the chains were not checked
  PASS    no chain deleted
  PASS  fw3: the one result line only
  PASS  nothing pending: no fw4 reload
  PASS  confirm for another name (refused): no fw4 reload
  PASS  status: no fw4 reload

## openwrt-network-show (busybox ash)

  PASS  show exits 0
  PASS  no secret value printed (WireGuard key)
  PASS  no secret value printed (PPPoE password)
  PASS  no secret value printed (preshared key)
  PASS  lan interface read
  PASS  a one-item list is a list; anonymous section named @device[0]
  PASS  wg0: list kept, private_key left out
  PASS  a quote in a value survives
  PASS  secrets named as left out (public_key is not one)
  PASS  firewall and dhcp read
  PASS  bridge ports, addresses, port_of
  PASS  VLAN device (from /proc/net/vlan/config), mac, mtu, state
  PASS  default routes, both families
  PASS  sources ok
  PASS  --text: uci-like option
  PASS  --text: list items
  PASS  --text: device line
  PASS  --text: VLAN line
  PASS  --text: route line
  PASS  --text: secret named
  PASS  --text: no secret value
  PASS  default output is text (0.3.15): the same as --text
  PASS  --json wins over the no-op --text
  PASS  unknown option refused
  PASS  a config uci cannot export: uci failed, the rest still shown
  PASS    and network still read

## openwrt-network-add: arguments (busybox ash)

  PASS  add --name 1abc refused (exit 2)
  PASS  add --name Vlan refused (exit 2)
  PASS  add --name abcdefghijklm refused (exit 2)
  PASS  add --name a-b refused (exit 2)
  PASS  add --device -x refused (exit 2)
  PASS  add --device eth0.0 refused (exit 2)
  PASS  add --device eth0.4095 refused (exit 2)
  PASS  add --device eth0.1.2 refused (exit 2)
  PASS  add --device eth0. refused (exit 2)
  PASS  add --device a;b refused (exit 2)
  PASS  add --address 203.0.113.1 refused (exit 2)
  PASS  add --address 203.0.113.1/31 refused (exit 2)
  PASS  add --address 203.0.113.1/7 refused (exit 2)
  PASS  add --address 203.0.113.256/24 refused (exit 2)
  PASS  add --address 203.0.113.01/24 refused (exit 2)
  PASS  add --address 203.0.113/24 refused (exit 2)
  PASS  add --dhcp-start 0 refused (exit 2)
  PASS  add --dhcp-start x refused (exit 2)
  PASS  add --dhcp-leasetime 12x refused (exit 2)
  PASS  add --dhcp-leasetime 0h refused (exit 2)
  PASS  add --zone abcdefghijkl refused (exit 2)
  PASS  add --input allow refused (exit 2)
  PASS  add --forward wan,wan refused (exit 2)
  PASS  add --forward wan, refused (exit 2)
  PASS  add --forward vlan201 refused (exit 2)
  PASS  add --window 9 refused (exit 2)
  PASS  add --window 601 refused (exit 2)
  PASS  add --window 060 refused (exit 2)
  PASS  add --bogus x refused (exit 2)
  PASS  neither --dhcp-* nor --no-dhcp refused
  PASS  --no-dhcp with --dhcp-* refused
  PASS  a 12-character name needs --zone
  PASS  --forward twice refused
  PASS  no ubus call for any usage error

## openwrt-network-add: preview and refusals (busybox ash)

  PASS  preview exits 10
  PASS  preview heading
  PASS  preview: interface
  PASS  preview: marker
  PASS  preview: DHCP
  PASS  preview: zone lists the network
  PASS  preview: zone input reject by default
  PASS  preview: forwarding to wan
  PASS  preview: DNS rule (input is not accept)
  PASS  preview: DHCP rule
  PASS  preview: no forwarding into the new zone
  PASS  preview made no ubus call at all
  PASS  preview wrote no state
  PASS  --no-dhcp --input accept preview exits 10
  PASS  --no-dhcp: ignore 1
  PASS  --input accept: no DNS/DHCP rules
  PASS  --zone names the zone
  PASS  no --forward: no forwarding
  PASS  --input drop: DNS rule, no DHCP rule
  PASS  --input drop --no-dhcp: no DHCP rule
  PASS  device of mgmt (eth1): refused (exit 3)
  PASS  device of mgmt (eth1): reason given
  PASS  a bridge port (eth0): refused (exit 3)
  PASS  a bridge port (eth0): reason given
  PASS  a bridge (br-lan): refused (exit 3)
  PASS  a bridge (br-lan): reason given
  PASS  a live VLAN (eth2.300): refused (exit 3)
  PASS  a live VLAN (eth2.300): reason given
  PASS  a missing NIC: refused (exit 3)
  PASS  a missing NIC: reason given
  PASS  overlap with mgmt (CIDR ipaddr): refused (exit 3)
  PASS  overlap with mgmt (CIDR ipaddr): reason given
  PASS  overlap with lan (ipaddr + netmask): refused (exit 3)
  PASS  overlap with lan (ipaddr + netmask): reason given
  PASS  a supernet of lan: refused (exit 3)
  PASS  a supernet of lan: reason given
  PASS  overlap with a live address only (pppoe): refused (exit 3)
  PASS  overlap with a live address only (pppoe): reason given
  PASS  an existing network name: refused (exit 3)
  PASS  an existing network name: reason given
  PASS  an existing zone: refused (exit 3)
  PASS  an existing zone: reason given
  PASS  a missing forward zone: refused (exit 3)
  PASS  a missing forward zone: reason given
  PASS  the network address: refused (exit 3)
  PASS  the network address: reason given
  PASS  the broadcast address: refused (exit 3)
  PASS  the broadcast address: reason given
  PASS  a DHCP range past the subnet: refused (exit 3)
  PASS  a DHCP range past the subnet: reason given
  PASS  a DHCP range over the router: refused (exit 3)
  PASS  a DHCP range over the router: reason given
  PASS  the largest DHCP range that fits (.100-.126 of /25) passes
  PASS  several reasons at once: refused (exit 3)
  PASS  several reasons at once: reason given
  PASS    all of them listed
  PASS  no change staged for any refusal
  PASS  no apply for any refusal

## openwrt-network-add: apply (busybox ash)

  PASS  add exits 0
  PASS  add heading
  PASS  the applied changes are the preview's, line for line
  PASS  one staged ubus change per printed uci change
  PASS  call order: pending probe, session create, grant, stage..., apply, destroy
  PASS  apply with rollback and the window
  PASS  the session may write only network, dhcp, firewall
  PASS  a list option is staged as an array
  PASS  state file
  PASS  logged
  PASS  a second add while ours is pending: refused
  PASS    naming ours
  PASS  another tool's pending apply (no state of ours): refused
  PASS    saying so
  PASS  a preview is not blocked by a pending apply
  PASS  a staging failure: exit 1
  PASS    says nothing changed
  PASS    no apply
  PASS    the session (and its staged changes) destroyed
  PASS    no state left
  PASS  an apply failure: exit 1
  PASS    says nothing changed
  PASS    a rollback with our session is tried (in case rpcd applied after all)
  PASS    no state left
  PASS  no session: exit 1
  PASS  rpcd not answering: exit 1
  PASS    says so
  PASS    nothing staged

## openwrt-network-confirm (busybox ash)

  PASS  status, idle
  PASS  confirm with nothing pending: exit 1
  PASS  confirm 'confirm' refused (exit 2)
  PASS  confirm 'rollback' refused (exit 2)
  PASS  confirm 'status x' refused (exit 2)
  PASS  confirm 'confirm Vlan' refused (exit 2)
  PASS  confirm 'confirm a b' refused (exit 2)
  PASS  confirm 'keep vlan201' refused (exit 2)
  PASS  status, ours pending
  PASS  confirm for another name: exit 3
  PASS    and the pending apply is untouched
  PASS  confirm: exit 0
  PASS  confirm: says so, then the firewall
  PASS  confirm cleared rpcd and our state
  PASS  rollback: exit 0
  PASS  rollback: says so
  PASS  rollback went to rpcd
  PASS  status after the window: rolled back
  PASS  a late confirm: exit 1
  PASS    ROLLED BACK, too late
  PASS  rpcd lost it, change in place: exit 0
  PASS    says KEPT
  PASS    and logs it
  PASS  status, another tool's apply
  PASS  rollback leaves another tool's apply alone (exit 3)
  PASS    untouched

## openwrt-network-remove (busybox ash)

  PASS  remove preview exits 10
  PASS  remove preview: exactly our sections, rules and forwardings first
  PASS  remove preview made no ubus call
  PASS  a network made by hand: refused
  PASS    saying why
  PASS  even a preview of removing mgmt: refused
  PASS  no such network: refused
  PASS  remove --window 5: usage
  PASS  a hand-made forwarding into the zone: refused
  PASS    naming it
  PASS  a dhcp.vlan201 without the marker: refused
  PASS    saying so
  PASS  remove exits 0
  PASS  remove heading
  PASS  five deletes staged
  PASS  the look-alike ce_vlan2_fwd_wan is not touched
  PASS  state: op remove

## fw4 chains left behind: confirm deletes them, the shows report them (busybox ash)

  PASS  network-show names the stale chains
  PASS    nft ok in sources
  PASS  network-show --json: stale_chains
  PASS  network-show: nft refused (no CAP_NET_ADMIN): failed, the rest shown
  PASS  network-show: no fw4 table: notloaded
  PASS  firewall-show names the stale chains
  PASS    and counts them
  PASS  firewall-show --json: stale_chains
  PASS  confirm: exit 0
  PASS  confirm: the result line, then the firewall line
  PASS    fw4 reloaded once, after the confirm
  PASS    exactly the stale chains deleted
  PASS    nothing else deleted
  PASS    helper_lan kept
  PASS    logged
  PASS  rollback: exit 0
  PASS  rollback: a chain nft would not delete is named
  PASS  late confirm: exit 1, rolled back, firewall tidied
  PASS  fw4 reload fails: still confirmed, exit 0
  PASS    says the chains were not checked
  PASS    no chain deleted
  PASS  fw3: the one result line only
  PASS  nothing pending: no fw4 reload
  PASS  confirm for another name (refused): no fw4 reload
  PASS  status: no fw4 reload

## openwrt-network-add and -remove: checks that cannot run

  PASS  add: failing checks exit 1
  PASS  add: says so
  PASS  add: nothing staged or applied
  PASS  remove: failing checks exit 1
  PASS  remove: says so
  PASS  remove: nothing staged or applied

## openwrt-status (sh)

  PASS  status exits 0
  PASS  status: release and target
  PASS  status: board from procd (ubus system board)
  PASS  status: uptime
  PASS  status: load
  PASS  status: memory
  PASS  status: zone
  PASS  status: NTP
  PASS  status: storage lines
  PASS  status: result line last
  PASS  status --json
  PASS  status: without procd's board, /tmp/sysinfo and /proc
  PASS  status: no ntpd, no stratum yet
  PASS  status: extra argument refused

## openwrt-interfaces (sh)

  PASS  interfaces exits 0
  PASS  interfaces: lan
  PASS  interfaces: wan with gateway, DNS and the lease
  PASS  interfaces: wan6 with its delegated prefix
  PASS  interfaces: a down interface
  PASS  interfaces: device with speed, duplex and errors
  PASS  interfaces: no link, no speed
  PASS  interfaces: bridge port
  PASS  interfaces: secret data named
  PASS  interfaces: secret data not printed
  PASS  interfaces: result line
  PASS  interfaces --json: no secret
  PASS  interfaces --json
  PASS  interfaces: netifd not answering: still exit 0
  PASS  interfaces: netifd failure reported

## openwrt-routes (sh)

  PASS  routes exits 0
  PASS  routes: default route
  PASS  routes: route type kept
  PASS  routes: IPv6
  PASS  routes: result line
  PASS  routes --json
  PASS  --table all asks ip for all tables (no stub answer: empty)
  PASS  --table all reached ip
  PASS  routes --table 'a;b' refused
  PASS  routes --table 'Main' refused
  PASS  routes --table '' refused
  PASS  routes --table '../x' refused
  PASS  neighbours takes no --table
  PASS  neighbours: reachable
  PASS  neighbours: failed, no MAC
  PASS  neighbours: IPv6 router
  PASS  neighbours: result line
  PASS  neighbours --json
  PASS  routes: ip failing exits 1

## openwrt-ipv6 (sh)

  PASS  ipv6 exits 0
  PASS  ipv6: ULA prefix
  PASS  ipv6: outer address and delegated prefix
  PASS  ipv6: the prefix handed to lan
  PASS  ipv6: ip6assign
  PASS  ipv6: RA and DHCPv6 settings
  PASS  ipv6: odhcpd
  PASS  ipv6: default route
  PASS  ipv6: result line
  PASS  ipv6 --json

## openwrt-firewall-show (sh)

  PASS  firewall-show exits 0
  PASS  firewall-show: lan configured and applied
  PASS  firewall-show: wan applied: devices, policies, masquerade
  PASS  firewall-show: a zone fw4 did not load
  PASS  firewall-show: forwarding
  PASS  firewall-show: port forward
  PASS  firewall-show: rule counter
  PASS  firewall-show: redirect counter
  PASS  firewall-show: result line
  PASS  firewall-show: nft asked for the fw4 table only
  PASS  firewall-show --json
  PASS  firewall-show: fw4 table not loaded: reported, exit 0
  PASS  firewall-show: nft refused (not root): configuration only
  PASS  firewall-show: no nft: absent with its package
  PASS  firewall-show: fw3 is configuration only

## openwrt-dhcp-leases (sh)

  PASS  dhcp-leases exits 0
  PASS  dhcp-leases: lan pool with its range
  PASS  dhcp-leases: a /16 pool
  PASS  dhcp-leases: a pool with ignore
  PASS  dhcp-leases: a lease with time left
  PASS  dhcp-leases: an infinite lease, hostname * unknown
  PASS  dhcp-leases: expired, in the /16
  PASS  dhcp-leases: an address in no pool
  PASS  dhcp-leases: DHCPv6 lease, network by device
  PASS  dhcp-leases: result line
  PASS  dhcp-leases --network: its pool
  PASS  dhcp-leases --network: no other pool
  PASS  dhcp-leases --network: no other network's lease
  PASS  dhcp-leases --network: result line
  PASS  dhcp-leases --network unknown: exit 4
  PASS  dhcp-leases --network 'a;b' refused
  PASS  dhcp-leases --json
  PASS  dhcp-leases: no lease file, no odhcpd: exit 0
  PASS  dhcp-leases: sources reported

## openwrt-dns (sh)

  PASS  resolve exits 0
  PASS  resolve: the addresses, then the result
  PASS  resolve: the router's own resolver (no server argument)
  PASS  resolve --type aaaa asks for AAAA
  PASS  resolve --json
  PASS  resolve: a CNAME
  PASS  resolve: NXDOMAIN is not found (exit 4)
  PASS  resolve: no server is failed (exit 1)
  PASS  resolve name 'a;b' refused
  PASS  resolve name '-x' refused
  PASS  resolve name 'a b' refused
  PASS  resolve name '$(id)' refused
  PASS  resolve name '.lan' refused
  PASS  resolve name 'a..b' refused
  PASS  resolve name 'xxxxxxxxxxxxxxxxxxxx' refused
  PASS  resolve --type mx refused
  PASS  show takes no --type
  PASS  no nslookup ran for any refused argument
  PASS  show exits 0
  PASS  show: a uci upstream
  PASS  show: upstream from the resolv file, by interface
  PASS  show: dnsmasq settings
  PASS  show: domain record
  PASS  show: host record
  PASS  show: cname
  PASS  show: address entry
  PASS  show: /etc/hosts, tab or space, comment dropped
  PASS  show: result line
  PASS  show --json

## openwrt-reach (sh)

  PASS  ping exits 0
  PASS  ping: bounded count, wait and deadline
  PASS  ping: result line
  PASS  ping --from a logical interface: its device
  PASS  ping --json
  PASS  ping --from a device; IPv6 host
  PASS  ping --from an unknown interface: exit 4
  PASS  ping: no reply exits 1
  PASS  reach ping 192.0.2.1 --count 0 refused (exit 2)
  PASS  reach ping 192.0.2.1 --count 11 refused (exit 2)
  PASS  reach ping 192.0.2.1 --family 5 refused (exit 2)
  PASS  reach ping 192.0.2.1 --hops 3 refused (exit 2)
  PASS  reach ping a;b refused (exit 2)
  PASS  reach ping 192.0.2.1 --from ../x refused (exit 2)
  PASS  reach ping 192.0.2.1 --from -x refused (exit 2)
  PASS  reach trace 192.0.2.1 --hops 31 refused (exit 2)
  PASS  reach trace 192.0.2.1 --count 3 refused (exit 2)
  PASS  reach tcp 192.0.2.1 refused (exit 2)
  PASS  reach tcp 192.0.2.1 0 refused (exit 2)
  PASS  reach tcp 192.0.2.1 65536 refused (exit 2)
  PASS  reach tcp 192.0.2.1 22 --timeout 16 refused (exit 2)
  PASS  reach tcp 192.0.2.1 22 --from lan refused (exit 2)
  PASS  reach nmap 192.0.2.1 refused (exit 2)
  PASS  no tool ran for any refused argument
  PASS  trace exits 0 when it reaches HOST
  PASS  trace: bounded, numeric, from the device
  PASS  trace: a silent hop
  PASS  trace: result line
  PASS  trace --json
  PASS  trace: not reached exits 1
  PASS  tcp: refused exits 1
  PASS  tcp: refused named
  PASS  tcp: connected (nc ended cleanly)
  PASS  tcp: no answer within the timeout exits 1

## openwrt-capture (sh)

  PASS  capture exits 0
  PASS  capture: the filter built from the fixed words; device from netifd
  PASS  capture: packet lines
  PASS  capture: result line
  PASS  capture: tcp port filter on a device
  PASS  capture --json: count reached
  PASS  capture: stopped at the time limit
  PASS  capture --host 192.0.2.1 refused (exit 2)
  PASS  capture --interface eth1 --proto icmp --port 22 refused (exit 2)
  PASS  capture --interface eth1 --family 4 --proto icmp6 refused (exit 2)
  PASS  capture --interface eth1 --family 6 --proto arp refused (exit 2)
  PASS  capture --interface eth1 --host example.com refused (exit 2)
  PASS  capture --interface eth1 --host 192.0.2.1 --family 6 refused (exit 2)
  PASS  capture --interface eth1 --count 1001 refused (exit 2)
  PASS  capture --interface eth1 --count 0 refused (exit 2)
  PASS  capture --interface eth1 --seconds 61 refused (exit 2)
  PASS  capture --interface eth1 --proto ip refused (exit 2)
  PASS  capture --interface eth1 --filter tcp refused (exit 2)
  PASS  capture --interface eth1 --port 1;id refused (exit 2)
  PASS  capture --interface eth1 --port 0 refused (exit 2)
  PASS  capture --interface a/b refused (exit 2)
  PASS  capture: a raw expression in --host refused
  PASS  no tcpdump ran for any refused argument
  PASS  capture: unknown interface exits 4
  PASS  capture: tcpdump failing exits 1
  PASS  capture: its message passed on
  PASS  capture: no tcpdump: absent with its package, exit 0
  PASS  capture --json: absent

## openwrt-conntrack (sh)

  PASS  conntrack count
  PASS  conntrack count --json
  PASS  conntrack host: its entries
  PASS  conntrack host: result line
  PASS  conntrack host: the reply side counts too; --limit lists fewer
  PASS  conntrack host: IPv6 in short form matches the kernel's full form
  PASS  conntrack top
  PASS  conntrack top --json --limit 1
  PASS  conntrack host example.com refused (exit 2)
  PASS  conntrack host 192.0.2.300 refused (exit 2)
  PASS  conntrack host refused (exit 2)
  PASS  conntrack host 192.0.2.1 --limit 501 refused (exit 2)
  PASS  conntrack top --limit 101 refused (exit 2)
  PASS  conntrack count --limit 5 refused (exit 2)
  PASS  conntrack flush 192.0.2.1 refused (exit 2)
  PASS  conntrack: no table: absent with its package, exit 0

## openwrt-kernel-log (sh)

  PASS  kernel-log: default 100 lines, newest last
  PASS  kernel-log --grep is literal
  PASS  kernel-log --json
  PASS  kernel-log --lines 0 refused (exit 2)
  PASS  kernel-log --lines 1001 refused (exit 2)
  PASS  kernel-log --lines x refused (exit 2)
  PASS  kernel-log --grep refused (exit 2)
  PASS  kernel-log --since 1h refused (exit 2)
  PASS  kernel-log: dmesg failing exits 1
  PASS  kernel-log: its message passed on

## openwrt-vpn (sh)

  PASS  vpn exits 0
  PASS  vpn: no secret printed
  PASS  vpn: interface
  PASS  vpn: a configured peer, joined with the live one
  PASS  vpn: its traffic and keepalive
  PASS  vpn: a live peer not in the config
  PASS  vpn: the secrets named
  PASS  vpn: result line
  PASS  vpn --json: no secret
  PASS  vpn --json
  PASS  vpn: unknown interface exits 4
  PASS  vpn: bad interface name refused
  PASS  vpn: no wg: config only, absent with its package
  PASS  vpn: no wg: the configured peer still listed
  PASS  vpn: no wg: no secret

## openwrt-wifi (sh)

  PASS  wifi exits 0
  PASS  wifi: no key printed
  PASS  wifi: radio
  PASS  wifi: access point
  PASS  wifi: a client without carrier
  PASS  wifi: the keys named
  PASS  wifi: result line
  PASS  wifi --json: no key
  PASS  wifi --json
  PASS  wifi: no iwinfo: absent with its package
  PASS  wifi: a router without Wi-Fi

## openwrt-packages (sh)

  PASS  packages installed
  PASS  packages installed --json
  PASS  packages upgradable without lists: unknown, never none
  PASS    and opkg list-upgradable not run
  PASS  packages upgradable with lists
  PASS  packages: lists_dir from /etc/opkg.conf
  PASS  packages: opkg failing exits 1
  PASS  packages: unknown subcommand refused

## openwrt-status (busybox ash)

  PASS  status exits 0
  PASS  status: release and target
  PASS  status: board from procd (ubus system board)
  PASS  status: uptime
  PASS  status: load
  PASS  status: memory
  PASS  status: zone
  PASS  status: NTP
  PASS  status: storage lines
  PASS  status: result line last
  PASS  status --json
  PASS  status: without procd's board, /tmp/sysinfo and /proc
  PASS  status: no ntpd, no stratum yet
  PASS  status: extra argument refused

## openwrt-interfaces (busybox ash)

  PASS  interfaces exits 0
  PASS  interfaces: lan
  PASS  interfaces: wan with gateway, DNS and the lease
  PASS  interfaces: wan6 with its delegated prefix
  PASS  interfaces: a down interface
  PASS  interfaces: device with speed, duplex and errors
  PASS  interfaces: no link, no speed
  PASS  interfaces: bridge port
  PASS  interfaces: secret data named
  PASS  interfaces: secret data not printed
  PASS  interfaces: result line
  PASS  interfaces --json: no secret
  PASS  interfaces --json
  PASS  interfaces: netifd not answering: still exit 0
  PASS  interfaces: netifd failure reported

## openwrt-routes (busybox ash)

  PASS  routes exits 0
  PASS  routes: default route
  PASS  routes: route type kept
  PASS  routes: IPv6
  PASS  routes: result line
  PASS  routes --json
  PASS  --table all asks ip for all tables (no stub answer: empty)
  PASS  --table all reached ip
  PASS  routes --table 'a;b' refused
  PASS  routes --table 'Main' refused
  PASS  routes --table '' refused
  PASS  routes --table '../x' refused
  PASS  neighbours takes no --table
  PASS  neighbours: reachable
  PASS  neighbours: failed, no MAC
  PASS  neighbours: IPv6 router
  PASS  neighbours: result line
  PASS  neighbours --json
  PASS  routes: ip failing exits 1

## openwrt-ipv6 (busybox ash)

  PASS  ipv6 exits 0
  PASS  ipv6: ULA prefix
  PASS  ipv6: outer address and delegated prefix
  PASS  ipv6: the prefix handed to lan
  PASS  ipv6: ip6assign
  PASS  ipv6: RA and DHCPv6 settings
  PASS  ipv6: odhcpd
  PASS  ipv6: default route
  PASS  ipv6: result line
  PASS  ipv6 --json

## openwrt-firewall-show (busybox ash)

  PASS  firewall-show exits 0
  PASS  firewall-show: lan configured and applied
  PASS  firewall-show: wan applied: devices, policies, masquerade
  PASS  firewall-show: a zone fw4 did not load
  PASS  firewall-show: forwarding
  PASS  firewall-show: port forward
  PASS  firewall-show: rule counter
  PASS  firewall-show: redirect counter
  PASS  firewall-show: result line
  PASS  firewall-show: nft asked for the fw4 table only
  PASS  firewall-show --json
  PASS  firewall-show: fw4 table not loaded: reported, exit 0
  PASS  firewall-show: nft refused (not root): configuration only
  PASS  firewall-show: no nft: absent with its package
  PASS  firewall-show: fw3 is configuration only

## openwrt-dhcp-leases (busybox ash)

  PASS  dhcp-leases exits 0
  PASS  dhcp-leases: lan pool with its range
  PASS  dhcp-leases: a /16 pool
  PASS  dhcp-leases: a pool with ignore
  PASS  dhcp-leases: a lease with time left
  PASS  dhcp-leases: an infinite lease, hostname * unknown
  PASS  dhcp-leases: expired, in the /16
  PASS  dhcp-leases: an address in no pool
  PASS  dhcp-leases: DHCPv6 lease, network by device
  PASS  dhcp-leases: result line
  PASS  dhcp-leases --network: its pool
  PASS  dhcp-leases --network: no other pool
  PASS  dhcp-leases --network: no other network's lease
  PASS  dhcp-leases --network: result line
  PASS  dhcp-leases --network unknown: exit 4
  PASS  dhcp-leases --network 'a;b' refused
  PASS  dhcp-leases --json
  PASS  dhcp-leases: no lease file, no odhcpd: exit 0
  PASS  dhcp-leases: sources reported

## openwrt-dns (busybox ash)

  PASS  resolve exits 0
  PASS  resolve: the addresses, then the result
  PASS  resolve: the router's own resolver (no server argument)
  PASS  resolve --type aaaa asks for AAAA
  PASS  resolve --json
  PASS  resolve: a CNAME
  PASS  resolve: NXDOMAIN is not found (exit 4)
  PASS  resolve: no server is failed (exit 1)
  PASS  resolve name 'a;b' refused
  PASS  resolve name '-x' refused
  PASS  resolve name 'a b' refused
  PASS  resolve name '$(id)' refused
  PASS  resolve name '.lan' refused
  PASS  resolve name 'a..b' refused
  PASS  resolve name 'xxxxxxxxxxxxxxxxxxxx' refused
  PASS  resolve --type mx refused
  PASS  show takes no --type
  PASS  no nslookup ran for any refused argument
  PASS  show exits 0
  PASS  show: a uci upstream
  PASS  show: upstream from the resolv file, by interface
  PASS  show: dnsmasq settings
  PASS  show: domain record
  PASS  show: host record
  PASS  show: cname
  PASS  show: address entry
  PASS  show: /etc/hosts, tab or space, comment dropped
  PASS  show: result line
  PASS  show --json

## openwrt-reach (busybox ash)

  PASS  ping exits 0
  PASS  ping: bounded count, wait and deadline
  PASS  ping: result line
  PASS  ping --from a logical interface: its device
  PASS  ping --json
  PASS  ping --from a device; IPv6 host
  PASS  ping --from an unknown interface: exit 4
  PASS  ping: no reply exits 1
  PASS  reach ping 192.0.2.1 --count 0 refused (exit 2)
  PASS  reach ping 192.0.2.1 --count 11 refused (exit 2)
  PASS  reach ping 192.0.2.1 --family 5 refused (exit 2)
  PASS  reach ping 192.0.2.1 --hops 3 refused (exit 2)
  PASS  reach ping a;b refused (exit 2)
  PASS  reach ping 192.0.2.1 --from ../x refused (exit 2)
  PASS  reach ping 192.0.2.1 --from -x refused (exit 2)
  PASS  reach trace 192.0.2.1 --hops 31 refused (exit 2)
  PASS  reach trace 192.0.2.1 --count 3 refused (exit 2)
  PASS  reach tcp 192.0.2.1 refused (exit 2)
  PASS  reach tcp 192.0.2.1 0 refused (exit 2)
  PASS  reach tcp 192.0.2.1 65536 refused (exit 2)
  PASS  reach tcp 192.0.2.1 22 --timeout 16 refused (exit 2)
  PASS  reach tcp 192.0.2.1 22 --from lan refused (exit 2)
  PASS  reach nmap 192.0.2.1 refused (exit 2)
  PASS  no tool ran for any refused argument
  PASS  trace exits 0 when it reaches HOST
  PASS  trace: bounded, numeric, from the device
  PASS  trace: a silent hop
  PASS  trace: result line
  PASS  trace --json
  PASS  trace: not reached exits 1
  PASS  tcp: refused exits 1
  PASS  tcp: refused named
  PASS  tcp: connected (nc ended cleanly)
  PASS  tcp: no answer within the timeout exits 1

## openwrt-capture (busybox ash)

  PASS  capture exits 0
  PASS  capture: the filter built from the fixed words; device from netifd
  PASS  capture: packet lines
  PASS  capture: result line
  PASS  capture: tcp port filter on a device
  PASS  capture --json: count reached
  PASS  capture: stopped at the time limit
  PASS  capture --host 192.0.2.1 refused (exit 2)
  PASS  capture --interface eth1 --proto icmp --port 22 refused (exit 2)
  PASS  capture --interface eth1 --family 4 --proto icmp6 refused (exit 2)
  PASS  capture --interface eth1 --family 6 --proto arp refused (exit 2)
  PASS  capture --interface eth1 --host example.com refused (exit 2)
  PASS  capture --interface eth1 --host 192.0.2.1 --family 6 refused (exit 2)
  PASS  capture --interface eth1 --count 1001 refused (exit 2)
  PASS  capture --interface eth1 --count 0 refused (exit 2)
  PASS  capture --interface eth1 --seconds 61 refused (exit 2)
  PASS  capture --interface eth1 --proto ip refused (exit 2)
  PASS  capture --interface eth1 --filter tcp refused (exit 2)
  PASS  capture --interface eth1 --port 1;id refused (exit 2)
  PASS  capture --interface eth1 --port 0 refused (exit 2)
  PASS  capture --interface a/b refused (exit 2)
  PASS  capture: a raw expression in --host refused
  PASS  no tcpdump ran for any refused argument
  PASS  capture: unknown interface exits 4
  PASS  capture: tcpdump failing exits 1
  PASS  capture: its message passed on
  PASS  capture: no tcpdump: absent with its package, exit 0
  PASS  capture --json: absent

## openwrt-conntrack (busybox ash)

  PASS  conntrack count
  PASS  conntrack count --json
  PASS  conntrack host: its entries
  PASS  conntrack host: result line
  PASS  conntrack host: the reply side counts too; --limit lists fewer
  PASS  conntrack host: IPv6 in short form matches the kernel's full form
  PASS  conntrack top
  PASS  conntrack top --json --limit 1
  PASS  conntrack host example.com refused (exit 2)
  PASS  conntrack host 192.0.2.300 refused (exit 2)
  PASS  conntrack host refused (exit 2)
  PASS  conntrack host 192.0.2.1 --limit 501 refused (exit 2)
  PASS  conntrack top --limit 101 refused (exit 2)
  PASS  conntrack count --limit 5 refused (exit 2)
  PASS  conntrack flush 192.0.2.1 refused (exit 2)
  PASS  conntrack: no table: absent with its package, exit 0

## openwrt-kernel-log (busybox ash)

  PASS  kernel-log: default 100 lines, newest last
  PASS  kernel-log --grep is literal
  PASS  kernel-log --json
  PASS  kernel-log --lines 0 refused (exit 2)
  PASS  kernel-log --lines 1001 refused (exit 2)
  PASS  kernel-log --lines x refused (exit 2)
  PASS  kernel-log --grep refused (exit 2)
  PASS  kernel-log --since 1h refused (exit 2)
  PASS  kernel-log: dmesg failing exits 1
  PASS  kernel-log: its message passed on

## openwrt-vpn (busybox ash)

  PASS  vpn exits 0
  PASS  vpn: no secret printed
  PASS  vpn: interface
  PASS  vpn: a configured peer, joined with the live one
  PASS  vpn: its traffic and keepalive
  PASS  vpn: a live peer not in the config
  PASS  vpn: the secrets named
  PASS  vpn: result line
  PASS  vpn --json: no secret
  PASS  vpn --json
  PASS  vpn: unknown interface exits 4
  PASS  vpn: bad interface name refused
  PASS  vpn: no wg: config only, absent with its package
  PASS  vpn: no wg: the configured peer still listed
  PASS  vpn: no wg: no secret

## openwrt-wifi (busybox ash)

  PASS  wifi exits 0
  PASS  wifi: no key printed
  PASS  wifi: radio
  PASS  wifi: access point
  PASS  wifi: a client without carrier
  PASS  wifi: the keys named
  PASS  wifi: result line
  PASS  wifi --json: no key
  PASS  wifi --json
  PASS  wifi: no iwinfo: absent with its package
  PASS  wifi: a router without Wi-Fi

## openwrt-packages (busybox ash)

  PASS  packages installed
  PASS  packages installed --json
  PASS  packages upgradable without lists: unknown, never none
  PASS    and opkg list-upgradable not run
  PASS  packages upgradable with lists
  PASS  packages: lists_dir from /etc/opkg.conf
  PASS  packages: opkg failing exits 1
  PASS  packages: unknown subcommand refused

## Schema sidecars

  PASS  openwrt-firewall-reload schema: argv covers exactly the properties
  PASS  openwrt-clients schema: argv covers exactly the properties
  PASS  openwrt-service-restart schema: argv covers exactly the properties
  PASS  openwrt-log schema: argv covers exactly the properties
  PASS  openwrt-network-show schema: argv covers exactly the properties
  PASS  openwrt-network-add schema: argv covers exactly the properties
  PASS  openwrt-network-remove schema: argv covers exactly the properties
  PASS  openwrt-network-confirm schema: argv covers exactly the properties
  PASS  openwrt-status schema: argv covers exactly the properties
  PASS  openwrt-interfaces schema: argv covers exactly the properties
  PASS  openwrt-routes schema: argv covers exactly the properties
  PASS  openwrt-ipv6 schema: argv covers exactly the properties
  PASS  openwrt-firewall-show schema: argv covers exactly the properties
  PASS  openwrt-dhcp-leases schema: argv covers exactly the properties
  PASS  openwrt-dns schema: argv covers exactly the properties
  PASS  openwrt-reach schema: argv covers exactly the properties
  PASS  openwrt-capture schema: argv covers exactly the properties
  PASS  openwrt-conntrack schema: argv covers exactly the properties
  PASS  openwrt-kernel-log schema: argv covers exactly the properties
  PASS  openwrt-vpn schema: argv covers exactly the properties
  PASS  openwrt-wifi schema: argv covers exactly the properties
  PASS  openwrt-packages schema: argv covers exactly the properties
  PASS  openwrt-firewall-reload schema argv for {} runs (exit 0)
  PASS  openwrt-clients schema argv for {} runs (exit 0)
  PASS  openwrt-clients schema argv for {"text": true} runs (exit 0)
  PASS  openwrt-clients schema argv for {"json": true} runs (exit 0)
  PASS  openwrt-clients schema argv for {"json": true, "text": true} runs (exit 0)
  PASS  openwrt-service-restart schema argv for {"name": "dnsmasq"} runs (exit 0)
  PASS  openwrt-service-restart schema argv for {"name": "dnsmasq", "action": "reload"} runs (exit 0)
  PASS  openwrt-log schema argv for {} runs (exit 0)
  PASS  openwrt-log schema argv for {"lines": 5, "grep": "a.b*"} runs (exit 0)
  PASS  openwrt-log schema argv for {"json": true, "lines": 5} runs (exit 0)
  PASS  openwrt-network-show schema argv for {} runs (exit 0)
  PASS  openwrt-network-show schema argv for {"text": true} runs (exit 0)
  PASS  openwrt-network-show schema argv for {"json": true} runs (exit 0)
  PASS  openwrt-network-add schema argv for {"name": "vlan201", "device": "eth0.201", "address": "203.0.113.1/25", "dhcp_start": 100, "dhcp_limit": 20, "forward": "wan", "preview": true} runs (exit 10)
  PASS  openwrt-network-add schema argv for {"name": "vlan201", "device": "eth0.201", "address": "203.0.113.1/25", "no_dhcp": true, "zone": "egress", "input": "drop", "forward": "wan,lan", "window": 90, "dhcp_leasetime": "1h", "preview": true} runs (exit 2)
  PASS  openwrt-network-add schema argv for {"name": "vlan201", "device": "eth0.201", "address": "203.0.113.1/25", "no_dhcp": true, "zone": "egress", "input": "drop", "forward": "wan,lan", "window": 90, "preview": true} runs (exit 10)
  PASS  openwrt-network-remove schema argv for {"name": "lan", "preview": true} runs (exit 3)
  PASS  openwrt-network-confirm schema argv for {"action": "status"} runs (exit 0)
  PASS  openwrt-network-confirm schema argv for {"action": "confirm", "name": "vlan201"} runs (exit 1)
  PASS  openwrt-status schema argv for {} runs (exit 0)
  PASS  openwrt-status schema argv for {"json": true} runs (exit 0)
  PASS  openwrt-interfaces schema argv for {"json": true, "text": true} runs (exit 0)
  PASS  openwrt-routes schema argv for {"action": "routes", "table": "main"} runs (exit 0)
  PASS  openwrt-routes schema argv for {"action": "neighbours", "json": true} runs (exit 0)
  PASS  openwrt-ipv6 schema argv for {} runs (exit 0)
  PASS  openwrt-firewall-show schema argv for {"json": true} runs (exit 0)
  PASS  openwrt-dhcp-leases schema argv for {"network": "lan"} runs (exit 0)
  PASS  openwrt-dhcp-leases schema argv for {"network": "nosuch"} runs (exit 4)
  PASS  openwrt-dns schema argv for {"action": "show"} runs (exit 0)
  PASS  openwrt-dns schema argv for {"action": "resolve", "name": "nas.lan", "type": "a", "json": true} runs (exit 0)
  PASS  openwrt-reach schema argv for {"action": "ping", "host": "192.0.2.10", "count": 1, "from": "lan", "family": "4"} runs (exit 0)
  PASS  openwrt-reach schema argv for {"action": "trace", "host": "192.0.2.10", "hops": 1} runs (exit 1)
  PASS  openwrt-reach schema argv for {"action": "tcp", "host": "192.0.2.10", "port": 22, "timeout": 1, "json": true} runs (exit 0)
  PASS  openwrt-capture schema argv for {"interface": "eth1", "proto": "tcp", "port": 22, "host": "192.0.2.10", "family": "4", "count": 1, "seconds": 1} runs (exit 0)
  PASS  openwrt-conntrack schema argv for {"action": "count"} runs (exit 0)
  PASS  openwrt-conntrack schema argv for {"action": "host", "address": "192.0.2.10", "limit": 5} runs (exit 0)
  PASS  openwrt-conntrack schema argv for {"action": "top", "limit": 5} runs (exit 0)
  PASS  openwrt-kernel-log schema argv for {"lines": 5, "grep": "x", "json": true} runs (exit 0)
  PASS  openwrt-vpn schema argv for {"interface": "wg0"} runs (exit 0)
  PASS  openwrt-wifi schema argv for {} runs (exit 0)
  PASS  openwrt-packages schema argv for {"action": "installed"} runs (exit 0)
  PASS  openwrt-packages schema argv for {"action": "upgradable", "json": true} runs (exit 0)
  PASS  reach schema count bounds = script bounds
  PASS  reach schema hops bounds = script bounds
  PASS  reach schema timeout bounds = script bounds
  PASS  capture schema count bounds = script bounds
  PASS  capture schema seconds bounds = script bounds
  PASS  kernel-log schema lines bounds = script bounds
  PASS  openwrt-clients schema: json is the first property
  PASS  openwrt-log schema: json is the first property
  PASS  openwrt-network-show schema: json is the first property
  PASS  openwrt-status schema: json is the first property
  PASS  openwrt-interfaces schema: json is the first property
  PASS  openwrt-routes schema: json is the first property
  PASS  openwrt-ipv6 schema: json is the first property
  PASS  openwrt-firewall-show schema: json is the first property
  PASS  openwrt-dhcp-leases schema: json is the first property
  PASS  openwrt-dns schema: json is the first property
  PASS  openwrt-reach schema: json is the first property
  PASS  openwrt-capture schema: json is the first property
  PASS  openwrt-conntrack schema: json is the first property
  PASS  openwrt-kernel-log schema: json is the first property
  PASS  openwrt-vpn schema: json is the first property
  PASS  openwrt-wifi schema: json is the first property
  PASS  openwrt-packages schema: json is the first property
  PASS  add schema window bounds = script bounds
  PASS  confirm schema actions = script actions
  PASS  log schema lines bounds = script bounds
  PASS  service schema action enum = script actions

## install.sh

  PASS  dry-run exits 0
  PASS  dry-run reports the release
  PASS  dry-run would add the entries
  PASS  dry-run prints the profile snippet
  PASS  the snippet has the caps line
  PASS  the snippet keeps no_new_privileges
  PASS  dry-run created no script dir
  PASS  dry-run left scripts.conf alone
  PASS  install exits 0
  PASS  installed openwrt-firewall-reload.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-clients.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-service-restart.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-log.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-network-show.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-network-add.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-network-remove.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-network-confirm.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-status.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-interfaces.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-routes.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-ipv6.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-firewall-show.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-dhcp-leases.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-dns.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-reach.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-capture.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-conntrack.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-kernel-log.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-vpn.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-wifi.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-packages.sh
  PASS    its sidecar beside it, 644
  PASS  no scripts.conf entry for a sidecar
  PASS  a sidecar install reported
  PASS  an entry per script appended, each once
  PASS  twenty-two scripts
  PASS  openwrt-read.lib installed beside the scripts, not executable
  PASS  openwrt-network.lib installed beside the scripts, not executable
  PASS  no scripts.conf entry for the library
  PASS  the library checked with sh -n
  PASS  missing final newline handled
  PASS  agent.conf never edited
  PASS  missing profile warned
  PASS  executor present noted
  PASS  installed scripts checked with sh -n
  PASS  second run exits 0
  PASS  second run: nothing changed
  PASS  second run leaves scripts.conf as it is
  PASS  an operator's own entry is kept and reported
  PASS  the operator's entry is unchanged
  PASS  our changed script is replaced
  PASS  replaced script equals the plugin's
  PASS  a current sidecar is left alone
  PASS  a changed sidecar is replaced
  PASS    with the plugin's
  PASS  a missing sidecar is installed (a host installed without them)
  PASS  profile found
  PASS  a profile without caps: warned, all three named
  PASS    with the line to set
  PASS  a profile with two of the caps (the bench's first fix): the third named
  PASS  all three caps, any order and spacing: ok
  PASS    no caps warning
  PASS  run_as in the profile warned
  PASS  script dir outside script_dirs refused
  PASS  script_dirs refusal explained
  PASS  --script-dir under script_dirs installs
  PASS  --script-dir used
  PASS  relative --script-dir refused
  PASS  unknown option refused
  PASS  no executor warned
  PASS  no scripts.conf: exit 1
  PASS  no scripts.conf explained
  PASS  non-root without --dry-run refused

Results: 1537 passed, 0 failed, 0 skipped
VERDICT: PASS
