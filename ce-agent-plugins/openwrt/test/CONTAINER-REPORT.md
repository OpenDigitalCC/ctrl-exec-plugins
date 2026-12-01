# Container check: openwrt (ce-agent-plugins)
Generated: 2026-12-01T12:26:51Z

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
  PASS  package has openwrt-network.lib, not executable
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
  PASS  eight scripts.conf entries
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
  PASS  opkg remove exits 0
  PASS  package files removed (opkg leaves empty folders)
  PASS  installed scripts stay (operator's to remove)

Results: 144 passed, 0 failed, 0 skipped
VERDICT: PASS
