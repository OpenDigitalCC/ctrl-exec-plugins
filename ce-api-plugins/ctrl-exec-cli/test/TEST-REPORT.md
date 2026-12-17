# Test report: ctrl-exec-cli (ce-api-plugins)
Generated: 2026-12-17T20:52:16Z

test/audit.t ...... ok
test/cli.t ........ ok
test/hint.t ....... ok
test/input.t ...... ok
test/timeout.t .... ok
test/transport.t .. ok
All tests successful.
Files=6, Tests=306, 25 wallclock secs ( 0.08 usr  0.02 sys +  7.34 cusr  1.95 csys =  9.39 CPU)
Result: PASS

1..54
ok 1 a tick that runs a job exits 0
ok 2 a tick with nothing due exits 0 and says so
ok 3 a failing job is recorded and the tick still exits 0
ok 4 logging goes to the named syslog socket
ok 5 with no syslog socket, log lines go to stderr
ok 6 jobs still run when logger fails
ok 7 a day-of-week range matches weekdays only
ok 8 Sunday is both 0 and 7
ok 9 a step counts from the start of the field's range
ok 10 restricted day-of-month and day-of-week match either, as cron does
ok 11 lists and leading zeros match
ok 12 an invalid expression is reported with the field at fault
ok 13 a Sunday schedule written as 0 runs on Sunday
ok 14 an invalid schedule is logged, not silently ignored
ok 15 a .conf whose last line has no newline is still read
ok 16 a .conf with CRLF line endings is read
ok 17 keys other than schedule and runat are left to the job
ok 18 a minute between 5-minute ticks runs at the next tick
ok 19 a job runs once, not again at a repeated or early tick
ok 20 a minute that passed during an overrunning tick is caught up
ok 21 after more than an hour without a tick, missed minutes are not run
ok 22 a schedule that matches several minutes of one tick runs once
ok 23 runat runs at the first tick at or after it, never before
ok 24 runat on a tick boundary runs at that tick
ok 25 a runat that is not a date is logged
ok 26 explain names the jobs a real tick at the same time runs, and runs none
ok 27 explain shows the next ticks, and the minute an off-grid one is for
ok 28 explain shows where each runat stands
ok 29 explain reports problems and exits 1
ok 30 explain of a named job shows only that job
ok 31 explain skips a local time lost to daylight saving, as ticks do
ok 32 explain and the runner reject bad arguments with status 2
ok 33 background: the tick returns while the job runs, and a later job runs on time
ok 34 background: the state dir shows that it runs and since when, then the result
ok 35 background: a job is not started while its previous run is still going
ok 36 background: changed to no while it runs, it still does not run twice
ok 37 background: no descriptor of the tick is held open
ok 38 background: a killed run is recorded as interrupted, not as the success before it
ok 39 background: what a killed container left behind does not block the job
ok 40 background: the job outliving its runner still counts as running
ok 41 background: with no syslog socket the end is logged by the next tick
ok 42 background: no is the default, and a value that is neither is a problem and means no
ok 43 a job in the foreground may leave a process behind and still run at the next tick
ok 44 explain shows background and a problem with it
ok 45 all agents up and certificates fresh: ok at user.info, exit 0
ok 46 one agent down: fail at user.err naming it, exit 1
ok 47 certificate inside the window: warn at user.warning, exit 1
ok 48 HEARTBEAT_CERT_DAYS moves the window
ok 49 fail beats warn when an agent is down and another certificate is close
ok 50 API down: fail at user.err with the error
ok 51 discovery failing is reported as an API failure
ok 52 zero registered agents: warn, never ok
ok 53 exactly one logger call per run, in every state
ok 54 HEARTBEAT_TAG overrides the tag

VERDICT: PASS
