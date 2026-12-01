# Container check: openwrt (ce-agent-plugins)
Generated: 2026-12-01T12:29:36Z

## 24.10.4-x86-64 (openwrt/rootfs:x86-64-24.10.4, .ipk)

  INFO  OpenWrt 24.10.4 r28959-29397011cc (x86/64)
  PASS  opkg install exits 0
  PASS  postinst says nothing is active yet
  PASS  opkg lists the package
  PASS  package has README.md
  PASS  package has LICENSE
  PASS  package has sbom.json
  PASS  package has install.sh
  PASS  package has openwrt-firewall-reload.sh, executable
  PASS  package has openwrt-firewall-reload.sh.schema.json
  PASS  package has openwrt-clients.sh, executable
  PASS  package has openwrt-clients.sh.schema.json
  PASS  package has openwrt-service-restart.sh, executable
  PASS  package has openwrt-service-restart.sh.schema.json
  PASS  package has openwrt-log.sh, executable
  PASS  package has openwrt-log.sh.schema.json
  PASS  package has openwrt-network-show.sh, executable
  PASS  package has openwrt-network-show.sh.schema.json
  PASS  package has openwrt-network-add.sh, executable
  PASS  package has openwrt-network-add.sh.schema.json
  PASS  package has openwrt-network-remove.sh, executable
  PASS  package has openwrt-network-remove.sh.schema.json
  PASS  package has openwrt-network-confirm.sh, executable
  PASS  package has openwrt-network-confirm.sh.schema.json
  PASS  package has openwrt-status.sh, executable
  PASS  package has openwrt-status.sh.schema.json
  PASS  package has openwrt-interfaces.sh, executable
  PASS  package has openwrt-interfaces.sh.schema.json
  PASS  package has openwrt-routes.sh, executable
  PASS  package has openwrt-routes.sh.schema.json
  PASS  package has openwrt-ipv6.sh, executable
  PASS  package has openwrt-ipv6.sh.schema.json
  PASS  package has openwrt-firewall-show.sh, executable
  PASS  package has openwrt-firewall-show.sh.schema.json
  PASS  package has openwrt-dhcp-leases.sh, executable
  PASS  package has openwrt-dhcp-leases.sh.schema.json
  PASS  package has openwrt-dns.sh, executable
  PASS  package has openwrt-dns.sh.schema.json
  PASS  package has openwrt-reach.sh, executable
  PASS  package has openwrt-reach.sh.schema.json
  PASS  package has openwrt-capture.sh, executable
  PASS  package has openwrt-capture.sh.schema.json
  PASS  package has openwrt-conntrack.sh, executable
  PASS  package has openwrt-conntrack.sh.schema.json
  PASS  package has openwrt-kernel-log.sh, executable
  PASS  package has openwrt-kernel-log.sh.schema.json
  PASS  package has openwrt-vpn.sh, executable
  PASS  package has openwrt-vpn.sh.schema.json
  PASS  package has openwrt-wifi.sh, executable
  PASS  package has openwrt-wifi.sh.schema.json
  PASS  package has openwrt-packages.sh, executable
  PASS  package has openwrt-packages.sh.schema.json
  PASS  package has openwrt-network.lib, not executable
  PASS  package has openwrt-read.lib, not executable
  PASS  package has no test/
  PASS  files are root-owned
  PASS  the package activated nothing (no /opt/ctrl-exec-scripts)
  PASS  install.sh --dry-run exits 0
  PASS  dry-run names the release
  PASS  dry-run would add entries
  PASS  dry-run prints the profile
  PASS  dry-run changed nothing
  PASS  dry-run left scripts.conf
  PASS  install.sh exits 0
  PASS  a scripts.conf entry per script (22)
  PASS  agent.conf untouched
  PASS  installed scripts pass sh -n
  PASS  second run changes nothing
  PASS  openwrt-firewall-reload: no args exits 2
  PASS  openwrt-clients: no args exits 2
  PASS  openwrt-service-restart: no args exits 2
  PASS  openwrt-log: no args exits 2
  PASS  openwrt-network-show: no args exits 2
  PASS  openwrt-network-add: no args exits 2
  PASS  openwrt-network-remove: no args exits 2
  PASS  openwrt-network-confirm: no args exits 2
  PASS  openwrt-status: no args exits 2
  PASS  openwrt-interfaces: no args exits 2
  PASS  openwrt-routes: no args exits 2
  PASS  openwrt-ipv6: no args exits 2
  PASS  openwrt-firewall-show: no args exits 2
  PASS  openwrt-dhcp-leases: no args exits 2
  PASS  openwrt-dns: no args exits 2
  PASS  openwrt-reach: no args exits 2
  PASS  openwrt-capture: no args exits 2
  PASS  openwrt-conntrack: no args exits 2
  PASS  openwrt-kernel-log: no args exits 2
  PASS  openwrt-vpn: no args exits 2
  PASS  openwrt-wifi: no args exits 2
  PASS  openwrt-packages: no args exits 2
  PASS  service name '-x' refused
  PASS  service name '..' refused
  PASS  service name '../network' refused
  PASS  service name 'a b' refused
  PASS  service name 'x;id' refused
  PASS  service name '' refused
  PASS  action enable refused
  PASS  unknown service exits 1
  PASS  --lines 0 refused
  PASS  --lines 1001 refused
  PASS  --lines abc refused
  PASS  --lines 0100 refused
  PASS  logread without logd: exit 1 (no ubusd here)
  PASS  firewall reload runs the real init script (exit 1 without procd)
  PASS  firewall kind detected
  PASS  clients exits 0
  PASS  clients JSON parses (jsonfilter): lease hostname
  PASS  clients: dhcp source ok (real uci leasefile)
  PASS  clients: no ubusd, wifi absent
  PASS  clients: text by default
  PASS  show exits 0
  PASS  show JSON parses (jsonfilter): lan device
  PASS  show: a list stays a list
  PASS  show: anonymous section named as uci counts it
  PASS  show: the WireGuard private key is named as left out
  PASS  show: the private key value is not printed
  PASS  show: firewall zones read
  PASS  show (text by default): uci-like line
  PASS  show --text: secret named
  PASS  show --text: no secret value
  PASS  add --preview exits 10
  PASS  add --preview heading
  PASS  add --preview shows the interface
  PASS  add --preview shows the forwarding
  PASS  add --preview changed no config
  PASS  add --preview left no pending state
  PASS  add on eth1 (mgmt's device) refused
  PASS  refusal names the user of eth1
  PASS  add on eth0 (a bridge port) refused
  PASS  add overlapping mgmt's subnet refused
  PASS  overlap named
  PASS  add overlapping lan (ipaddr + netmask) refused
  PASS  add with an existing name refused
  PASS  add forwarding to a missing zone refused
  PASS  add on a missing NIC refused
  PASS  no refusal changed a config
  PASS  add exits 0
  PASS  add heading
  PASS  network.vlan201 committed
  PASS  marker set
  PASS  dhcp.vlan201 committed
  PASS  zone committed
  PASS  forwarding to wan committed
  PASS  no forwarding into the new zone
  PASS  fw4 has no warning about our sections
  PASS  status: pending
  PASS  a second add while one is pending is refused
  PASS  the refusal names the pending change
  PASS  confirm for another name refused
  PASS  no confirm: after the window the configs are as before (byte for byte)
  PASS  status after the window: rolled back
  PASS  a late confirm exits 1
  PASS  a late confirm says rolled back
  PASS  add again exits 0
  PASS  confirm exits 0
  PASS  confirm says so
  PASS  confirmed: the change is still there after the window
  PASS  status after confirm
  PASS  confirm with nothing pending exits 1
  PASS  remove --preview exits 10
  PASS  remove --preview heading
  PASS  remove --preview deletes the forwarding
  PASS  remove --preview changed nothing
  PASS  removing a hand-made network refused
  PASS  the refusal says why
  PASS  even a preview of removing mgmt is refused
  PASS  remove exits 0
  PASS  network.vlan201 gone
  PASS  rollback on request exits 0
  PASS  rollback says so
  PASS  rollback on request: the network is back as it was
  PASS  remove again exits 0
  PASS  confirm the remove
  PASS  add then remove, both confirmed: configs as at the start
  PASS  add while another tool's apply is pending is refused
  PASS  the refusal names it
  PASS  status: someone else's
  PASS  our confirm leaves another tool's apply alone
  PASS  the other tool's change rolled back by itself
  INFO  rpcd: an apply without rollback by another session inside the window purged the snapshot: the change stayed (documented in README, Limitations)
  PASS  confirm reports a change rpcd no longer tracks as KEPT or ROLLED BACK
  PASS  cleaned up
  PASS  add without rpcd fails (exit 1)
  PASS  and says nothing changed
  PASS  add without rpcd changed no config
  PASS  add without rpcd left no pending state
  PASS  openwrt-status: no args exits 2
  PASS  openwrt-status: unknown subcommand exits 2
  PASS  openwrt-interfaces: no args exits 2
  PASS  openwrt-interfaces: unknown subcommand exits 2
  PASS  openwrt-routes: no args exits 2
  PASS  openwrt-routes: unknown subcommand exits 2
  PASS  openwrt-ipv6: no args exits 2
  PASS  openwrt-ipv6: unknown subcommand exits 2
  PASS  openwrt-firewall-show: no args exits 2
  PASS  openwrt-firewall-show: unknown subcommand exits 2
  PASS  openwrt-dhcp-leases: no args exits 2
  PASS  openwrt-dhcp-leases: unknown subcommand exits 2
  PASS  openwrt-dns: no args exits 2
  PASS  openwrt-dns: unknown subcommand exits 2
  PASS  openwrt-reach: no args exits 2
  PASS  openwrt-reach: unknown subcommand exits 2
  PASS  openwrt-capture: no args exits 2
  PASS  openwrt-capture: unknown subcommand exits 2
  PASS  openwrt-conntrack: no args exits 2
  PASS  openwrt-conntrack: unknown subcommand exits 2
  PASS  openwrt-kernel-log: no args exits 2
  PASS  openwrt-kernel-log: unknown subcommand exits 2
  PASS  openwrt-vpn: no args exits 2
  PASS  openwrt-vpn: unknown subcommand exits 2
  PASS  openwrt-wifi: no args exits 2
  PASS  openwrt-wifi: unknown subcommand exits 2
  PASS  openwrt-packages: no args exits 2
  PASS  openwrt-packages: unknown subcommand exits 2
  PASS  status exits 0
  PASS  status: release from /etc/openwrt_release
  PASS  status: storage from busybox df -kP
  PASS  status: result line
  PASS  status --json parses: target
  PASS  status --json: uptime is a number
  PASS  status --json: memory total from /proc/meminfo
  PASS  interfaces exits 0 (no netifd here)
  PASS  interfaces: the loopback device from sysfs
  PASS  interfaces --json parses: lo
  PASS  routes exits 0 (busybox ip)
  PASS  routes: result line
  PASS  routes --table all --json: the local table
  PASS  neighbours --json parses
  PASS  ipv6 exits 0
  PASS  ipv6 --json: real uci read
  PASS  firewall-show exits 0
  PASS  firewall-show: the image's lan zone
  PASS  firewall-show: nft not permitted here: configuration only
  PASS  firewall-show --json parses: engine
  PASS  dhcp-leases exits 0
  PASS  dhcp-leases: lan pool from the image's config
  PASS  dhcp-leases: the lease in lan
  PASS  dhcp-leases --json: remaining seconds
  PASS  dns show exits 0
  PASS  dns show --json: the image's dnsmasq domain
  PASS  dns resolve: an answer or a failure, no hang (exit 1, 1 s)
  PASS  dns resolve: within its 15 s limit
  PASS  dns resolve: a bad name refused
  PASS  ping 127.0.0.1 exits 0
  PASS  ping: busybox summary parsed
  PASS  ping ::1 from lo --json
  PASS  trace 127.0.0.1 reaches it
  PASS  trace: result line
  PASS  tcp to a closed port: refused, exit 1
  PASS  tcp: refused named
  PASS  tcp to a listening server: connected (ESTABLISHED seen in /proc/net/tcp)
  PASS  tcp: answered before the timeout ran out
  PASS  tcp: the server's banner is not passed on
  PASS  ping --from an unknown interface: exit 4
  PASS  capture without tcpdump: absent, exit 0
  PASS  capture: a raw expression refused
  PASS  vpn without wireguard-tools: config only
  PASS  wifi: no netifd, no radios: exit 0
  PASS  wifi: result line
  PASS  conntrack count: ok: 0 connections tracked, limit 262144 (0.0%)
  PASS  conntrack top: exit 0
  PASS  kernel-log: dmesg refused here (no CAP_SYSLOG): exit 1 with its reason
  PASS  packages installed exits 0 (real opkg)
  PASS  packages: busybox listed
  PASS  packages --json: manager opkg
  PASS  packages --json: more than 100 packages
  PASS  packages upgradable without lists: missing, not none
  PASS  opkg remove exits 0
  PASS  package files removed (opkg leaves empty folders)
  PASS  installed scripts stay (operator's to remove)

Results: 268 passed, 0 failed, 0 skipped
VERDICT: PASS
