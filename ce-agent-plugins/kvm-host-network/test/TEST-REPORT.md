# Test report: kvm-host-network (ce-agent-plugins)
Generated: 2026-12-01T13:11:55Z

## Static checks

  PASS  kvm-net-show.sh parses (bash -n)
  PASS  kvm-net-show.sh is executable
  PASS  kvm-net-bridge-add.sh parses (bash -n)
  PASS  kvm-net-bridge-add.sh is executable
  PASS  kvm-net-bridge-remove.sh parses (bash -n)
  PASS  kvm-net-bridge-remove.sh is executable
  PASS  kvm-net-nic-attach.sh parses (bash -n)
  PASS  kvm-net-nic-attach.sh is executable
  PASS  kvm-net-nic-detach.sh parses (bash -n)
  PASS  kvm-net-nic-detach.sh is executable
  PASS  library parses
  PASS  shellcheck clean

## Usage

  PASS  kvm-net-show: no arguments exits 2
  PASS  kvm-net-show: no arguments prints usage
  PASS  kvm-net-bridge-add: no arguments exits 2
  PASS  kvm-net-bridge-add: no arguments prints usage
  PASS  kvm-net-bridge-remove: no arguments exits 2
  PASS  kvm-net-bridge-remove: no arguments prints usage
  PASS  kvm-net-nic-attach: no arguments exits 2
  PASS  kvm-net-nic-attach: no arguments prints usage
  PASS  kvm-net-nic-detach: no arguments exits 2
  PASS  kvm-net-nic-detach: no arguments prints usage
  PASS  show: unknown subcommand exits 2
  PASS  show: unknown flag exits 2
  PASS  show: --json with --text exits 2
  PASS  show: extra argument exits 2
  PASS  bridge-add: one argument exits 2
  PASS  bridge-add: only the flag exits 2
  PASS  nic-attach: two arguments exits 2
  PASS  nic-detach: one argument exits 2
  PASS  bridge-remove: two arguments exits 2

## kvm-net-show

  PASS  show (default) exits 0
  PASS  show prints text by default
  PASS  default output is the text listing
  PASS  show --json exits 0
  PASS  show is valid JSON with the host name
  PASS  bridge br-80 members
  PASS  br0 members
  PASS  vlan80 parent eno1 id 80
  PASS  br0 address
  PASS  interface kinds
  PASS  default route
  PASS  route without via: dst dev src proto in place
  PASS  bench route line without via
  PASS  IPv6 route without via: dev metric proto
  PASS  ifupdown files listed
  PASS  wpa options named as left out
  PASS  libvirt ok
  PASS  guest router-01 running with two NICs
  PASS  NIC on br-80 is in config and live on vnet1
  PASS  shut-off guest NIC is config only
  PASS  psk value is not in the JSON
  PASS  ssid value is not in the JSON
  PASS  wireless key value is not in the JSON
  PASS  redacted line keeps the option name
  PASS  other lines are kept
  PASS  show --text exits 0
  PASS  show --text is the same as the default
  PASS  text names the bridge members
  PASS  text: route without via
  PASS  text: bench route without via
  PASS  text: IPv6 route without via
  PASS  text: default route keeps via
  PASS  text names the VLAN
  PASS  text names what was left out
  PASS  psk value is not in the text
  PASS  ssid value is not in the text
  PASS  text lists the guest NIC
  PASS  show changed nothing
  PASS  show without virsh exits 0
  PASS  libvirt absent is reported

## kvm-net-bridge-add

  PASS  preview exits 0
  PASS  preview prints the iface line
  PASS  preview prints the vlan add
  PASS  preview prints auto
  PASS  preview names the command
  PASS  preview wrote no file
  PASS  preview ran nothing
  PASS  add exits 0
  PASS  add says what it did
  PASS  file is exactly the host's pattern
  PASS  file mode 644
  PASS  ifup saw the file already in place
  PASS  ifup br-201 was run once
  PASS  no stray temp file left
  PASS  the LAN interfaces file is untouched
  PASS  second add of the same id is refused
  PASS  second add names the file
  PASS  id with a file: exit 3
  PASS  id with a file: says why
  PASS  id with a file: nothing changed
  PASS  id with only a bridge device (no file): exit 3
  PASS  id with only a bridge device (no file): says why
  PASS  id with only a bridge device (no file): nothing changed
  PASS  id with only a VLAN device: exit 3
  PASS  id with only a VLAN device: says why
  PASS  id with only a VLAN device: nothing changed
  PASS  id defined in a differently named ifupdown file: exit 3
  PASS  id defined in a differently named ifupdown file: says why
  PASS  id defined in a differently named ifupdown file: nothing changed
  PASS  vlan device defined in /etc/network/interfaces: exit 3
  PASS  vlan device defined in /etc/network/interfaces: says why
  PASS  vlan device defined in /etc/network/interfaces: nothing changed
  PASS  trunk does not exist: exit 4
  PASS  trunk does not exist: says not found
  PASS  trunk does not exist: says why
  PASS  trunk does not exist: nothing changed
  PASS  trunk is the LAN bridge: exit 3
  PASS  trunk is the LAN bridge: says why
  PASS  trunk is the LAN bridge: nothing changed
  PASS  trunk is a VLAN device: exit 3
  PASS  trunk is a VLAN device: says why
  PASS  trunk is a VLAN device: nothing changed
  PASS  trunk is lo: exit 3
  PASS  trunk is lo: says why
  PASS  trunk is lo: nothing changed
  PASS  id 0: exit 3
  PASS  id 0: says why
  PASS  id 0: nothing changed
  PASS  id 4095: exit 3
  PASS  id 4095: says why
  PASS  id 4095: nothing changed
  PASS  id with a leading zero: exit 3
  PASS  id with a leading zero: says why
  PASS  id with a leading zero: nothing changed
  PASS  id not a number: exit 3
  PASS  id not a number: says why
  PASS  id not a number: nothing changed
  PASS  trunk name with a shell character: exit 3
  PASS  trunk name with a shell character: says why
  PASS  trunk name with a shell character: nothing changed
  PASS  trunk name too long: exit 3
  PASS  trunk name too long: says why
  PASS  trunk name too long: nothing changed
  PASS  preview of a refused id still refuses: exit 3
  PASS  preview of a refused id still refuses: says why
  PASS  preview of a refused id still refuses: nothing changed
  PASS  preview with a missing trunk is not found (exit 4)
  PASS  failed ifup exits 1
  PASS  failed ifup says so and why
  PASS  failed ifup says the file was removed
  PASS  failed ifup left no file
  PASS  failed ifup left the host as it was
  PASS  the half-made vlan device was deleted

## kvm-net-nic-attach

  PASS  preview exits 0
  PASS  preview prints the command
  PASS  preview attached nothing
  PASS  attach exits 0
  PASS  attach says what it did
  PASS  attach ran virsh attach-interface with --live --config
  PASS  the saved definition has the NIC
  PASS  the running guest has the NIC
  PASS  attach to a shut-off guest exits 0
  PASS  shut-off guest gets --config only
  PASS  shut-off guest gets no --live
  PASS  attach says saved definition only
  PASS  attaching the same MAC again is refused
  PASS  MAC of a host interface: exit 3
  PASS  MAC of a host interface: says why
  PASS  MAC of a host interface: nothing changed
  PASS  MAC of a host interface, upper case: exit 3
  PASS  MAC of a host interface, upper case: says why
  PASS  MAC of a host interface, upper case: nothing changed
  PASS  MAC of a host tap: exit 3
  PASS  MAC of a host tap: says why
  PASS  MAC of a host tap: nothing changed
  PASS  MAC in another guest's saved definition: exit 3
  PASS  MAC in another guest's saved definition: says why
  PASS  MAC in another guest's saved definition: nothing changed
  PASS  MAC in the same guest's saved definition: exit 3
  PASS  MAC in the same guest's saved definition: says why
  PASS  MAC in the same guest's saved definition: nothing changed
  PASS  MAC only in a running definition: exit 3
  PASS  MAC only in a running definition: says why
  PASS  MAC only in a running definition: nothing changed
  PASS  bridge does not exist: exit 4
  PASS  bridge does not exist: says not found
  PASS  bridge does not exist: says why
  PASS  bridge does not exist: nothing changed
  PASS  bridge is not a bridge: exit 3
  PASS  bridge is not a bridge: says why
  PASS  bridge is not a bridge: nothing changed
  PASS  guest does not exist: exit 4
  PASS  guest does not exist: says not found
  PASS  guest does not exist: says why
  PASS  guest does not exist: nothing changed
  PASS  MAC malformed: exit 3
  PASS  MAC malformed: says why
  PASS  MAC malformed: nothing changed
  PASS  MAC multicast: exit 3
  PASS  MAC multicast: says why
  PASS  MAC multicast: nothing changed
  PASS  guest name with a shell character: exit 3
  PASS  guest name with a shell character: says why
  PASS  guest name with a shell character: nothing changed
  PASS  virsh failure exits 1
  PASS  virsh failure is reported

## kvm-net-nic-detach

  PASS  preview exits 0
  PASS  preview prints the command
  PASS  preview detached nothing
  PASS  detach exits 0
  PASS  detach says what it did
  PASS  the saved definition lost the NIC
  PASS  the running guest lost the NIC
  PASS  the LAN NIC stays
  PASS  detach from a shut-off guest exits 0
  PASS  shut-off guest: --config only
  PASS  shut-off guest: no --live
  PASS  live-only NIC detaches
  PASS  live-only NIC: --live only
  PASS  live-only NIC: not --config
  PASS  unacknowledged unplug exits 5
  PASS  pending: says the unplug is pending
  PASS  pending: says the guest did not acknowledge
  PASS  pending: says the config was removed
  PASS  pending: not reported as removed
  PASS  pending: the saved definition lost the NIC
  PASS  pending: the live NIC is still there
  PASS  second detach of the pending NIC exits 5 again, not 0
  PASS  shut-off guest detach is unaffected
  PASS  MAC in neither table (after a pending unplug): exit 4
  PASS  MAC in neither table (after a pending unplug): says not found
  PASS  MAC in neither table (after a pending unplug): says why
  PASS  MAC in neither table (after a pending unplug): nothing changed
  PASS  guest has no such NIC: exit 4
  PASS  guest has no such NIC: says not found
  PASS  guest has no such NIC: says why
  PASS  guest has no such NIC: nothing changed
  PASS  other guest's MAC: exit 4
  PASS  other guest's MAC: says not found
  PASS  other guest's MAC: says why
  PASS  other guest's MAC: nothing changed
  PASS  guest does not exist: exit 4
  PASS  guest does not exist: says not found
  PASS  guest does not exist: says why
  PASS  guest does not exist: nothing changed
  PASS  MAC malformed: exit 3
  PASS  MAC malformed: says why
  PASS  MAC malformed: nothing changed

## kvm-net-bridge-remove

  PASS  guest NIC live and saved on the bridge: exit 3
  PASS  guest NIC live and saved on the bridge: says why
  PASS  guest NIC live and saved on the bridge: nothing changed
  PASS  guest NIC only in a saved definition: exit 3
  PASS  guest NIC only in a saved definition: says why
  PASS  guest NIC only in a saved definition: nothing changed
  PASS  guest NIC through a libvirt network: exit 3
  PASS  guest NIC through a libvirt network: says why
  PASS  guest NIC through a libvirt network: nothing changed
  PASS  member other than the vlan device: exit 3
  PASS  member other than the vlan device: says why
  PASS  member other than the vlan device: nothing changed
  PASS  hand-written file with an address: exit 3
  PASS  hand-written file with an address: says why
  PASS  hand-written file with an address: nothing changed
  PASS  id without a file: exit 4
  PASS  id without a file: says not found
  PASS  id without a file: says why
  PASS  id without a file: nothing changed
  PASS  id outside the range: exit 3
  PASS  id outside the range: says why
  PASS  id outside the range: nothing changed
  PASS  id that is the LAN bridge's name: exit 3
  PASS  id that is the LAN bridge's name: says why
  PASS  id that is the LAN bridge's name: nothing changed
  PASS  a pattern file with an extra stanza: exit 3
  PASS  a pattern file with an extra stanza: says why
  PASS  a pattern file with an extra stanza: nothing changed
  PASS  a pattern file with an added address line: exit 3
  PASS  a pattern file with an added address line: says why
  PASS  a pattern file with an added address line: nothing changed
  PASS  a pattern file with a post-up: exit 3
  PASS  a pattern file with a post-up: says why
  PASS  a pattern file with a post-up: nothing changed
  PASS  bridge with an address: exit 3
  PASS  bridge with an address: says why
  PASS  bridge with an address: nothing changed
  PASS  several guest NICs: the first: exit 3
  PASS  several guest NICs: the first: says why
  PASS  several guest NICs: the first: nothing changed
  PASS  several guest NICs: the second is named too
  PASS  bridge with only link-local addresses: preview exits 0
  PASS  bridge with only link-local addresses: remove exits 0
  PASS  link-local only: the file is deleted
  PASS  link-local plus a global IPv6 address: exit 3
  PASS  link-local plus a global IPv6 address: says why
  PASS  link-local plus a global IPv6 address: nothing changed
  PASS  the link-local address is not named
  PASS  preview exits 0
  PASS  preview names ifdown
  PASS  preview names the file
  PASS  preview changed nothing
  PASS  remove exits 0
  PASS  remove says what it did
  PASS  ifdown br-120 was run
  PASS  the file is deleted
  PASS  the devices are gone
  PASS  other files are untouched
  PASS  removing again is not found (exit 4)
  PASS  failed ifdown exits 1
  PASS  failed ifdown says the file was kept
  PASS  failed ifdown kept the file
  PASS  bridge not up: remove exits 0
  PASS  bridge not up: no ifdown

## Plain-token arguments

  PASS  guest with 'a b': exit 3
  PASS  guest with 'a b': says why
  PASS  guest with 'a b': nothing changed
  PASS  bridge with 'a b': exit 3
  PASS  bridge with 'a b': says why
  PASS  bridge with 'a b': nothing changed
  PASS  trunk with 'a b': exit 3
  PASS  trunk with 'a b': says why
  PASS  trunk with 'a b': nothing changed
  PASS  detach guest with 'a b': exit 3
  PASS  detach guest with 'a b': says why
  PASS  detach guest with 'a b': nothing changed
  PASS  mac with 'a b': exit 3
  PASS  mac with 'a b': says why
  PASS  mac with 'a b': nothing changed
  PASS  id with 'a b': exit 3
  PASS  id with 'a b': says why
  PASS  id with 'a b': nothing changed
  PASS  guest with 'a/b': exit 3
  PASS  guest with 'a/b': says why
  PASS  guest with 'a/b': nothing changed
  PASS  bridge with 'a/b': exit 3
  PASS  bridge with 'a/b': says why
  PASS  bridge with 'a/b': nothing changed
  PASS  trunk with 'a/b': exit 3
  PASS  trunk with 'a/b': says why
  PASS  trunk with 'a/b': nothing changed
  PASS  detach guest with 'a/b': exit 3
  PASS  detach guest with 'a/b': says why
  PASS  detach guest with 'a/b': nothing changed
  PASS  mac with 'a/b': exit 3
  PASS  mac with 'a/b': says why
  PASS  mac with 'a/b': nothing changed
  PASS  id with 'a/b': exit 3
  PASS  id with 'a/b': says why
  PASS  id with 'a/b': nothing changed
  PASS  guest with 'a;b': exit 3
  PASS  guest with 'a;b': says why
  PASS  guest with 'a;b': nothing changed
  PASS  bridge with 'a;b': exit 3
  PASS  bridge with 'a;b': says why
  PASS  bridge with 'a;b': nothing changed
  PASS  trunk with 'a;b': exit 3
  PASS  trunk with 'a;b': says why
  PASS  trunk with 'a;b': nothing changed
  PASS  detach guest with 'a;b': exit 3
  PASS  detach guest with 'a;b': says why
  PASS  detach guest with 'a;b': nothing changed
  PASS  mac with 'a;b': exit 3
  PASS  mac with 'a;b': says why
  PASS  mac with 'a;b': nothing changed
  PASS  id with 'a;b': exit 3
  PASS  id with 'a;b': says why
  PASS  id with 'a;b': nothing changed
  PASS  guest with 'a$b': exit 3
  PASS  guest with 'a$b': says why
  PASS  guest with 'a$b': nothing changed
  PASS  bridge with 'a$b': exit 3
  PASS  bridge with 'a$b': says why
  PASS  bridge with 'a$b': nothing changed
  PASS  trunk with 'a$b': exit 3
  PASS  trunk with 'a$b': says why
  PASS  trunk with 'a$b': nothing changed
  PASS  detach guest with 'a$b': exit 3
  PASS  detach guest with 'a$b': says why
  PASS  detach guest with 'a$b': nothing changed
  PASS  mac with 'a$b': exit 3
  PASS  mac with 'a$b': says why
  PASS  mac with 'a$b': nothing changed
  PASS  id with 'a$b': exit 3
  PASS  id with 'a$b': says why
  PASS  id with 'a$b': nothing changed
  PASS  guest with 'a`b': exit 3
  PASS  guest with 'a`b': says why
  PASS  guest with 'a`b': nothing changed
  PASS  bridge with 'a`b': exit 3
  PASS  bridge with 'a`b': says why
  PASS  bridge with 'a`b': nothing changed
  PASS  trunk with 'a`b': exit 3
  PASS  trunk with 'a`b': says why
  PASS  trunk with 'a`b': nothing changed
  PASS  detach guest with 'a`b': exit 3
  PASS  detach guest with 'a`b': says why
  PASS  detach guest with 'a`b': nothing changed
  PASS  mac with 'a`b': exit 3
  PASS  mac with 'a`b': says why
  PASS  mac with 'a`b': nothing changed
  PASS  id with 'a`b': exit 3
  PASS  id with 'a`b': says why
  PASS  id with 'a`b': nothing changed
  PASS  guest with 'a*b': exit 3
  PASS  guest with 'a*b': says why
  PASS  guest with 'a*b': nothing changed
  PASS  bridge with 'a*b': exit 3
  PASS  bridge with 'a*b': says why
  PASS  bridge with 'a*b': nothing changed
  PASS  trunk with 'a*b': exit 3
  PASS  trunk with 'a*b': says why
  PASS  trunk with 'a*b': nothing changed
  PASS  detach guest with 'a*b': exit 3
  PASS  detach guest with 'a*b': says why
  PASS  detach guest with 'a*b': nothing changed
  PASS  mac with 'a*b': exit 3
  PASS  mac with 'a*b': says why
  PASS  mac with 'a*b': nothing changed
  PASS  id with 'a*b': exit 3
  PASS  id with 'a*b': says why
  PASS  id with 'a*b': nothing changed
  PASS  guest with 'a'b': exit 3
  PASS  guest with 'a'b': says why
  PASS  guest with 'a'b': nothing changed
  PASS  bridge with 'a'b': exit 3
  PASS  bridge with 'a'b': says why
  PASS  bridge with 'a'b': nothing changed
  PASS  trunk with 'a'b': exit 3
  PASS  trunk with 'a'b': says why
  PASS  trunk with 'a'b': nothing changed
  PASS  detach guest with 'a'b': exit 3
  PASS  detach guest with 'a'b': says why
  PASS  detach guest with 'a'b': nothing changed
  PASS  mac with 'a'b': exit 3
  PASS  mac with 'a'b': says why
  PASS  mac with 'a'b': nothing changed
  PASS  id with 'a'b': exit 3
  PASS  id with 'a'b': says why
  PASS  id with 'a'b': nothing changed
  PASS  guest with 'a"b': exit 3
  PASS  guest with 'a"b': says why
  PASS  guest with 'a"b': nothing changed
  PASS  bridge with 'a"b': exit 3
  PASS  bridge with 'a"b': says why
  PASS  bridge with 'a"b': nothing changed
  PASS  trunk with 'a"b': exit 3
  PASS  trunk with 'a"b': says why
  PASS  trunk with 'a"b': nothing changed
  PASS  detach guest with 'a"b': exit 3
  PASS  detach guest with 'a"b': says why
  PASS  detach guest with 'a"b': nothing changed
  PASS  mac with 'a"b': exit 3
  PASS  mac with 'a"b': says why
  PASS  mac with 'a"b': nothing changed
  PASS  id with 'a"b': exit 3
  PASS  id with 'a"b': says why
  PASS  id with 'a"b': nothing changed
  PASS  guest with 'a|b': exit 3
  PASS  guest with 'a|b': says why
  PASS  guest with 'a|b': nothing changed
  PASS  bridge with 'a|b': exit 3
  PASS  bridge with 'a|b': says why
  PASS  bridge with 'a|b': nothing changed
  PASS  trunk with 'a|b': exit 3
  PASS  trunk with 'a|b': says why
  PASS  trunk with 'a|b': nothing changed
  PASS  detach guest with 'a|b': exit 3
  PASS  detach guest with 'a|b': says why
  PASS  detach guest with 'a|b': nothing changed
  PASS  mac with 'a|b': exit 3
  PASS  mac with 'a|b': says why
  PASS  mac with 'a|b': nothing changed
  PASS  id with 'a|b': exit 3
  PASS  id with 'a|b': says why
  PASS  id with 'a|b': nothing changed
  PASS  guest with 'a\\b': exit 3
  PASS  guest with 'a\\b': says why
  PASS  guest with 'a\\b': nothing changed
  PASS  bridge with 'a\\b': exit 3
  PASS  bridge with 'a\\b': says why
  PASS  bridge with 'a\\b': nothing changed
  PASS  trunk with 'a\\b': exit 3
  PASS  trunk with 'a\\b': says why
  PASS  trunk with 'a\\b': nothing changed
  PASS  detach guest with 'a\\b': exit 3
  PASS  detach guest with 'a\\b': says why
  PASS  detach guest with 'a\\b': nothing changed
  PASS  mac with 'a\\b': exit 3
  PASS  mac with 'a\\b': says why
  PASS  mac with 'a\\b': nothing changed
  PASS  id with 'a\\b': exit 3
  PASS  id with 'a\\b': says why
  PASS  id with 'a\\b': nothing changed
  PASS  guest with 'a(b': exit 3
  PASS  guest with 'a(b': says why
  PASS  guest with 'a(b': nothing changed
  PASS  bridge with 'a(b': exit 3
  PASS  bridge with 'a(b': says why
  PASS  bridge with 'a(b': nothing changed
  PASS  trunk with 'a(b': exit 3
  PASS  trunk with 'a(b': says why
  PASS  trunk with 'a(b': nothing changed
  PASS  detach guest with 'a(b': exit 3
  PASS  detach guest with 'a(b': says why
  PASS  detach guest with 'a(b': nothing changed
  PASS  mac with 'a(b': exit 3
  PASS  mac with 'a(b': says why
  PASS  mac with 'a(b': nothing changed
  PASS  id with 'a(b': exit 3
  PASS  id with 'a(b': says why
  PASS  id with 'a(b': nothing changed
  PASS  sidecar patterns admit plain tokens only

## Add, attach, refuse, detach, remove

  PASS  e2e: add br-201
  PASS  e2e: attach a NIC
  PASS  e2e: remove refused while the NIC is there
  PASS  e2e: names the guest
  PASS  e2e: file still there
  PASS  e2e: detach the NIC
  PASS  e2e: remove br-201
  PASS  e2e: file gone
  PASS  e2e: the id can be added again

## Schema sidecars

  PASS  kvm-net-show sidecar is consistent with the script
  PASS  kvm-net-bridge-add sidecar is consistent with the script
  PASS  kvm-net-bridge-remove sidecar is consistent with the script
  PASS  kvm-net-nic-attach sidecar is consistent with the script
  PASS  kvm-net-nic-detach sidecar is consistent with the script
  PASS  argv order of bridge-add (preview, vlan_id, trunk) is accepted
  PASS  argv order of nic-attach (preview, guest, bridge, mac) is accepted
  PASS  argv order of nic-detach (preview, guest, mac) is accepted
  PASS  argv order of bridge-remove (preview, vlan_id) is accepted
  PASS  argv order of show (show, text) is accepted
  PASS  argv order of show (show, json) is accepted

## install.sh

  PASS  dry-run exits 0
  PASS  dry-run installs nothing
  PASS  dry-run leaves scripts.conf alone
  PASS  install exits 0
  PASS  installed kvm-net-show.sh
  PASS  scripts.conf has kvm-net-show
  PASS  installed the sidecar kvm-net-show.sh.schema.json beside the script, 644
  PASS    its mode
  PASS  installed kvm-net-bridge-add.sh
  PASS  scripts.conf has kvm-net-bridge-add
  PASS  installed the sidecar kvm-net-bridge-add.sh.schema.json beside the script, 644
  PASS    its mode
  PASS  installed kvm-net-bridge-remove.sh
  PASS  scripts.conf has kvm-net-bridge-remove
  PASS  installed the sidecar kvm-net-bridge-remove.sh.schema.json beside the script, 644
  PASS    its mode
  PASS  installed kvm-net-nic-attach.sh
  PASS  scripts.conf has kvm-net-nic-attach
  PASS  installed the sidecar kvm-net-nic-attach.sh.schema.json beside the script, 644
  PASS    its mode
  PASS  installed kvm-net-nic-detach.sh
  PASS  scripts.conf has kvm-net-nic-detach
  PASS  installed the sidecar kvm-net-nic-detach.sh.schema.json beside the script, 644
  PASS    its mode
  PASS  no scripts.conf entry for a sidecar
  PASS  installed the library
  PASS  the profile snippet is printed
  PASS  the snippet says no run_as
  PASS  the snippet has caps = CAP_NET_ADMIN
  PASS  the snippet keeps no_new_privileges
  PASS  agent.conf is never edited
  PASS  an installed script finds its library
  PASS  second install exits 0
  PASS  second install changes nothing
  PASS  an existing entry is reported, not changed
  PASS  a changed script is replaced
  PASS  a changed sidecar is replaced
  PASS    with the plugin's
  PASS    a current sidecar is left alone
  PASS  a defined profile is recognised
  PASS  a defined profile without caps is warned about
  PASS  a profile with caps is not warned about
  PASS  missing brctl is warned about
  PASS  brctl found
  PASS  no bridge-utils warning when brctl is there
  PASS  script_dirs mismatch exits 1
  PASS  script_dirs mismatch installs nothing
  PASS  --script-dir under script_dirs installs
  PASS  installed under the chosen folder
  PASS  tool check is reported
  PASS  no scripts.conf fails
  PASS  no scripts.conf explained

Results: 574 passed, 0 failed, 0 skipped
VERDICT: PASS
