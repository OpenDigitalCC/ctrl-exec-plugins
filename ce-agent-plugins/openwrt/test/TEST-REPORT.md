# Test report: openwrt (ce-agent-plugins)
Generated: 2026-12-01T12:26:40Z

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
  PASS  openwrt-network.lib parses (sh -n)
  PASS  openwrt-network.lib shellcheck -s sh clean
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
  PASS  confirm: says so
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
  PASS  confirm: says so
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

## openwrt-network-add and -remove: checks that cannot run

  PASS  add: failing checks exit 1
  PASS  add: says so
  PASS  add: nothing staged or applied
  PASS  remove: failing checks exit 1
  PASS  remove: says so
  PASS  remove: nothing staged or applied

## Schema sidecars

  PASS  openwrt-firewall-reload schema: argv covers exactly the properties
  PASS  openwrt-clients schema: argv covers exactly the properties
  PASS  openwrt-service-restart schema: argv covers exactly the properties
  PASS  openwrt-log schema: argv covers exactly the properties
  PASS  openwrt-network-show schema: argv covers exactly the properties
  PASS  openwrt-network-add schema: argv covers exactly the properties
  PASS  openwrt-network-remove schema: argv covers exactly the properties
  PASS  openwrt-network-confirm schema: argv covers exactly the properties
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
  PASS  add schema window bounds = script bounds
  PASS  confirm schema actions = script actions
  PASS  log schema lines bounds = script bounds
  PASS  service schema action enum = script actions

## install.sh

  PASS  dry-run exits 0
  PASS  dry-run reports the release
  PASS  dry-run would add the entries
  PASS  dry-run prints the profile snippet
  PASS  dry-run created no script dir
  PASS  dry-run left scripts.conf alone
  PASS  install exits 0
  PASS  installed openwrt-firewall-reload.sh
  PASS  installed openwrt-clients.sh
  PASS  installed openwrt-service-restart.sh
  PASS  installed openwrt-log.sh
  PASS  installed openwrt-network-show.sh
  PASS  installed openwrt-network-add.sh
  PASS  installed openwrt-network-remove.sh
  PASS  installed openwrt-network-confirm.sh
  PASS  eight entries appended, each once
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
  PASS  profile found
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

Results: 733 passed, 0 failed, 0 skipped
VERDICT: PASS
