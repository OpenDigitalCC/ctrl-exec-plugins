# Test report: kvm-host-network (ce-agent-plugins)
Generated: 2026-12-20T17:40:33Z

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
  PASS  kvm-net-trunk-add.sh parses (bash -n)
  PASS  kvm-net-trunk-add.sh is executable
  PASS  kvm-net-trunk-remove.sh parses (bash -n)
  PASS  kvm-net-trunk-remove.sh is executable
  PASS  kvm-net-vlan-add.sh parses (bash -n)
  PASS  kvm-net-vlan-add.sh is executable
  PASS  kvm-net-vlan-remove.sh parses (bash -n)
  PASS  kvm-net-vlan-remove.sh is executable
  PASS  kvm-net-lib/kvm-net-lib.sh parses (bash -n)
  PASS  kvm-net-lib/kvm-net-ports.sh parses (bash -n)
  PASS  hooks/kvm-host-network parses (bash -n)
  PASS  the hook is executable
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
  PASS  kvm-net-trunk-add: no arguments exits 2
  PASS  kvm-net-trunk-add: no arguments prints usage
  PASS  kvm-net-trunk-remove: no arguments exits 2
  PASS  kvm-net-trunk-remove: no arguments prints usage
  PASS  kvm-net-vlan-add: no arguments exits 2
  PASS  kvm-net-vlan-add: no arguments prints usage
  PASS  kvm-net-vlan-remove: no arguments exits 2
  PASS  kvm-net-vlan-remove: no arguments prints usage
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

## kvm-net-trunk-add

  PASS  preview exits 0
  PASS  preview prints the file
  PASS  preview names the command
  PASS  preview changed nothing
  PASS  preview ran nothing
  PASS  add exits 0
  PASS  add says what it did
  PASS  the file is the documented pattern, ids sorted
  PASS  file mode 644
  PASS  the NIC carries exactly the ids, and no default VLAN
  PASS  no stray temp file left
  PASS  NIC in a bridge already: exit 3
  PASS  NIC in a bridge already: says why
  PASS  NIC in a bridge already: nothing changed
  PASS  NIC is a bridge: exit 3
  PASS  NIC is a bridge: says why
  PASS  NIC is a bridge: nothing changed
  PASS  NIC is a VLAN device: exit 3
  PASS  NIC is a VLAN device: says why
  PASS  NIC is a VLAN device: nothing changed
  PASS  NIC is lo: exit 3
  PASS  NIC is lo: says why
  PASS  NIC is lo: nothing changed
  PASS  NIC does not exist: exit 4
  PASS  NIC does not exist: says not found
  PASS  NIC does not exist: says why
  PASS  NIC does not exist: nothing changed
  PASS  an id with a VLAN device on the NIC: exit 3
  PASS  an id with a VLAN device on the NIC: says why
  PASS  an id with a VLAN device on the NIC: nothing changed
  PASS  an id whose VLAN device is in an ifupdown file, not up: exit 3
  PASS  an id whose VLAN device is in an ifupdown file, not up: says why
  PASS  an id whose VLAN device is in an ifupdown file, not up: nothing changed
  PASS  another NIC's VLAN device does not matter
  PASS  the bridge name exists: exit 3
  PASS  the bridge name exists: says why
  PASS  the bridge name exists: nothing changed
  PASS  a file of that name exists: exit 3
  PASS  a file of that name exists: says why
  PASS  a file of that name exists: nothing changed
  PASS  a stanza of that name exists: exit 3
  PASS  a stanza of that name exists: says why
  PASS  a stanza of that name exists: nothing changed
  PASS  bridge name with a dot: exit 3
  PASS  bridge name with a dot: says why
  PASS  bridge name with a dot: nothing changed
  PASS  ids '0': exit 3
  PASS  ids '0': says why
  PASS  ids '0': nothing changed
  PASS  ids '4095': exit 3
  PASS  ids '4095': says why
  PASS  ids '4095': nothing changed
  PASS  ids '010': exit 3
  PASS  ids '010': says why
  PASS  ids '010': nothing changed
  PASS  ids '10,,20': exit 3
  PASS  ids '10,,20': says why
  PASS  ids '10,,20': nothing changed
  PASS  ids '10,': exit 3
  PASS  ids '10,': says why
  PASS  ids '10,': nothing changed
  PASS  ids ',10': exit 3
  PASS  ids ',10': says why
  PASS  ids ',10': nothing changed
  PASS  ids '10-20': exit 3
  PASS  ids '10-20': says why
  PASS  ids '10-20': nothing changed
  PASS  ids 'a': exit 3
  PASS  ids 'a': says why
  PASS  ids 'a': nothing changed
  PASS  ids '10 20': exit 3
  PASS  ids '10 20': says why
  PASS  ids '10 20': nothing changed
  PASS  ids '10;id': exit 3
  PASS  ids '10;id': says why
  PASS  ids '10;id': nothing changed
  PASS  an id twice: exit 3
  PASS  an id twice: says why
  PASS  an id twice: nothing changed
  PASS  a link-local address does not count
  PASS  NIC with an address: exit 3
  PASS  NIC with an address: says why
  PASS  NIC with an address: nothing changed
  PASS  NIC with the default route: exit 3
  PASS  NIC with the default route: says why
  PASS  NIC with the default route: nothing changed
  PASS  libvirt hook not in place: exit 3
  PASS  libvirt hook not in place: says why
  PASS  libvirt hook not in place: nothing changed
  PASS  ifup fails at 'link add name br-trunk': exit 1
  PASS    says so
  PASS    the host is as it was
  PASS  ifup fails at 'vlan_filtering': exit 1
  PASS    says so
  PASS    the host is as it was
  PASS  ifup fails at 'master br-trunk': exit 1
  PASS    says so
  PASS    the host is as it was
  PASS  ifup fails at 'eno3 up': exit 1
  PASS    says so
  PASS    the host is as it was
  PASS  ifup fails at 'br-trunk up': exit 1
  PASS    says so
  PASS    the host is as it was
  PASS  a VLAN cannot be added: exit 1
  PASS    the host is as it was
  PASS  ifup is happy but the NIC has no VLANs: exit 1
  PASS    says what is wrong
  PASS    ifdown was run
  PASS    the host is as it was

## kvm-net-bridge-add beside a trunk bridge

  PASS  an id the trunk bridge carries on that NIC: exit 3
  PASS  an id the trunk bridge carries on that NIC: says why
  PASS  an id the trunk bridge carries on that NIC: nothing changed
  PASS  an id only the running port carries: exit 3
  PASS  an id only the running port carries: says why
  PASS  an id only the running port carries: nothing changed
  PASS  another id on that NIC is fine
  PASS  the same id on another NIC is fine

## kvm-net-nic-attach on a trunk bridge

  PASS  preview exits 0
  PASS  preview names the record
  PASS  preview changed nothing
  PASS  attach exits 0
  PASS  attach says what it did
  PASS  the running port has the VLANs
  PASS  the record
  PASS  the record is mode 644
  PASS  no note when the trunk NIC carries them
  PASS  a shut-off guest: exit 0
  PASS  a shut-off guest: set at the next start
  PASS  a shut-off guest has its record
  PASS  an id the trunk NIC lacks is allowed
  PASS    and noted
  PASS  no VLAN options on a trunk bridge: exit 3
  PASS  no VLAN options on a trunk bridge: says why
  PASS  no VLAN options on a trunk bridge: nothing changed
  PASS  VLAN options on a plain bridge: exit 3
  PASS  VLAN options on a plain bridge: says why
  PASS  VLAN options on a plain bridge: nothing changed
  PASS  one id tagged and untagged: exit 3
  PASS  one id tagged and untagged: says why
  PASS  one id tagged and untagged: nothing changed
  PASS  a bad tagged list: exit 3
  PASS  a bad tagged list: says why
  PASS  a bad tagged list: nothing changed
  PASS  a bad untagged id: exit 3
  PASS  a bad untagged id: says why
  PASS  a bad untagged id: nothing changed
  PASS  an option without its value exits 2
  PASS  an unknown option exits 2
  PASS  libvirt hook not in place: exit 3
  PASS  libvirt hook not in place: says why
  PASS  libvirt hook not in place: nothing changed
  PASS  a bridge that gives new ports a VLAN: exit 3
  PASS  a bridge that gives new ports a VLAN: says why
  PASS  a bridge that gives new ports a VLAN: nothing changed
  PASS  the record cannot be written: exit 1
  PASS    nothing changed
  PASS    nothing was run
  PASS  virsh fails: exit 1
  PASS    says the record was taken back
  PASS    nothing changed
  PASS  the port cannot be set: exit 1
  PASS    says all was undone
  PASS    nothing changed
  PASS    and the guest keeps the NIC: exit 1
  PASS    says the guest still has it
  PASS    its port is closed
  PASS    no record is left

## kvm-net-vlan-add

  PASS  trunk NIC, preview: exit 0
  PASS    prints the command
  PASS  guest NIC, preview prints the record
  PASS  previews changed nothing
  PASS  trunk NIC: exit 0
  PASS    the running port
  PASS    the file, in order
  PASS  guest NIC, tagged (MAC in any case): exit 0
  PASS  guest NIC, untagged: exit 0
  PASS    says where
  PASS    the running port
  PASS    the record
  PASS  shut-off guest: exit 0
  PASS    set at the next start
  PASS    the record
  PASS  an id the trunk NIC lacks is noted
  PASS  a second untagged id: exit 3
  PASS  a second untagged id: says why
  PASS  a second untagged id: nothing changed
  PASS  an id it carries, tagged: exit 3
  PASS  an id it carries, tagged: says why
  PASS  an id it carries, tagged: nothing changed
  PASS  an id it carries, untagged: exit 3
  PASS  an id it carries, untagged: says why
  PASS  an id it carries, untagged: nothing changed
  PASS  an id the trunk NIC carries: exit 3
  PASS  an id the trunk NIC carries: says why
  PASS  an id the trunk NIC carries: nothing changed
  PASS  an untagged id on the trunk NIC: exit 3
  PASS  an untagged id on the trunk NIC: says why
  PASS  an untagged id on the trunk NIC: nothing changed
  PASS  a NIC that is not the trunk NIC: exit 4
  PASS  a NIC that is not the trunk NIC: says not found
  PASS  a NIC that is not the trunk NIC: says why
  PASS  a NIC that is not the trunk NIC: nothing changed
  PASS  a MAC no guest has there: exit 4
  PASS  a MAC no guest has there: says not found
  PASS  a MAC no guest has there: says why
  PASS  a MAC no guest has there: nothing changed
  PASS  no such bridge: exit 4
  PASS  no such bridge: says not found
  PASS  no such bridge: says why
  PASS  no such bridge: nothing changed
  PASS  a plain bridge: exit 3
  PASS  a plain bridge: says why
  PASS  a plain bridge: nothing changed
  PASS  a bad id: exit 3
  PASS  a bad id: says why
  PASS  a bad id: nothing changed
  PASS  an id with a VLAN device on the NIC: exit 3
  PASS  an id with a VLAN device on the NIC: says why
  PASS  an id with a VLAN device on the NIC: nothing changed
  PASS  a malformed record: exit 3
  PASS  a malformed record: says why
  PASS  a malformed record: nothing changed
  PASS  the guest port cannot be set: exit 1
  PASS    says both were put back
  PASS    nothing changed
  PASS  the trunk NIC cannot be set: exit 1
  PASS    says the file was put back
  PASS    nothing changed
  PASS  the record cannot be written: exit 1
  PASS  the file cannot be written: exit 1
  PASS    nothing changed
  PASS  a NIC without a record gets one
  PASS    for its guest

## kvm-net-vlan-remove

  PASS  trunk NIC, preview prints the command
  PASS  guest NIC, preview prints the record
  PASS  previews changed nothing
  PASS  an id guest ports still use: exit 3
  PASS  an id guest ports still use: says why
  PASS  an id guest ports still use: nothing changed
  PASS  an id used untagged: exit 3
  PASS  an id used untagged: says why
  PASS  an id used untagged: nothing changed
  PASS  an id only the running port uses: exit 3
  PASS  an id only the running port uses: says why
  PASS  an id only the running port uses: nothing changed
  PASS  the VLAN the host has an address on: exit 3
  PASS  the VLAN the host has an address on: says why
  PASS  the VLAN the host has an address on: nothing changed
  PASS  trunk NIC: exit 0
  PASS    the running port
  PASS    the file
  PASS  an id the trunk NIC does not carry: exit 4
  PASS  an id the trunk NIC does not carry: says not found
  PASS  an id the trunk NIC does not carry: says why
  PASS  an id the trunk NIC does not carry: nothing changed
  PASS  an untagged id asked for as tagged: exit 4
  PASS  an untagged id asked for as tagged: says not found
  PASS  an untagged id asked for as tagged: says why
  PASS  an untagged id asked for as tagged: nothing changed
  PASS  a tagged id asked for as untagged: exit 4
  PASS  a tagged id asked for as untagged: says not found
  PASS  a tagged id asked for as untagged: says why
  PASS  a tagged id asked for as untagged: nothing changed
  PASS  a MAC without a record: exit 4
  PASS  a MAC without a record: says not found
  PASS  a MAC without a record: says why
  PASS  a MAC without a record: nothing changed
  PASS  the guest port cannot be changed: exit 1
  PASS    nothing changed
  PASS  guest NIC, tagged: exit 0
  PASS    the running port
  PASS  guest NIC, its last: exit 0
  PASS    says it has none
  PASS    the port is closed
  PASS    the record is gone
  PASS  the last id of the trunk NIC: exit 3
  PASS  the last id of the trunk NIC: says why
  PASS  the last id of the trunk NIC: nothing changed
  PASS  the trunk NIC cannot be changed: exit 1
  PASS    nothing changed

## kvm-net-nic-detach on a trunk bridge

  PASS  preview names the record
  PASS  preview kept it
  PASS  virsh fails: exit 1
  PASS    the record stays
  PASS  detach exits 0
  PASS    says the record went
  PASS    the record is gone
  PASS  unplug pending: exit 5
  PASS    says the port is closed
  PASS    it is
  PASS    the record is gone

## kvm-net-trunk-remove

  PASS  a guest NIC on the bridge: exit 3
  PASS  a guest NIC on the bridge: says why
  PASS  a guest NIC on the bridge: nothing changed
  PASS  a guest NIC in a saved definition only: exit 3
  PASS  a guest NIC in a saved definition only: says why
  PASS  a guest NIC in a saved definition only: nothing changed
  PASS  a record whose guest NIC is gone: exit 3
  PASS  a record whose guest NIC is gone: says why
  PASS  a record whose guest NIC is gone: nothing changed
  PASS    kvm-net-vlan-remove clears it
  PASS  another port: exit 3
  PASS  another port: says why
  PASS  another port: nothing changed
  PASS  a VLAN device on the bridge: exit 3
  PASS  a VLAN device on the bridge: says why
  PASS  a VLAN device on the bridge: nothing changed
  PASS  an address on the bridge: exit 3
  PASS  an address on the bridge: says why
  PASS  an address on the bridge: nothing changed
  PASS  a file with another line: exit 3
  PASS  a file with another line: says why
  PASS  a file with another line: nothing changed
  PASS  a file with a changed line: exit 3
  PASS  a file with a changed line: says why
  PASS  a file with a changed line: nothing changed
  PASS  a VLAN bridge of kvm-net-bridge-add: exit 3
  PASS  a VLAN bridge of kvm-net-bridge-add: says why
  PASS  a VLAN bridge of kvm-net-bridge-add: nothing changed
  PASS  no file: exit 4
  PASS  no file: says not found
  PASS  no file: says why
  PASS  no file: nothing changed
  PASS  preview exits 0
  PASS  preview changed nothing
  PASS  ifdown fails: exit 1
  PASS    the file was kept
  PASS  remove exits 0
  PASS  the file is deleted
  PASS  the bridge is gone and the NIC free

## The libvirt hook

  PASS  started: the port gets its VLANs
  PASS    nothing is logged
  PASS  reconnect: still right
  PASS    and not touched when already right
  PASS  what should not be there goes
  PASS  operation prepare: nothing done
  PASS  operation start: nothing done
  PASS  operation stopped: nothing done
  PASS  operation release: nothing done
  PASS  operation migrate: nothing done
  PASS  operation restore: nothing done
  PASS  operation attach: nothing done
  PASS  another guest's record is ignored
  PASS    and logged
  PASS  a NIC with another MAC gets nothing
  PASS  a record for another bridge is ignored
  PASS  a device that is not a port of the bridge is left alone
  PASS    and logged
  PASS  an interface outside <devices> is not a NIC
  PASS  a NIC without a target device
  PASS  no XML at all
  PASS  malformed record 1 is ignored
  PASS    and logged
  PASS  malformed record 2 is ignored
  PASS    and logged
  PASS  malformed record 3 is ignored
  PASS    and logged
  PASS  malformed record 4 is ignored
  PASS    and logged
  PASS  malformed record 5 is ignored
  PASS    and logged
  PASS  malformed record 6 is ignored
  PASS    and logged
  PASS  malformed record 7 is ignored
  PASS    and logged
  PASS  malformed record 8 is ignored
  PASS    and logged
  PASS  a record is never run
  PASS  a record that is a symlink is ignored
  PASS  one bad record does not stop the next NIC
  PASS  a VLAN cannot be set: the port is closed
  PASS    and it is logged
  PASS    as closed
  PASS  bridge fails altogether: logged, exit 0
  PASS  no library: exit 0
  PASS    and logged
  PASS  the hook has no call to virsh

## kvm-net-show on a trunk bridge

  PASS  show exits 0
  PASS  filtering is shown
  PASS  the trunk NIC's VLANs
  PASS  the guest port's VLANs
  PASS  nothing differs
  PASS  the record of a shut-off guest
  PASS  a malformed record is named
  PASS  a guest port that differs is marked
  PASS  a trunk NIC that differs is marked
  PASS  JSON: filtering on and off
  PASS  JSON: the port
  PASS  JSON: the records
  PASS  a guest port with VLANs and no record is marked

## Trunk bridge, end to end

  PASS  e2e: trunk-add
  PASS  e2e: attach
  PASS  e2e: add a VLAN
  PASS  e2e: the hook reads what the scripts wrote
  PASS  e2e: detach
  PASS  e2e: trunk-remove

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
  PASS  kvm-net-trunk-add sidecar is consistent with the script
  PASS  kvm-net-trunk-remove sidecar is consistent with the script
  PASS  kvm-net-vlan-add sidecar is consistent with the script
  PASS  kvm-net-vlan-remove sidecar is consistent with the script
  PASS  argv order of bridge-add (preview, vlan_id, trunk) is accepted
  PASS  argv order of nic-attach (preview, guest, bridge, mac) is accepted
  PASS  argv order of nic-detach (preview, guest, mac) is accepted
  PASS  argv order of bridge-remove (preview, vlan_id) is accepted
  PASS  argv order of trunk-add (preview, bridge, nic, vlan_ids) is accepted
  PASS  argv order of nic-attach with tagged and untagged is accepted
  PASS  argv order of vlan-add (preview, bridge, port, vlan_id) is accepted
  PASS  argv order of vlan-remove (preview, untagged, bridge, port, vlan_id) is accepted
  PASS  argv order of trunk-remove (preview, bridge) is accepted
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
  PASS  installed kvm-net-trunk-add.sh
  PASS  scripts.conf has kvm-net-trunk-add
  PASS  installed the sidecar kvm-net-trunk-add.sh.schema.json beside the script, 644
  PASS    its mode
  PASS  installed kvm-net-trunk-remove.sh
  PASS  scripts.conf has kvm-net-trunk-remove
  PASS  installed the sidecar kvm-net-trunk-remove.sh.schema.json beside the script, 644
  PASS    its mode
  PASS  installed kvm-net-vlan-add.sh
  PASS  scripts.conf has kvm-net-vlan-add
  PASS  installed the sidecar kvm-net-vlan-add.sh.schema.json beside the script, 644
  PASS    its mode
  PASS  installed kvm-net-vlan-remove.sh
  PASS  scripts.conf has kvm-net-vlan-remove
  PASS  installed the sidecar kvm-net-vlan-remove.sh.schema.json beside the script, 644
  PASS    its mode
  PASS  no scripts.conf entry for a sidecar
  PASS  installed the library
  PASS  the profile snippet is printed
  PASS  the snippet says no run_as
  PASS  the snippet has caps = CAP_NET_ADMIN
  PASS  the snippet keeps no_new_privileges
  PASS  agent.conf is never edited
  PASS  installed the ports library
  PASS  no libvirt: the hook is not installed, and that is said
  PASS    nothing was made
  PASS  the hook: dry-run installs nothing
  PASS  the hook is installed, 755
  PASS    as shipped for the default folder
  PASS    a new hook: says libvirtd must be restarted
  PASS    an existing hooks/qemu is untouched
  PASS    nothing restarts libvirtd
  PASS    no scripts.conf entry for it
  PASS  a changed hook is replaced
  PASS    no restart needed then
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
  PASS  the hook looks for its library there
  PASS  tool check is reported
  PASS  no scripts.conf fails
  PASS  no scripts.conf explained

Results: 1028 passed, 0 failed, 0 skipped
VERDICT: PASS
