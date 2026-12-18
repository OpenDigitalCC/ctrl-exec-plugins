# Test report: openwrt (ce-agent-plugins)
Generated: 2026-12-18T08:55:47Z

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
  PASS  openwrt-dhcp-static-list.sh is executable
  PASS  openwrt-dhcp-static-list.sh shebang is #!/bin/sh
  PASS  openwrt-dhcp-static-list.sh parses (sh -n)
  PASS  openwrt-dhcp-static-list.sh has no bashisms
  PASS  openwrt-dhcp-static-list.sh shellcheck -s sh clean
  PASS  openwrt-dhcp-static-change.sh is executable
  PASS  openwrt-dhcp-static-change.sh shebang is #!/bin/sh
  PASS  openwrt-dhcp-static-change.sh parses (sh -n)
  PASS  openwrt-dhcp-static-change.sh has no bashisms
  PASS  openwrt-dhcp-static-change.sh shellcheck -s sh clean
  PASS  openwrt-dns-host-list.sh is executable
  PASS  openwrt-dns-host-list.sh shebang is #!/bin/sh
  PASS  openwrt-dns-host-list.sh parses (sh -n)
  PASS  openwrt-dns-host-list.sh has no bashisms
  PASS  openwrt-dns-host-list.sh shellcheck -s sh clean
  PASS  openwrt-dns-host-change.sh is executable
  PASS  openwrt-dns-host-change.sh shebang is #!/bin/sh
  PASS  openwrt-dns-host-change.sh parses (sh -n)
  PASS  openwrt-dns-host-change.sh has no bashisms
  PASS  openwrt-dns-host-change.sh shellcheck -s sh clean
  PASS  openwrt-port-forward-list.sh is executable
  PASS  openwrt-port-forward-list.sh shebang is #!/bin/sh
  PASS  openwrt-port-forward-list.sh parses (sh -n)
  PASS  openwrt-port-forward-list.sh has no bashisms
  PASS  openwrt-port-forward-list.sh shellcheck -s sh clean
  PASS  openwrt-port-forward-change.sh is executable
  PASS  openwrt-port-forward-change.sh shebang is #!/bin/sh
  PASS  openwrt-port-forward-change.sh parses (sh -n)
  PASS  openwrt-port-forward-change.sh has no bashisms
  PASS  openwrt-port-forward-change.sh shellcheck -s sh clean
  PASS  openwrt-firewall-rule-list.sh is executable
  PASS  openwrt-firewall-rule-list.sh shebang is #!/bin/sh
  PASS  openwrt-firewall-rule-list.sh parses (sh -n)
  PASS  openwrt-firewall-rule-list.sh has no bashisms
  PASS  openwrt-firewall-rule-list.sh shellcheck -s sh clean
  PASS  openwrt-firewall-rule-change.sh is executable
  PASS  openwrt-firewall-rule-change.sh shebang is #!/bin/sh
  PASS  openwrt-firewall-rule-change.sh parses (sh -n)
  PASS  openwrt-firewall-rule-change.sh has no bashisms
  PASS  openwrt-firewall-rule-change.sh shellcheck -s sh clean
  PASS  openwrt-block-list.sh is executable
  PASS  openwrt-block-list.sh shebang is #!/bin/sh
  PASS  openwrt-block-list.sh parses (sh -n)
  PASS  openwrt-block-list.sh has no bashisms
  PASS  openwrt-block-list.sh shellcheck -s sh clean
  PASS  openwrt-block-change.sh is executable
  PASS  openwrt-block-change.sh shebang is #!/bin/sh
  PASS  openwrt-block-change.sh parses (sh -n)
  PASS  openwrt-block-change.sh has no bashisms
  PASS  openwrt-block-change.sh shellcheck -s sh clean
  PASS  openwrt-reboot.sh is executable
  PASS  openwrt-reboot.sh shebang is #!/bin/sh
  PASS  openwrt-reboot.sh parses (sh -n)
  PASS  openwrt-reboot.sh has no bashisms
  PASS  openwrt-reboot.sh shellcheck -s sh clean
  PASS  openwrt-vpn-change.sh is executable
  PASS  openwrt-vpn-change.sh shebang is #!/bin/sh
  PASS  openwrt-vpn-change.sh parses (sh -n)
  PASS  openwrt-vpn-change.sh has no bashisms
  PASS  openwrt-vpn-change.sh shellcheck -s sh clean
  PASS  openwrt-vpn-psk.sh is executable
  PASS  openwrt-vpn-psk.sh shebang is #!/bin/sh
  PASS  openwrt-vpn-psk.sh parses (sh -n)
  PASS  openwrt-vpn-psk.sh has no bashisms
  PASS  openwrt-vpn-psk.sh shellcheck -s sh clean
  PASS  openwrt-interface-config.sh is executable
  PASS  openwrt-interface-config.sh shebang is #!/bin/sh
  PASS  openwrt-interface-config.sh parses (sh -n)
  PASS  openwrt-interface-config.sh has no bashisms
  PASS  openwrt-interface-config.sh shellcheck -s sh clean
  PASS  openwrt-interface-change.sh is executable
  PASS  openwrt-interface-change.sh shebang is #!/bin/sh
  PASS  openwrt-interface-change.sh parses (sh -n)
  PASS  openwrt-interface-change.sh has no bashisms
  PASS  openwrt-interface-change.sh shellcheck -s sh clean
  PASS  openwrt-config-backup.sh is executable
  PASS  openwrt-config-backup.sh shebang is #!/bin/sh
  PASS  openwrt-config-backup.sh parses (sh -n)
  PASS  openwrt-config-backup.sh has no bashisms
  PASS  openwrt-config-backup.sh shellcheck -s sh clean
  PASS  openwrt-config-restore.sh is executable
  PASS  openwrt-config-restore.sh shebang is #!/bin/sh
  PASS  openwrt-config-restore.sh parses (sh -n)
  PASS  openwrt-config-restore.sh has no bashisms
  PASS  openwrt-config-restore.sh shellcheck -s sh clean
  PASS  openwrt-package-install.sh is executable
  PASS  openwrt-package-install.sh shebang is #!/bin/sh
  PASS  openwrt-package-install.sh parses (sh -n)
  PASS  openwrt-package-install.sh has no bashisms
  PASS  openwrt-package-install.sh shellcheck -s sh clean
  PASS  openwrt-egress-list.sh is executable
  PASS  openwrt-egress-list.sh shebang is #!/bin/sh
  PASS  openwrt-egress-list.sh parses (sh -n)
  PASS  openwrt-egress-list.sh has no bashisms
  PASS  openwrt-egress-list.sh shellcheck -s sh clean
  PASS  openwrt-egress-change.sh is executable
  PASS  openwrt-egress-change.sh shebang is #!/bin/sh
  PASS  openwrt-egress-change.sh parses (sh -n)
  PASS  openwrt-egress-change.sh has no bashisms
  PASS  openwrt-egress-change.sh shellcheck -s sh clean
  PASS  openwrt-traffic.sh is executable
  PASS  openwrt-traffic.sh shebang is #!/bin/sh
  PASS  openwrt-traffic.sh parses (sh -n)
  PASS  openwrt-traffic.sh has no bashisms
  PASS  openwrt-traffic.sh shellcheck -s sh clean
  PASS  openwrt-vrrp.sh is executable
  PASS  openwrt-vrrp.sh shebang is #!/bin/sh
  PASS  openwrt-vrrp.sh parses (sh -n)
  PASS  openwrt-vrrp.sh has no bashisms
  PASS  openwrt-vrrp.sh shellcheck -s sh clean
  PASS  openwrt-conntrack-flush.sh is executable
  PASS  openwrt-conntrack-flush.sh shebang is #!/bin/sh
  PASS  openwrt-conntrack-flush.sh parses (sh -n)
  PASS  openwrt-conntrack-flush.sh has no bashisms
  PASS  openwrt-conntrack-flush.sh shellcheck -s sh clean
  PASS  openwrt-dns-domain-change.sh is executable
  PASS  openwrt-dns-domain-change.sh shebang is #!/bin/sh
  PASS  openwrt-dns-domain-change.sh parses (sh -n)
  PASS  openwrt-dns-domain-change.sh has no bashisms
  PASS  openwrt-dns-domain-change.sh shellcheck -s sh clean
  PASS  openwrt-dns-address-change.sh is executable
  PASS  openwrt-dns-address-change.sh shebang is #!/bin/sh
  PASS  openwrt-dns-address-change.sh parses (sh -n)
  PASS  openwrt-dns-address-change.sh has no bashisms
  PASS  openwrt-dns-address-change.sh shellcheck -s sh clean
  PASS  openwrt-dns-serve-change.sh is executable
  PASS  openwrt-dns-serve-change.sh shebang is #!/bin/sh
  PASS  openwrt-dns-serve-change.sh parses (sh -n)
  PASS  openwrt-dns-serve-change.sh has no bashisms
  PASS  openwrt-dns-serve-change.sh shellcheck -s sh clean
  PASS  openwrt-route-list.sh is executable
  PASS  openwrt-route-list.sh shebang is #!/bin/sh
  PASS  openwrt-route-list.sh parses (sh -n)
  PASS  openwrt-route-list.sh has no bashisms
  PASS  openwrt-route-list.sh shellcheck -s sh clean
  PASS  openwrt-route-change.sh is executable
  PASS  openwrt-route-change.sh shebang is #!/bin/sh
  PASS  openwrt-route-change.sh parses (sh -n)
  PASS  openwrt-route-change.sh has no bashisms
  PASS  openwrt-route-change.sh shellcheck -s sh clean
  PASS  openwrt-dns-forward-list.sh is executable
  PASS  openwrt-dns-forward-list.sh shebang is #!/bin/sh
  PASS  openwrt-dns-forward-list.sh parses (sh -n)
  PASS  openwrt-dns-forward-list.sh has no bashisms
  PASS  openwrt-dns-forward-list.sh shellcheck -s sh clean
  PASS  openwrt-dns-forward-change.sh is executable
  PASS  openwrt-dns-forward-change.sh shebang is #!/bin/sh
  PASS  openwrt-dns-forward-change.sh parses (sh -n)
  PASS  openwrt-dns-forward-change.sh has no bashisms
  PASS  openwrt-dns-forward-change.sh shellcheck -s sh clean
  PASS  openwrt-dns-alias-change.sh is executable
  PASS  openwrt-dns-alias-change.sh shebang is #!/bin/sh
  PASS  openwrt-dns-alias-change.sh parses (sh -n)
  PASS  openwrt-dns-alias-change.sh has no bashisms
  PASS  openwrt-dns-alias-change.sh shellcheck -s sh clean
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
  PASS  openwrt-dhcp-static-list: no args exits 2
  PASS  openwrt-dhcp-static-list: no args prints usage on stderr
  PASS  openwrt-dhcp-static-list: unknown subcommand refused
  PASS  openwrt-dhcp-static-change: no args exits 2
  PASS  openwrt-dhcp-static-change: no args prints usage on stderr
  PASS  openwrt-dhcp-static-change: unknown subcommand refused
  PASS  openwrt-dns-host-list: no args exits 2
  PASS  openwrt-dns-host-list: no args prints usage on stderr
  PASS  openwrt-dns-host-list: unknown subcommand refused
  PASS  openwrt-dns-host-change: no args exits 2
  PASS  openwrt-dns-host-change: no args prints usage on stderr
  PASS  openwrt-dns-host-change: unknown subcommand refused
  PASS  openwrt-port-forward-list: no args exits 2
  PASS  openwrt-port-forward-list: no args prints usage on stderr
  PASS  openwrt-port-forward-list: unknown subcommand refused
  PASS  openwrt-port-forward-change: no args exits 2
  PASS  openwrt-port-forward-change: no args prints usage on stderr
  PASS  openwrt-port-forward-change: unknown subcommand refused
  PASS  openwrt-firewall-rule-list: no args exits 2
  PASS  openwrt-firewall-rule-list: no args prints usage on stderr
  PASS  openwrt-firewall-rule-list: unknown subcommand refused
  PASS  openwrt-firewall-rule-change: no args exits 2
  PASS  openwrt-firewall-rule-change: no args prints usage on stderr
  PASS  openwrt-firewall-rule-change: unknown subcommand refused
  PASS  openwrt-block-list: no args exits 2
  PASS  openwrt-block-list: no args prints usage on stderr
  PASS  openwrt-block-list: unknown subcommand refused
  PASS  openwrt-block-change: no args exits 2
  PASS  openwrt-block-change: no args prints usage on stderr
  PASS  openwrt-block-change: unknown subcommand refused
  PASS  openwrt-reboot: no args exits 2
  PASS  openwrt-reboot: no args prints usage on stderr
  PASS  openwrt-reboot: unknown subcommand refused
  PASS  openwrt-vpn-change: no args exits 2
  PASS  openwrt-vpn-change: no args prints usage on stderr
  PASS  openwrt-vpn-change: unknown subcommand refused
  PASS  openwrt-vpn-psk: no args exits 2
  PASS  openwrt-vpn-psk: no args prints usage on stderr
  PASS  openwrt-vpn-psk: unknown subcommand refused
  PASS  openwrt-interface-config: no args exits 2
  PASS  openwrt-interface-config: no args prints usage on stderr
  PASS  openwrt-interface-config: unknown subcommand refused
  PASS  openwrt-interface-change: no args exits 2
  PASS  openwrt-interface-change: no args prints usage on stderr
  PASS  openwrt-interface-change: unknown subcommand refused
  PASS  openwrt-config-backup: no args exits 2
  PASS  openwrt-config-backup: no args prints usage on stderr
  PASS  openwrt-config-backup: unknown subcommand refused
  PASS  openwrt-config-restore: no args exits 2
  PASS  openwrt-config-restore: no args prints usage on stderr
  PASS  openwrt-config-restore: unknown subcommand refused
  PASS  openwrt-package-install: no args exits 2
  PASS  openwrt-package-install: no args prints usage on stderr
  PASS  openwrt-package-install: unknown subcommand refused
  PASS  openwrt-egress-list: no args exits 2
  PASS  openwrt-egress-list: no args prints usage on stderr
  PASS  openwrt-egress-list: unknown subcommand refused
  PASS  openwrt-egress-change: no args exits 2
  PASS  openwrt-egress-change: no args prints usage on stderr
  PASS  openwrt-egress-change: unknown subcommand refused
  PASS  openwrt-traffic: no args exits 2
  PASS  openwrt-traffic: no args prints usage on stderr
  PASS  openwrt-traffic: unknown subcommand refused
  PASS  openwrt-vrrp: no args exits 2
  PASS  openwrt-vrrp: no args prints usage on stderr
  PASS  openwrt-vrrp: unknown subcommand refused
  PASS  openwrt-conntrack-flush: no args exits 2
  PASS  openwrt-conntrack-flush: no args prints usage on stderr
  PASS  openwrt-conntrack-flush: unknown subcommand refused
  PASS  openwrt-dns-domain-change: no args exits 2
  PASS  openwrt-dns-domain-change: no args prints usage on stderr
  PASS  openwrt-dns-domain-change: unknown subcommand refused
  PASS  openwrt-dns-address-change: no args exits 2
  PASS  openwrt-dns-address-change: no args prints usage on stderr
  PASS  openwrt-dns-address-change: unknown subcommand refused
  PASS  openwrt-dns-serve-change: no args exits 2
  PASS  openwrt-dns-serve-change: no args prints usage on stderr
  PASS  openwrt-dns-serve-change: unknown subcommand refused
  PASS  openwrt-route-list: no args exits 2
  PASS  openwrt-route-list: no args prints usage on stderr
  PASS  openwrt-route-list: unknown subcommand refused
  PASS  openwrt-route-change: no args exits 2
  PASS  openwrt-route-change: no args prints usage on stderr
  PASS  openwrt-route-change: unknown subcommand refused
  PASS  openwrt-dns-forward-list: no args exits 2
  PASS  openwrt-dns-forward-list: no args prints usage on stderr
  PASS  openwrt-dns-forward-list: unknown subcommand refused
  PASS  openwrt-dns-forward-change: no args exits 2
  PASS  openwrt-dns-forward-change: no args prints usage on stderr
  PASS  openwrt-dns-forward-change: unknown subcommand refused
  PASS  openwrt-dns-alias-change: no args exits 2
  PASS  openwrt-dns-alias-change: no args prints usage on stderr
  PASS  openwrt-dns-alias-change: unknown subcommand refused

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
  PASS  openwrt-dhcp-static-list: no args exits 2
  PASS  openwrt-dhcp-static-list: no args prints usage on stderr
  PASS  openwrt-dhcp-static-list: unknown subcommand refused
  PASS  openwrt-dhcp-static-change: no args exits 2
  PASS  openwrt-dhcp-static-change: no args prints usage on stderr
  PASS  openwrt-dhcp-static-change: unknown subcommand refused
  PASS  openwrt-dns-host-list: no args exits 2
  PASS  openwrt-dns-host-list: no args prints usage on stderr
  PASS  openwrt-dns-host-list: unknown subcommand refused
  PASS  openwrt-dns-host-change: no args exits 2
  PASS  openwrt-dns-host-change: no args prints usage on stderr
  PASS  openwrt-dns-host-change: unknown subcommand refused
  PASS  openwrt-port-forward-list: no args exits 2
  PASS  openwrt-port-forward-list: no args prints usage on stderr
  PASS  openwrt-port-forward-list: unknown subcommand refused
  PASS  openwrt-port-forward-change: no args exits 2
  PASS  openwrt-port-forward-change: no args prints usage on stderr
  PASS  openwrt-port-forward-change: unknown subcommand refused
  PASS  openwrt-firewall-rule-list: no args exits 2
  PASS  openwrt-firewall-rule-list: no args prints usage on stderr
  PASS  openwrt-firewall-rule-list: unknown subcommand refused
  PASS  openwrt-firewall-rule-change: no args exits 2
  PASS  openwrt-firewall-rule-change: no args prints usage on stderr
  PASS  openwrt-firewall-rule-change: unknown subcommand refused
  PASS  openwrt-block-list: no args exits 2
  PASS  openwrt-block-list: no args prints usage on stderr
  PASS  openwrt-block-list: unknown subcommand refused
  PASS  openwrt-block-change: no args exits 2
  PASS  openwrt-block-change: no args prints usage on stderr
  PASS  openwrt-block-change: unknown subcommand refused
  PASS  openwrt-reboot: no args exits 2
  PASS  openwrt-reboot: no args prints usage on stderr
  PASS  openwrt-reboot: unknown subcommand refused
  PASS  openwrt-vpn-change: no args exits 2
  PASS  openwrt-vpn-change: no args prints usage on stderr
  PASS  openwrt-vpn-change: unknown subcommand refused
  PASS  openwrt-vpn-psk: no args exits 2
  PASS  openwrt-vpn-psk: no args prints usage on stderr
  PASS  openwrt-vpn-psk: unknown subcommand refused
  PASS  openwrt-interface-config: no args exits 2
  PASS  openwrt-interface-config: no args prints usage on stderr
  PASS  openwrt-interface-config: unknown subcommand refused
  PASS  openwrt-interface-change: no args exits 2
  PASS  openwrt-interface-change: no args prints usage on stderr
  PASS  openwrt-interface-change: unknown subcommand refused
  PASS  openwrt-config-backup: no args exits 2
  PASS  openwrt-config-backup: no args prints usage on stderr
  PASS  openwrt-config-backup: unknown subcommand refused
  PASS  openwrt-config-restore: no args exits 2
  PASS  openwrt-config-restore: no args prints usage on stderr
  PASS  openwrt-config-restore: unknown subcommand refused
  PASS  openwrt-package-install: no args exits 2
  PASS  openwrt-package-install: no args prints usage on stderr
  PASS  openwrt-package-install: unknown subcommand refused
  PASS  openwrt-egress-list: no args exits 2
  PASS  openwrt-egress-list: no args prints usage on stderr
  PASS  openwrt-egress-list: unknown subcommand refused
  PASS  openwrt-egress-change: no args exits 2
  PASS  openwrt-egress-change: no args prints usage on stderr
  PASS  openwrt-egress-change: unknown subcommand refused
  PASS  openwrt-traffic: no args exits 2
  PASS  openwrt-traffic: no args prints usage on stderr
  PASS  openwrt-traffic: unknown subcommand refused
  PASS  openwrt-vrrp: no args exits 2
  PASS  openwrt-vrrp: no args prints usage on stderr
  PASS  openwrt-vrrp: unknown subcommand refused
  PASS  openwrt-conntrack-flush: no args exits 2
  PASS  openwrt-conntrack-flush: no args prints usage on stderr
  PASS  openwrt-conntrack-flush: unknown subcommand refused
  PASS  openwrt-dns-domain-change: no args exits 2
  PASS  openwrt-dns-domain-change: no args prints usage on stderr
  PASS  openwrt-dns-domain-change: unknown subcommand refused
  PASS  openwrt-dns-address-change: no args exits 2
  PASS  openwrt-dns-address-change: no args prints usage on stderr
  PASS  openwrt-dns-address-change: unknown subcommand refused
  PASS  openwrt-dns-serve-change: no args exits 2
  PASS  openwrt-dns-serve-change: no args prints usage on stderr
  PASS  openwrt-dns-serve-change: unknown subcommand refused
  PASS  openwrt-route-list: no args exits 2
  PASS  openwrt-route-list: no args prints usage on stderr
  PASS  openwrt-route-list: unknown subcommand refused
  PASS  openwrt-route-change: no args exits 2
  PASS  openwrt-route-change: no args prints usage on stderr
  PASS  openwrt-route-change: unknown subcommand refused
  PASS  openwrt-dns-forward-list: no args exits 2
  PASS  openwrt-dns-forward-list: no args prints usage on stderr
  PASS  openwrt-dns-forward-list: unknown subcommand refused
  PASS  openwrt-dns-forward-change: no args exits 2
  PASS  openwrt-dns-forward-change: no args prints usage on stderr
  PASS  openwrt-dns-forward-change: unknown subcommand refused
  PASS  openwrt-dns-alias-change: no args exits 2
  PASS  openwrt-dns-alias-change: no args prints usage on stderr
  PASS  openwrt-dns-alias-change: unknown subcommand refused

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

## openwrt-dhcp-static-list (sh)

  PASS  list exits 0
  PASS  a pin made by hand: anonymous, held now, MAC in lower case
  PASS  our pin: not held, the device still on its old lease
  PASS  result line last
  PASS  --json parses
  PASS  no lease file: said so
  PASS    and the pins still listed, held=no
  PASS  unknown option refused

## openwrt-dhcp-static-change: arguments (sh)

  PASS  dhcp-static 'pin --name sw-01 --mac aa:bb:cc:00:00:03' refused (exit 2)
  PASS  dhcp-static 'pin --mac aa:bb:cc:00:00:03 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name Sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name -sw --mac aa:bb:cc:00:00:03 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name sw- --mac aa:bb:cc:00:00:03 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name sw_01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name abcdefghijabcdefghijabcdefghijabc --mac aa:bb:cc:00:00:03 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name sw-01 --mac aa:bb:cc:00:00 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name sw-01 --mac aa-bb-cc-00-00-03 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.256' refused (exit 2)
  PASS  dhcp-static 'pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.0/24' refused (exit 2)
  PASS  dhcp-static 'pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.050' refused (exit 2)
  PASS  dhcp-static 'pin --name sw-01 --mac aa:bb:cc:00:00:03 --address' refused (exit 2)
  PASS  dhcp-static 'pin-current' refused (exit 2)
  PASS  dhcp-static 'pin-current --mac aa:bb:cc:00:00:03 --address 192.0.2.233' refused (exit 2)
  PASS  dhcp-static 'remove' refused (exit 2)
  PASS  dhcp-static 'remove --name sw-01 --mac aa:bb:cc:00:00:03' refused (exit 2)
  PASS  dhcp-static 'remove --address 192.0.2.20' refused (exit 2)
  PASS  dhcp-static 'add --name sw-01' refused (exit 2)
  PASS  dhcp-static 'pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50 --bogus' refused (exit 2)
  PASS  no ubus call for any usage error

## openwrt-dhcp-static-change: preview and refusals (sh)

  PASS  preview exits 10
  PASS  preview: heading and the uci changes
  PASS  preview made no ubus call
  PASS  an address in a /16 network (old) passes
  PASS  a name pinned already: refused (exit 3)
  PASS  a name pinned already: reason given
  PASS  a MAC pinned already (any case): refused (exit 3)
  PASS  a MAC pinned already (any case): reason given
  PASS  an address pinned already: refused (exit 3)
  PASS  an address pinned already: reason given
  PASS  an address outside every network: refused (exit 3)
  PASS  an address outside every network: reason given
  PASS  a loopback address: refused (exit 3)
  PASS  a loopback address: reason given
  PASS  the network address: refused (exit 3)
  PASS  the network address: reason given
  PASS  the broadcast address: refused (exit 3)
  PASS  the broadcast address: reason given
  PASS  the router's lan address: refused (exit 3)
  PASS  the router's lan address: reason given
  PASS  the router's mgmt address (CIDR ipaddr): refused (exit 3)
  PASS  the router's mgmt address (CIDR ipaddr): reason given
  PASS  several reasons: refused (exit 3)
  PASS  several reasons: reason given
  PASS    all listed
  PASS  no change staged for any refusal
  PASS  the same pin again: exit 0
  PASS    NO CHANGE, naming it
  PASS    nothing staged or applied

## openwrt-dhcp-static-change: apply (sh)

  PASS  pin exits 0
  PASS  heading
  PASS  the applied changes are the preview's
  PASS  then the resulting pin and the reload
  PASS  call order: pending probe, session, grant, stage, apply, destroy
  PASS  applied without rollback
  PASS  nothing left pending, no state file
  PASS  dnsmasq reloaded once
  PASS  logged
  PASS  a failing dnsmasq reload: still exit 0 (the pin is committed)
  PASS    and said
  PASS  pin-current by MAC: preview
  PASS    the lease's address and host name
  PASS    the MAC in lower case
  PASS  pin-current by address, --name given
  PASS  pin-current: a lease without a host name: refused (exit 3)
  PASS  pin-current: a lease without a host name: reason given
  PASS    with --name: preview
  PASS  pin-current: no lease: exit 4
  PASS    said
  PASS  pin-current of a device pinned to its lease: NO CHANGE, exit 0
  PASS  pin-current under another name: refused (exit 3)
  PASS  pin-current under another name: reason given
  PASS  pin-current applied
  PASS    the resulting pin

## openwrt-dhcp-static-change: remove (sh)

  PASS  remove a pin made by hand, by name: preview, by its real section name
  PASS  remove ours by MAC: exit 0
  PASS    heading, change, the removed pin, reload
  PASS    staged as a delete
  PASS  remove of no such pin: exit 4
  PASS    said
  PASS  remove: a name two pins have: refused (exit 3)
  PASS  remove: a name two pins have: reason given

## openwrt-dhcp-static-change: pending and failures (sh)

  PASS  a pin while an apply with rollback is pending: refused (exit 3)
  PASS  a pin while an apply with rollback is pending: reason given
  PASS    a preview is not blocked
  PASS  an apply failure: exit 1
  PASS    says nothing changed
  PASS    no reload
  PASS  a staging failure: exit 1
  PASS    says which

## openwrt-dhcp-static-list (busybox ash)

  PASS  list exits 0
  PASS  a pin made by hand: anonymous, held now, MAC in lower case
  PASS  our pin: not held, the device still on its old lease
  PASS  result line last
  PASS  --json parses
  PASS  no lease file: said so
  PASS    and the pins still listed, held=no
  PASS  unknown option refused

## openwrt-dhcp-static-change: arguments (busybox ash)

  PASS  dhcp-static 'pin --name sw-01 --mac aa:bb:cc:00:00:03' refused (exit 2)
  PASS  dhcp-static 'pin --mac aa:bb:cc:00:00:03 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name Sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name -sw --mac aa:bb:cc:00:00:03 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name sw- --mac aa:bb:cc:00:00:03 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name sw_01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name abcdefghijabcdefghijabcdefghijabc --mac aa:bb:cc:00:00:03 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name sw-01 --mac aa:bb:cc:00:00 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name sw-01 --mac aa-bb-cc-00-00-03 --address 192.0.2.50' refused (exit 2)
  PASS  dhcp-static 'pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.256' refused (exit 2)
  PASS  dhcp-static 'pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.0/24' refused (exit 2)
  PASS  dhcp-static 'pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.050' refused (exit 2)
  PASS  dhcp-static 'pin --name sw-01 --mac aa:bb:cc:00:00:03 --address' refused (exit 2)
  PASS  dhcp-static 'pin-current' refused (exit 2)
  PASS  dhcp-static 'pin-current --mac aa:bb:cc:00:00:03 --address 192.0.2.233' refused (exit 2)
  PASS  dhcp-static 'remove' refused (exit 2)
  PASS  dhcp-static 'remove --name sw-01 --mac aa:bb:cc:00:00:03' refused (exit 2)
  PASS  dhcp-static 'remove --address 192.0.2.20' refused (exit 2)
  PASS  dhcp-static 'add --name sw-01' refused (exit 2)
  PASS  dhcp-static 'pin --name sw-01 --mac aa:bb:cc:00:00:03 --address 192.0.2.50 --bogus' refused (exit 2)
  PASS  no ubus call for any usage error

## openwrt-dhcp-static-change: preview and refusals (busybox ash)

  PASS  preview exits 10
  PASS  preview: heading and the uci changes
  PASS  preview made no ubus call
  PASS  an address in a /16 network (old) passes
  PASS  a name pinned already: refused (exit 3)
  PASS  a name pinned already: reason given
  PASS  a MAC pinned already (any case): refused (exit 3)
  PASS  a MAC pinned already (any case): reason given
  PASS  an address pinned already: refused (exit 3)
  PASS  an address pinned already: reason given
  PASS  an address outside every network: refused (exit 3)
  PASS  an address outside every network: reason given
  PASS  a loopback address: refused (exit 3)
  PASS  a loopback address: reason given
  PASS  the network address: refused (exit 3)
  PASS  the network address: reason given
  PASS  the broadcast address: refused (exit 3)
  PASS  the broadcast address: reason given
  PASS  the router's lan address: refused (exit 3)
  PASS  the router's lan address: reason given
  PASS  the router's mgmt address (CIDR ipaddr): refused (exit 3)
  PASS  the router's mgmt address (CIDR ipaddr): reason given
  PASS  several reasons: refused (exit 3)
  PASS  several reasons: reason given
  PASS    all listed
  PASS  no change staged for any refusal
  PASS  the same pin again: exit 0
  PASS    NO CHANGE, naming it
  PASS    nothing staged or applied

## openwrt-dhcp-static-change: apply (busybox ash)

  PASS  pin exits 0
  PASS  heading
  PASS  the applied changes are the preview's
  PASS  then the resulting pin and the reload
  PASS  call order: pending probe, session, grant, stage, apply, destroy
  PASS  applied without rollback
  PASS  nothing left pending, no state file
  PASS  dnsmasq reloaded once
  PASS  logged
  PASS  a failing dnsmasq reload: still exit 0 (the pin is committed)
  PASS    and said
  PASS  pin-current by MAC: preview
  PASS    the lease's address and host name
  PASS    the MAC in lower case
  PASS  pin-current by address, --name given
  PASS  pin-current: a lease without a host name: refused (exit 3)
  PASS  pin-current: a lease without a host name: reason given
  PASS    with --name: preview
  PASS  pin-current: no lease: exit 4
  PASS    said
  PASS  pin-current of a device pinned to its lease: NO CHANGE, exit 0
  PASS  pin-current under another name: refused (exit 3)
  PASS  pin-current under another name: reason given
  PASS  pin-current applied
  PASS    the resulting pin

## openwrt-dhcp-static-change: remove (busybox ash)

  PASS  remove a pin made by hand, by name: preview, by its real section name
  PASS  remove ours by MAC: exit 0
  PASS    heading, change, the removed pin, reload
  PASS    staged as a delete
  PASS  remove of no such pin: exit 4
  PASS    said
  PASS  remove: a name two pins have: refused (exit 3)
  PASS  remove: a name two pins have: reason given

## openwrt-dhcp-static-change: pending and failures (busybox ash)

  PASS  a pin while an apply with rollback is pending: refused (exit 3)
  PASS  a pin while an apply with rollback is pending: reason given
  PASS    a preview is not blocked
  PASS  an apply failure: exit 1
  PASS    says nothing changed
  PASS    no reload
  PASS  a staging failure: exit 1
  PASS    says which

## openwrt-dns-host-list (sh)

  PASS  list: a record by hand, one of ours, the result line
  PASS  --json
  PASS  an extra argument refused

## openwrt-dns-host-change (sh)

  PASS  dns-host 'add --name Nas --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name nas..lan --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name .nas --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name nas. --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name -nas --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name nas-.lan --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name na_s --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name a234567890123456789012345678901234567890123456789012345678901234.lan --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name nas --address 192.0.2.300' refused (exit 2)
  PASS  dns-host 'add --name nas --address 2001:db8::/64' refused (exit 2)
  PASS  dns-host 'add --name nas --address nas' refused (exit 2)
  PASS  dns-host 'add --name nas' refused (exit 2)
  PASS  dns-host 'remove --address 192.0.2.20' refused (exit 2)
  PASS  dns-host 'remove --name nas --bogus' refused (exit 2)
  PASS  dns-host 'list' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  add preview
  PASS    exit 10, no ubus call
  PASS  a section name taken: the next free one
  PASS  the same record again: NO CHANGE, exit 0
  PASS    the same in upper case too
  PASS  another IPv4 address for the name: refused (exit 3)
  PASS  another IPv4 address for the name: reason given
  PASS  another IPv6 address for the name: refused (exit 3)
  PASS  another IPv6 address for the name: reason given
  PASS  add: exit 0
  PASS    heading, changes, the record
  PASS    with rollback and the default window
  PASS    call order
  PASS    the state: op, token, check, health
  PASS    the state names the confirm
  PASS    the state checks the section and its address
  PASS    the state carries health=dns
  PASS    --window: the heading
  PASS    --window: to rpcd
  PASS    --window 5 refused (exit 2)
  PASS    no confirm in the window: a late confirm says ROLLED BACK
  PASS  remove both records of a name (one by hand: its real name)
  PASS  remove one record by address
  PASS    the state checks the section gone
  PASS  remove both: the state checks both gone
  PASS    health=dns
  PASS  remove of no such record: exit 4
  PASS    said
  PASS  remove --name Grandstream-cordless: found, the name printed as stored
  PASS  remove --name grandstream-cordless: found, the name printed as stored
  PASS  remove --name Grandstream-cordless --address 192.0.2.103: found, the name printed as stored
  PASS  remove --name grandstream-cordless --address 192.0.2.103: found, the name printed as stored
  PASS  remove --name archer-MR600: found, the name printed as stored
  PASS  remove --name archer-mr600: found, the name printed as stored
  PASS  remove --name archer-MR600 --address 192.0.2.2: found, the name printed as stored
  PASS  remove --name archer-mr600 --address 192.0.2.2: found, the name printed as stored
  PASS  remove --name NAS --address 192.0.2.20: found, the name printed as stored
  PASS  remove, another address: exit 4, the name as given
  PASS  remove, only the start of a stored name: exit 4
  PASS  dns-host 'remove --name Nas..lan' refused (exit 2)
  PASS  dns-host 'remove --name -Nas' refused (exit 2)
  PASS  dns-host 'remove --name Nas-.lan' refused (exit 2)
  PASS  dns-host 'remove --name Na_s' refused (exit 2)
  PASS  dns-host 'remove --name A234567890123456789012345678901234567890123456789012345678901234.lan' refused (exit 2)
  PASS  remove of a name ending in a newline refused (exit 2)
  PASS  add keeps the lower-case rule, and says so
  PASS  add of a name stored with capitals, the same address: NO CHANGE
  PASS  add of a name stored with capitals, another IPv4 address: refused (exit 3)
  PASS  add of a name stored with capitals, another IPv4 address: reason given
  PASS  add of a name stored with capitals, another IPv6 address: refused (exit 3)
  PASS  add of a name stored with capitals, another IPv6 address: reason given
  PASS    an address of the other family is added, in lower case
  PASS  an add while an apply with rollback is pending: refused (exit 3)
  PASS  an add while an apply with rollback is pending: reason given

## openwrt-dns-host-list (busybox ash)

  PASS  list: a record by hand, one of ours, the result line
  PASS  --json
  PASS  an extra argument refused

## openwrt-dns-host-change (busybox ash)

  PASS  dns-host 'add --name Nas --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name nas..lan --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name .nas --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name nas. --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name -nas --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name nas-.lan --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name na_s --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name a234567890123456789012345678901234567890123456789012345678901234.lan --address 192.0.2.30' refused (exit 2)
  PASS  dns-host 'add --name nas --address 192.0.2.300' refused (exit 2)
  PASS  dns-host 'add --name nas --address 2001:db8::/64' refused (exit 2)
  PASS  dns-host 'add --name nas --address nas' refused (exit 2)
  PASS  dns-host 'add --name nas' refused (exit 2)
  PASS  dns-host 'remove --address 192.0.2.20' refused (exit 2)
  PASS  dns-host 'remove --name nas --bogus' refused (exit 2)
  PASS  dns-host 'list' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  add preview
  PASS    exit 10, no ubus call
  PASS  a section name taken: the next free one
  PASS  the same record again: NO CHANGE, exit 0
  PASS    the same in upper case too
  PASS  another IPv4 address for the name: refused (exit 3)
  PASS  another IPv4 address for the name: reason given
  PASS  another IPv6 address for the name: refused (exit 3)
  PASS  another IPv6 address for the name: reason given
  PASS  add: exit 0
  PASS    heading, changes, the record
  PASS    with rollback and the default window
  PASS    call order
  PASS    the state: op, token, check, health
  PASS    the state names the confirm
  PASS    the state checks the section and its address
  PASS    the state carries health=dns
  PASS    --window: the heading
  PASS    --window: to rpcd
  PASS    --window 5 refused (exit 2)
  PASS    no confirm in the window: a late confirm says ROLLED BACK
  PASS  remove both records of a name (one by hand: its real name)
  PASS  remove one record by address
  PASS    the state checks the section gone
  PASS  remove both: the state checks both gone
  PASS    health=dns
  PASS  remove of no such record: exit 4
  PASS    said
  PASS  remove --name Grandstream-cordless: found, the name printed as stored
  PASS  remove --name grandstream-cordless: found, the name printed as stored
  PASS  remove --name Grandstream-cordless --address 192.0.2.103: found, the name printed as stored
  PASS  remove --name grandstream-cordless --address 192.0.2.103: found, the name printed as stored
  PASS  remove --name archer-MR600: found, the name printed as stored
  PASS  remove --name archer-mr600: found, the name printed as stored
  PASS  remove --name archer-MR600 --address 192.0.2.2: found, the name printed as stored
  PASS  remove --name archer-mr600 --address 192.0.2.2: found, the name printed as stored
  PASS  remove --name NAS --address 192.0.2.20: found, the name printed as stored
  PASS  remove, another address: exit 4, the name as given
  PASS  remove, only the start of a stored name: exit 4
  PASS  dns-host 'remove --name Nas..lan' refused (exit 2)
  PASS  dns-host 'remove --name -Nas' refused (exit 2)
  PASS  dns-host 'remove --name Nas-.lan' refused (exit 2)
  PASS  dns-host 'remove --name Na_s' refused (exit 2)
  PASS  dns-host 'remove --name A234567890123456789012345678901234567890123456789012345678901234.lan' refused (exit 2)
  PASS  remove of a name ending in a newline refused (exit 2)
  PASS  add keeps the lower-case rule, and says so
  PASS  add of a name stored with capitals, the same address: NO CHANGE
  PASS  add of a name stored with capitals, another IPv4 address: refused (exit 3)
  PASS  add of a name stored with capitals, another IPv4 address: reason given
  PASS  add of a name stored with capitals, another IPv6 address: refused (exit 3)
  PASS  add of a name stored with capitals, another IPv6 address: reason given
  PASS    an address of the other family is added, in lower case
  PASS  an add while an apply with rollback is pending: refused (exit 3)
  PASS  an add while an apply with rollback is pending: reason given

## openwrt-port-forward-list (sh)

  PASS  list: by hand, ours (proto list joined by ,); SNAT left out
  PASS  --json

## openwrt-port-forward-change: arguments (sh)

  PASS  port-forward add --name Web refused (exit 2)
  PASS  port-forward add --name web_ refused (exit 2)
  PASS  port-forward add --name a__b refused (exit 2)
  PASS  port-forward add --name abcdefghijabcdefghijk refused (exit 2)
  PASS  port-forward add --zone w-an refused (exit 2)
  PASS  port-forward add --zone abcdefghijkl refused (exit 2)
  PASS  port-forward add --proto sctp refused (exit 2)
  PASS  port-forward add --proto all refused (exit 2)
  PASS  port-forward add --port 0 refused (exit 2)
  PASS  port-forward add --port 65536 refused (exit 2)
  PASS  port-forward add --port 10-5 refused (exit 2)
  PASS  port-forward add --port 5-5 refused (exit 2)
  PASS  port-forward add --port 8080- refused (exit 2)
  PASS  port-forward add --to 192.0.2 refused (exit 2)
  PASS  port-forward add --to 2001:db8::1 refused (exit 2)
  PASS  port-forward add --to-port 0 refused (exit 2)
  PASS  port-forward add --from 203.0.113.0/33 refused (exit 2)
  PASS  port-forward add --from 203.0.113.5,203.0.113.5 refused (exit 2)
  PASS  port-forward add --from 203.0.113.5,,203.0.113.6 refused (exit 2)
  PASS  port-forward add --from 1.0.0.1,1.0.0.2,1.0.0.3,1.0.0.4,1.0.0.5,1.0.0.6,1.0.0.7,1.0.0.8,1.0.0.9 refused (exit 2)
  PASS  port-forward add --from 2001:db8::/48 refused (exit 2)
  PASS  port-forward add --window 9 refused (exit 2)
  PASS  port-forward add --bogus x refused (exit 2)
  PASS  --to-port with a port range refused
  PASS  add without --port refused
  PASS  remove with --zone refused
  PASS  no ubus call for any usage error

## openwrt-port-forward-change: preview and refusals (sh)

  PASS  preview exits 10
  PASS  preview: one section per source, the inner zone found
  PASS  preview made no ubus call
  PASS  a range, tcpudp, no --to-port: inner ports = outer
  PASS    proto as fw4 writes it
  PASS    no src_ip without --from
  PASS  udp over a tcp forward's port: no conflict
  PASS  a zone that does not exist: refused (exit 3)
  PASS  a zone that does not exist: reason given
  PASS  an inner address in no network (a live address only): refused (exit 3)
  PASS  an inner address in no network (a live address only): reason given
  PASS  the router's own address: refused (exit 3)
  PASS  the router's own address: reason given
  PASS  a broadcast address: refused (exit 3)
  PASS  a broadcast address: reason given
  PASS  a network in no zone: refused (exit 3)
  PASS  a network in no zone: reason given
  PASS  an inner address in the outer zone: refused (exit 3)
  PASS  an inner address in the outer zone: reason given
  PASS  a port a hand-made forward has: refused (exit 3)
  PASS  a port a hand-made forward has: reason given
  PASS  a port another forward of ours has (tcpudp): refused (exit 3)
  PASS  a port another forward of ours has (tcpudp): reason given
  PASS  a forward of that name, made otherwise: refused (exit 3)
  PASS  a forward of that name, made otherwise: reason given
  PASS  no change staged for any refusal
  PASS  the same forward again: NO CHANGE, exit 0
  PASS    says so and shows it
  PASS    nothing staged or applied

## openwrt-port-forward-change: apply, confirm, remove (sh)

  PASS  add exits 0
  PASS  heading names the confirm
  PASS  call order
  PASS  applied with rollback
  PASS  state: kind, name, check
  PASS  status names it
  PASS  a second change while it is pending: refused
  PASS    naming it
  PASS    so is a dns host change
  PASS  confirm web
  PASS  rpcd's window passed, no cepf_web in the config: too late
  PASS  rpcd lost it, cepf_web in the config: KEPT (the state's check)
  PASS  remove preview
  PASS  remove applied
  PASS    state check: gone
  PASS  rollback dns
  PASS  remove of a hand-made forward: refused (exit 3)
  PASS  remove of a hand-made forward: reason given
  PASS  remove of no such forward: exit 4
  PASS    said
  PASS  an apply failure: exit 1, no state

## openwrt-port-forward-list (busybox ash)

  PASS  list: by hand, ours (proto list joined by ,); SNAT left out
  PASS  --json

## openwrt-port-forward-change: arguments (busybox ash)

  PASS  port-forward add --name Web refused (exit 2)
  PASS  port-forward add --name web_ refused (exit 2)
  PASS  port-forward add --name a__b refused (exit 2)
  PASS  port-forward add --name abcdefghijabcdefghijk refused (exit 2)
  PASS  port-forward add --zone w-an refused (exit 2)
  PASS  port-forward add --zone abcdefghijkl refused (exit 2)
  PASS  port-forward add --proto sctp refused (exit 2)
  PASS  port-forward add --proto all refused (exit 2)
  PASS  port-forward add --port 0 refused (exit 2)
  PASS  port-forward add --port 65536 refused (exit 2)
  PASS  port-forward add --port 10-5 refused (exit 2)
  PASS  port-forward add --port 5-5 refused (exit 2)
  PASS  port-forward add --port 8080- refused (exit 2)
  PASS  port-forward add --to 192.0.2 refused (exit 2)
  PASS  port-forward add --to 2001:db8::1 refused (exit 2)
  PASS  port-forward add --to-port 0 refused (exit 2)
  PASS  port-forward add --from 203.0.113.0/33 refused (exit 2)
  PASS  port-forward add --from 203.0.113.5,203.0.113.5 refused (exit 2)
  PASS  port-forward add --from 203.0.113.5,,203.0.113.6 refused (exit 2)
  PASS  port-forward add --from 1.0.0.1,1.0.0.2,1.0.0.3,1.0.0.4,1.0.0.5,1.0.0.6,1.0.0.7,1.0.0.8,1.0.0.9 refused (exit 2)
  PASS  port-forward add --from 2001:db8::/48 refused (exit 2)
  PASS  port-forward add --window 9 refused (exit 2)
  PASS  port-forward add --bogus x refused (exit 2)
  PASS  --to-port with a port range refused
  PASS  add without --port refused
  PASS  remove with --zone refused
  PASS  no ubus call for any usage error

## openwrt-port-forward-change: preview and refusals (busybox ash)

  PASS  preview exits 10
  PASS  preview: one section per source, the inner zone found
  PASS  preview made no ubus call
  PASS  a range, tcpudp, no --to-port: inner ports = outer
  PASS    proto as fw4 writes it
  PASS    no src_ip without --from
  PASS  udp over a tcp forward's port: no conflict
  PASS  a zone that does not exist: refused (exit 3)
  PASS  a zone that does not exist: reason given
  PASS  an inner address in no network (a live address only): refused (exit 3)
  PASS  an inner address in no network (a live address only): reason given
  PASS  the router's own address: refused (exit 3)
  PASS  the router's own address: reason given
  PASS  a broadcast address: refused (exit 3)
  PASS  a broadcast address: reason given
  PASS  a network in no zone: refused (exit 3)
  PASS  a network in no zone: reason given
  PASS  an inner address in the outer zone: refused (exit 3)
  PASS  an inner address in the outer zone: reason given
  PASS  a port a hand-made forward has: refused (exit 3)
  PASS  a port a hand-made forward has: reason given
  PASS  a port another forward of ours has (tcpudp): refused (exit 3)
  PASS  a port another forward of ours has (tcpudp): reason given
  PASS  a forward of that name, made otherwise: refused (exit 3)
  PASS  a forward of that name, made otherwise: reason given
  PASS  no change staged for any refusal
  PASS  the same forward again: NO CHANGE, exit 0
  PASS    says so and shows it
  PASS    nothing staged or applied

## openwrt-port-forward-change: apply, confirm, remove (busybox ash)

  PASS  add exits 0
  PASS  heading names the confirm
  PASS  call order
  PASS  applied with rollback
  PASS  state: kind, name, check
  PASS  status names it
  PASS  a second change while it is pending: refused
  PASS    naming it
  PASS    so is a dns host change
  PASS  confirm web
  PASS  rpcd's window passed, no cepf_web in the config: too late
  PASS  rpcd lost it, cepf_web in the config: KEPT (the state's check)
  PASS  remove preview
  PASS  remove applied
  PASS    state check: gone
  PASS  rollback dns
  PASS  remove of a hand-made forward: refused (exit 3)
  PASS  remove of a hand-made forward: reason given
  PASS  remove of no such forward: exit 4
  PASS    said
  PASS  an apply failure: exit 1, no state

## openwrt-firewall-rule-list (sh)

  PASS  list: by hand (to the router), ours (IPv6), a block
  PASS  --json: lists as arrays
  PASS  --json parses

## openwrt-firewall-rule-change: arguments (sh)

  PASS  rule add --name Ssh6 refused (exit 2)
  PASS  rule add --name ssh__6 refused (exit 2)
  PASS  rule add --src a-b refused (exit 2)
  PASS  rule add --dest a-b refused (exit 2)
  PASS  rule add --target allow refused (exit 2)
  PASS  rule add --proto sctp refused (exit 2)
  PASS  rule add --port 0 refused (exit 2)
  PASS  rule add --port 23-22 refused (exit 2)
  PASS  rule add --src-ip 2001:db8::/129 refused (exit 2)
  PASS  rule add --src-ip 192.0.2.0/33 refused (exit 2)
  PASS  rule add --src-ip host.example refused (exit 2)
  PASS  rule add --src-ip 2001:db8:5::/48,2001:db8:5::/48 refused (exit 2)
  PASS  rule add --src-ip 192.0.2.1/24/1 refused (exit 2)
  PASS  rule add --dest-ip 192.0.2.20 refused (exit 2)
  PASS  rule add --family 5 refused (exit 2)
  PASS  rule add --family 4 refused (exit 2)
  PASS  rule add --window 601 refused (exit 2)
  PASS  rule add --bogus x refused (exit 2)
  PASS  rule add --src-mac refused (exit 2)
  PASS  rule 'add --name r1 --src wan --dest lan' refused (exit 2)
  PASS  rule 'add --name r1 --src wan --target accept' refused (exit 2)
  PASS  rule 'add --name r1 --src wan --dest lan --target accept --port 22' refused (exit 2)
  PASS  rule 'add --name r1 --src wan --dest lan --target accept --proto icmp --port 22' refused (exit 2)
  PASS  rule 'add --name r1 --src wan --dest lan --target accept --src-ip 1.0.0.1,1.0.0.2,1.0.0.3,1.0.0.4,1.0.0.5,1.0.0.6,1.0.0.7,1.0.0.8,1.0.0.9,1.0.0.10,1.0.0.11,1.0.0.12,1.0.0.13,1.0.0.14,1.0.0.15,1.0.0.16,1.0.0.17' refused (exit 2)
  PASS  rule 'add --name r1 --src wan --dest lan --target accept --src-ip 203.0.113.5 --dest-ip 2001:db8::20' refused (exit 2)
  PASS  rule 'add --name r1 --src wan --dest lan --target accept --src-ip 2001:db8::5 --family 4' refused (exit 2)
  PASS  rule 'remove --name r1 --src wan' refused (exit 2)
  PASS  rule 'remove --name r1 --src-mac aa:bb:cc:00:00:05' refused (exit 2)
  PASS  rule 'remove' refused (exit 2)
  PASS  port list '80,443,0,7443' refused (exit 2)
  PASS    names '--port: 0 is not a port 1-65535'
  PASS  port list '80,65536' refused (exit 2)
  PASS    names '--port: 65536 is not a port 1-65535'
  PASS  port list '80,http' refused (exit 2)
  PASS    names '--port: http is not a port 1-65535'
  PASS  port list '80,080' refused (exit 2)
  PASS    names '--port: 080 is not a port 1-65535'
  PASS  port list '80,8010-8000' refused (exit 2)
  PASS    names '--port: 8010-8000 runs backwards'
  PASS  port list '80,1-2-3' refused (exit 2)
  PASS    names '--port: 1-2-3 is not a port or a range P1-P2'
  PASS  port list '80,8000-x' refused (exit 2)
  PASS    names '--port: 8000-x is not a range P1-P2'
  PASS  port list '80,443,80' refused (exit 2)
  PASS    names '--port names 80 twice'
  PASS  port list '8000-8010,8000-8010' refused (exit 2)
  PASS    names '--port names 8000-8010 twice'
  PASS  port list '8000-8010,8005' refused (exit 2)
  PASS    names '--port: 8005 overlaps 8000-8010'
  PASS  port list '8005,8000-8010' refused (exit 2)
  PASS    names '--port: 8000-8010 overlaps 8005'
  PASS  port list '8000-8010,8010-8020' refused (exit 2)
  PASS    names '--port: 8010-8020 overlaps 8000-8010'
  PASS  port list '80,,443' refused (exit 2)
  PASS    names '--port: an empty entry'
  PASS  port list '80,443,' refused (exit 2)
  PASS    names '--port: an empty entry'
  PASS  port list ',80' refused (exit 2)
  PASS    names '--port: an empty entry'
  PASS  port list '1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17' refused (exit 2)
  PASS    names '--port: at most 16 ports or ranges'
  PASS  MAC list '' refused (exit 2)
  PASS    says '--src-mac: an empty entry'
  PASS  MAC list 'aa:bb:cc:00:00:05,' refused (exit 2)
  PASS    says '--src-mac: an empty entry'
  PASS  MAC list ',aa:bb:cc:00:00:05' refused (exit 2)
  PASS    says '--src-mac: an empty entry'
  PASS  MAC list 'aa:bb:cc:00:00:05,,aa:bb:cc:00:00:06' refused (exit 2)
  PASS    says '--src-mac: an empty entry'
  PASS  MAC list 'aa:bb:cc:00:00' refused (exit 2)
  PASS    says '--src-mac: aa:bb:cc:00:00 is not six pairs'
  PASS  MAC list 'aa:bb:cc:00:00:05:06' refused (exit 2)
  PASS    says '--src-mac: aa:bb:cc:00:00:05:06 is not six pairs'
  PASS  MAC list 'aa:bb:cc:0:0:5' refused (exit 2)
  PASS    says '--src-mac: aa:bb:cc:0:0:5 is not six pairs'
  PASS  MAC list 'aa-bb-cc-00-00-05' refused (exit 2)
  PASS    says '--src-mac: aa-bb-cc-00-00-05 is not six pairs'
  PASS  MAC list 'aabbcc000005' refused (exit 2)
  PASS    says '--src-mac: aabbcc000005 is not six pairs'
  PASS  MAC list 'aa:bb:cc:00:00:0g' refused (exit 2)
  PASS    says '--src-mac: aa:bb:cc:00:00:0g is not six pairs'
  PASS  MAC list '!aa:bb:cc:00:00:05' refused (exit 2)
  PASS    says '--src-mac: !aa:bb:cc:00:00:05 is not six pairs'
  PASS  MAC list 'aa:bb:cc:00:00:05 aa:bb:cc:00:00:06' refused (exit 2)
  PASS    says 'is not six pairs'
  PASS  MAC list 'aa:bb:cc:00:00:05,192.0.2.10' refused (exit 2)
  PASS    says '--src-mac: 192.0.2.10 is not six pairs'
  PASS  MAC list 'aa:bb:cc:00:00:05,aa:bb:cc:00:00:06,aa:bb:cc:00:00:05' refused (exit 2)
  PASS    says '--src-mac names aa:bb:cc:00:00:05 twice'
  PASS  MAC list 'aa:bb:cc:00:00:05,AA:BB:CC:00:00:05' refused (exit 2)
  PASS    says '--src-mac names aa:bb:cc:00:00:05 twice'
  PASS  MAC list 'aa:bb:cc:00:01:00,aa:bb:cc:00:01:01,aa:bb:cc:00:01:02,aa:bb:cc:00:01:03,aa:bb:cc:00:01:04,aa:bb:cc:00:01:05,aa:bb:cc:00:01:06,aa:bb:cc:00:01:07,aa:bb:cc:00:01:08,aa:bb:cc:00:01:09,aa:bb:cc:00:01:0a,aa:bb:cc:00:01:0b,aa:bb:cc:00:01:0c,aa:bb:cc:00:01:0d,aa:bb:cc:00:01:0e,aa:bb:cc:00:01:0f,aa:bb:cc:00:01:10' refused (exit 2)
  PASS    says '--src-mac: at most 16 MAC addresses'
  PASS  the usage says what a MAC can and cannot do
  PASS  a port list needs tcp, udp or tcpudp (exit 2)
  PASS  the usage names the name rule
  PASS  a name of 22 characters refused (exit 2)
  PASS    the reason names the limit
  PASS  no ubus call for any usage error

## openwrt-firewall-rule-change: preview and refusals (sh)

  PASS  an inbound IPv6 rule naming the outside hosts
  PASS    exit 10, no ubus call
  PASS  a rule to the router: no dest, no family
  PASS  mixed families: no family option
  PASS    proto any
  PASS  --family 6 without addresses
  PASS  IPv4 addresses: family ipv4, tcpudp, a range
  PASS    tcp udp
  PASS    the range as given
  PASS  a port list: one rule, one dest_port naming every port
  PASS    exit 10
  PASS  ports and ranges mixed, in the order given
  PASS  a rule by one MAC: a src_mac list, lower case, no family
  PASS    exit 10, no ubus call
  PASS  several MACs with addresses and ports: in the order given, the family the addresses'
  PASS  a MAC with --family 6: the family is ipv6
  PASS  a MAC with --family 4: the family is ipv4
  PASS  a MAC with --src-ip 2001:db8::5: the family is ipv6
  PASS  a MAC with --src-ip 192.0.2.10,2001:db8::5: the family is none
  PASS  a MAC with --proto icmp: the family is none
  PASS  a MAC with --proto tcpudp --port 53: the family is none
  PASS  16 MACs are accepted, one add_list each
  PASS  a source zone that does not exist: refused (exit 3)
  PASS  a source zone that does not exist: reason given
  PASS  a destination zone that does not exist: refused (exit 3)
  PASS  a destination zone that does not exist: reason given
  PASS  a rule of that name, made otherwise: refused (exit 3)
  PASS  a rule of that name, made otherwise: reason given
  PASS  no change staged for any refusal
  PASS  the same rule again: NO CHANGE, exit 0
  PASS    nothing staged or applied
  PASS  a port list rule again: NO CHANGE, exit 0
  PASS    nothing staged or applied
  PASS  the same name, the ports in another order: refused (exit 3)
  PASS  the same name, the ports in another order: reason given
  PASS  rule list prints the port list back as given
  PASS    --json: the uci value
  PASS  a rule by MAC again, in another case: NO CHANGE, exit 0
  PASS    nothing staged or applied
  PASS  the same name, another MAC: refused (exit 3)
  PASS  the same name, another MAC: reason given
  PASS  the same name, no MAC: refused (exit 3)
  PASS  the same name, no MAC: reason given
  PASS  rule list shows every MAC
  PASS    --json: an array

## openwrt-firewall-rule-change: apply, confirm, remove (sh)

  PASS  add exits 0
  PASS  heading names the confirm
  PASS  a list staged as one array
  PASS  applied with rollback
  PASS  state
  PASS  confirm
  PASS  remove ours
  PASS    state check: gone
  PASS  rollback on request
  PASS  remove of a hand-made rule: refused (exit 3)
  PASS  remove of a hand-made rule: reason given
  PASS  remove of no such rule: exit 4
  PASS  a port list applies as one rule, one window
  PASS    one dest_port staged
  PASS    one apply with rollback
  PASS  a rule by MAC applies with rollback
  PASS    the MACs staged as one array
  PASS    confirmed

## openwrt-firewall-rule-list (busybox ash)

  PASS  list: by hand (to the router), ours (IPv6), a block
  PASS  --json: lists as arrays
  PASS  --json parses

## openwrt-firewall-rule-change: arguments (busybox ash)

  PASS  rule add --name Ssh6 refused (exit 2)
  PASS  rule add --name ssh__6 refused (exit 2)
  PASS  rule add --src a-b refused (exit 2)
  PASS  rule add --dest a-b refused (exit 2)
  PASS  rule add --target allow refused (exit 2)
  PASS  rule add --proto sctp refused (exit 2)
  PASS  rule add --port 0 refused (exit 2)
  PASS  rule add --port 23-22 refused (exit 2)
  PASS  rule add --src-ip 2001:db8::/129 refused (exit 2)
  PASS  rule add --src-ip 192.0.2.0/33 refused (exit 2)
  PASS  rule add --src-ip host.example refused (exit 2)
  PASS  rule add --src-ip 2001:db8:5::/48,2001:db8:5::/48 refused (exit 2)
  PASS  rule add --src-ip 192.0.2.1/24/1 refused (exit 2)
  PASS  rule add --dest-ip 192.0.2.20 refused (exit 2)
  PASS  rule add --family 5 refused (exit 2)
  PASS  rule add --family 4 refused (exit 2)
  PASS  rule add --window 601 refused (exit 2)
  PASS  rule add --bogus x refused (exit 2)
  PASS  rule add --src-mac refused (exit 2)
  PASS  rule 'add --name r1 --src wan --dest lan' refused (exit 2)
  PASS  rule 'add --name r1 --src wan --target accept' refused (exit 2)
  PASS  rule 'add --name r1 --src wan --dest lan --target accept --port 22' refused (exit 2)
  PASS  rule 'add --name r1 --src wan --dest lan --target accept --proto icmp --port 22' refused (exit 2)
  PASS  rule 'add --name r1 --src wan --dest lan --target accept --src-ip 1.0.0.1,1.0.0.2,1.0.0.3,1.0.0.4,1.0.0.5,1.0.0.6,1.0.0.7,1.0.0.8,1.0.0.9,1.0.0.10,1.0.0.11,1.0.0.12,1.0.0.13,1.0.0.14,1.0.0.15,1.0.0.16,1.0.0.17' refused (exit 2)
  PASS  rule 'add --name r1 --src wan --dest lan --target accept --src-ip 203.0.113.5 --dest-ip 2001:db8::20' refused (exit 2)
  PASS  rule 'add --name r1 --src wan --dest lan --target accept --src-ip 2001:db8::5 --family 4' refused (exit 2)
  PASS  rule 'remove --name r1 --src wan' refused (exit 2)
  PASS  rule 'remove --name r1 --src-mac aa:bb:cc:00:00:05' refused (exit 2)
  PASS  rule 'remove' refused (exit 2)
  PASS  port list '80,443,0,7443' refused (exit 2)
  PASS    names '--port: 0 is not a port 1-65535'
  PASS  port list '80,65536' refused (exit 2)
  PASS    names '--port: 65536 is not a port 1-65535'
  PASS  port list '80,http' refused (exit 2)
  PASS    names '--port: http is not a port 1-65535'
  PASS  port list '80,080' refused (exit 2)
  PASS    names '--port: 080 is not a port 1-65535'
  PASS  port list '80,8010-8000' refused (exit 2)
  PASS    names '--port: 8010-8000 runs backwards'
  PASS  port list '80,1-2-3' refused (exit 2)
  PASS    names '--port: 1-2-3 is not a port or a range P1-P2'
  PASS  port list '80,8000-x' refused (exit 2)
  PASS    names '--port: 8000-x is not a range P1-P2'
  PASS  port list '80,443,80' refused (exit 2)
  PASS    names '--port names 80 twice'
  PASS  port list '8000-8010,8000-8010' refused (exit 2)
  PASS    names '--port names 8000-8010 twice'
  PASS  port list '8000-8010,8005' refused (exit 2)
  PASS    names '--port: 8005 overlaps 8000-8010'
  PASS  port list '8005,8000-8010' refused (exit 2)
  PASS    names '--port: 8000-8010 overlaps 8005'
  PASS  port list '8000-8010,8010-8020' refused (exit 2)
  PASS    names '--port: 8010-8020 overlaps 8000-8010'
  PASS  port list '80,,443' refused (exit 2)
  PASS    names '--port: an empty entry'
  PASS  port list '80,443,' refused (exit 2)
  PASS    names '--port: an empty entry'
  PASS  port list ',80' refused (exit 2)
  PASS    names '--port: an empty entry'
  PASS  port list '1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17' refused (exit 2)
  PASS    names '--port: at most 16 ports or ranges'
  PASS  MAC list '' refused (exit 2)
  PASS    says '--src-mac: an empty entry'
  PASS  MAC list 'aa:bb:cc:00:00:05,' refused (exit 2)
  PASS    says '--src-mac: an empty entry'
  PASS  MAC list ',aa:bb:cc:00:00:05' refused (exit 2)
  PASS    says '--src-mac: an empty entry'
  PASS  MAC list 'aa:bb:cc:00:00:05,,aa:bb:cc:00:00:06' refused (exit 2)
  PASS    says '--src-mac: an empty entry'
  PASS  MAC list 'aa:bb:cc:00:00' refused (exit 2)
  PASS    says '--src-mac: aa:bb:cc:00:00 is not six pairs'
  PASS  MAC list 'aa:bb:cc:00:00:05:06' refused (exit 2)
  PASS    says '--src-mac: aa:bb:cc:00:00:05:06 is not six pairs'
  PASS  MAC list 'aa:bb:cc:0:0:5' refused (exit 2)
  PASS    says '--src-mac: aa:bb:cc:0:0:5 is not six pairs'
  PASS  MAC list 'aa-bb-cc-00-00-05' refused (exit 2)
  PASS    says '--src-mac: aa-bb-cc-00-00-05 is not six pairs'
  PASS  MAC list 'aabbcc000005' refused (exit 2)
  PASS    says '--src-mac: aabbcc000005 is not six pairs'
  PASS  MAC list 'aa:bb:cc:00:00:0g' refused (exit 2)
  PASS    says '--src-mac: aa:bb:cc:00:00:0g is not six pairs'
  PASS  MAC list '!aa:bb:cc:00:00:05' refused (exit 2)
  PASS    says '--src-mac: !aa:bb:cc:00:00:05 is not six pairs'
  PASS  MAC list 'aa:bb:cc:00:00:05 aa:bb:cc:00:00:06' refused (exit 2)
  PASS    says 'is not six pairs'
  PASS  MAC list 'aa:bb:cc:00:00:05,192.0.2.10' refused (exit 2)
  PASS    says '--src-mac: 192.0.2.10 is not six pairs'
  PASS  MAC list 'aa:bb:cc:00:00:05,aa:bb:cc:00:00:06,aa:bb:cc:00:00:05' refused (exit 2)
  PASS    says '--src-mac names aa:bb:cc:00:00:05 twice'
  PASS  MAC list 'aa:bb:cc:00:00:05,AA:BB:CC:00:00:05' refused (exit 2)
  PASS    says '--src-mac names aa:bb:cc:00:00:05 twice'
  PASS  MAC list 'aa:bb:cc:00:01:00,aa:bb:cc:00:01:01,aa:bb:cc:00:01:02,aa:bb:cc:00:01:03,aa:bb:cc:00:01:04,aa:bb:cc:00:01:05,aa:bb:cc:00:01:06,aa:bb:cc:00:01:07,aa:bb:cc:00:01:08,aa:bb:cc:00:01:09,aa:bb:cc:00:01:0a,aa:bb:cc:00:01:0b,aa:bb:cc:00:01:0c,aa:bb:cc:00:01:0d,aa:bb:cc:00:01:0e,aa:bb:cc:00:01:0f,aa:bb:cc:00:01:10' refused (exit 2)
  PASS    says '--src-mac: at most 16 MAC addresses'
  PASS  the usage says what a MAC can and cannot do
  PASS  a port list needs tcp, udp or tcpudp (exit 2)
  PASS  the usage names the name rule
  PASS  a name of 22 characters refused (exit 2)
  PASS    the reason names the limit
  PASS  no ubus call for any usage error

## openwrt-firewall-rule-change: preview and refusals (busybox ash)

  PASS  an inbound IPv6 rule naming the outside hosts
  PASS    exit 10, no ubus call
  PASS  a rule to the router: no dest, no family
  PASS  mixed families: no family option
  PASS    proto any
  PASS  --family 6 without addresses
  PASS  IPv4 addresses: family ipv4, tcpudp, a range
  PASS    tcp udp
  PASS    the range as given
  PASS  a port list: one rule, one dest_port naming every port
  PASS    exit 10
  PASS  ports and ranges mixed, in the order given
  PASS  a rule by one MAC: a src_mac list, lower case, no family
  PASS    exit 10, no ubus call
  PASS  several MACs with addresses and ports: in the order given, the family the addresses'
  PASS  a MAC with --family 6: the family is ipv6
  PASS  a MAC with --family 4: the family is ipv4
  PASS  a MAC with --src-ip 2001:db8::5: the family is ipv6
  PASS  a MAC with --src-ip 192.0.2.10,2001:db8::5: the family is none
  PASS  a MAC with --proto icmp: the family is none
  PASS  a MAC with --proto tcpudp --port 53: the family is none
  PASS  16 MACs are accepted, one add_list each
  PASS  a source zone that does not exist: refused (exit 3)
  PASS  a source zone that does not exist: reason given
  PASS  a destination zone that does not exist: refused (exit 3)
  PASS  a destination zone that does not exist: reason given
  PASS  a rule of that name, made otherwise: refused (exit 3)
  PASS  a rule of that name, made otherwise: reason given
  PASS  no change staged for any refusal
  PASS  the same rule again: NO CHANGE, exit 0
  PASS    nothing staged or applied
  PASS  a port list rule again: NO CHANGE, exit 0
  PASS    nothing staged or applied
  PASS  the same name, the ports in another order: refused (exit 3)
  PASS  the same name, the ports in another order: reason given
  PASS  rule list prints the port list back as given
  PASS    --json: the uci value
  PASS  a rule by MAC again, in another case: NO CHANGE, exit 0
  PASS    nothing staged or applied
  PASS  the same name, another MAC: refused (exit 3)
  PASS  the same name, another MAC: reason given
  PASS  the same name, no MAC: refused (exit 3)
  PASS  the same name, no MAC: reason given
  PASS  rule list shows every MAC
  PASS    --json: an array

## openwrt-firewall-rule-change: apply, confirm, remove (busybox ash)

  PASS  add exits 0
  PASS  heading names the confirm
  PASS  a list staged as one array
  PASS  applied with rollback
  PASS  state
  PASS  confirm
  PASS  remove ours
  PASS    state check: gone
  PASS  rollback on request
  PASS  remove of a hand-made rule: refused (exit 3)
  PASS  remove of a hand-made rule: reason given
  PASS  remove of no such rule: exit 4
  PASS  a port list applies as one rule, one window
  PASS    one dest_port staged
  PASS    one apply with rollback
  PASS  a rule by MAC applies with rollback
  PASS    the MACs staged as one array
  PASS    confirmed

## openwrt-block-list (sh)

  PASS  list: our block only
  PASS  --json

## openwrt-block-change (sh)

  PASS  block 'block' refused (exit 2)
  PASS  block 'block --mac aa:bb:cc:00:00:05 --address 192.0.2.10' refused (exit 2)
  PASS  block 'block --mac aa:bb:cc:00:00' refused (exit 2)
  PASS  block 'block --address 192.0.2.256' refused (exit 2)
  PASS  block 'block --address 192.0.2.0/24' refused (exit 2)
  PASS  block 'block --mac aa:bb:cc:00:00:05 --zone w-an' refused (exit 2)
  PASS  block 'lift --mac aa:bb:cc:00:00:05 --zone wan' refused (exit 2)
  PASS  block 'block --mac aa:bb:cc:00:00:05 --bogus' refused (exit 2)
  PASS  block 'unblock --mac aa:bb:cc:00:00:05' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  block by MAC: preview
  PASS  block by IPv4 address: its section
  PASS    and family
  PASS  block by IPv6 address towards another zone
  PASS    family ipv6
  PASS  the same block again: NO CHANGE
  PASS  a client blocked towards another zone: refused (exit 3)
  PASS  a client blocked towards another zone: reason given
  PASS  a zone that does not exist: refused (exit 3)
  PASS  a zone that does not exist: reason given
  PASS  block: exit 0
  PASS    heading
  PASS    the changes are the preview's
  PASS    the block and the reload
  PASS    without rollback
  PASS    fw4 reloaded
  PASS    no state file
  PASS  fw4 reload failing: still exit 0, said
  PASS  lift
  PASS  lift of a client not blocked: exit 4
  PASS    said
  PASS  a block while an apply with rollback is pending: refused (exit 3)
  PASS  a block while an apply with rollback is pending: reason given

## openwrt-block-list (busybox ash)

  PASS  list: our block only
  PASS  --json

## openwrt-block-change (busybox ash)

  PASS  block 'block' refused (exit 2)
  PASS  block 'block --mac aa:bb:cc:00:00:05 --address 192.0.2.10' refused (exit 2)
  PASS  block 'block --mac aa:bb:cc:00:00' refused (exit 2)
  PASS  block 'block --address 192.0.2.256' refused (exit 2)
  PASS  block 'block --address 192.0.2.0/24' refused (exit 2)
  PASS  block 'block --mac aa:bb:cc:00:00:05 --zone w-an' refused (exit 2)
  PASS  block 'lift --mac aa:bb:cc:00:00:05 --zone wan' refused (exit 2)
  PASS  block 'block --mac aa:bb:cc:00:00:05 --bogus' refused (exit 2)
  PASS  block 'unblock --mac aa:bb:cc:00:00:05' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  block by MAC: preview
  PASS  block by IPv4 address: its section
  PASS    and family
  PASS  block by IPv6 address towards another zone
  PASS    family ipv6
  PASS  the same block again: NO CHANGE
  PASS  a client blocked towards another zone: refused (exit 3)
  PASS  a client blocked towards another zone: reason given
  PASS  a zone that does not exist: refused (exit 3)
  PASS  a zone that does not exist: reason given
  PASS  block: exit 0
  PASS    heading
  PASS    the changes are the preview's
  PASS    the block and the reload
  PASS    without rollback
  PASS    fw4 reloaded
  PASS    no state file
  PASS  fw4 reload failing: still exit 0, said
  PASS  lift
  PASS  lift of a client not blocked: exit 4
  PASS    said
  PASS  a block while an apply with rollback is pending: refused (exit 3)
  PASS  a block while an apply with rollback is pending: reason given

## openwrt-reboot (sh)

  PASS  reboot '' refused (exit 2)
  PASS  reboot 'now' refused (exit 2)
  PASS  reboot 'reboot --delay 2' refused (exit 2)
  PASS  reboot 'reboot --delay 61' refused (exit 2)
  PASS  reboot 'reboot --delay 05' refused (exit 2)
  PASS  reboot 'reboot --delay x' refused (exit 2)
  PASS  reboot 'reboot --delay' refused (exit 2)
  PASS  reboot 'reboot extra' refused (exit 2)
  PASS  preview
  PASS  an apply with rollback pending: refused (exit 3)
  PASS    saying why
  PASS  reboot: exit 0, the answer first
  PASS    the run returned before the reboot (0 s)
  PASS    no reboot yet
  PASS    logged
  PASS    the detached job rebooted once, after the delay

## openwrt-reboot (busybox ash)

  PASS  reboot '' refused (exit 2)
  PASS  reboot 'now' refused (exit 2)
  PASS  reboot 'reboot --delay 2' refused (exit 2)
  PASS  reboot 'reboot --delay 61' refused (exit 2)
  PASS  reboot 'reboot --delay 05' refused (exit 2)
  PASS  reboot 'reboot --delay x' refused (exit 2)
  PASS  reboot 'reboot --delay' refused (exit 2)
  PASS  reboot 'reboot extra' refused (exit 2)
  PASS  preview
  PASS  an apply with rollback pending: refused (exit 3)
  PASS    saying why
  PASS  reboot: exit 0, the answer first
  PASS    the run returned before the reboot (0 s)
  PASS    no reboot yet
  PASS    logged
  PASS    the detached job rebooted once, after the delay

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
  PASS  wifi: no network.wireless object: no Wi-Fi, not failed
  PASS    --json: netifd ok
  PASS  wifi: network.wireless there but its status fails: netifd failed
  PASS  wifi: no network object either: netifd failed

## openwrt-packages (sh)

  PASS  packages installed
  PASS  packages installed --json
  PASS  packages upgradable without lists: unknown, never none
  PASS    and opkg list-upgradable not run
  PASS  packages upgradable with lists
  PASS  packages: lists_dir from /etc/opkg.conf
  PASS  packages: opkg failing exits 1
  PASS  packages: unknown subcommand refused

## openwrt-packages on apk (sh)

  PASS  apk installed: name and version, versions with and without a release
  PASS  apk upgradable without an index: unknown, never none
  PASS    read offline; list --upgradable not run; no update
  PASS    --json: lists missing
  PASS  apk upgradable with an index
  PASS    never apk update
  PASS    every apk call offline
  PASS    --json
  PASS  apk failing exits 1, its words passed on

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
  PASS  wifi: no network.wireless object: no Wi-Fi, not failed
  PASS    --json: netifd ok
  PASS  wifi: network.wireless there but its status fails: netifd failed
  PASS  wifi: no network object either: netifd failed

## openwrt-packages (busybox ash)

  PASS  packages installed
  PASS  packages installed --json
  PASS  packages upgradable without lists: unknown, never none
  PASS    and opkg list-upgradable not run
  PASS  packages upgradable with lists
  PASS  packages: lists_dir from /etc/opkg.conf
  PASS  packages: opkg failing exits 1
  PASS  packages: unknown subcommand refused

## openwrt-packages on apk (busybox ash)

  PASS  apk installed: name and version, versions with and without a release
  PASS  apk upgradable without an index: unknown, never none
  PASS    read offline; list --upgradable not run; no update
  PASS    --json: lists missing
  PASS  apk upgradable with an index
  PASS    never apk update
  PASS    every apk call offline
  PASS    --json
  PASS  apk failing exits 1, its words passed on

## openwrt-vpn-change: arguments (sh)

  PASS  up without --interface: usage
  PASS  peer-add without --allowed-ips: usage
  PASS  a public key that is not one: usage
  PASS  a key without its = : usage
  PASS  a CIDR out of range: usage
  PASS  no --psk argument exists: usage
  PASS  an endpoint without a port: usage
  PASS  up takes no peer: usage
  PASS  an interface that is no token: usage

## openwrt-vpn-change: preview, refusals, not found (sh)

  PASS  preview exits 10
  PASS  preview heading says rollback and why
  PASS    the peer section
  PASS    the key in the standard alphabet
  PASS    both allowed IPs
  PASS    an IPv6 endpoint split at its last colon
  PASS    the port
  PASS    route
  PASS  preview stages nothing
  PASS  no such interface: 4
  PASS  not WireGuard: refused (exit 3)
  PASS  not WireGuard: reason given
  PASS  a key another peer has: refused (exit 3)
  PASS  a key another peer has: reason given
  PASS  remove of no such peer: 4
  PASS  up of an interface not disabled: 0
  PASS    NO CHANGE

## openwrt-vpn-change: apply with and without rollback (sh)

  PASS  down without context: applied with rollback
  PASS    call order
  PASS    state: kind, name, check
  PASS  confirm keeps it
  PASS  the dispatcher on mgmt: applied at once
  PASS    without rollback
  PASS    nothing pending
  PASS  the dispatcher through wg0: rollback
  PASS  the same peer again: 0
  PASS    NO CHANGE
  PASS    its pre-shared key not shown
  PASS  the peer name with other values: refused (exit 3)
  PASS  the peer name with other values: reason given
  PASS  a peer added at once: the interface set up again
  PASS    by ifup
  PASS  psk-clear preview
  PASS  peer-remove preview deletes the section
  PASS  remove of a peer made by hand: refused (exit 3)
  PASS  remove of a peer made by hand: reason given

## openwrt-vpn-psk (sh)

  PASS  no key on stdin: usage
  PASS    says where the key comes from
  PASS  not a key: usage
  PASS    the input not echoed
  PASS  preview exits 10
  PASS    the key left out
  PASS    the key not shown
  PASS  set exits 0
  PASS    applied with rollback (no context)
  PASS    the key not in the output
  PASS    the key on no command line
  PASS    staged by ucode from stdin, standard alphabet
  PASS    with rpcd's uci set in the run's own session
  PASS    call order (the key staged between grant and apply)
  PASS    no uci -t (rpcd 2026.10.04 reads no change folder written by another)
  PASS    no change folder made under /var/run/rpcd
  PASS    the interface set up again for its peers
  PASS    by ifup
  PASS  staging the key fails: exit 1
  PASS    the reason, the key not named
  PASS    the key not in the output
  PASS    the session destroyed, nothing applied
  PASS    nothing pending
  PASS    no change folder left under /var/run/rpcd
  PASS  the dispatcher on mgmt: applied at once
  PASS    without rollback
  PASS    the key staged by ucode first
  PASS    the key staged once
  PASS  no ucode: exit 1
  PASS    names the packages
  PASS    the session destroyed, nothing applied
  PASS  the same key again: NO CHANGE
  PASS  no such peer: 4
  PASS  not WireGuard: 3

## openwrt-vpn-change: arguments (busybox ash)

  PASS  up without --interface: usage
  PASS  peer-add without --allowed-ips: usage
  PASS  a public key that is not one: usage
  PASS  a key without its = : usage
  PASS  a CIDR out of range: usage
  PASS  no --psk argument exists: usage
  PASS  an endpoint without a port: usage
  PASS  up takes no peer: usage
  PASS  an interface that is no token: usage

## openwrt-vpn-change: preview, refusals, not found (busybox ash)

  PASS  preview exits 10
  PASS  preview heading says rollback and why
  PASS    the peer section
  PASS    the key in the standard alphabet
  PASS    both allowed IPs
  PASS    an IPv6 endpoint split at its last colon
  PASS    the port
  PASS    route
  PASS  preview stages nothing
  PASS  no such interface: 4
  PASS  not WireGuard: refused (exit 3)
  PASS  not WireGuard: reason given
  PASS  a key another peer has: refused (exit 3)
  PASS  a key another peer has: reason given
  PASS  remove of no such peer: 4
  PASS  up of an interface not disabled: 0
  PASS    NO CHANGE

## openwrt-vpn-change: apply with and without rollback (busybox ash)

  PASS  down without context: applied with rollback
  PASS    call order
  PASS    state: kind, name, check
  PASS  confirm keeps it
  PASS  the dispatcher on mgmt: applied at once
  PASS    without rollback
  PASS    nothing pending
  PASS  the dispatcher through wg0: rollback
  PASS  the same peer again: 0
  PASS    NO CHANGE
  PASS    its pre-shared key not shown
  PASS  the peer name with other values: refused (exit 3)
  PASS  the peer name with other values: reason given
  PASS  a peer added at once: the interface set up again
  PASS    by ifup
  PASS  psk-clear preview
  PASS  peer-remove preview deletes the section
  PASS  remove of a peer made by hand: refused (exit 3)
  PASS  remove of a peer made by hand: reason given

## openwrt-vpn-psk (busybox ash)

  PASS  no key on stdin: usage
  PASS    says where the key comes from
  PASS  not a key: usage
  PASS    the input not echoed
  PASS  preview exits 10
  PASS    the key left out
  PASS    the key not shown
  PASS  set exits 0
  PASS    applied with rollback (no context)
  PASS    the key not in the output
  PASS    the key on no command line
  PASS    staged by ucode from stdin, standard alphabet
  PASS    with rpcd's uci set in the run's own session
  PASS    call order (the key staged between grant and apply)
  PASS    no uci -t (rpcd 2026.10.04 reads no change folder written by another)
  PASS    no change folder made under /var/run/rpcd
  PASS    the interface set up again for its peers
  PASS    by ifup
  PASS  staging the key fails: exit 1
  PASS    the reason, the key not named
  PASS    the key not in the output
  PASS    the session destroyed, nothing applied
  PASS    nothing pending
  PASS    no change folder left under /var/run/rpcd
  PASS  the dispatcher on mgmt: applied at once
  PASS    without rollback
  PASS    the key staged by ucode first
  PASS    the key staged once
  PASS  no ucode: exit 1
  PASS    names the packages
  PASS    the session destroyed, nothing applied
  PASS  the same key again: NO CHANGE
  PASS  no such peer: 4
  PASS  not WireGuard: 3

## openwrt-interface-config (sh)

  PASS  show exits 0
  PASS    proto and device
  PASS    live MTU
  PASS    live MAC
  PASS    dispatcher unknown without context
  PASS  json: the dispatcher arrives on mgmt
  PASS    valid JSON
  PASS  no such interface: 4

## openwrt-interface-change (sh)

  PASS  MTU below 68: usage
  PASS  static without prefix: usage
  PASS  dhcp with gateway: usage
  PASS  mac and reset: usage
  PASS  no context and no --window: refused
  PASS    the rule stated
  PASS  the dispatcher's interface without --window: refused
  PASS    naming it
  PASS  another interface: applied with rollback
  PASS    the MTU
  PASS    state check
  PASS  too late but in place: KEPT
  PASS  the dispatcher's interface with --window: applied
  PASS    with that window
  PASS  address of a PPPoE interface: refused (exit 3)
  PASS  address of a PPPoE interface: reason given
  PASS  an overlapping static address: refused (exit 3)
  PASS  an overlapping static address: reason given
  PASS  a gateway outside the subnet: refused (exit 3)
  PASS  a gateway outside the subnet: reason given
  PASS  static preview
  PASS  dhcp preview
  PASS  the same address: NO CHANGE
  PASS  a multicast MAC: refused (exit 3)
  PASS  a multicast MAC: reason given
  PASS  mac on a device without a section: one of ours
  PASS  mac on the bridge's own device section, by its real name
  PASS  a config without anonymous sections: the plan stays whole
  PASS  reset with nothing set: NO CHANGE
  PASS  the same MAC again: NO CHANGE
  PASS  reset deletes our section

## openwrt-interface-config (busybox ash)

  PASS  show exits 0
  PASS    proto and device
  PASS    live MTU
  PASS    live MAC
  PASS    dispatcher unknown without context
  PASS  json: the dispatcher arrives on mgmt
  PASS    valid JSON
  PASS  no such interface: 4

## openwrt-interface-change (busybox ash)

  PASS  MTU below 68: usage
  PASS  static without prefix: usage
  PASS  dhcp with gateway: usage
  PASS  mac and reset: usage
  PASS  no context and no --window: refused
  PASS    the rule stated
  PASS  the dispatcher's interface without --window: refused
  PASS    naming it
  PASS  another interface: applied with rollback
  PASS    the MTU
  PASS    state check
  PASS  too late but in place: KEPT
  PASS  the dispatcher's interface with --window: applied
  PASS    with that window
  PASS  address of a PPPoE interface: refused (exit 3)
  PASS  address of a PPPoE interface: reason given
  PASS  an overlapping static address: refused (exit 3)
  PASS  an overlapping static address: reason given
  PASS  a gateway outside the subnet: refused (exit 3)
  PASS  a gateway outside the subnet: reason given
  PASS  static preview
  PASS  dhcp preview
  PASS  the same address: NO CHANGE
  PASS  a multicast MAC: refused (exit 3)
  PASS  a multicast MAC: reason given
  PASS  mac on a device without a section: one of ours
  PASS  mac on the bridge's own device section, by its real name
  PASS  a config without anonymous sections: the plan stays whole
  PASS  reset with nothing set: NO CHANGE
  PASS  the same MAC again: NO CHANGE
  PASS  reset deletes our section

## openwrt-config-backup (sh)

  PASS  backup exits 0
  PASS  first line
  PASS    target
  PASS    board
  PASS    the agent's own named as left out
  PASS    three files
  PASS    the archive matches its sha256
  PASS    the base64 decodes to the archive's size
  PASS    the archive holds the config, not the agent's
  PASS    76 characters a line
  PASS    no agent secret in it
  PASS  json: the same archive
  PASS  json: left_out

## openwrt-config-restore (sh)

  PASS  no backup on stdin: usage
  PASS  not a backup: refused
  PASS  identical to the router: NO CHANGE
  PASS  preview
  PASS    nothing written
  PASS  another board: refused
  PASS    naming both
  PASS  another target: refused
  PASS  a wrong sha256: refused
  PASS  apply exits 0
  PASS    heading
  PASS    the network file is the backup's
  PASS    the missing file is back
  PASS    the services reloaded
  PASS    the agent's own never touched
  PASS  status: pending
  PASS  another change while it is pending: refused
  PASS    naming the restore
  PASS  confirm of another name: refused
  PASS  rollback config
  PASS    the network file as it was
  PASS    the added file deleted
  PASS    timer and state gone
  PASS  the JSON form applies too
  PASS  confirm config
  PASS    the backup's file stays
  PASS    the copies dropped
  PASS  an archive with the agent's own: only the rest
  PASS  an archive with ..: refused

## openwrt-config-backup (busybox ash)

  PASS  backup exits 0
  PASS  first line
  PASS    target
  PASS    board
  PASS    the agent's own named as left out
  PASS    three files
  PASS    the archive matches its sha256
  PASS    the base64 decodes to the archive's size
  PASS    the archive holds the config, not the agent's
  PASS    76 characters a line
  PASS    no agent secret in it
  PASS  json: the same archive
  PASS  json: left_out

## openwrt-config-restore (busybox ash)

  PASS  no backup on stdin: usage
  PASS  not a backup: refused
  PASS  identical to the router: NO CHANGE
  PASS  preview
  PASS    nothing written
  PASS  another board: refused
  PASS    naming both
  PASS  another target: refused
  PASS  a wrong sha256: refused
  PASS  apply exits 0
  PASS    heading
  PASS    the network file is the backup's
  PASS    the missing file is back
  PASS    the services reloaded
  PASS    the agent's own never touched
  PASS  status: pending
  PASS  another change while it is pending: refused
  PASS    naming the restore
  PASS  confirm of another name: refused
  PASS  rollback config
  PASS    the network file as it was
  PASS    the added file deleted
  PASS    timer and state gone
  PASS  the JSON form applies too
  PASS  confirm config
  PASS    the backup's file stays
  PASS    the copies dropped
  PASS  an archive with the agent's own: only the rest
  PASS  an archive with ..: refused

## openwrt-package-install (sh)

  PASS  a path: usage
  PASS  not an .ipk name: usage
  PASS  no such file: 4
  PASS  the same version installed: NO CHANGE
  PASS  another architecture: refused (exit 3)
  PASS  another architecture: reason given
  PASS  a dependency nowhere (local): refused (exit 3)
  PASS  a dependency nowhere (local): reason given
  PASS  with feeds: preview names what comes from the feeds
  PASS  preview: the package and the dependency beside it, nothing else
  PASS    opkg install not run
  PASS  install exits 0
  PASS    heading
  PASS    one opkg install of both files
  PASS  opkg fails: 1
  PASS    its words passed on

## openwrt-package-install (busybox ash)

  PASS  a path: usage
  PASS  not an .ipk name: usage
  PASS  no such file: 4
  PASS  the same version installed: NO CHANGE
  PASS  another architecture: refused (exit 3)
  PASS  another architecture: reason given
  PASS  a dependency nowhere (local): refused (exit 3)
  PASS  a dependency nowhere (local): reason given
  PASS  with feeds: preview names what comes from the feeds
  PASS  preview: the package and the dependency beside it, nothing else
  PASS    opkg install not run
  PASS  install exits 0
  PASS    heading
  PASS    one opkg install of both files
  PASS  opkg fails: 1
  PASS    its words passed on

## openwrt-package-install on apk (sh)

  PASS  an .ipk on apk: usage, names .apk
  PASS  a path: usage
  PASS  no such file: 4
  PASS  the same version installed: NO CHANGE
  PASS  another architecture: refused (exit 3)
  PASS  another architecture: reason given
  PASS  a file apk cannot read: refused (exit 3)
  PASS  a file apk cannot read: reason given
  PASS  a dependency nowhere (local): refused (exit 3)
  PASS  a dependency nowhere (local): reason given
  PASS  with feeds: preview names what comes from the feeds (no version constraint)
  PASS  preview: the package and the dependency beside it; provides (libpthread, so:) met
  PASS    apk add not run
  PASS  a dependency met by what a file beside it provides
  PASS  install exits 0
  PASS    heading, the files, apk's lines
  PASS    one apk add of both files, offline
  PASS  --deps feeds: apk add with the network
  PASS  --deps local: apk's cache warnings per feed left out
  PASS  --deps feeds: every apk line kept
  PASS  apk fails: 1
  PASS    its words passed on
  PASS    named as apk add
  PASS    --deps local: the cache warnings left out there too, the other kept
  PASS  no /etc/apk/arch: apk --print-arch
  PASS  neither opkg nor apk: failed (1)

## openwrt-package-install on apk (busybox ash)

  PASS  an .ipk on apk: usage, names .apk
  PASS  a path: usage
  PASS  no such file: 4
  PASS  the same version installed: NO CHANGE
  PASS  another architecture: refused (exit 3)
  PASS  another architecture: reason given
  PASS  a file apk cannot read: refused (exit 3)
  PASS  a file apk cannot read: reason given
  PASS  a dependency nowhere (local): refused (exit 3)
  PASS  a dependency nowhere (local): reason given
  PASS  with feeds: preview names what comes from the feeds (no version constraint)
  PASS  preview: the package and the dependency beside it; provides (libpthread, so:) met
  PASS    apk add not run
  PASS  a dependency met by what a file beside it provides
  PASS  install exits 0
  PASS    heading, the files, apk's lines
  PASS    one apk add of both files, offline
  PASS  --deps feeds: apk add with the network
  PASS  --deps local: apk's cache warnings per feed left out
  PASS  --deps feeds: every apk line kept
  PASS  apk fails: 1
  PASS    its words passed on
  PASS    named as apk add
  PASS    --deps local: the cache warnings left out there too, the other kept
  PASS  no /etc/apk/arch: apk --print-arch
  PASS  neither opkg nor apk: failed (1)

## openwrt-egress-change and -list (sh)

  PASS  add-timed without --minutes: usage
  PASS  0 minutes: usage
  PASS  a port without tcp/udp: usage
  PASS  no such zone: refused (exit 3)
  PASS  no such zone: reason given
  PASS  the same zone both sides: refused (exit 3)
  PASS  the same zone both sides: reason given
  PASS  preview exits 10
  PASS    heading names the end
  PASS    the rule
  PASS    IPv6 family
  PASS    stop_date in fw4's form
  PASS    marked ours
  PASS  add-timed exits 0
  PASS    heading
  PASS    without rollback
  PASS    the firewall reloaded
  PASS  list: the live entry
  PASS  list: the expired one
  PASS  list: lan forwards anyway
  PASS  list: result line
  PASS  json: two entries, one expired
  PASS  the same values again: RENEWED
  PASS    the expired entry deleted with it
  PASS  other values for the name: refused (exit 3)
  PASS  other values for the name: reason given
  PASS  remove preview
  PASS  remove of no such entry: 4
  PASS  remove of a rule made by hand: refused (exit 3)
  PASS  remove of a rule made by hand: reason given

## openwrt-egress-change and -list (busybox ash)

  PASS  add-timed without --minutes: usage
  PASS  0 minutes: usage
  PASS  a port without tcp/udp: usage
  PASS  no such zone: refused (exit 3)
  PASS  no such zone: reason given
  PASS  the same zone both sides: refused (exit 3)
  PASS  the same zone both sides: reason given
  PASS  preview exits 10
  PASS    heading names the end
  PASS    the rule
  PASS    IPv6 family
  PASS    stop_date in fw4's form
  PASS    marked ours
  PASS  add-timed exits 0
  PASS    heading
  PASS    without rollback
  PASS    the firewall reloaded
  PASS  list: the live entry
  PASS  list: the expired one
  PASS  list: lan forwards anyway
  PASS  list: result line
  PASS  json: two entries, one expired
  PASS  the same values again: RENEWED
  PASS    the expired entry deleted with it
  PASS  other values for the name: refused (exit 3)
  PASS  other values for the name: reason given
  PASS  remove preview
  PASS  remove of no such entry: 4
  PASS  remove of a rule made by hand: refused (exit 3)
  PASS  remove of a rule made by hand: reason given

## openwrt-traffic (sh)

  PASS  clients exits 0
  PASS  busiest first
  PASS    a client without an address
  PASS    result line
  PASS    nlbw grouped by mac and ip
  PASS    the period passed on
  PASS  json: one listed of three, the busiest
  PASS  periods newest first
  PASS  a period not a date: usage
  PASS  periods takes no limit: usage
  PASS  nlbwmon not running: 1
  PASS    nlbw's words
  PASS  without nlbwmon: absent, exit 0

## openwrt-vrrp (sh)

  PASS  no keepalived: absent
  PASS  holds both: master
  PASS    the address held
  PASS    result line
  PASS  holds none, running: backup
  PASS    not held
  PASS    valid JSON
  PASS  not running: stopped

## openwrt-conntrack-flush (sh)

  PASS  preview counts
  PASS  preview of an IPv6 address in short form
  PASS  the router's own address: refused (exit 3)
  PASS  the router's own address: reason given
  PASS  the dispatcher's address: refused (exit 3)
  PASS  the dispatcher's address: reason given
  PASS  an unknown flag: usage
  PASS  not an address: usage
  PASS  flush counts every side (nothing matched is no error)
  PASS    four deletes, each side
  PASS  conntrack refused by the kernel: 1
  PASS    says why
  PASS  without conntrack: the package named

## openwrt-traffic (busybox ash)

  PASS  clients exits 0
  PASS  busiest first
  PASS    a client without an address
  PASS    result line
  PASS    nlbw grouped by mac and ip
  PASS    the period passed on
  PASS  json: one listed of three, the busiest
  PASS  periods newest first
  PASS  a period not a date: usage
  PASS  periods takes no limit: usage
  PASS  nlbwmon not running: 1
  PASS    nlbw's words
  PASS  without nlbwmon: absent, exit 0

## openwrt-vrrp (busybox ash)

  PASS  no keepalived: absent
  PASS  holds both: master
  PASS    the address held
  PASS    result line
  PASS  holds none, running: backup
  PASS    not held
  PASS    valid JSON
  PASS  not running: stopped

## openwrt-conntrack-flush (busybox ash)

  PASS  preview counts
  PASS  preview of an IPv6 address in short form
  PASS  the router's own address: refused (exit 3)
  PASS  the router's own address: reason given
  PASS  the dispatcher's address: refused (exit 3)
  PASS  the dispatcher's address: reason given
  PASS  an unknown flag: usage
  PASS  not an address: usage
  PASS  flush counts every side (nothing matched is no error)
  PASS    four deletes, each side
  PASS  conntrack refused by the kernel: 1
  PASS    says why
  PASS  without conntrack: the package named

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
  PASS  openwrt-dhcp-static-list schema: argv covers exactly the properties
  PASS  openwrt-dhcp-static-change schema: argv covers exactly the properties
  PASS  openwrt-dns-host-list schema: argv covers exactly the properties
  PASS  openwrt-dns-host-change schema: argv covers exactly the properties
  PASS  openwrt-port-forward-list schema: argv covers exactly the properties
  PASS  openwrt-port-forward-change schema: argv covers exactly the properties
  PASS  openwrt-firewall-rule-list schema: argv covers exactly the properties
  PASS  openwrt-firewall-rule-change schema: argv covers exactly the properties
  PASS  openwrt-block-list schema: argv covers exactly the properties
  PASS  openwrt-block-change schema: argv covers exactly the properties
  PASS  openwrt-reboot schema: argv covers exactly the properties
  PASS  openwrt-vpn-change schema: argv covers exactly the properties
  PASS  openwrt-vpn-psk schema: argv covers exactly the properties
  PASS  openwrt-interface-config schema: argv covers exactly the properties
  PASS  openwrt-interface-change schema: argv covers exactly the properties
  PASS  openwrt-config-backup schema: argv covers exactly the properties
  PASS  openwrt-config-restore schema: argv covers exactly the properties
  PASS  openwrt-package-install schema: argv covers exactly the properties
  PASS  openwrt-egress-list schema: argv covers exactly the properties
  PASS  openwrt-egress-change schema: argv covers exactly the properties
  PASS  openwrt-traffic schema: argv covers exactly the properties
  PASS  openwrt-vrrp schema: argv covers exactly the properties
  PASS  openwrt-conntrack-flush schema: argv covers exactly the properties
  PASS  openwrt-dns-domain-change schema: argv covers exactly the properties
  PASS  openwrt-dns-address-change schema: argv covers exactly the properties
  PASS  openwrt-dns-serve-change schema: argv covers exactly the properties
  PASS  openwrt-route-list schema: argv covers exactly the properties
  PASS  openwrt-route-change schema: argv covers exactly the properties
  PASS  openwrt-dns-forward-list schema: argv covers exactly the properties
  PASS  openwrt-dns-forward-change schema: argv covers exactly the properties
  PASS  openwrt-dns-alias-change schema: argv covers exactly the properties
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
  PASS  openwrt-dhcp-static-list schema argv for {} runs (exit 0)
  PASS  openwrt-dhcp-static-list schema argv for {"json": true, "text": true} runs (exit 0)
  PASS  openwrt-dhcp-static-change schema argv for {"action": "pin", "name": "sw-01", "mac": "aa:bb:cc:00:00:03", "address": "192.0.2.50", "preview": true} runs (exit 10)
  PASS  openwrt-dhcp-static-change schema argv for {"action": "pin-current", "mac": "aa:bb:cc:00:00:03", "preview": true} runs (exit 10)
  PASS  openwrt-dhcp-static-change schema argv for {"action": "remove", "name": "nas-01", "preview": true} runs (exit 10)
  PASS  openwrt-dhcp-static-change schema argv for {"action": "remove", "mac": "aa:bb:cc:00:00:09"} runs (exit 4)
  PASS  openwrt-dns-host-list schema argv for {"json": true} runs (exit 0)
  PASS  openwrt-dns-host-change schema argv for {"action": "add", "name": "printer.lan", "address": "2001:db8::30", "preview": true} runs (exit 10)
  PASS  openwrt-dns-host-change schema argv for {"action": "remove", "name": "nas", "address": "192.0.2.20", "preview": true} runs (exit 10)
  PASS  openwrt-dns-host-change schema argv for {"action": "remove", "name": "NAS", "preview": true} runs (exit 10)
  PASS  dns-host-change schema: the name pattern takes capitals (remove), and no other new character
  PASS  openwrt-dns-alias-change schema argv for {"action": "remove", "name": "Registry.example.internal", "preview": true} runs (exit 4)
  PASS  dns-alias-change schema: the name pattern takes capitals (remove), and no other new character; the target pattern does not
  PASS  openwrt-port-forward-list schema argv for {"json": true} runs (exit 0)
  PASS  openwrt-port-forward-change schema argv for {"action": "add", "name": "web", "zone": "wan", "proto": "tcpudp", "port": "8080", "to": "192.0.2.20", "to_port": 80, "from": "203.0.113.5,198.51.100.0/24", "window": 90, "preview": true} runs (exit 10)
  PASS  openwrt-port-forward-change schema argv for {"action": "remove", "name": "dns", "preview": true} runs (exit 10)
  PASS  openwrt-firewall-rule-list schema argv for {"json": true} runs (exit 0)
  PASS  openwrt-firewall-rule-change schema argv for {"action": "add", "name": "ssh_in", "src": "wan", "dest": "lan", "target": "accept", "proto": "tcp", "port": "22", "src_ip": "2001:db8:5::7,2001:db8:6::/48", "dest_ip": "2001:db8::20", "family": "6", "window": 30, "preview": true} runs (exit 10)
  PASS  openwrt-firewall-rule-change schema argv for {"action": "add", "name": "icmp_in", "src": "wan", "dest": "router", "target": "drop", "proto": "icmp", "preview": true} runs (exit 10)
  PASS  openwrt-firewall-rule-change schema argv for {"action": "add", "name": "by_mac", "src": "lan", "dest": "router", "target": "accept", "src_mac": "AA:BB:CC:00:00:05,aa:bb:cc:00:00:06", "src_ip": "192.0.2.10", "preview": true} runs (exit 10)
  PASS  firewall-rule-change schema: the src_mac pattern
  PASS  openwrt-firewall-rule-change schema argv for {"action": "remove", "name": "ssh6", "preview": true} runs (exit 10)
  PASS  openwrt-block-list schema argv for {} runs (exit 0)
  PASS  openwrt-block-change schema argv for {"action": "block", "mac": "aa:bb:cc:00:00:05", "zone": "wan", "preview": true} runs (exit 10)
  PASS  openwrt-block-change schema argv for {"action": "lift", "address": "192.0.2.10"} runs (exit 4)
  PASS  openwrt-vpn-change schema argv for {"action": "peer-remove", "interface": "nope", "name": "lap"} runs (exit 4)
  PASS  openwrt-vpn-change schema argv for {"action": "peer-add", "interface": "nope", "name": "lap", "public_key": "xTIBA5rboUvnH4ht_djb6e697QjLERt1NAB4mZqp8Dg=", "allowed_ips": "10.99.0.2/32,fd00::2/128", "endpoint": "vpn.example.com:51820", "keepalive": 25, "route": true, "window": 30, "preview": true} runs (exit 4)
  PASS  openwrt-vpn-psk schema argv for {"action": "set", "interface": "wg0", "name": "lap", "window": 30, "preview": true} runs (exit 2)
  PASS  openwrt-interface-config schema argv for {"interface": "nope", "json": true} runs (exit 4)
  PASS  openwrt-interface-change schema argv for {"action": "mtu", "interface": "nope", "mtu": 1450, "window": 30, "preview": true} runs (exit 4)
  PASS  openwrt-interface-change schema argv for {"action": "address", "interface": "nope", "static": "192.0.2.10/24", "gateway": "192.0.2.1", "window": 30} runs (exit 4)
  PASS  openwrt-interface-change schema argv for {"action": "mac", "interface": "nope", "reset": true, "window": 30} runs (exit 4)
  PASS  openwrt-config-restore schema argv for {"window": 30, "preview": true} runs (exit 2)
  PASS  openwrt-package-install schema argv for {"file": "nope_1.0_all.ipk", "deps": "feeds", "preview": true} runs (exit 4)
  PASS  openwrt-egress-list schema argv for {"json": true} runs (exit 0)
  PASS  openwrt-egress-change schema argv for {"action": "remove", "name": "nope", "preview": true} runs (exit 4)
  PASS  openwrt-egress-change schema argv for {"action": "add-timed", "name": "upd", "zone": "nope", "host": "203.0.113.7", "minutes": 30, "to_zone": "wan", "proto": "tcp", "port": "443", "preview": true} runs (exit 3)
  PASS  openwrt-traffic schema argv for {"action": "clients", "period": "2026-11-01", "limit": 5, "json": true} runs (exit 0)
  PASS  openwrt-traffic schema argv for {"action": "periods"} runs (exit 0)
  PASS  openwrt-vrrp schema argv for {"json": true} runs (exit 0)
  PASS  openwrt-conntrack-flush schema argv for {"address": "192.0.2.20"} runs (exit 1)
  PASS  openwrt-reboot schema argv for {"delay": 10, "preview": true} runs (exit 10)
  PASS  port-forward schema window bounds = script bounds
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
  PASS  openwrt-dhcp-static-list schema: json is the first property
  PASS  openwrt-dns-host-list schema: json is the first property
  PASS  openwrt-port-forward-list schema: json is the first property
  PASS  openwrt-firewall-rule-list schema: json is the first property
  PASS  openwrt-block-list schema: json is the first property
  PASS  openwrt-interface-config schema: json is the first property
  PASS  openwrt-config-backup schema: json is the first property
  PASS  openwrt-egress-list schema: json is the first property
  PASS  openwrt-traffic schema: json is the first property
  PASS  openwrt-vrrp schema: json is the first property
  PASS  openwrt-route-list schema: json is the first property
  PASS  openwrt-dns-forward-list schema: json is the first property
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
  PASS  installed openwrt-dhcp-static-list.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-dhcp-static-change.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-dns-host-list.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-dns-host-change.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-port-forward-list.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-port-forward-change.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-firewall-rule-list.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-firewall-rule-change.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-block-list.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-block-change.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-reboot.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-vpn-change.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-vpn-psk.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-interface-config.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-interface-change.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-config-backup.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-config-restore.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-package-install.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-egress-list.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-egress-change.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-traffic.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-vrrp.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-conntrack-flush.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-dns-domain-change.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-dns-address-change.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-dns-serve-change.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-route-list.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-route-change.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-dns-forward-list.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-dns-forward-change.sh
  PASS    its sidecar beside it, 644
  PASS  installed openwrt-dns-alias-change.sh
  PASS    its sidecar beside it, 644
  PASS  no scripts.conf entry for a sidecar
  PASS  a sidecar install reported
  PASS  an entry per script appended, each once
  PASS  the psk script takes confidential input
  PASS  the scripts install.sh installs are the ones tested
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

## openwrt-dns-domain-change (sh)

  PASS  domain-change '' refused (exit 2)
  PASS  domain-change 'set' refused (exit 2)
  PASS  domain-change 'clear --domain site.example.lan' refused (exit 2)
  PASS  domain-change 'set --domain Site.example.lan' refused (exit 2)
  PASS  domain-change 'set --domain .lab' refused (exit 2)
  PASS  domain-change 'set --domain lab..lan' refused (exit 2)
  PASS  domain-change 'set --domain -example.lan' refused (exit 2)
  PASS  domain-change 'set --domain lab_lan' refused (exit 2)
  PASS  domain-change 'set --domain site.example.lan --window 5' refused (exit 2)
  PASS  domain-change 'set --domain site.example.lan --window 601' refused (exit 2)
  PASS  domain-change 'set --domain site.example.lan --bogus' refused (exit 2)
  PASS  domain-change 'set --domain' refused (exit 2)
  PASS  domain-change 'show' refused (exit 2)
  PASS  domain-change 'clear extra' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  set --preview exits 10
  PASS  set preview: the uci changes
  PASS    no ubus call, nothing staged
  PASS  set exits 0
  PASS  set heading
  PASS  the applied changes are the preview's
  PASS    then what was set
  PASS  applied with rollback and the window
  PASS  call order: pending probe, session, grant, stage, apply, destroy
  PASS  three changes staged
  PASS  the state file names the check
  PASS    and the confirm token
  PASS  confirm dns_domain
  PASS  the same again: NO CHANGE, exit 0
  PASS  another domain of ours: preview changes the three options
  PASS  clear preview: the three options go
  PASS  clear exits 0
  PASS    heading
  PASS    the check: domain unset
  PASS  set then clear: the configs are as they were (exactly)
  PASS  status after clear, rpcd's window not over: pending
  PASS  window over, the configs show the clear: in place
  PASS  window over, the configs show the set again (a rollback put it back): rolled back
  PASS  stock pair: set preview exits 10
  PASS    the changes, the record of the pair, what is replaced
  PASS    nothing staged, no ubus call
  PASS    the preview changed nothing (exactly)
  PASS  stock pair: set applied, exit 0
  PASS    says what it replaced
  PASS    five changes staged
  PASS    confirmed
  PASS  set another domain while ours: exit 0
  PASS    no replaced line (the record stays)
  PASS    the record is not touched
  PASS    the original record is kept
  PASS  clear preview: the stock pair comes back
  PASS  clear exits 0
  PASS    restored line
  PASS    the check: the stock domain is back
  PASS  set, set again, clear: the stock config is back (exactly)
  PASS  set over another domain: refused (exit 3)
  PASS  set over another domain: reason given
  PASS  clear of another domain: refused (exit 3)
  PASS  clear of another domain: reason given
  PASS  set when only domain lan is set: refused (exit 3)
  PASS  set when only domain lan is set: reason given
  PASS  set when only local /lan/ is set: refused (exit 3)
  PASS  set when only local /lan/ is set: reason given
  PASS  set over domain lan with another local: refused (exit 3)
  PASS  set over domain lan with another local: reason given
  PASS  set over local /lan/ with another domain: refused (exit 3)
  PASS  set over local /lan/ with another domain: reason given
  PASS  set of the very values the router has: NO CHANGE
  PASS  clear with no domain: not found, exit 4
  PASS    said
  PASS  set after the domain was changed by hand: refused (exit 3)
  PASS  set after the domain was changed by hand: reason given
  PASS  clear after the domain was changed by hand: refused (exit 3)
  PASS  clear after the domain was changed by hand: reason given
  PASS  set while an apply with rollback is pending: refused (exit 3)
  PASS  set while an apply with rollback is pending: reason given
  PASS    a preview is not blocked
  PASS  clear while a serve instance answers the domain: refused (exit 3)
  PASS  clear while a serve instance answers the domain: reason given
  PASS  set another domain: the serve instance follows

## openwrt-dns-domain-change (busybox ash)

  PASS  domain-change '' refused (exit 2)
  PASS  domain-change 'set' refused (exit 2)
  PASS  domain-change 'clear --domain site.example.lan' refused (exit 2)
  PASS  domain-change 'set --domain Site.example.lan' refused (exit 2)
  PASS  domain-change 'set --domain .lab' refused (exit 2)
  PASS  domain-change 'set --domain lab..lan' refused (exit 2)
  PASS  domain-change 'set --domain -example.lan' refused (exit 2)
  PASS  domain-change 'set --domain lab_lan' refused (exit 2)
  PASS  domain-change 'set --domain site.example.lan --window 5' refused (exit 2)
  PASS  domain-change 'set --domain site.example.lan --window 601' refused (exit 2)
  PASS  domain-change 'set --domain site.example.lan --bogus' refused (exit 2)
  PASS  domain-change 'set --domain' refused (exit 2)
  PASS  domain-change 'show' refused (exit 2)
  PASS  domain-change 'clear extra' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  set --preview exits 10
  PASS  set preview: the uci changes
  PASS    no ubus call, nothing staged
  PASS  set exits 0
  PASS  set heading
  PASS  the applied changes are the preview's
  PASS    then what was set
  PASS  applied with rollback and the window
  PASS  call order: pending probe, session, grant, stage, apply, destroy
  PASS  three changes staged
  PASS  the state file names the check
  PASS    and the confirm token
  PASS  confirm dns_domain
  PASS  the same again: NO CHANGE, exit 0
  PASS  another domain of ours: preview changes the three options
  PASS  clear preview: the three options go
  PASS  clear exits 0
  PASS    heading
  PASS    the check: domain unset
  PASS  set then clear: the configs are as they were (exactly)
  PASS  status after clear, rpcd's window not over: pending
  PASS  window over, the configs show the clear: in place
  PASS  window over, the configs show the set again (a rollback put it back): rolled back
  PASS  stock pair: set preview exits 10
  PASS    the changes, the record of the pair, what is replaced
  PASS    nothing staged, no ubus call
  PASS    the preview changed nothing (exactly)
  PASS  stock pair: set applied, exit 0
  PASS    says what it replaced
  PASS    five changes staged
  PASS    confirmed
  PASS  set another domain while ours: exit 0
  PASS    no replaced line (the record stays)
  PASS    the record is not touched
  PASS    the original record is kept
  PASS  clear preview: the stock pair comes back
  PASS  clear exits 0
  PASS    restored line
  PASS    the check: the stock domain is back
  PASS  set, set again, clear: the stock config is back (exactly)
  PASS  set over another domain: refused (exit 3)
  PASS  set over another domain: reason given
  PASS  clear of another domain: refused (exit 3)
  PASS  clear of another domain: reason given
  PASS  set when only domain lan is set: refused (exit 3)
  PASS  set when only domain lan is set: reason given
  PASS  set when only local /lan/ is set: refused (exit 3)
  PASS  set when only local /lan/ is set: reason given
  PASS  set over domain lan with another local: refused (exit 3)
  PASS  set over domain lan with another local: reason given
  PASS  set over local /lan/ with another domain: refused (exit 3)
  PASS  set over local /lan/ with another domain: reason given
  PASS  set of the very values the router has: NO CHANGE
  PASS  clear with no domain: not found, exit 4
  PASS    said
  PASS  set after the domain was changed by hand: refused (exit 3)
  PASS  set after the domain was changed by hand: reason given
  PASS  clear after the domain was changed by hand: refused (exit 3)
  PASS  clear after the domain was changed by hand: reason given
  PASS  set while an apply with rollback is pending: refused (exit 3)
  PASS  set while an apply with rollback is pending: reason given
  PASS    a preview is not blocked
  PASS  clear while a serve instance answers the domain: refused (exit 3)
  PASS  clear while a serve instance answers the domain: reason given
  PASS  set another domain: the serve instance follows

## openwrt-dns-address-change (sh)

  PASS  address-change '' refused (exit 2)
  PASS  address-change 'add --name lab.site.example.lan' refused (exit 2)
  PASS  address-change 'add --address 192.0.2.50' refused (exit 2)
  PASS  address-change 'add --name Lab.site.example.lan --address 192.0.2.50' refused (exit 2)
  PASS  address-change 'add --name lab..lan --address 192.0.2.50' refused (exit 2)
  PASS  address-change 'add --name lab.site.example.lan --address 192.0.2.256' refused (exit 2)
  PASS  address-change 'add --name lab.site.example.lan --address 2001:db8::1' refused (exit 2)
  PASS  address-change 'add --name lab.site.example.lan --address 192.0.2.50/24' refused (exit 2)
  PASS  address-change 'remove' refused (exit 2)
  PASS  address-change 'remove --name lab.site.example.lan --address 192.0.2.50' refused (exit 2)
  PASS  address-change 'list --name x' refused (exit 2)
  PASS  address-change 'list --preview' refused (exit 2)
  PASS  address-change 'add --name a.site.example.lan --address 192.0.2.50 --json' refused (exit 2)
  PASS  address-change 'list --window 30' refused (exit 2)
  PASS  address-change 'set' refused (exit 2)
  PASS  address-change 'add --name lab.site.example.lan --address 192.0.2.50 --window 9' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  list: the entry made by hand
  PASS  list --json
  PASS  add --preview exits 10
  PASS  add preview: both lists are rewritten whole, the new item last
  PASS    no ubus call, nothing staged
  PASS  add exits 0
  PASS  add heading
  PASS  the applied changes are the preview's
  PASS    then the entry
  PASS  applied with rollback
  PASS  call order
  PASS  two lists staged
  PASS    as whole lists
  PASS  the state file names the check
  PASS  not confirmed, the config as it was: rolled back
  PASS    the configs are as they were
  PASS  the config with the entry: in place
  PASS  list: ours now
  PASS  the same entry again: NO CHANGE, exit 0
  PASS  another address for the name (ours): refused (exit 3)
  PASS  another address for the name (ours): reason given
  PASS  an entry by hand, another address: refused (exit 3)
  PASS  an entry by hand, another address: reason given
  PASS  an entry by hand, the same address: refused (exit 3)
  PASS  an entry by hand, the same address: reason given
  PASS  a name outside the domain: refused (exit 3)
  PASS  a name outside the domain: reason given
  PASS  a name that only ends in the domain's letters: refused (exit 3)
  PASS  a name that only ends in the domain's letters: reason given
  PASS  the domain itself is inside it
  PASS  a name deep under it is inside
  PASS  remove an entry by hand: refused (exit 3)
  PASS  remove an entry by hand: reason given
  PASS  remove of a name with no entry: exit 4
  PASS    said
  PASS  remove preview: the lists as they were
  PASS  remove exits 0
  PASS    heading
  PASS    the removed entry
  PASS    the check
  PASS  add then remove: the configs are as they were (exactly)
  PASS  remove of the only entry: both options deleted
  PASS  add then remove on an empty list: the configs are as they were (exactly)
  PASS  no domain set: any name
  PASS  our record of an entry that is gone: add refused: refused (exit 3)
  PASS  our record of an entry that is gone: add refused: reason given
  PASS    remove takes the record out
  PASS  a list item with a space is never rewritten: refused (exit 3)
  PASS  a list item with a space is never rewritten: reason given
  PASS  add while an apply with rollback is pending: refused (exit 3)
  PASS  add while an apply with rollback is pending: reason given
  PASS    a preview is not blocked
  PASS    list is not blocked
  PASS  an apply failure: exit 1
  PASS    nothing changed

## openwrt-dns-address-change (busybox ash)

  PASS  address-change '' refused (exit 2)
  PASS  address-change 'add --name lab.site.example.lan' refused (exit 2)
  PASS  address-change 'add --address 192.0.2.50' refused (exit 2)
  PASS  address-change 'add --name Lab.site.example.lan --address 192.0.2.50' refused (exit 2)
  PASS  address-change 'add --name lab..lan --address 192.0.2.50' refused (exit 2)
  PASS  address-change 'add --name lab.site.example.lan --address 192.0.2.256' refused (exit 2)
  PASS  address-change 'add --name lab.site.example.lan --address 2001:db8::1' refused (exit 2)
  PASS  address-change 'add --name lab.site.example.lan --address 192.0.2.50/24' refused (exit 2)
  PASS  address-change 'remove' refused (exit 2)
  PASS  address-change 'remove --name lab.site.example.lan --address 192.0.2.50' refused (exit 2)
  PASS  address-change 'list --name x' refused (exit 2)
  PASS  address-change 'list --preview' refused (exit 2)
  PASS  address-change 'add --name a.site.example.lan --address 192.0.2.50 --json' refused (exit 2)
  PASS  address-change 'list --window 30' refused (exit 2)
  PASS  address-change 'set' refused (exit 2)
  PASS  address-change 'add --name lab.site.example.lan --address 192.0.2.50 --window 9' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  list: the entry made by hand
  PASS  list --json
  PASS  add --preview exits 10
  PASS  add preview: both lists are rewritten whole, the new item last
  PASS    no ubus call, nothing staged
  PASS  add exits 0
  PASS  add heading
  PASS  the applied changes are the preview's
  PASS    then the entry
  PASS  applied with rollback
  PASS  call order
  PASS  two lists staged
  PASS    as whole lists
  PASS  the state file names the check
  PASS  not confirmed, the config as it was: rolled back
  PASS    the configs are as they were
  PASS  the config with the entry: in place
  PASS  list: ours now
  PASS  the same entry again: NO CHANGE, exit 0
  PASS  another address for the name (ours): refused (exit 3)
  PASS  another address for the name (ours): reason given
  PASS  an entry by hand, another address: refused (exit 3)
  PASS  an entry by hand, another address: reason given
  PASS  an entry by hand, the same address: refused (exit 3)
  PASS  an entry by hand, the same address: reason given
  PASS  a name outside the domain: refused (exit 3)
  PASS  a name outside the domain: reason given
  PASS  a name that only ends in the domain's letters: refused (exit 3)
  PASS  a name that only ends in the domain's letters: reason given
  PASS  the domain itself is inside it
  PASS  a name deep under it is inside
  PASS  remove an entry by hand: refused (exit 3)
  PASS  remove an entry by hand: reason given
  PASS  remove of a name with no entry: exit 4
  PASS    said
  PASS  remove preview: the lists as they were
  PASS  remove exits 0
  PASS    heading
  PASS    the removed entry
  PASS    the check
  PASS  add then remove: the configs are as they were (exactly)
  PASS  remove of the only entry: both options deleted
  PASS  add then remove on an empty list: the configs are as they were (exactly)
  PASS  no domain set: any name
  PASS  our record of an entry that is gone: add refused: refused (exit 3)
  PASS  our record of an entry that is gone: add refused: reason given
  PASS    remove takes the record out
  PASS  a list item with a space is never rewritten: refused (exit 3)
  PASS  a list item with a space is never rewritten: reason given
  PASS  add while an apply with rollback is pending: refused (exit 3)
  PASS  add while an apply with rollback is pending: reason given
  PASS    a preview is not blocked
  PASS    list is not blocked
  PASS  an apply failure: exit 1
  PASS    nothing changed

## openwrt-dns-serve-change (sh)

  PASS  serve-change '' refused (exit 2)
  PASS  serve-change 'allow' refused (exit 2)
  PASS  serve-change 'allow --zone wan' refused (exit 2)
  PASS  serve-change 'allow --src-ip 10.125.202.0/24' refused (exit 2)
  PASS  serve-change 'allow --zone wan --src-ip 10.125.202.0/33' refused (exit 2)
  PASS  serve-change 'allow --zone wan --src-ip 10.125.202.0/0' refused (exit 2)
  PASS  serve-change 'allow --zone wan --src-ip 10.125.202.0/' refused (exit 2)
  PASS  serve-change 'allow --zone wan --src-ip 300.1.1.1' refused (exit 2)
  PASS  serve-change 'allow --zone wan --src-ip lan' refused (exit 2)
  PASS  serve-change 'allow --zone 1wan --src-ip 10.0.0.1' refused (exit 2)
  PASS  serve-change 'allow --zone averylongzonename --src-ip 10.0.0.1' refused (exit 2)
  PASS  serve-change 'allow --zone w-an --src-ip 10.0.0.1' refused (exit 2)
  PASS  serve-change 'deny' refused (exit 2)
  PASS  serve-change 'deny --zone wan --src-ip 10.0.0.1' refused (exit 2)
  PASS  serve-change 'allow --zone wan --src-ip 10.0.0.1 --window 9' refused (exit 2)
  PASS  serve-change 'allow --zone wan --src-ip 10.0.0.1 --bogus' refused (exit 2)
  PASS  serve-change 'list --zone wan' refused (exit 2)
  PASS  serve-change 'allow --zone' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  allow --preview exits 10
  PASS    no ubus call, nothing staged
  PASS  preview heading
  PASS  preview: the serve is recorded on the main instance
  PASS    localservice, as it was
  PASS    the serve needs it off
  PASS    localservice off (the source is not on a subnet of the router)
  PASS    no second instance
  PASS    no instance section at all
  PASS    no notinterface
  PASS    no server line, no noresolv
  PASS  the firewall rule: tcp udp 53
  PASS    from the named source
  PASS    from the zone
  PASS    to the router
  PASS    no dest (so input to the router, not forward)
  PASS  allow exits 0
  PASS  allow heading
  PASS  the applied changes are the preview's
  PASS  then what changed on the main instance, and the rule
  PASS  applied with rollback and the window
  PASS  call order
  PASS  reloads right after the apply: dnsmasq, then the firewall (the door opens last)
  PASS  the state file: the rule and the record checked
  PASS  confirm dns_serve
  PASS    the health check asked the LAN address for a local name
  PASS    and 127.0.0.1, where dnsmasq listens
  PASS  show: the serve, on the main instance
  PASS  show --json: the serve
  PASS  the same again: NO CHANGE
  PASS  another source for a served zone: refused (exit 3)
  PASS  another source for a served zone: reason given
  PASS  another single address for a served zone: refused (exit 3)
  PASS  another single address for a served zone: reason given
  PASS  deny preview: the rule goes, localservice back, the records go
  PASS  deny exits 0
  PASS  deny reloads the firewall first (the door closes before the script returns), then dnsmasq
  PASS    the check: the rule and the record gone
  PASS    said what was put back
  PASS  allow then deny: dhcp, firewall and network are as they were (exactly)
  PASS  deny of a zone with no serve: exit 4
  PASS    said
  PASS  fw4 reload fails: still APPLIED, exit 0
  PASS    and the last line says so
  PASS  no domain set: allowed (no domain restriction)
  PASS  a DHCP pool serving the zone: allowed (no second instance to inherit it)
  PASS  notinterface: the whole list without wan
  PASS    the items taken out, and the list as it was, recorded
  PASS    localservice off already: not touched, no record of it
  PASS    the main instance line
  PASS    deny: wan back, between lan and vpn
  PASS  notinterface lan wan vpn: allow then deny, the list as it was (exactly)
  PASS  notinterface only wan: the option is deleted
  PASS  notinterface wan alone: allow then deny (exactly)
  PASS  interface list: wan added
  PASS    recorded
  PASS    the main instance line
  PASS  interface list lan loopback: allow then deny (exactly)
  PASS  wan in the interface list already: no change to it
  PASS    nor a record of one
  PASS  a source inside the zone's own subnet: localservice not touched
  PASS    no ls0 record either
  PASS  a single address inside it: the same
  PASS    the line says nothing changed
  PASS  allow then deny with localservice untouched (exactly)
  PASS  a /23 wider than the zone's /24: not inside, localservice off
  PASS  a source on another network: localservice off
  PASS  localservice absent: not set
  PASS    no previous value to record
  PASS    but the serve needs it off
  PASS  a second zone: localservice is off already, no change to it
  PASS    but it needs it off too
  PASS  deny the first while the second needs localservice off: its record is handed on
  PASS    localservice is not set back
  PASS    said so
  PASS  the last deny puts localservice back
  PASS  two zones, allow wan, allow dmz, deny wan, deny dmz (exactly)
  PASS  two zones, the other order of deny (exactly)
  PASS  two networks: both are taken out of notinterface
  PASS    the second too
  PASS  a single address as the source
  PASS  two networks: allow then deny, exact restoration
  PASS  0.3.23 serve, deny preview: the instance, the rule, wan out of notinterface
  PASS    said
  PASS  0.3.23 serve, deny: the configs are as they were before it (exactly)
  PASS  0.3.23 serve, allow converts: the instance and wan in notinterface go
  PASS    the one-instance records
  PASS    localservice off
  PASS    the rule is kept, not made again
  PASS    the line about the instance
  PASS    the state file checks the instance gone
  PASS    converted: no second instance, one serve record
  PASS    the firewall config is as it was (the rule is kept)
  PASS    the same again: NO CHANGE
  PASS    and deny of the converted serve: the configs as before 0.3.23 (exactly)
  PASS  0.3.23 serve, allow from another source: refused (exit 3)
  PASS  0.3.23 serve, allow from another source: reason given
  PASS  0.3.23 serve with another notinterface item: only wan goes
  PASS    deny puts vpn alone back; the 0.3.23 additions are gone
  PASS  a zone that does not exist: refused (exit 3)
  PASS  a zone that does not exist: reason given
  PASS  a zone with no network: refused (exit 3)
  PASS  a zone with no network: reason given
  PASS  a zone holding loopback: refused (exit 3)
  PASS  a zone holding loopback: reason given
  PASS  the main instance disabled: refused (exit 3)
  PASS  the main instance disabled: reason given
  PASS  the main instance with port 0: refused (exit 3)
  PASS  the main instance with port 0: reason given
  PASS  the main instance with a listen_address list: refused (exit 3)
  PASS  the main instance with a listen_address list: reason given
  PASS  a notinterface item with a space: refused (exit 3)
  PASS  a notinterface item with a space: reason given
  PASS  an interface item with a space: refused (exit 3)
  PASS  an interface item with a space: reason given
  PASS  a dhcp section of that name, not ours: allow: refused (exit 3)
  PASS  a dhcp section of that name, not ours: allow: reason given
  PASS  a dhcp section of that name, not ours: deny: refused (exit 3)
  PASS  a dhcp section of that name, not ours: deny: reason given
  PASS  a firewall rule of that name, not ours: allow: refused (exit 3)
  PASS  a firewall rule of that name, not ours: allow: reason given
  PASS  a firewall rule of that name, not ours: deny: refused (exit 3)
  PASS  a firewall rule of that name, not ours: deny: reason given
  PASS  our rule without its serve record: refused (exit 3)
  PASS  our rule without its serve record: reason given
  PASS    deny removes the half that is there
  PASS  a serve record without its rule: refused (exit 3)
  PASS  a serve record without its rule: reason given
  PASS    deny removes the record
  PASS  allow while an apply with rollback is pending: refused (exit 3)
  PASS  allow while an apply with rollback is pending: reason given
  PASS  deny while an apply with rollback is pending: refused (exit 3)
  PASS  deny while an apply with rollback is pending: reason given
  PASS    a preview is not blocked
  PASS  a second instance with interface wan: allow refused: refused (exit 3)
  PASS  a second instance with interface wan: allow refused: reason given
  PASS    says what would happen
  PASS    nothing staged
  PASS    a preview is refused too
  PASS    configs untouched
  PASS  a second instance naming the zone's device (eth2): refused: refused (exit 3)
  PASS  a second instance naming the zone's device (eth2): refused: reason given
  PASS  a second instance, disabled: allowed
  PASS  a second instance on lan only: allowed
  PASS  a second instance whose notinterface excludes wan: allowed
  PASS  a second instance with port 0: allowed
  PASS  a second instance with no interface list (every interface): refused: refused (exit 3)
  PASS  a second instance with no interface list (every interface): refused: reason given
  PASS  the main instance listens everywhere already (allow changes nothing it binds): not refused
  PASS  a second instance with listen_address = the zone's address: refused: refused (exit 3)
  PASS  a second instance with listen_address = the zone's address: refused: reason given
  PASS  dns show: the other instance and what it binds
  PASS  dns show --json: other_instances
  PASS  health: allow applied
  PASS    the state keeps the check
  PASS  dnsmasq not running (procd: running false): exit 1
  PASS    rolled back, and why
  PASS    not CONFIRMED
  PASS    rpcd was asked to roll back, not to confirm
  PASS    rpcd's rollback ran
  PASS    the state is gone
  PASS  a crash loop (running, but a new pid each time): rolled back, exit 1
  PASS  dnsmasq running but no answer for a local name: exit 1
  PASS    rolled back, and why
  PASS    rolled back by rpcd
  PASS  listening on 127.0.0.1 without answering there: rolled back
  PASS  not listening on 127.0.0.1: confirmed, 127.0.0.1 not asked
  PASS  deny: no health check in the state
  PASS  procd not init: confirmed, the check said skipped
  PASS  procd init, service query fails: rolled back
  PASS    rpcd's rollback ran

## openwrt-dns-serve-change (busybox ash)

  PASS  serve-change '' refused (exit 2)
  PASS  serve-change 'allow' refused (exit 2)
  PASS  serve-change 'allow --zone wan' refused (exit 2)
  PASS  serve-change 'allow --src-ip 10.125.202.0/24' refused (exit 2)
  PASS  serve-change 'allow --zone wan --src-ip 10.125.202.0/33' refused (exit 2)
  PASS  serve-change 'allow --zone wan --src-ip 10.125.202.0/0' refused (exit 2)
  PASS  serve-change 'allow --zone wan --src-ip 10.125.202.0/' refused (exit 2)
  PASS  serve-change 'allow --zone wan --src-ip 300.1.1.1' refused (exit 2)
  PASS  serve-change 'allow --zone wan --src-ip lan' refused (exit 2)
  PASS  serve-change 'allow --zone 1wan --src-ip 10.0.0.1' refused (exit 2)
  PASS  serve-change 'allow --zone averylongzonename --src-ip 10.0.0.1' refused (exit 2)
  PASS  serve-change 'allow --zone w-an --src-ip 10.0.0.1' refused (exit 2)
  PASS  serve-change 'deny' refused (exit 2)
  PASS  serve-change 'deny --zone wan --src-ip 10.0.0.1' refused (exit 2)
  PASS  serve-change 'allow --zone wan --src-ip 10.0.0.1 --window 9' refused (exit 2)
  PASS  serve-change 'allow --zone wan --src-ip 10.0.0.1 --bogus' refused (exit 2)
  PASS  serve-change 'list --zone wan' refused (exit 2)
  PASS  serve-change 'allow --zone' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  allow --preview exits 10
  PASS    no ubus call, nothing staged
  PASS  preview heading
  PASS  preview: the serve is recorded on the main instance
  PASS    localservice, as it was
  PASS    the serve needs it off
  PASS    localservice off (the source is not on a subnet of the router)
  PASS    no second instance
  PASS    no instance section at all
  PASS    no notinterface
  PASS    no server line, no noresolv
  PASS  the firewall rule: tcp udp 53
  PASS    from the named source
  PASS    from the zone
  PASS    to the router
  PASS    no dest (so input to the router, not forward)
  PASS  allow exits 0
  PASS  allow heading
  PASS  the applied changes are the preview's
  PASS  then what changed on the main instance, and the rule
  PASS  applied with rollback and the window
  PASS  call order
  PASS  reloads right after the apply: dnsmasq, then the firewall (the door opens last)
  PASS  the state file: the rule and the record checked
  PASS  confirm dns_serve
  PASS    the health check asked the LAN address for a local name
  PASS    and 127.0.0.1, where dnsmasq listens
  PASS  show: the serve, on the main instance
  PASS  show --json: the serve
  PASS  the same again: NO CHANGE
  PASS  another source for a served zone: refused (exit 3)
  PASS  another source for a served zone: reason given
  PASS  another single address for a served zone: refused (exit 3)
  PASS  another single address for a served zone: reason given
  PASS  deny preview: the rule goes, localservice back, the records go
  PASS  deny exits 0
  PASS  deny reloads the firewall first (the door closes before the script returns), then dnsmasq
  PASS    the check: the rule and the record gone
  PASS    said what was put back
  PASS  allow then deny: dhcp, firewall and network are as they were (exactly)
  PASS  deny of a zone with no serve: exit 4
  PASS    said
  PASS  fw4 reload fails: still APPLIED, exit 0
  PASS    and the last line says so
  PASS  no domain set: allowed (no domain restriction)
  PASS  a DHCP pool serving the zone: allowed (no second instance to inherit it)
  PASS  notinterface: the whole list without wan
  PASS    the items taken out, and the list as it was, recorded
  PASS    localservice off already: not touched, no record of it
  PASS    the main instance line
  PASS    deny: wan back, between lan and vpn
  PASS  notinterface lan wan vpn: allow then deny, the list as it was (exactly)
  PASS  notinterface only wan: the option is deleted
  PASS  notinterface wan alone: allow then deny (exactly)
  PASS  interface list: wan added
  PASS    recorded
  PASS    the main instance line
  PASS  interface list lan loopback: allow then deny (exactly)
  PASS  wan in the interface list already: no change to it
  PASS    nor a record of one
  PASS  a source inside the zone's own subnet: localservice not touched
  PASS    no ls0 record either
  PASS  a single address inside it: the same
  PASS    the line says nothing changed
  PASS  allow then deny with localservice untouched (exactly)
  PASS  a /23 wider than the zone's /24: not inside, localservice off
  PASS  a source on another network: localservice off
  PASS  localservice absent: not set
  PASS    no previous value to record
  PASS    but the serve needs it off
  PASS  a second zone: localservice is off already, no change to it
  PASS    but it needs it off too
  PASS  deny the first while the second needs localservice off: its record is handed on
  PASS    localservice is not set back
  PASS    said so
  PASS  the last deny puts localservice back
  PASS  two zones, allow wan, allow dmz, deny wan, deny dmz (exactly)
  PASS  two zones, the other order of deny (exactly)
  PASS  two networks: both are taken out of notinterface
  PASS    the second too
  PASS  a single address as the source
  PASS  two networks: allow then deny, exact restoration
  PASS  0.3.23 serve, deny preview: the instance, the rule, wan out of notinterface
  PASS    said
  PASS  0.3.23 serve, deny: the configs are as they were before it (exactly)
  PASS  0.3.23 serve, allow converts: the instance and wan in notinterface go
  PASS    the one-instance records
  PASS    localservice off
  PASS    the rule is kept, not made again
  PASS    the line about the instance
  PASS    the state file checks the instance gone
  PASS    converted: no second instance, one serve record
  PASS    the firewall config is as it was (the rule is kept)
  PASS    the same again: NO CHANGE
  PASS    and deny of the converted serve: the configs as before 0.3.23 (exactly)
  PASS  0.3.23 serve, allow from another source: refused (exit 3)
  PASS  0.3.23 serve, allow from another source: reason given
  PASS  0.3.23 serve with another notinterface item: only wan goes
  PASS    deny puts vpn alone back; the 0.3.23 additions are gone
  PASS  a zone that does not exist: refused (exit 3)
  PASS  a zone that does not exist: reason given
  PASS  a zone with no network: refused (exit 3)
  PASS  a zone with no network: reason given
  PASS  a zone holding loopback: refused (exit 3)
  PASS  a zone holding loopback: reason given
  PASS  the main instance disabled: refused (exit 3)
  PASS  the main instance disabled: reason given
  PASS  the main instance with port 0: refused (exit 3)
  PASS  the main instance with port 0: reason given
  PASS  the main instance with a listen_address list: refused (exit 3)
  PASS  the main instance with a listen_address list: reason given
  PASS  a notinterface item with a space: refused (exit 3)
  PASS  a notinterface item with a space: reason given
  PASS  an interface item with a space: refused (exit 3)
  PASS  an interface item with a space: reason given
  PASS  a dhcp section of that name, not ours: allow: refused (exit 3)
  PASS  a dhcp section of that name, not ours: allow: reason given
  PASS  a dhcp section of that name, not ours: deny: refused (exit 3)
  PASS  a dhcp section of that name, not ours: deny: reason given
  PASS  a firewall rule of that name, not ours: allow: refused (exit 3)
  PASS  a firewall rule of that name, not ours: allow: reason given
  PASS  a firewall rule of that name, not ours: deny: refused (exit 3)
  PASS  a firewall rule of that name, not ours: deny: reason given
  PASS  our rule without its serve record: refused (exit 3)
  PASS  our rule without its serve record: reason given
  PASS    deny removes the half that is there
  PASS  a serve record without its rule: refused (exit 3)
  PASS  a serve record without its rule: reason given
  PASS    deny removes the record
  PASS  allow while an apply with rollback is pending: refused (exit 3)
  PASS  allow while an apply with rollback is pending: reason given
  PASS  deny while an apply with rollback is pending: refused (exit 3)
  PASS  deny while an apply with rollback is pending: reason given
  PASS    a preview is not blocked
  PASS  a second instance with interface wan: allow refused: refused (exit 3)
  PASS  a second instance with interface wan: allow refused: reason given
  PASS    says what would happen
  PASS    nothing staged
  PASS    a preview is refused too
  PASS    configs untouched
  PASS  a second instance naming the zone's device (eth2): refused: refused (exit 3)
  PASS  a second instance naming the zone's device (eth2): refused: reason given
  PASS  a second instance, disabled: allowed
  PASS  a second instance on lan only: allowed
  PASS  a second instance whose notinterface excludes wan: allowed
  PASS  a second instance with port 0: allowed
  PASS  a second instance with no interface list (every interface): refused: refused (exit 3)
  PASS  a second instance with no interface list (every interface): refused: reason given
  PASS  the main instance listens everywhere already (allow changes nothing it binds): not refused
  PASS  a second instance with listen_address = the zone's address: refused: refused (exit 3)
  PASS  a second instance with listen_address = the zone's address: refused: reason given
  PASS  dns show: the other instance and what it binds
  PASS  dns show --json: other_instances
  PASS  health: allow applied
  PASS    the state keeps the check
  PASS  dnsmasq not running (procd: running false): exit 1
  PASS    rolled back, and why
  PASS    not CONFIRMED
  PASS    rpcd was asked to roll back, not to confirm
  PASS    rpcd's rollback ran
  PASS    the state is gone
  PASS  a crash loop (running, but a new pid each time): rolled back, exit 1
  PASS  dnsmasq running but no answer for a local name: exit 1
  PASS    rolled back, and why
  PASS    rolled back by rpcd
  PASS  listening on 127.0.0.1 without answering there: rolled back
  PASS  not listening on 127.0.0.1: confirmed, 127.0.0.1 not asked
  PASS  deny: no health check in the state
  PASS  procd not init: confirmed, the check said skipped
  PASS  procd init, service query fails: rolled back
  PASS    rpcd's rollback ran

## openwrt-dns-forward-list and -change (sh)

  PASS  forward-list '' refused (exit 2)
  PASS  forward-list 'show' refused (exit 2)
  PASS  forward-list 'list extra' refused (exit 2)
  PASS  forward-list 'list --bogus' refused (exit 2)
  PASS  forward-list 'list --preview' refused (exit 2)
  PASS  forward-list: a forwarder by hand, plain servers not listed
  PASS  forward-list --json
  PASS  forward-change '' refused (exit 2)
  PASS  forward-change 'add --domain lab.example' refused (exit 2)
  PASS  forward-change 'add --server 192.0.2.9' refused (exit 2)
  PASS  forward-change 'add --domain Lab.example --server 192.0.2.9' refused (exit 2)
  PASS  forward-change 'add --domain lab..example --server 192.0.2.9' refused (exit 2)
  PASS  forward-change 'add --domain lab.example --server lab' refused (exit 2)
  PASS  forward-change 'add --domain lab.example --server 192.0.2.300' refused (exit 2)
  PASS  forward-change 'add --domain lab.example --server 192.0.2.9/24' refused (exit 2)
  PASS  forward-change 'remove' refused (exit 2)
  PASS  forward-change 'remove --domain lab.example --server 192.0.2.9' refused (exit 2)
  PASS  forward-change 'remove --domain lab.example --allow-private' refused (exit 2)
  PASS  forward-change 'add --domain lab.example --server 192.0.2.9 --window 9' refused (exit 2)
  PASS  forward-change 'add --domain lab.example --server 192.0.2.9 --bogus' refused (exit 2)
  PASS  forward-change 'set' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  add --preview exits 10
  PASS  add preview: the lists and the warning
  PASS    no ubus call, nothing staged
  PASS  add exits 0
  PASS  add heading
  PASS    the warning is in the output
  PASS    no rebind_domain written
  PASS  applied with rollback
  PASS  call order
  PASS  the state file: the check
  PASS  forward-list: ours, private answers dropped
  PASS  the same again: NO CHANGE, exit 0
  PASS    said, with the warning
  PASS    and the warning
  PASS  another server for a domain of ours: refused (exit 3)
  PASS  another server for a domain of ours: reason given
  PASS  remove exits 0
  PASS    the removed forwarder
  PASS    the check
  PASS  add (no private) then remove: the configs are as they were (exactly)
  PASS  remove with no forwarder: exit 4
  PASS    said
  PASS  add --allow-private preview: the domain goes into rebind_domain
  PASS    no warning
  PASS    the check names both lists
  PASS  forward-list: private answers kept
  PASS  the same again: NO CHANGE
  PASS  remove takes the rebind_domain entry too
  PASS  add --allow-private then remove: the configs are as they were (exactly)
  PASS  a forwarder of ours, now with --allow-private: only rebind_domain is added
  PASS  an IPv6 server, lower case
  PASS  rebind protection off: said, no warning
  PASS    no WARNING line
  PASS  rebind protection off with --allow-private: the entry still goes in
  PASS  remove a forwarder by hand: refused (exit 3)
  PASS  remove a forwarder by hand: reason given
  PASS  add over a forwarder by hand, another server: refused (exit 3)
  PASS  add over a forwarder by hand, another server: reason given
  PASS  add over a forwarder by hand, the same server: refused (exit 3)
  PASS  add over a forwarder by hand, the same server: reason given
  PASS  a rebind_domain entry there already: not recorded as ours
  PASS    ce_dns_rebind not written
  PASS    remove leaves it in
  PASS    and the configs (the plain server 8.8.8.8 too) are as they were (exactly)
  PASS  a list item with a space is never rewritten: refused (exit 3)
  PASS  a list item with a space is never rewritten: reason given
  PASS  add while an apply with rollback is pending: refused (exit 3)
  PASS  add while an apply with rollback is pending: reason given
  PASS    a preview is not blocked
  PASS  an apply failure: exit 1

## openwrt-dns-forward-list and -change (busybox ash)

  PASS  forward-list '' refused (exit 2)
  PASS  forward-list 'show' refused (exit 2)
  PASS  forward-list 'list extra' refused (exit 2)
  PASS  forward-list 'list --bogus' refused (exit 2)
  PASS  forward-list 'list --preview' refused (exit 2)
  PASS  forward-list: a forwarder by hand, plain servers not listed
  PASS  forward-list --json
  PASS  forward-change '' refused (exit 2)
  PASS  forward-change 'add --domain lab.example' refused (exit 2)
  PASS  forward-change 'add --server 192.0.2.9' refused (exit 2)
  PASS  forward-change 'add --domain Lab.example --server 192.0.2.9' refused (exit 2)
  PASS  forward-change 'add --domain lab..example --server 192.0.2.9' refused (exit 2)
  PASS  forward-change 'add --domain lab.example --server lab' refused (exit 2)
  PASS  forward-change 'add --domain lab.example --server 192.0.2.300' refused (exit 2)
  PASS  forward-change 'add --domain lab.example --server 192.0.2.9/24' refused (exit 2)
  PASS  forward-change 'remove' refused (exit 2)
  PASS  forward-change 'remove --domain lab.example --server 192.0.2.9' refused (exit 2)
  PASS  forward-change 'remove --domain lab.example --allow-private' refused (exit 2)
  PASS  forward-change 'add --domain lab.example --server 192.0.2.9 --window 9' refused (exit 2)
  PASS  forward-change 'add --domain lab.example --server 192.0.2.9 --bogus' refused (exit 2)
  PASS  forward-change 'set' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  add --preview exits 10
  PASS  add preview: the lists and the warning
  PASS    no ubus call, nothing staged
  PASS  add exits 0
  PASS  add heading
  PASS    the warning is in the output
  PASS    no rebind_domain written
  PASS  applied with rollback
  PASS  call order
  PASS  the state file: the check
  PASS  forward-list: ours, private answers dropped
  PASS  the same again: NO CHANGE, exit 0
  PASS    said, with the warning
  PASS    and the warning
  PASS  another server for a domain of ours: refused (exit 3)
  PASS  another server for a domain of ours: reason given
  PASS  remove exits 0
  PASS    the removed forwarder
  PASS    the check
  PASS  add (no private) then remove: the configs are as they were (exactly)
  PASS  remove with no forwarder: exit 4
  PASS    said
  PASS  add --allow-private preview: the domain goes into rebind_domain
  PASS    no warning
  PASS    the check names both lists
  PASS  forward-list: private answers kept
  PASS  the same again: NO CHANGE
  PASS  remove takes the rebind_domain entry too
  PASS  add --allow-private then remove: the configs are as they were (exactly)
  PASS  a forwarder of ours, now with --allow-private: only rebind_domain is added
  PASS  an IPv6 server, lower case
  PASS  rebind protection off: said, no warning
  PASS    no WARNING line
  PASS  rebind protection off with --allow-private: the entry still goes in
  PASS  remove a forwarder by hand: refused (exit 3)
  PASS  remove a forwarder by hand: reason given
  PASS  add over a forwarder by hand, another server: refused (exit 3)
  PASS  add over a forwarder by hand, another server: reason given
  PASS  add over a forwarder by hand, the same server: refused (exit 3)
  PASS  add over a forwarder by hand, the same server: reason given
  PASS  a rebind_domain entry there already: not recorded as ours
  PASS    ce_dns_rebind not written
  PASS    remove leaves it in
  PASS    and the configs (the plain server 8.8.8.8 too) are as they were (exactly)
  PASS  a list item with a space is never rewritten: refused (exit 3)
  PASS  a list item with a space is never rewritten: reason given
  PASS  add while an apply with rollback is pending: refused (exit 3)
  PASS  add while an apply with rollback is pending: reason given
  PASS    a preview is not blocked
  PASS  an apply failure: exit 1

## openwrt-route-list and -change (sh)

  PASS  route-list '' refused (exit 2)
  PASS  route-list 'show' refused (exit 2)
  PASS  route-list 'list extra' refused (exit 2)
  PASS  route-list 'list --bogus' refused (exit 2)
  PASS  route-list 'list --preview' refused (exit 2)
  PASS  route-list: by hand, a netmask form, an IPv6 route
  PASS  route-list --json
  PASS  route-change '' refused (exit 2)
  PASS  route-change 'add --name tenant' refused (exit 2)
  PASS  route-change 'add --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9' refused (exit 2)
  PASS  route-change 'add --name Tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.0 --gateway 192.0.2.9 --interface lan' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.0/33 --gateway 192.0.2.9 --interface lan' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.5/24 --gateway 192.0.2.9 --interface lan' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.0/24 --gateway lan --interface lan' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface LAN' refused (exit 2)
  PASS  route-change 'remove' refused (exit 2)
  PASS  route-change 'remove --name tenant --target 192.168.62.0/24' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan --window 9' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan --bogus' refused (exit 2)
  PASS  route-change 'add --name a__b --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan' refused (exit 2)
  PASS  route-change 'set' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  add --preview exits 10
  PASS  add preview: the section
  PASS    no ubus call, nothing staged
  PASS  add exits 0
  PASS  add heading
  PASS  the applied changes are the preview's
  PASS  applied with rollback and the window
  PASS  call order
  PASS  the state file: the check
  PASS  confirm tenant
  PASS  route-list: ours
  PASS  the same again: NO CHANGE, exit 0
  PASS  the same name, another gateway: refused (exit 3)
  PASS  the same name, another gateway: reason given
  PASS  another name for a target ours routes: refused (exit 3)
  PASS  another name for a target ours routes: reason given
  PASS  remove preview
  PASS  remove exits 0
  PASS    the removed route
  PASS    the check
  PASS  add then remove: the configs are as they were (exactly)
  PASS  remove of a name with no route: exit 4
  PASS    said
  PASS  remove a route by hand (section name): refused (exit 3)
  PASS  remove a route by hand (section name): reason given
  PASS  remove a route by hand (option name): refused (exit 3)
  PASS  remove a route by hand (option name): reason given
  PASS  a target a hand route has: refused (exit 3)
  PASS  a target a hand route has: reason given
  PASS  a target a netmask-form route has: refused (exit 3)
  PASS  a target a netmask-form route has: reason given
  PASS  an interface that does not exist: refused (exit 3)
  PASS  an interface that does not exist: reason given
  PASS  an interface with no static address: refused (exit 3)
  PASS  an interface with no static address: reason given
  PASS  a gateway outside the interface's network: refused (exit 3)
  PASS  a gateway outside the interface's network: reason given
  PASS  the router's own address as the gateway: refused (exit 3)
  PASS  the router's own address as the gateway: reason given
  PASS  the broadcast address as the gateway: refused (exit 3)
  PASS  the broadcast address as the gateway: reason given
  PASS  a default route: refused (exit 3)
  PASS  a default route: reason given
  PASS  add while an apply with rollback is pending: refused (exit 3)
  PASS  add while an apply with rollback is pending: reason given
  PASS    a preview is not blocked
  PASS  an apply failure: exit 1
  PASS  no static routes: ok 0 routes

## openwrt-route-list and -change (busybox ash)

  PASS  route-list '' refused (exit 2)
  PASS  route-list 'show' refused (exit 2)
  PASS  route-list 'list extra' refused (exit 2)
  PASS  route-list 'list --bogus' refused (exit 2)
  PASS  route-list 'list --preview' refused (exit 2)
  PASS  route-list: by hand, a netmask form, an IPv6 route
  PASS  route-list --json
  PASS  route-change '' refused (exit 2)
  PASS  route-change 'add --name tenant' refused (exit 2)
  PASS  route-change 'add --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9' refused (exit 2)
  PASS  route-change 'add --name Tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.0 --gateway 192.0.2.9 --interface lan' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.0/33 --gateway 192.0.2.9 --interface lan' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.5/24 --gateway 192.0.2.9 --interface lan' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.0/24 --gateway lan --interface lan' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface LAN' refused (exit 2)
  PASS  route-change 'remove' refused (exit 2)
  PASS  route-change 'remove --name tenant --target 192.168.62.0/24' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan --window 9' refused (exit 2)
  PASS  route-change 'add --name tenant --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan --bogus' refused (exit 2)
  PASS  route-change 'add --name a__b --target 192.168.62.0/24 --gateway 192.0.2.9 --interface lan' refused (exit 2)
  PASS  route-change 'set' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  add --preview exits 10
  PASS  add preview: the section
  PASS    no ubus call, nothing staged
  PASS  add exits 0
  PASS  add heading
  PASS  the applied changes are the preview's
  PASS  applied with rollback and the window
  PASS  call order
  PASS  the state file: the check
  PASS  confirm tenant
  PASS  route-list: ours
  PASS  the same again: NO CHANGE, exit 0
  PASS  the same name, another gateway: refused (exit 3)
  PASS  the same name, another gateway: reason given
  PASS  another name for a target ours routes: refused (exit 3)
  PASS  another name for a target ours routes: reason given
  PASS  remove preview
  PASS  remove exits 0
  PASS    the removed route
  PASS    the check
  PASS  add then remove: the configs are as they were (exactly)
  PASS  remove of a name with no route: exit 4
  PASS    said
  PASS  remove a route by hand (section name): refused (exit 3)
  PASS  remove a route by hand (section name): reason given
  PASS  remove a route by hand (option name): refused (exit 3)
  PASS  remove a route by hand (option name): reason given
  PASS  a target a hand route has: refused (exit 3)
  PASS  a target a hand route has: reason given
  PASS  a target a netmask-form route has: refused (exit 3)
  PASS  a target a netmask-form route has: reason given
  PASS  an interface that does not exist: refused (exit 3)
  PASS  an interface that does not exist: reason given
  PASS  an interface with no static address: refused (exit 3)
  PASS  an interface with no static address: reason given
  PASS  a gateway outside the interface's network: refused (exit 3)
  PASS  a gateway outside the interface's network: reason given
  PASS  the router's own address as the gateway: refused (exit 3)
  PASS  the router's own address as the gateway: reason given
  PASS  the broadcast address as the gateway: refused (exit 3)
  PASS  the broadcast address as the gateway: reason given
  PASS  a default route: refused (exit 3)
  PASS  a default route: reason given
  PASS  add while an apply with rollback is pending: refused (exit 3)
  PASS  add while an apply with rollback is pending: reason given
  PASS    a preview is not blocked
  PASS  an apply failure: exit 1
  PASS  no static routes: ok 0 routes

## openwrt-dns show: domain, forwarders, rebind, serve (sh)

  PASS  no domain, no forwarder, no serve: none of those lines
  PASS    rebind protection on by default
  PASS  show: domain and local
  PASS  show: the address entry
  PASS  show: the forwarder, its rebind_domain, ours
  PASS  show: the rebind domains
  PASS  show: the serve, on the main instance
  PASS  show: the domain line is the main instance's, once
  PASS  show --json: forwarders
  PASS  show --json: rebind
  PASS  show --json: serve
  PASS  show: a 0.3.23 serve instance
  PASS  show --json: a 0.3.23 serve instance

## openwrt-dns show: domain, forwarders, rebind, serve (busybox ash)

  PASS  no domain, no forwarder, no serve: none of those lines
  PASS    rebind protection on by default
  PASS  show: domain and local
  PASS  show: the address entry
  PASS  show: the forwarder, its rebind_domain, ours
  PASS  show: the rebind domains
  PASS  show: the serve, on the main instance
  PASS  show: the domain line is the main instance's, once
  PASS  show --json: forwarders
  PASS  show --json: rebind
  PASS  show --json: serve
  PASS  show: a 0.3.23 serve instance
  PASS  show --json: a 0.3.23 serve instance

## openwrt-dns-alias-change (sh)

  PASS  alias-change '' refused (exit 2)
  PASS  alias-change 'add --name registry.example.internal' refused (exit 2)
  PASS  alias-change 'add --target node1.site.example.lan' refused (exit 2)
  PASS  alias-change 'add --name Registry.example.internal --target node1' refused (exit 2)
  PASS  alias-change 'add --name registry..internal --target node1' refused (exit 2)
  PASS  alias-change 'add --name registry.example.internal --target Node1' refused (exit 2)
  PASS  alias-change 'add --name registry.example.internal --target 192.0.2.5' refused (exit 2)
  PASS  alias-change 'add --name 192.0.2.5 --target node1' refused (exit 2)
  PASS  alias-change 'remove' refused (exit 2)
  PASS  alias-change 'remove --name registry.example.internal --target node1' refused (exit 2)
  PASS  alias-change 'list --name x' refused (exit 2)
  PASS  alias-change 'list --preview' refused (exit 2)
  PASS  alias-change 'add --name a.b --target c --json' refused (exit 2)
  PASS  alias-change 'list --window 30' refused (exit 2)
  PASS  alias-change 'set' refused (exit 2)
  PASS  alias-change 'add --name registry.example.internal --target node1 --window 9' refused (exit 2)
  PASS  alias-change 'add --name registry.example.internal --target node1 --bogus' refused (exit 2)
  PASS  alias-change 'add --name -a.b --target node1' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  wildcard 'add --name *.registry.example.internal --target node1': refused (exit 3)
  PASS    with the reason
  PASS  wildcard 'add --name registry.example.internal --target *.node1': refused (exit 3)
  PASS    with the reason
  PASS  wildcard 'remove --name *.registry.example.internal': refused (exit 3)
  PASS    with the reason
  PASS  list: a cname by hand
  PASS  list --json
  PASS  add --preview exits 10
  PASS  add preview: a new named section, marked
  PASS    no ubus call, nothing staged
  PASS    the configs are untouched (exactly)
  PASS  add exits 0
  PASS  add heading
  PASS  the applied changes are the preview's
  PASS    then the alias
  PASS  applied with rollback
  PASS  the state file names the check
  PASS  dnsmasq reloaded right after the apply
  PASS    it was dnsmasq
  PASS  not confirmed, the config as it was: rolled back
  PASS    the configs are as they were
  PASS  the config with the alias: in place
  PASS  list: ours now
  PASS  the same alias again: NO CHANGE, exit 0
  PASS  another target for an alias of ours: refused (exit 3)
  PASS  another target for an alias of ours: reason given
  PASS  a cname by hand, another target: refused (exit 3)
  PASS  a cname by hand, another target: reason given
  PASS  a cname by hand, the same target: refused (exit 3)
  PASS  a cname by hand, the same target: reason given
  PASS  an alias that is its target: refused (exit 3)
  PASS  an alias that is its target: reason given
  PASS  an alias that closes a loop (ours): refused (exit 3)
  PASS  an alias that closes a loop (ours): reason given
  PASS  an alias that closes a loop through a cname by hand: refused (exit 3)
  PASS  an alias that closes a loop through a cname by hand: reason given
  PASS  a name that is a host record: refused (exit 3)
  PASS  a name that is a host record: reason given
  PASS  a name that is a static host (bare): refused (exit 3)
  PASS  a name that is a static host (bare): reason given
  PASS  a name that is a static host (with the domain): refused (exit 3)
  PASS  a name that is a static host (with the domain): reason given
  PASS  a name that is an address entry: refused (exit 3)
  PASS  a name that is an address entry: reason given
  PASS  an alias of an alias is allowed (dnsmasq follows the chain)
  PASS  a target no lease holds yet is not refused (a single label, as dnsmasq knows lease names)
  PASS  remove a cname by hand: refused (exit 3)
  PASS  remove a cname by hand: reason given
  PASS  remove of an alias with no section: exit 4
  PASS    said
  PASS  remove preview: the section goes
  PASS  remove exits 0
  PASS    heading
  PASS    the removed alias
  PASS    the check
  PASS  add then remove: the configs are as they were (exactly)
  PASS    applied
  PASS  the same section name: _2
  PASS  remove takes the right one of two
  PASS  openwrt-dns show: the aliases
  PASS    one made by hand
  PASS  openwrt-dns show --json: aliases
  PASS  no domain set, a cname of someone else in place: add then remove, exactly as it was
  PASS  add while an apply with rollback is pending: refused (exit 3)
  PASS  add while an apply with rollback is pending: reason given
  PASS  remove while an apply with rollback is pending: refused (exit 3)
  PASS  remove while an apply with rollback is pending: reason given
  PASS    a preview is not blocked
  PASS    list is not blocked
  PASS  an apply failure: exit 1
  PASS    nothing changed

## openwrt-dns-alias-change (busybox ash)

  PASS  alias-change '' refused (exit 2)
  PASS  alias-change 'add --name registry.example.internal' refused (exit 2)
  PASS  alias-change 'add --target node1.site.example.lan' refused (exit 2)
  PASS  alias-change 'add --name Registry.example.internal --target node1' refused (exit 2)
  PASS  alias-change 'add --name registry..internal --target node1' refused (exit 2)
  PASS  alias-change 'add --name registry.example.internal --target Node1' refused (exit 2)
  PASS  alias-change 'add --name registry.example.internal --target 192.0.2.5' refused (exit 2)
  PASS  alias-change 'add --name 192.0.2.5 --target node1' refused (exit 2)
  PASS  alias-change 'remove' refused (exit 2)
  PASS  alias-change 'remove --name registry.example.internal --target node1' refused (exit 2)
  PASS  alias-change 'list --name x' refused (exit 2)
  PASS  alias-change 'list --preview' refused (exit 2)
  PASS  alias-change 'add --name a.b --target c --json' refused (exit 2)
  PASS  alias-change 'list --window 30' refused (exit 2)
  PASS  alias-change 'set' refused (exit 2)
  PASS  alias-change 'add --name registry.example.internal --target node1 --window 9' refused (exit 2)
  PASS  alias-change 'add --name registry.example.internal --target node1 --bogus' refused (exit 2)
  PASS  alias-change 'add --name -a.b --target node1' refused (exit 2)
  PASS  no ubus call for any usage error
  PASS  wildcard 'add --name *.registry.example.internal --target node1': refused (exit 3)
  PASS    with the reason
  PASS  wildcard 'add --name registry.example.internal --target *.node1': refused (exit 3)
  PASS    with the reason
  PASS  wildcard 'remove --name *.registry.example.internal': refused (exit 3)
  PASS    with the reason
  PASS  list: a cname by hand
  PASS  list --json
  PASS  add --preview exits 10
  PASS  add preview: a new named section, marked
  PASS    no ubus call, nothing staged
  PASS    the configs are untouched (exactly)
  PASS  add exits 0
  PASS  add heading
  PASS  the applied changes are the preview's
  PASS    then the alias
  PASS  applied with rollback
  PASS  the state file names the check
  PASS  dnsmasq reloaded right after the apply
  PASS    it was dnsmasq
  PASS  not confirmed, the config as it was: rolled back
  PASS    the configs are as they were
  PASS  the config with the alias: in place
  PASS  list: ours now
  PASS  the same alias again: NO CHANGE, exit 0
  PASS  another target for an alias of ours: refused (exit 3)
  PASS  another target for an alias of ours: reason given
  PASS  a cname by hand, another target: refused (exit 3)
  PASS  a cname by hand, another target: reason given
  PASS  a cname by hand, the same target: refused (exit 3)
  PASS  a cname by hand, the same target: reason given
  PASS  an alias that is its target: refused (exit 3)
  PASS  an alias that is its target: reason given
  PASS  an alias that closes a loop (ours): refused (exit 3)
  PASS  an alias that closes a loop (ours): reason given
  PASS  an alias that closes a loop through a cname by hand: refused (exit 3)
  PASS  an alias that closes a loop through a cname by hand: reason given
  PASS  a name that is a host record: refused (exit 3)
  PASS  a name that is a host record: reason given
  PASS  a name that is a static host (bare): refused (exit 3)
  PASS  a name that is a static host (bare): reason given
  PASS  a name that is a static host (with the domain): refused (exit 3)
  PASS  a name that is a static host (with the domain): reason given
  PASS  a name that is an address entry: refused (exit 3)
  PASS  a name that is an address entry: reason given
  PASS  an alias of an alias is allowed (dnsmasq follows the chain)
  PASS  a target no lease holds yet is not refused (a single label, as dnsmasq knows lease names)
  PASS  remove a cname by hand: refused (exit 3)
  PASS  remove a cname by hand: reason given
  PASS  remove of an alias with no section: exit 4
  PASS    said
  PASS  remove preview: the section goes
  PASS  remove exits 0
  PASS    heading
  PASS    the removed alias
  PASS    the check
  PASS  add then remove: the configs are as they were (exactly)
  PASS    applied
  PASS  the same section name: _2
  PASS  remove takes the right one of two
  PASS  openwrt-dns show: the aliases
  PASS    one made by hand
  PASS  openwrt-dns show --json: aliases
  PASS  no domain set, a cname of someone else in place: add then remove, exactly as it was
  PASS  add while an apply with rollback is pending: refused (exit 3)
  PASS  add while an apply with rollback is pending: reason given
  PASS  remove while an apply with rollback is pending: refused (exit 3)
  PASS  remove while an apply with rollback is pending: reason given
  PASS    a preview is not blocked
  PASS    list is not blocked
  PASS  an apply failure: exit 1
  PASS    nothing changed

## openwrt-dns-alias-change: names in any case (T-173) (sh)

  PASS  add beside a host record stored with capitals: refused (exit 3)
  PASS  add beside a host record stored with capitals: reason given
  PASS  add beside a static host stored with capitals (bare): refused (exit 3)
  PASS  add beside a static host stored with capitals (bare): reason given
  PASS  add beside a static host stored with capitals (with the domain): refused (exit 3)
  PASS  add beside a static host stored with capitals (with the domain): reason given
  PASS  add beside an address entry stored with capitals: refused (exit 3)
  PASS  add beside an address entry stored with capitals: reason given
  PASS  add beside a cname by hand stored with capitals: refused (exit 3)
  PASS  add beside a cname by hand stored with capitals: reason given
  PASS  add beside an alias of ours stored with capitals, another target: refused (exit 3)
  PASS  add beside an alias of ours stored with capitals, another target: reason given
  PASS  add that closes a loop through cnames stored with capitals: refused (exit 3)
  PASS  add that closes a loop through cnames stored with capitals: reason given
  PASS  add of an alias of ours stored with capitals, the same target: NO CHANGE, as stored
  PASS    a name only like a stored one is not refused
  PASS  remove --name old.example.internal: the alias stored as Old.example.internal
  PASS  remove --name Old.example.internal: the alias stored as Old.example.internal
  PASS  remove --name OLD.EXAMPLE.INTERNAL: the alias stored as Old.example.internal
  PASS  remove applied: the alias named as stored
  PASS  remove of a cname by hand stored with capitals, by its lower-case name: refused (exit 3)
  PASS  remove of a cname by hand stored with capitals, by its lower-case name: reason given
  PASS  remove of no such alias: exit 4, the name as given
  PASS  remove, only the start of a stored name: exit 4
  PASS  alias 'remove --name Old..internal' refused (exit 2)
  PASS  alias 'remove --name -Old.x' refused (exit 2)
  PASS  alias 'remove --name Old-.x' refused (exit 2)
  PASS  alias 'remove --name O_ld.x' refused (exit 2)
  PASS  alias 'remove --name Old.x.' refused (exit 2)
  PASS  alias 'remove --name A234567890123456789012345678901234567890123456789012345678901234.x' refused (exit 2)
  PASS  alias 'remove --name 192.0.2.5' refused (exit 2)
  PASS  alias 'add --name Old.example.internal --target node1' refused (exit 2)
  PASS  alias 'add --name old.example.internal --target Node1' refused (exit 2)
  PASS  remove of a name ending in a newline refused (exit 2)
  PASS  add keeps the lower-case rule, and says so
  PASS  add beside a static host, the domain stored with capitals: refused (exit 3)
  PASS  add beside a static host, the domain stored with capitals: reason given

## openwrt-dns-address-change: names in any case (T-173) (sh)

  PASS  add of a name with an entry by hand stored with capitals: refused (exit 3)
  PASS  add of a name with an entry by hand stored with capitals: reason given
  PASS  remove of an entry by hand stored with capitals: refused (exit 3)
  PASS  remove of an entry by hand stored with capitals: reason given
  PASS  add of our entry, stored with capitals: NO CHANGE, as stored
  PASS  add of our entry, stored with capitals, another address: refused (exit 3)
  PASS  add of our entry, stored with capitals, another address: reason given
  PASS  remove of our entry, stored with capitals: the entry and the record go
  PASS  remove with an entry in another case beside ours: only ours goes
  PASS  add under a domain stored with capitals: not outside it
  PASS    a name outside it is still refused: refused (exit 3)
  PASS    a name outside it is still refused: reason given
  PASS  add keeps the lower-case rule

## openwrt-dns-forward-change: domains in any case (T-173) (sh)

  PASS  add of a domain with a forwarder by hand stored with capitals, another server: refused (exit 3)
  PASS  add of a domain with a forwarder by hand stored with capitals, another server: reason given
  PASS  add of the same forwarder, stored with capitals: refused (exit 3)
  PASS  add of the same forwarder, stored with capitals: reason given
  PASS  remove beside a forwarder by hand stored with capitals: refused (exit 3)
  PASS  remove beside a forwarder by hand stored with capitals: reason given
  PASS  add --allow-private, rebind_domain holds it with capitals: not added twice
  PASS  add without --allow-private: no warning, it is in rebind_domain
  PASS    no WARNING
  PASS  forward-list: rebind_domain stored with capitals counts
  PASS  openwrt-dns show: the same
  PASS  add keeps the lower-case rule

## openwrt-dns-domain-change: the domain in any case (T-173) (sh)

  PASS  set of a domain stored with capitals by hand: NO CHANGE, as stored
  PASS    another domain is still refused: refused (exit 3)
  PASS    another domain is still refused: reason given
  PASS  set of our domain, stored with capitals: NO CHANGE, as stored
  PASS  clear of our domain, stored with capitals: cleared
  PASS  the stock pair is lan exactly: Lan is not taken over: refused (exit 3)
  PASS  the stock pair is lan exactly: Lan is not taken over: reason given

## openwrt-dhcp-static-change: names in any case (T-173) (sh)

  PASS  pin of a name stored with capitals: refused (exit 3)
  PASS  pin of a name stored with capitals: reason given
  PASS  the same pin, stored with capitals: NO CHANGE, as stored
  PASS  remove of a pin stored with capitals, by its lower-case name
  PASS  remove: a name two pins have, in different case: refused (exit 3)
  PASS  remove: a name two pins have, in different case: reason given
  PASS  remove keeps the lower-case rule

## openwrt-dns-alias-change: names in any case (T-173) (busybox ash)

  PASS  add beside a host record stored with capitals: refused (exit 3)
  PASS  add beside a host record stored with capitals: reason given
  PASS  add beside a static host stored with capitals (bare): refused (exit 3)
  PASS  add beside a static host stored with capitals (bare): reason given
  PASS  add beside a static host stored with capitals (with the domain): refused (exit 3)
  PASS  add beside a static host stored with capitals (with the domain): reason given
  PASS  add beside an address entry stored with capitals: refused (exit 3)
  PASS  add beside an address entry stored with capitals: reason given
  PASS  add beside a cname by hand stored with capitals: refused (exit 3)
  PASS  add beside a cname by hand stored with capitals: reason given
  PASS  add beside an alias of ours stored with capitals, another target: refused (exit 3)
  PASS  add beside an alias of ours stored with capitals, another target: reason given
  PASS  add that closes a loop through cnames stored with capitals: refused (exit 3)
  PASS  add that closes a loop through cnames stored with capitals: reason given
  PASS  add of an alias of ours stored with capitals, the same target: NO CHANGE, as stored
  PASS    a name only like a stored one is not refused
  PASS  remove --name old.example.internal: the alias stored as Old.example.internal
  PASS  remove --name Old.example.internal: the alias stored as Old.example.internal
  PASS  remove --name OLD.EXAMPLE.INTERNAL: the alias stored as Old.example.internal
  PASS  remove applied: the alias named as stored
  PASS  remove of a cname by hand stored with capitals, by its lower-case name: refused (exit 3)
  PASS  remove of a cname by hand stored with capitals, by its lower-case name: reason given
  PASS  remove of no such alias: exit 4, the name as given
  PASS  remove, only the start of a stored name: exit 4
  PASS  alias 'remove --name Old..internal' refused (exit 2)
  PASS  alias 'remove --name -Old.x' refused (exit 2)
  PASS  alias 'remove --name Old-.x' refused (exit 2)
  PASS  alias 'remove --name O_ld.x' refused (exit 2)
  PASS  alias 'remove --name Old.x.' refused (exit 2)
  PASS  alias 'remove --name A234567890123456789012345678901234567890123456789012345678901234.x' refused (exit 2)
  PASS  alias 'remove --name 192.0.2.5' refused (exit 2)
  PASS  alias 'add --name Old.example.internal --target node1' refused (exit 2)
  PASS  alias 'add --name old.example.internal --target Node1' refused (exit 2)
  PASS  remove of a name ending in a newline refused (exit 2)
  PASS  add keeps the lower-case rule, and says so
  PASS  add beside a static host, the domain stored with capitals: refused (exit 3)
  PASS  add beside a static host, the domain stored with capitals: reason given

## openwrt-dns-address-change: names in any case (T-173) (busybox ash)

  PASS  add of a name with an entry by hand stored with capitals: refused (exit 3)
  PASS  add of a name with an entry by hand stored with capitals: reason given
  PASS  remove of an entry by hand stored with capitals: refused (exit 3)
  PASS  remove of an entry by hand stored with capitals: reason given
  PASS  add of our entry, stored with capitals: NO CHANGE, as stored
  PASS  add of our entry, stored with capitals, another address: refused (exit 3)
  PASS  add of our entry, stored with capitals, another address: reason given
  PASS  remove of our entry, stored with capitals: the entry and the record go
  PASS  remove with an entry in another case beside ours: only ours goes
  PASS  add under a domain stored with capitals: not outside it
  PASS    a name outside it is still refused: refused (exit 3)
  PASS    a name outside it is still refused: reason given
  PASS  add keeps the lower-case rule

## openwrt-dns-forward-change: domains in any case (T-173) (busybox ash)

  PASS  add of a domain with a forwarder by hand stored with capitals, another server: refused (exit 3)
  PASS  add of a domain with a forwarder by hand stored with capitals, another server: reason given
  PASS  add of the same forwarder, stored with capitals: refused (exit 3)
  PASS  add of the same forwarder, stored with capitals: reason given
  PASS  remove beside a forwarder by hand stored with capitals: refused (exit 3)
  PASS  remove beside a forwarder by hand stored with capitals: reason given
  PASS  add --allow-private, rebind_domain holds it with capitals: not added twice
  PASS  add without --allow-private: no warning, it is in rebind_domain
  PASS    no WARNING
  PASS  forward-list: rebind_domain stored with capitals counts
  PASS  openwrt-dns show: the same
  PASS  add keeps the lower-case rule

## openwrt-dns-domain-change: the domain in any case (T-173) (busybox ash)

  PASS  set of a domain stored with capitals by hand: NO CHANGE, as stored
  PASS    another domain is still refused: refused (exit 3)
  PASS    another domain is still refused: reason given
  PASS  set of our domain, stored with capitals: NO CHANGE, as stored
  PASS  clear of our domain, stored with capitals: cleared
  PASS  the stock pair is lan exactly: Lan is not taken over: refused (exit 3)
  PASS  the stock pair is lan exactly: Lan is not taken over: reason given

## openwrt-dhcp-static-change: names in any case (T-173) (busybox ash)

  PASS  pin of a name stored with capitals: refused (exit 3)
  PASS  pin of a name stored with capitals: reason given
  PASS  the same pin, stored with capitals: NO CHANGE, as stored
  PASS  remove of a pin stored with capitals, by its lower-case name
  PASS  remove: a name two pins have, in different case: refused (exit 3)
  PASS  remove: a name two pins have, in different case: reason given
  PASS  remove keeps the lower-case rule

## T-159, T-160 health check on the dns change scripts (sh)

  PASS  dns_domain health: applied
  PASS    the state carries health=dns
  PASS    healthy: confirmed
  PASS    the inverse action carries health=dns too
  PASS    dnsmasq failing (stop): exit 1, ROLLED BACK
  PASS    with the health reason
  PASS    rpcd's rollback ran, no confirm
  PASS  dns_forward health: applied
  PASS    the state carries health=dns
  PASS    healthy: confirmed
  PASS    the inverse action carries health=dns too
  PASS    dnsmasq failing (mute): exit 1, ROLLED BACK
  PASS    with the health reason
  PASS    rpcd's rollback ran, no confirm
  PASS  dns_address health: applied
  PASS    the state carries health=dns
  PASS    healthy: confirmed
  PASS    the inverse action carries health=dns too
  PASS    dnsmasq failing (stop): exit 1, ROLLED BACK
  PASS    with the health reason
  PASS    rpcd's rollback ran, no confirm
  PASS  dns_host health: applied
  PASS    the state carries health=dns
  PASS    healthy: confirmed
  PASS    the inverse action carries health=dns too
  PASS    dnsmasq failing (stop): exit 1, ROLLED BACK
  PASS    with the health reason
  PASS    rpcd's rollback ran, no confirm
  PASS  dns_host health: applied
  PASS    the state carries health=dns
  PASS    healthy: confirmed
  PASS    the inverse action carries health=dns too
  PASS    dnsmasq failing (mute): exit 1, ROLLED BACK
  PASS    with the health reason
  PASS    rpcd's rollback ran, no confirm
  PASS  dns_alias health: applied
  PASS    the state carries health=dns
  PASS    healthy: confirmed
  PASS    the inverse action carries health=dns too
  PASS    dnsmasq failing (mute): exit 1, ROLLED BACK
  PASS    with the health reason
  PASS    rpcd's rollback ran, no confirm

## T-159, T-160 health check on the dns change scripts (busybox ash)

  PASS  dns_domain health: applied
  PASS    the state carries health=dns
  PASS    healthy: confirmed
  PASS    the inverse action carries health=dns too
  PASS    dnsmasq failing (stop): exit 1, ROLLED BACK
  PASS    with the health reason
  PASS    rpcd's rollback ran, no confirm
  PASS  dns_forward health: applied
  PASS    the state carries health=dns
  PASS    healthy: confirmed
  PASS    the inverse action carries health=dns too
  PASS    dnsmasq failing (mute): exit 1, ROLLED BACK
  PASS    with the health reason
  PASS    rpcd's rollback ran, no confirm
  PASS  dns_address health: applied
  PASS    the state carries health=dns
  PASS    healthy: confirmed
  PASS    the inverse action carries health=dns too
  PASS    dnsmasq failing (stop): exit 1, ROLLED BACK
  PASS    with the health reason
  PASS    rpcd's rollback ran, no confirm
  PASS  dns_host health: applied
  PASS    the state carries health=dns
  PASS    healthy: confirmed
  PASS    the inverse action carries health=dns too
  PASS    dnsmasq failing (stop): exit 1, ROLLED BACK
  PASS    with the health reason
  PASS    rpcd's rollback ran, no confirm
  PASS  dns_host health: applied
  PASS    the state carries health=dns
  PASS    healthy: confirmed
  PASS    the inverse action carries health=dns too
  PASS    dnsmasq failing (mute): exit 1, ROLLED BACK
  PASS    with the health reason
  PASS    rpcd's rollback ran, no confirm
  PASS  dns_alias health: applied
  PASS    the state carries health=dns
  PASS    healthy: confirmed
  PASS    the inverse action carries health=dns too
  PASS    dnsmasq failing (mute): exit 1, ROLLED BACK
  PASS    with the health reason
  PASS    rpcd's rollback ran, no confirm

Results: 4935 passed, 0 failed, 0 skipped
VERDICT: PASS
