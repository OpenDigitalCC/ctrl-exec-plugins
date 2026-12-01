# Container check: openwrt (ce-agent-plugins)
Generated: 2026-12-01T08:06:20Z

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
  PASS  four scripts.conf entries
  PASS  agent.conf untouched
  PASS  installed scripts pass sh -n
  PASS  second run changes nothing
  PASS  openwrt-firewall-reload: no args exits 2
  PASS  openwrt-clients: no args exits 2
  PASS  openwrt-service-restart: no args exits 2
  PASS  openwrt-log: no args exits 2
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
  PASS  clients --text
  PASS  opkg remove exits 0
  PASS  package files removed (opkg leaves empty folders)
  PASS  installed scripts stay (operator's to remove)

Results: 56 passed, 0 failed, 0 skipped
VERDICT: PASS
