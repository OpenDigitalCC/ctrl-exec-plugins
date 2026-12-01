# Test report: openwrt (ce-agent-plugins)
Generated: 2026-12-01T08:06:10Z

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
  PASS  unknown option refused
  PASS  extra argument refused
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
  PASS  unknown option refused
  PASS  extra argument refused
  PASS  lease file path taken from uci
  PASS  no lease file, no wifi, ip failing: still exit 0
  PASS  sources reported

## Schema sidecars

  PASS  openwrt-firewall-reload schema: argv covers exactly the properties
  PASS  openwrt-clients schema: argv covers exactly the properties
  PASS  openwrt-service-restart schema: argv covers exactly the properties
  PASS  openwrt-log schema: argv covers exactly the properties
  PASS  openwrt-firewall-reload schema argv for {} runs (exit 0)
  PASS  openwrt-clients schema argv for {} runs (exit 0)
  PASS  openwrt-clients schema argv for {"text": true} runs (exit 0)
  PASS  openwrt-service-restart schema argv for {"name": "dnsmasq"} runs (exit 0)
  PASS  openwrt-service-restart schema argv for {"name": "dnsmasq", "action": "reload"} runs (exit 0)
  PASS  openwrt-log schema argv for {} runs (exit 0)
  PASS  openwrt-log schema argv for {"lines": 5, "grep": "a.b*"} runs (exit 0)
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
  PASS  four entries appended, each once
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

Results: 257 passed, 0 failed, 0 skipped
VERDICT: PASS
