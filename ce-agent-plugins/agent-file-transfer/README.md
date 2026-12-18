---
title: agent-to-agent-transfer
subtitle: Transfer files directly between two ctrl-exec agents
brand: odcc
---

# agent-to-agent-transfer

Transfers a file archive directly between two ctrl-exec agents without the
data passing through the dispatcher host. The dispatcher orchestrates both
sides via the ctrl-exec API but carries no file data itself.

Six components:

`agent-file-transfer.sh`
: The sender, on the sending agent. Archives a file or directory the agent's
  own map permits (gzip tar), or with `--raw` takes one regular file as it is,
  checks the receiver's certificate fingerprint on the connection, and only
  then streams the data to it.

`agent-file-receive.sh`
: The receiver, on the receiving agent (or, for `ce-collect-blob`, on the
  dispatcher host). A one-shot throwaway-TLS listener.

`agent-file-list.sh`
: Lists the files in one directory the agent's own map permits: name, size
  and time only (see "Listing a directory").

`ce-file-transfer`
: Coordinator. Runs on the dispatcher host. Instructs the receiving agent to
  start `agent-file-receive`, captures the cert fingerprint, instructs the
  sending agent to run `agent-file-transfer` pointing directly at the receiver,
  then confirms receipt with the receiver's `--status` call.

`ce-push-blob`
: Coordinator. Pushes a file from the dispatcher host to an agent.

`ce-collect-blob`
: Coordinator. Pulls a file or directory from an agent to the dispatcher host:
  it starts a receiver on the dispatcher host, has the agent send to it, and
  checks size and sha256. With `--raw` it pulls one file unchanged and checks
  it against its `.sha256` sidecar (see "Pulling one file unchanged").

`run-jobs/collect-files.sh`
: A job for run-jobs that collects finished files from one agent to another on
  a schedule (see "Scheduled collection").

The sender and the receiver must be installed and allowlisted on their
respective agents.

> Status: proof of concept

## Purpose

Move log archives, database snapshots, or deployment artefacts between agents
without staging through the dispatcher. Useful when the dispatcher host has
limited disk space, when transfers are large, or when the agents are on a fast
local network relative to the dispatcher.

The agent-side receiver (`agent-file-receive.sh`) ships a schema sidecar
(`agent-file-receive.sh.schema.json`) so it is advertised as a typed tool via
`/discovery` and the `ctrl-exec-mcp` bridge - its `port` / `output` / `timeout`
/ `status` arguments are typed, and it is flagged **destructive** (it writes a
file to the receiving host).

## How the receiver works

`agent-file-receive.sh` is one allowlisted script with five calls.

Receive (`--port <n> --output <file> [--timeout <s>] [--raw] [--hold]`)
: Generates a throwaway cert, starts a **detached listener** (its own session,
  stdin/stdout/stderr on `/dev/null`) and returns at once with exit 0 and two
  lines on stdout: `fingerprint:<hex>` and `id:<hex>`. The ctrl-exec run is
  finished by then, so the coordinator has the fingerprint straight away; no
  `async` run is needed. The listener keeps its own `--timeout`, writes the
  data to `--output`, verifies it as a gzip tar archive (not with `--raw`,
  which takes the data as it is), deletes its cert, and
  records the result in a status file beside the output
  (`<output dir>/.agent-file-receive.<id>.status`). Status files older than
  a day are removed by the next receive call in that directory.

Status (`--status <id> --output <file>`)
: Reads that status file. `--output` is the same path as the receive call (the
  status file lives in its directory). Prints `pending` (exit 0);
  `received:<bytes>` and `sha256:<hex>` (exit 0); `failed:<reason>` or
  `timedout:<reason>` (exit 1). An unknown id exits 1. The coordinators call
  this through `/run` until it reports a final state.

Stop (`--stop <id> --output <file>`)
: Closes the listener of that transfer at once and prints `stopped:<id>`
  (exit 0); the status file then reports `failed`. `ce-push-blob` and
  `ce-file-transfer` call it when the send fails, so a failed send leaves no
  listener holding the port until `--timeout`. An unknown id exits 1.
  If the listener itself has died (killed outright, so it could not clean up)
  but its `openssl s_server` still holds the port, `--stop` closes that server
  as well, removes the stale pid files and, when the status still reads
  `pending`, marks it `failed` (`stopped by --stop (listener had died)`). It
  signals only a process it can positively identify as that transfer's server:
  the pid recorded for the transfer, running `openssl s_server` with the
  receiver's `recv.crt` and the recorded `-accept` value. Any other process is
  left alone.

Commit (`--commit <id> --sha256 <hex> --output <file>`)
: For a transfer started with `--hold`: puts the received file at `--output`
  and prints `committed:<id>`. See "Holding a file until it is checked".

Discard (`--discard <id> --output <file>`)
: For a transfer started with `--hold`: removes what was received, closes the
  listener if it is still open, and prints `discarded:<id>`.

A listener that is killed outright (SIGKILL, the OOM killer) never writes its
final state. `--status` then reports `failed:listener died (status left
pending)` (exit 1) when the transfer's recorded listener pid is no longer a
running receiver and the status file still reads `pending`.

Beside the output the receiver keeps, per transfer id, `.agent-file-receive.<id>.status`,
`.pid` (the listener) and `.srv` (the `openssl s_server`: its pid, then its
`-accept` value); the listener removes the last two when it ends.

### Holding a file until it is checked

The receiver alone cannot tell whether what arrived is what it should be: the
sender's sha256 and its `.sha256` check are known to the caller. With `--hold`
the caller decides, and a file that failed is never seen under its final name.
`ce-file-transfer --raw` works this way.

1. A receive call with `--hold` writes the data to
   `.agent-file-receive.<id>.part` in the output directory. The output path is
   not touched, and `--status` reports as usual.
2. `--commit` with the sha256 that `--status` reported renames that file to the
   output path, in one step. A file already there is replaced, and the new one
   has the permissions of a newly created file, not those of the old one. A
   link there is replaced, not followed. The commit is refused when the
   transfer is not complete, when the sha256 is another one, when `--output` is
   not the receive call's, and when it is a directory.
3. `--discard` removes the data instead. It is refused once the transfer is
   committed.

Both can be repeated and then answer the same, so a caller that lost the answer
can ask again.

With `--hold`, every failure (a timeout, `--stop`, a listener that died) removes
the data; there is no `.failed.<epoch>` file. When the caller itself vanishes,
the data stays until a later receive call in the same directory finds it more
than a day old with no listener alive, and removes it (as `find -mtime +1`
counts, that is after two full days). The output directory needs room for the
new file beside the one it replaces.

### When the port is already in use

A receive call on a port that something is already listening on exits 2 and
prints, on stderr, the unchanged first line followed by what `/proc` says
about the holder (read without `ss` or `lsof`, so it works on a busybox
router):

```
Error: Port 7450 is already in use
holder: pid=1234 command=openssl s_server -cert /tmp/tmp.x/recv.crt -key ... -accept 7450 -quiet
holder: orphaned receiver server of transfer 5682a87d47f6c824; close it with --stop 5682a87d47f6c824 --output /var/backups/in.tar.gz
```

The last line appears when the holder is the server of a transfer whose
listener is gone; run the `--stop` call it prints (any `--output` in the same
directory will do) and the port is free. For a holder that is a live transfer
it says so and gives the same `--stop`. A holder that is not a receiver's
server (another service, another program) is named by pid and command only
and is never stopped by this script. When the holder's `/proc/<pid>/fd`
cannot be read (another user's process) the refusal says `holder: not
readable by this user`.

Run with no arguments, or with an unknown one, the script prints usage and
exits 2. On failure or timeout the partial output is renamed to
`<file>.failed.<epoch>` (with `--hold` it is removed).

### Allowlisting and profile

All calls are the same script, so one `scripts.conf` entry covers them:

```
agent-file-receive = /opt/ctrl-exec-scripts/agent-file-receive.sh profile=receive
```

The receiving agent's profile must let the script write the output directory,
because the output, the status file, any `.failed` file and the data of a
`--hold` transfer go there:

- a profile with a `writable` list needs the output directory on it (the
  listener keeps the profile's mount namespace for as long as it lives, so the
  list applies to it exactly as to the run that started it);
- a profile with no `writable` list needs the output directory writable by the
  profile's `run_as` user.

If the directory cannot be written the receive call fails at once with exit 1
and says so.

### Caveats

- Under systemd the detached listener stays in the executor's cgroup, and
  `ctrl-exec-exec.service` uses the default `KillMode` (control-group). Stopping
  or restarting the executor (an upgrade, `Restart=on-failure`) therefore kills
  an in-flight listener: that transfer fails and must be retried. Starting a
  receive call after the restart is enough; nothing is left behind except the
  status file, which reports `failed`.
- A listener killed on its own (SIGKILL or the OOM killer, with its server
  left running) is the one way a port stays held past `--timeout`; the refusal
  then names the orphan and `--stop` closes it (see "When the port is already
  in use"). Terminating the listener, or the listener and its server together
  (SIGTERM or SIGKILL to the whole control group, as a service restart does),
  at any point of a transfer leaves the port free and a final status (tested).
- The senders (`ce-push-blob`, and the `agent-file-transfer` sender) stream
  with `openssl s_client`. On Alpine 3.21 (OpenSSL 3.3.7) `s_client` was seen
  to send nothing when a single read from stdin returns 8192 bytes or more, so
  an archive larger than that never arrives and the transfer times out. The
  sender does not work around it: the supported OpenSSL builds for a sender
  are those that send correctly (Debian's 3.0 and 3.5); a sending agent on
  Alpine 3.21 is not supported. The receiver side is unaffected.
- One transfer per port at a time; the listener serves one archive and then
  exits.
- A connection that sends no data (a fingerprint check) does not end the
  transfer. Any data sent on it does: a sender must not write to a probe
  connection and must close its side when the archive is complete
  (`openssl s_client -quiet -no_ign_eof -nocommands`).

## How the sender works

`agent-file-transfer.sh --path <p> --dest <host:port> --cert-fingerprint <hex>
[--timeout <s>] [--raw]` is the call `ce-file-transfer` and `ce-collect-blob` make.

1. The path is checked against the agent's map (below). A refused path ends
   the call before any connection is made.
2. It connects to the receiver and completes the TLS handshake. `openssl
   s_client` reads the archive only from its standard input, so nothing has
   been sent yet. The sender takes the certificate the receiver presented,
   computes its SHA-256 fingerprint and compares it with `--cert-fingerprint`.
3. Only on a match does it write the archive, `tar -czf -` of the path
   (members named from the path's base, so `/srv/data/out` arrives as
   `out/...`), to that same connection. A mismatch closes the connection
   having sent no byte of the archive, and exits 1.
4. It prints `size:<bytes>` and `sha256:<hex>` of the archive stream and exits
   0. Any failure exits 1 with the reason on stderr (2 for bad usage).

The archive is streamed: nothing is written to the sending agent's disk, so
the profile needs no `writable` list. The format is a gzip tar, as the
receiver checks (`tar -tzf`) what it receives. A single file is sent the same
way, as a one-member archive, unless `--raw` is given (below).

## Pulling one file unchanged

`--raw` (on `ce-collect-blob` and `ce-file-transfer`, which pass it to both
the sender and the receiver) sends one regular file as it is: no tar, no
gzip. What lands is the file itself, and the sha256 reported is the file's
own, so it can be compared with a checksum made where the file was written.

- `--path` must name a regular file. A path that is itself a symbolic link, a
  directory or anything else is refused, and so is an empty file. The map
  check is the one above, unchanged.
- The file is read once: its size and sha256 are measured while it streams.
- When `<file>.sha256` lies beside it, the sender checks the file against it.
  The sidecar must be a regular file (a link is never read), permitted by the
  map, at most 4 KiB, and hold one line: a `sha256sum` line (`<hex>  <name>`
  or `<hex> *<name>`, where the last part of the name is the file's name) or
  the 64 hex digits alone. The result is reported as `sidecar:ok`,
  `sidecar:absent` (no sidecar), `sidecar:mismatch` or `sidecar:invalid`
  (unreadable, too large, linked, outside the map, or naming another file).
- An invalid sidecar is found before the connection is made, so nothing is
  sent. A mismatch can only be found once the file has been read, so the file
  has been sent by then: `ce-collect-blob` keeps what landed as
  `<output>.failed.<epoch>`; `ce-file-transfer` has the receiving agent discard
  it, so it is never at `--output`.
- `ce-file-transfer --raw` puts the file at `--output` only when the sender
  succeeded, its sidecar result is `ok` or `absent`, receipt was confirmed, and
  both sides report the same sha256. In every other case, and when it is
  interrupted, what arrived is discarded, a file already at `--output` is
  untouched, and the exit is not 0. Receipt that cannot be confirmed is an error
  with `--raw`. When the last step itself is not confirmed, the tool says that
  the state of the file is unknown: it is either the old file or the new one,
  complete.
- Either way the tool exits 1, and on success it prints the sidecar result
  beside the size and sha256.
- A map that lists the file alone does not permit its sidecar: list the
  directory, or the sidecar as well.
- An agent whose `agent-file-transfer` predates `--raw` refuses the call; the
  tool then says the agent's sender does not support `--raw` and the plugin
  must be upgraded there. Nothing is sent. The same goes for
  `ce-file-transfer --raw` and an `agent-file-receive` that predates `--hold`.

Example: an application writes its exports, each with a `.sha256` beside it,
to `/srv/app/transfer/out/` on `db-01`, whose map lists that directory:

```
# /etc/ctrl-exec-agent/agent-file-transfer.conf on db-01
/srv/app/transfer/out
```

```
/srv/app/transfer/out/db-2026-12-16.dump
/srv/app/transfer/out/db-2026-12-16.dump.sha256
/srv/app/transfer/out/filestore-2026-12-16.tar.zst
/srv/app/transfer/out/filestore-2026-12-16.tar.zst.sha256
/srv/app/transfer/out/manifest-2026-12-16.json
/srv/app/transfer/out/manifest-2026-12-16.json.sha256
```

Each file is pulled on its own (192.0.2.10 is the dispatcher host as `db-01`
reaches it):

```bash
ce-collect-blob --raw \
  --host db-01 \
  --path /srv/app/transfer/out/filestore-2026-12-16.tar.zst \
  --address 192.0.2.10 \
  --port 9100 \
  --timeout 3600 \
  --output /srv/inbox/db-01/filestore-2026-12-16.tar.zst
```

The output ends with the size, the sha256 and `Sidecar: ok`.

### Large files: time and restarts

- `--timeout` (default 300 seconds) bounds the whole transfer, on the sender
  and on the listener. A file of several GB needs it raised to cover the
  transfer at the slowest expected rate with a margin: for example 5 GB at
  20 MB/s is about 250 seconds, so give at least 600; at 5 MB/s, at least
  1800.
- There is no resume. A transfer that fails or times out restarts from the
  first byte when it is run again; the partial file is kept as
  `<output>.failed.<epoch>` and can be removed.

### The agent connects back to the dispatcher host

With `ce-collect-blob` the data connection is made by the agent: it connects
to `--address:--port` on the dispatcher host, where the listener waits. That
port must be reachable from the agent (routing, firewalls and NAT on the way,
and the dispatcher host's own firewall). A machine that the dispatcher can
reach but that cannot connect back to the dispatcher host cannot be collected
from this way.

### What the sender may read: the agent's map

The caller of `agent-file-transfer` chooses `--path`, so the limit cannot be
the caller's. A ctrl-exec profile confines what a script may *write*
(`writable`); it has no list of readable paths. The limit is therefore this
host's own map, `/etc/ctrl-exec-agent/agent-file-transfer.conf` (or
`$AGENT_FILE_TRANSFER_MAP`), which the script itself enforces:

```
# /etc/ctrl-exec-agent/agent-file-transfer.conf
# One absolute path per line: a directory (it and everything below it) or a file.
/srv/exports/out
/var/backups/app/dump.sql.gz
```

- `--path` is resolved through symlinks (`realpath`) and must then be one of
  the listed paths or lie below one. A `..` escape, a symlink that points out
  of a listed directory, a relative path, a sibling that only shares a prefix
  (`/srv/exports/out2`) and a path that does not exist are all refused, with
  the same `path not permitted` message.
- A link *inside* a permitted directory is archived as a link; the sender
  never follows it, so it cannot be used to reach a file outside the map.
- The map must be owned by root and not group- or world-writable, or every
  call is refused. A missing map refuses every call: with no map the sender
  sends nothing. An entry of `/` is refused, and nothing in
  `/etc/ctrl-exec-agent` or `/etc/ctrl-exec-dispatcher` is ever sent, whatever
  the map says.
- The profile's `run_as` user is a second, operating-system limit: the sender
  can read only what that user can. Use an unprivileged user that can read the
  listed paths and nothing more.
- The schema sidecar declares the call read-only, so the MCP bridge shows it
  as such. The sender writes nothing.

## Listing a directory

`agent-file-list.sh --dir <abs dir> [--all] [--json]` says what is in one
directory of an agent, so that a caller can decide what to send. It is
read-only, is not recursive, lists regular files only (never links) and never
opens a file.

- By default it lists the files that are **ready**: not empty, with a regular
  `<name>.sha256` beside them (a link does not count). The `.sha256` files
  themselves are not listed. Write the `.sha256` last, once the file is
  complete: it is the sign that the file will not change any more.
- `--all` lists every regular file, for the receiving side: what it holds.
- The receiver's own `.agent-file-receive.*` files are never listed.
- A line is size in bytes, modification time (epoch seconds) and name,
  separated by tabs, in byte order of the names. `--json` prints
  `{"files":[{"name":"...","size":n,"mtime":n}]}`.
- A name that holds a control character, or that is not valid UTF-8 (ctrl-exec
  carries output as UTF-8 text, so it would arrive changed), is left out and
  reported on stderr. The exit is then 3, and the other names are still listed.
- An empty directory is an empty list and exit 0. A missing or refused
  directory, or one that cannot be read, is exit 1.

What it may list is decided by the same map as the sender's, with the same
rules and the same `path not permitted` refusal (see "What the sender may
read"). The directory itself must be permitted: a map that lists single files
does not permit listing the directory they are in. To list the receiving
directory, the receiving agent needs a map with that directory in it; if
`agent-file-transfer` is allowlisted there as well, files in that directory can
then also be sent from it.

```
$ ced run db-01 agent-file-list -- --dir /srv/app/transfer/out
52428800	1797465600	db-2026-12-16.dump
1288490188	1797466200	filestore-2026-12-16.tar.zst
```

## Scheduled collection

`run-jobs/collect-files.sh` is a job for run-jobs (the scheduler in the
`ctrl-exec-cli` plugin). At each run it sends the files that are ready in a
directory of one agent to a directory of another, and that the receiving side
does not have yet. `run-jobs/collect-files.conf.example` documents every key:

```
schedule   = <cron expression>
background = yes
from       = <sending agent>
from_dir   = <directory there>
to         = <receiving agent>
to_dir     = <directory there>
port       = <receiver's port>
timeout    = <seconds for one file>
```

What a run does:

1. It lists the ready files in `from_dir` (`agent-file-list`: not empty, with a
   `.sha256` beside them).
2. It lists every file in `to_dir` (`agent-file-list --all`).
3. It takes the ready files in name order. A file that `to_dir` has with the same
   size is skipped. One that it has with another size is an error that names the
   file: it is not sent, and nothing is overwritten. Any other is sent with
   `ce-file-transfer --raw`, which puts it under its name only when it arrived
   whole and matches its `.sha256`.

One failure does not stop the other files. The run fails (exit 1) when anything
failed: a list call, a name that could not be listed, or a file. A run with
nothing to send succeeds. The job logs to syslog under `run-jobs.<job name>`,
prints errors on stderr as well, and ends with one line on stdout, which run-jobs
keeps in `<job>.out`:

```
complete: sent 2, skipped 14, failed 0, bytes 1340917588
```

Two rules follow from how it decides:

- **A file must not change once its `.sha256` exists.** Write the file, then
  the `.sha256`, and then leave both alone. To publish new contents, use a new
  name.
- **An equal name and size is taken as collected.** The job does not compare
  contents, so a file that was changed afterwards without changing its size is
  not sent again, and damage at the receiver that keeps the size is not seen.

The `.sha256` files are not collected, and nothing is ever deleted on either
side: emptying the two directories is up to you. Delete a file at the sender
before, or together with, the one at the receiver; the other way round it is
collected again.

### Set-up

On the sending agent:

- Install `agent-file-list.sh` and `agent-file-transfer.sh` with their schemas.
- Map (`/etc/ctrl-exec-agent/agent-file-transfer.conf`): list `from_dir`. The
  profile's user must be able to reach the map:
  `setfacl -m u:filesend:x /etc/ctrl-exec-agent` (see "Installation").
- `scripts.conf`, with a profile whose user can read the files:

```
agent-file-list     = /opt/ctrl-exec-scripts/agent-file-list.sh     profile=file-send
agent-file-transfer = /opt/ctrl-exec-scripts/agent-file-transfer.sh profile=file-send
```

On the receiving agent:

- Install `agent-file-list.sh` and `agent-file-receive.sh` with their schemas.
- Map: list `to_dir`. The receiver does not need it, `agent-file-list` does, so
  its user must be able to reach the map here too:
  `setfacl -m u:filerecv:x /etc/ctrl-exec-agent`.
- `scripts.conf`, and a profile that may write `to_dir`:

```
agent-file-list    = /opt/ctrl-exec-scripts/agent-file-list.sh    profile=file-list
agent-file-receive = /opt/ctrl-exec-scripts/agent-file-receive.sh profile=receive
```

```ini
[profile file-list]
run_as = filerecv

[profile receive]
run_as   = filerecv
writable = /srv/collected/app-01
```

- `to_dir` must exist, or the listing fails. It needs room for the new files; a
  file that is being received lies in the same directory until it is checked.

Network:

- The sending agent connects to `to:port`, so `port` must be open from the
  sending to the receiving agent, and the sending agent must be able to resolve
  `to`. Nothing has to be opened in the other direction, nor towards the
  run-jobs host.
- Give each collection that can overlap another at the same receiving agent a
  port of its own.

On the run-jobs host:

- Build the run-jobs image with `ce-file-transfer` in the build context (see the
  run-jobs README), or have `ctrl-exec-cli`, `ce-file-transfer`, `curl` and `jq`
  in the job's `PATH`.
- Both tools read `CTRL_EXEC_API_URL` (or `CTRL_EXEC_API_SOCKET`),
  `CTRL_EXEC_TOKEN` and `CTRL_EXEC_USERNAME` from the container's environment.
- Copy the job under a name of its own, with its configuration beside it:

```bash
install -m 755 run-jobs/collect-files.sh           <scripts dir>/app-01-exports.sh
install -m 644 run-jobs/collect-files.conf.example <scripts dir>/app-01-exports.conf
```

  One pair per collection: the script reads the `.conf` that has its own name.
  Edit the `.conf`, then check it with `run-jobs.sh --explain app-01-exports`.

### Long transfers

Two limits decide how long one file may take. Both must cover the largest file
at the slowest rate you expect, with a margin.

`timeout` in the `.conf`
: Bounds the transfer on both agents. The receiver also has this long again
  to finish its checksum.

`read_timeout` of the dispatcher
: ctrl-exec waits for the sender's run until the whole file is sent, and gives
  up after `read_timeout`: **60 seconds by default**. The job then fails with
  `read timeout after 60s` and the receiver discards what it had. Raise it for
  the sending agent, above `timeout`:

```bash
ced edit-agent app-01 --read-timeout 3700
```

  or for every agent with `read_timeout` in `ctrl-exec.conf`. With
  `run_deadline = on` the agent also stops the run a few seconds before
  `read_timeout`. The receiving agent needs nothing: its calls return at once.

Keep `background = yes` as well: without it, run-jobs waits for the whole
collection before it runs another job.

ctrl-exec sets no other limit: the agent and the API have none of their own on
how long a run may last, and neither has `ce-file-transfer` on the call. A proxy
in front of the API may have one.

### Two collections at once

ctrl-exec runs a script once at a time on an agent. Two collections **from** the
same sending agent therefore cannot send at the same moment: the second fails
each file with `agent-file-transfer is already running on <agent>`, and a later
run sends them. Schedule them apart, or make them one collection. Collections
from different agents into one receiving agent can overlap, each on its own port;
the short calls to the receiver are repeated when they meet.

### Limits

- A link or a directory in `to_dir` is not in the listing. A file of the same
  name replaces the link; a directory makes the transfer fail.
- A file that appears in `to_dir` between the listing and the end of a transfer
  is replaced.
- For a name with a backslash, write the bare hash to the `.sha256`:
  `sha256sum` marks its line for such a name with a leading backslash, and the
  sender refuses that.
- Use plain ASCII file names. ctrl-exec (as of 0.14.32) does not carry other
  characters in a script's arguments unchanged, so a file such as `café.bin` is
  listed but then refused with `path not permitted`, at every run. Nothing is
  left at the receiver, and the other files are collected.

## Identity and integrity of these transfers

The data connection is not a ctrl-exec connection: the dispatcher's agent
identity check (mTLS to a paired agent) covers the `/run` calls that set a
transfer up, not the stream. What identifies the receiver on the stream is its
**certificate fingerprint**, and that is the guarantee:

- The receiver makes a throwaway certificate per transfer and prints its
  SHA-256 fingerprint as the result of an authenticated ctrl-exec run (for
  `ce-collect-blob`, the dispatcher host's own receiver prints it locally).
- The dispatcher hands that fingerprint to the sender in the arguments of a
  second authenticated run.
- The sender checks it on the connection it then sends on (the same handshake;
  no separate probe), and sends nothing on a mismatch. So the archive goes only
  to the holder of the private key of the certificate the receiver reported.
  Anyone who can reach the port but not read the receiver's run result cannot
  receive the archive, and the stream is encrypted.
- `ce-push-blob` runs on the dispatcher host. It opens its TLS connection to
  the run's `addr` itself, outside the dispatcher's agent identity check, and
  pins the fingerprint the run returned in the same way as the sender: one
  connection, the certificate compared after the handshake, the file written
  to that connection only on a match, nothing sent on a mismatch.

What the pin does not give: the receiver does not authenticate the sender (any
host that reaches the port first can send an archive; the receiver keeps the
first complete one). `ce-file-transfer` and `ce-collect-blob` therefore
compare the `sha256` the sender reports for what it streamed with the sha256
the receiver reports for what it holds, and fail on a difference, so a stranger
winning the race is detected (the transfer then fails; it is not prevented).
Keep the transfer port closed to anything but the sender, as the limitations
say.

## Relay via dispatcher

If a direct network path between agents is not available - due to firewalling,
NAT, or network segmentation - the same result can be achieved by chaining
`ce-collect-blob` and `ce-push-blob`: collect the file from the source agent
to the dispatcher, then push it from the dispatcher to the destination agent.

```bash
# Step 1: pull from source agent to dispatcher (the address is this host's,
# as the agent reaches it)
ce-collect-blob \
  --host db-01 \
  --path /var/log/app \
  --address 192.0.2.10 \
  --port 9100 \
  --output /tmp/relay.tar.gz

# Step 2: push from dispatcher to destination agent
ce-push-blob \
  --host backup-01 \
  --file /tmp/relay.tar.gz \
  --output /var/backups/db-01-app.tar.gz \
  --port 9101
```

This relay pattern requires the dispatcher to have sufficient disk space for
the intermediate file, and doubles the transfer time. The direct method
(`ce-file-transfer`) is preferred when network connectivity permits.

## Dependencies

Sending agent: `openssl`, `tar`, `realpath`, `sha256sum`, `timeout`, and for
`--raw` `stat`, `readlink` and `head`
(coreutils), bash 4.

`agent-file-list.sh` (on either agent): bash 4.4, `realpath`, `stat`, `sort`
(coreutils) and GNU `find` (findutils). A stock OpenWrt router has none of
the first two and only busybox's `find`; install `coreutils-realpath`,
`coreutils-stat` and `findutils-find` there.

Receiving agent: bash, `openssl`, `tar`, `setsid`, `sha256sum`. The
receiver reads `/proc/net/tcp` (no `ss`), uses `wc -c` where `stat` is missing
and whole-second waits where `sleep` takes no fractions, so it runs on the
busybox of a stock OpenWrt router; there install `bash` and `openssl-util`
(bash and the OpenSSL command line are not in the stock image).

### Receiving on a router

A router's firewall rejects an unlisted port, and the sender then sees
`Connection refused` after it has read the fingerprint. Open the receive port
for the sender's address only. Example for OpenWrt (`uci`), port 7450, the
sender at 192.0.2.10 reaching the router through the `lan` zone:

```
uci add firewall rule
uci set firewall.@rule[-1].name='Allow-ctrl-exec-receive'
uci set firewall.@rule[-1].src='lan'
uci set firewall.@rule[-1].src_ip='192.0.2.10'
uci set firewall.@rule[-1].proto='tcp'
uci set firewall.@rule[-1].dest_port='7450'
uci set firewall.@rule[-1].target='ACCEPT'
uci commit firewall
/etc/init.d/firewall reload
```

Use the zone the sender arrives from, the sender's own address (`src_ip`),
and the same port as `--port`. Remove the rule when transfers are no longer
needed.

Where each file is installed:

| File | Installed on | Role |
| --- | --- | --- |
| `agent-file-transfer.sh` and its `.schema.json` | the sending agent | Sender |
| `agent-file-receive.sh` and its `.schema.json` | the receiving agent; also the dispatcher host for `ce-collect-blob` | Receiver |
| `agent-file-list.sh` and its `.schema.json` | the sending and the receiving agent, where directories are to be listed | Lister |
| `ce-file-transfer`, `ce-push-blob`, `ce-collect-blob` | the dispatcher host | Coordinators |
| `run-jobs/collect-files.sh` and its `.conf` | the run-jobs scripts directory | Scheduled collection |

Dispatcher host:

| Tool | Package | Notes |
| --- | --- | --- |
| `curl` | `curl` | ctrl-exec API calls |
| `jq` | `jq` | JSON construction and parsing |
| `openssl`, `setsid` | `openssl`, `util-linux` | `ce-push-blob`, and the local receiver of `ce-collect-blob` |

## Installation

### Sending agent

Copy `agent-file-transfer.sh` and `agent-file-transfer.sh.schema.json` to the
agent's script directory (root-owned, not group- or world-writable), and
create the map of what may be sent (see above), root-owned and mode 0644, since
the profile's `run_as` user reads it:

```bash
sudo install -m 755 agent-file-transfer.sh /opt/ctrl-exec-scripts/
sudo install -m 644 agent-file-transfer.sh.schema.json /opt/ctrl-exec-scripts/
sudo install -m 644 -o root -g root /dev/null /etc/ctrl-exec-agent/agent-file-transfer.conf
```

then list the permitted paths in it.

The packages install `/etc/ctrl-exec-agent` with mode 0750 and group
`ctrl-exec-agent`, so an unprivileged `run_as` user cannot reach the map in it,
and every call is refused with `no map of permitted paths on this host`. Let
that user pass through the directory, and nothing more (`setfacl` is in the
`acl` package):

```bash
sudo setfacl -m u:filesend:x /etc/ctrl-exec-agent
```

Do not add the user to the `ctrl-exec-agent` group instead: that group can read
the agent's private key.

### Receiving agent

Copy `agent-file-receive.sh` and its schema the same way.

### Either agent, to list a directory

Copy `agent-file-list.sh` and its schema the same way, and put the directory in
that agent's `/etc/ctrl-exec-agent/agent-file-transfer.conf`.

### Dispatcher host

Copy the coordinators. `ce-collect-blob` finds `agent-file-receive.sh` beside
itself or on `PATH`, so put both there (or pass `--receiver`):

```bash
sudo install -m 755 ce-file-transfer ce-push-blob ce-collect-blob /usr/local/bin/
sudo install -m 755 agent-file-receive.sh /usr/local/bin/
```

## scripts.conf

On the sending agent, in `/etc/ctrl-exec-agent/scripts.conf`:

```
agent-file-transfer = /opt/ctrl-exec-scripts/agent-file-transfer.sh profile=file-send
```

with a profile in `agent.conf` for an unprivileged user that can read the
listed paths (it needs no `writable` list: the sender writes nothing):

```ini
[profile file-send]
run_as = filesend
```

On the receiving agent, one entry covers all calls of the receiver (see
Allowlisting and profile above):

```
agent-file-receive = /opt/ctrl-exec-scripts/agent-file-receive.sh profile=receive
```

To list directories, on whichever agent holds them (an unprivileged user that
can read the directory; no `writable` list):

```
agent-file-list = /opt/ctrl-exec-scripts/agent-file-list.sh profile=file-send
```

The names `agent-file-transfer` and `agent-file-receive` are the ones the
coordinators run. `ce-collect-blob` also runs the receiver directly on the
dispatcher host, as the calling user, and needs no entry for that.

## Subcommands

### ce-file-transfer (coordinator)

```
--from <agent>      Sending agent hostname (required)
--to <agent>        Receiving agent hostname (required)
--path <path>       Path or glob to collect from the sender (required)
--output <path>     Destination path on the receiving agent (required)
--port <n>          Transfer port - must be reachable from sender to receiver (required)
--timeout <n>       Transfer timeout in seconds (default: 300)
--raw               One regular file, sent unchanged and checked against its .sha256 sidecar
--api-url <url>     ctrl-exec API base URL (default: $CTRL_EXEC_API_URL)
--socket <path>     ctrl-exec API unix socket (default: $CTRL_EXEC_API_SOCKET)
--token <token>     Auth token (default: $CTRL_EXEC_TOKEN)
--username <n>      Username for auth hook
```

Environment variables: `CTRL_EXEC_API_URL`, `CTRL_EXEC_API_SOCKET`,
`CTRL_EXEC_TOKEN`, `CTRL_EXEC_USERNAME`

### ce-push-blob (dispatcher to one agent)

```
--host <agent>      Target agent (required)
--address <addr>    Address to stream to (default: see below)
--file <path>       Local file to push (required)
--output <path>     Destination path on the agent (required)
--port <n>          Transfer port - must be reachable from dispatcher to agent (required)
--timeout <n>       Transfer timeout in seconds (default: 300)
--script <entry>    The receiver's entry in the agent's scripts.conf (default: agent-file-receive)
--api-url <url>     ctrl-exec API base URL (default: $CTRL_EXEC_API_URL)
--socket <path>     ctrl-exec API unix socket (default: $CTRL_EXEC_API_SOCKET)
--token <token>     Auth token (default: $CTRL_EXEC_TOKEN)
--username <n>      Username for auth hook
```

Environment variables: as for `ce-file-transfer`.

From 0.3.26, `--script <entry>` names the receiver's scripts.conf entry for all of
the tool's runs (start, status, final check, and the stop after a failed send).
The default is `agent-file-receive`. The name is checked as the agent checks a
scripts.conf name (letters, digits, `_` and `-`); any other name is refused with
exit 2 before anything runs. One agent that carries two applications has two
entries for the one script, each with its own profile:

```
agent-file-receive         = /opt/ctrl-exec-scripts/agent-file-receive.sh profile=odoo-dev-transfer-in
agent-file-receive-boomlab = /opt/ctrl-exec-scripts/agent-file-receive.sh profile=boomlab-transfer-in
```

```
ce-push-blob --host app-01 --file ./site.tar.gz --output /srv/boomlab/transfer/in/site.tar.gz \
  --port 9100 --script agent-file-receive-boomlab
```

Without `--script` the push goes to `agent-file-receive`, whose profile is the
first application's.

The tool opens the TLS stream to the agent itself, so it needs an address. It
uses, in order: `--address`; the `addr` the dispatcher reports in the
`agent-file-receive` run result (the address it connected to for that agent,
the registry address for an agent paired by IP, so the agent's name need not
resolve on the dispatcher host); `--host`, for a dispatcher older than 0.14.8
that reports no `addr`. A bare IPv6 address is bracketed for `openssl`. The
`Sending ... to` line shows the address used.

### API URL or unix socket (both coordinators)

`--socket <path>` (or `CTRL_EXEC_API_SOCKET`) reaches the API on its unix
socket (`api_socket`) instead of a URL; curl is given `--unix-socket`. Use it
with a dispatcher run socket-only (`api_port = off`), where the caller's uid
is its identity. The rules are those of `ctrl-exec-cli`: `--api-url` and
`--socket` together are refused; a flag beats the environment; the first
source that names a URL or a socket decides, and a socket wins over a URL
when the environment sets both. With neither, the URL defaults to
`http://localhost:7445`.

### ce-collect-blob (one agent to the dispatcher host)

```
--host <agent>      Agent to collect from (required)
--path <path>       File or directory on the agent (required; its map must permit it)
--output <file>     Archive path on the dispatcher host (required)
--address <addr>    Address on the dispatcher host the agent connects to (required)
--port <n>          Transfer port - must be reachable from the agent to --address (required)
--timeout <n>       Transfer timeout in seconds (default: 300)
--raw               One regular file, sent unchanged and checked against its .sha256 sidecar
--receiver <path>   agent-file-receive.sh on this host (default: beside the tool, else PATH)
--api-url <url>     ctrl-exec API base URL (default: $CTRL_EXEC_API_URL)
--socket <path>     ctrl-exec API unix socket (default: $CTRL_EXEC_API_SOCKET)
--token <token>     Auth token (default: $CTRL_EXEC_TOKEN)
--username <n>      Username for auth hook
```

The listener on the dispatcher host binds to `--address` only (not every
address), serves one transfer and closes: after the archive, after
`--timeout`, or at once when the agent fails (the tool stops it). The agent is
told to connect to `--address:--port`, so it must be an address of this host
that the agent can reach. The archive lands in `--output` (its directory is
created when missing); the tool then compares the size and sha256 the agent
reports for the stream with those of the file, and on a difference exits 1 and
keeps the file as `<output>.failed.<epoch>`. A transfer the agent's map refuses
exits 1 with the agent's `path not permitted`, leaves no listener and no file.
With `--raw` the file lands unchanged and the sidecar result is printed; see
"Pulling one file unchanged".

### agent-file-transfer (on the sending agent)

```
--path <path>               File or directory to send (the agent's map must permit it)
--dest <host:port>          The receiver; an IPv6 address in brackets
--cert-fingerprint <hex>    SHA-256 fingerprint of the receiver's certificate
--timeout <s>               Seconds for the whole transfer (default 300)
--raw                       Send one regular file as it is; check <file>.sha256 when present
```

Stdout on success: `size:<bytes>` and `sha256:<hex>`, and with `--raw`
`sidecar:<ok|absent>` (`sidecar:mismatch` or `sidecar:invalid` come with exit
1). Exit 0 sent, 1 refused or failed, 2 bad usage. `--path` is one path, not a
glob.

### agent-file-list (on either agent)

```
--dir <dir>         Absolute directory to list (the agent's map must permit it)
--all               Every regular file (default: only files with a .sha256 beside them)
--json              JSON output (default: size, mtime and name, separated by tabs)
```

Exit 0 listed (also when empty), 1 refused or failed, 2 bad usage or a missing
tool, 3 listed but with names left out.

### agent-file-receive (on the receiving agent)

```
--port <n>          TCP port to listen on (receive)
--output <file>     Output path for the archive (receive and status)
--timeout <n>       Seconds the listener waits (receive, default 300)
--bind <addr>       Listen on this address only (receive, default every address)
--raw               Take the data as it is, no gzip-tar check (receive)
--hold              Leave the output path alone until --commit (receive)
--status <id>       Report the transfer <id> printed by the receive call
--stop <id>         Close the listener of transfer <id> (a send that failed)
--commit <id>       Put the file of a held transfer at --output (needs --sha256)
--sha256 <hex>      The sha256 the held file must have (commit)
--discard <id>      Remove the data of a held transfer, closing its listener
```

The coordinators (`ce-file-transfer`, `ce-push-blob` and `ce-collect-blob`) pass the token as
the API requires: in the body of `POST /run`, and as `Authorization: Bearer`
on every `GET /status` poll. From 0.3.35 the token is on none of the command
lines they start; give it in `CTRL_EXEC_TOKEN` rather than `--token`, because a
command-line argument is visible to every local user in `ps`.

## Examples

```bash
# Transfer /var/log/app from db-01 to backup-01 (direct)
ce-file-transfer \
  --from db-01 \
  --to backup-01 \
  --path /var/log/app \
  --output /var/backups/db-01-app.tar.gz \
  --port 9100

# Pull /srv/exports/out from db-01 to this host (192.0.2.10 is this host as
# db-01 sees it; db-01's map must list /srv/exports/out)
ce-collect-blob \
  --host db-01 \
  --path /srv/exports/out \
  --address 192.0.2.10 \
  --port 9100 \
  --output /srv/inbox/db-01-out.tar.gz

# With auth and custom timeout
CTRL_EXEC_TOKEN=mytoken \
ce-file-transfer \
  --from web-01 \
  --to archive-01 \
  --path /var/www/uploads \
  --output /mnt/archive/web-01-uploads.tar.gz \
  --port 9100 \
  --timeout 900
```

## Coordination sequence

```
Dispatcher                  Sending agent (--from)     Receiving agent (--to)
----------                  ----------------------     ----------------------
Dispatch agent-file-receive ─────────────────────────────────────────────>
                                                       Generate cert
                                                       Start detached listener
<─────────────────────────────── Print fingerprint:<hex> and id:<hex>, exit 0
Dispatch agent-file-transfer ──────────────────>
(with --dest <to-host:port>
 --cert-fingerprint <hex>)
                            Archive path
                            Verify fingerprint
                            Connect ─────────────────────────────────────>
                            Stream archive ──────────────────────────────>
                                                       Receive and verify
                            Print size:<bytes>         Verify, write status file
Dispatch agent-file-receive --status <id> ───────────────────────────────>
<─────────────────────────────────────── received:<bytes> sha256:<hex>
<──────────── Confirm completion from both sides ─────────────────────────
```

With `--raw` the first call has `--hold`, and the sequence ends with one more
call: `agent-file-receive --commit <id> --sha256 <hex>` when both sides agree,
`--discard <id>` in any other case.

## Security model

Control channel
: Both agents are authenticated via ctrl-exec mTLS before any transfer begins.
  The stream itself is covered by the fingerprint pin; see *Identity and
  integrity of these transfers*.

Data channel
: The receiving agent generates a throwaway TLS cert per transfer. The
  listener deletes it when the transfer ends, whatever the outcome.

Fingerprint binding
: The receiver's fingerprint is returned through the authenticated ctrl-exec
  channel to the dispatcher, which passes it to the sender through a second
  authenticated ctrl-exec call. The sender verifies the fingerprint on the
  connection before sending a byte, preventing the archive reaching an
  unintended receiver.

What may be read
: Only what the sending agent's own map lists, enforced by the sender.

No data on dispatcher
: The dispatcher host carries no file data. Only fingerprints and status
  are exchanged via the ctrl-exec API.

## Limitations

- `--raw` sends one file per call; there is no resume, and a failed transfer
  starts again from the first byte.
- The transfer port must be open from the sending agent to the receiving agent
  (for `ce-collect-blob`, from the agent to `--address` on the dispatcher host).
  This is the primary deployment constraint - agents on different networks or
  behind NAT may not have a direct path. Use the relay pattern (see above) when
  a direct path is not available.
- One concurrent transfer per port on the receiving agent.
- Both agents must be reachable by the dispatcher and paired with the same
  ctrl-exec instance.
- `ce-file-transfer` passes `--to` to the sender as the receiver's address, so
  `--to` must be a name or address the sending agent can use; `ce-collect-blob`
  has `--address` for the same reason.
- The sender's map is per agent: a path is sent only when that agent lists it.
- The receiving agent's hostname (`--to`) must be resolvable from the sending
  agent for the direct connection. If it is not, use the IP address and ensure
  the agent is registered under that address in ctrl-exec.
