# Test report: agent-file-transfer (ce-agent-plugins)
Generated: 2026-12-18T07:48:55Z

  PASS  no args -> exit 2 (--port required)
  PASS  missing --output -> exit 2
  PASS  non-numeric --port -> exit 2
  PASS  non-numeric --timeout -> exit 2
  PASS  unknown argument -> exit 2 (usage)
  PASS  --status without --output -> exit 2
  PASS  --status with a non-hex id -> exit 2
  PASS  --status unknown transfer -> exit 1
  PASS  every schema argv flag is declared and parsed
  PASS  schema marks the receiver destructive
  PASS  receiver schema: raw is a boolean flag --raw
  PASS  list: no args -> exit 2
  PASS  list: --dir without a value -> exit 2
  PASS  list: unknown argument -> exit 2
  PASS  list: an empty directory -> exit 0
  PASS  list: an empty directory -> no output
  PASS  list: an empty directory with --json -> an empty list
  PASS  list: ready files -> exit 0
  PASS  list: only files with a regular .sha256 beside them, in name order
  PASS  list: a line is size, mtime and name
  PASS  list --all: exit 0
  PASS  list --all: every regular file, no link, no directory, no receiver's own file
  PASS  list: an unreadable file is listed (its contents are never opened)
  PASS  list --json: odd names -> exit 0
  PASS  list --json: valid JSON with every name exact
  PASS  list --json: name, size and mtime only
  PASS  list --json: size and mtime are numbers
  PASS  list: text output keeps the names exact
  PASS  list: a name with a control character -> exit 3
  PASS  list: the control character is reported on stderr
  PASS  list: the report is one line
  PASS  list: the other names are still listed
  PASS  list: a name that is not UTF-8 -> exit 3
  PASS  list: the name that is not UTF-8 is reported
  PASS  list: a directory outside the map -> exit 1
  PASS  list: a directory outside the map -> path not permitted
  PASS  list: a directory outside the map -> nothing listed
  PASS  list: the parent of a mapped directory -> exit 1
  PASS  list: the parent of a mapped directory -> path not permitted
  PASS  list: the parent of a mapped directory -> nothing listed
  PASS  list: a .. escape -> exit 1
  PASS  list: a .. escape -> path not permitted
  PASS  list: a .. escape -> nothing listed
  PASS  list: a sibling that shares the prefix -> exit 1
  PASS  list: a sibling that shares the prefix -> path not permitted
  PASS  list: a sibling that shares the prefix -> nothing listed
  PASS  list: a link pointing out of the map -> exit 1
  PASS  list: a link pointing out of the map -> path not permitted
  PASS  list: a link pointing out of the map -> nothing listed
  PASS  list: a relative path -> exit 1
  PASS  list: a relative path -> path not permitted
  PASS  list: a relative path -> nothing listed
  PASS  list: a directory that does not exist -> exit 1
  PASS  list: a directory that does not exist -> path not permitted
  PASS  list: a directory that does not exist -> nothing listed
  PASS  list: a mapped file is not a directory -> exit 1
  PASS  list: a directory below a map entry -> exit 0
  PASS  list: no map -> exit 1
  PASS  list: a map others may write -> exit 1
  PASS  list: a map not owned by root -> exit 1
  PASS  list: a map entry of '/' -> exit 1
  PASS  list: a directory that cannot be read -> exit 1, not an empty list
  PASS  list: a map its user cannot reach -> exit 1, and says so
  PASS  list: the map rules are the sender's, word for word
  PASS  list: the rules compared are not empty
  PASS  list schema: read_only, and its flags are the ones parsed
  PASS  ce-file-transfer no args -> nonzero (usage)
  PASS  ce-push-blob no args -> nonzero (usage)
  PASS  receiver exits 0 once the listener is up
  PASS  receiver returns at once, not after --timeout
  PASS  stdout carries a 64-hex fingerprint:
  PASS  stdout carries a hex id:
  PASS  listener still running after the receiver exited
  PASS  listener holds no pipe on stdout/stderr
  PASS  listener runs in its own session
  PASS  throwaway cert exists while listening
  PASS  --status reports pending before the transfer
  PASS  a fingerprint probe does not end the transfer
  PASS  --status reports received:<bytes> after the transfer
  PASS  --status reports the sha256
  PASS  received file is identical to the sent file
  PASS  listener removed its throwaway cert
  PASS  listener exits after the transfer
  PASS  no .failed file after a good transfer
  PASS  --status reports timedout when no sender connects
  PASS  --status exits 1 for timedout
  PASS  timed-out listener leaves no output or .failed file
  PASS  --status reports failed for a non-archive
  PASS  failed transfer keeps its data as .failed.<epoch>
  PASS  unwritable output directory -> exit 1
  PASS  the error names the writable requirement
  PASS  ce-push-blob completes against the stub API (sync)
  PASS  ce-push-blob confirms receipt through --status (sync)
  PASS  pushed file arrives intact (sync)
  PASS  confirmation goes through the --status run call (sync)
  PASS  ce-push-blob sends no tokenless status poll (sync)
  PASS  ce-file-transfer completes against the stub API (sync)
  PASS  ce-file-transfer confirms receipt through --status (sync)
  PASS  ce-file-transfer confirms through the --status run call (sync)
  PASS  ce-file-transfer sends no tokenless status poll (sync)
  PASS  ce-push-blob completes against the stub API (async)
  PASS  ce-push-blob confirms receipt through --status (async)
  PASS  pushed file arrives intact (async)
  PASS  confirmation goes through the --status run call (async)
  PASS  ce-push-blob sends no tokenless status poll (async)
  PASS  async status polls carry the Bearer token
  PASS  ce-file-transfer completes against the stub API (async)
  PASS  ce-file-transfer confirms receipt through --status (async)
  PASS  ce-file-transfer confirms through the --status run call (async)
  PASS  ce-file-transfer sends no tokenless status poll (async)
  PASS  push streams to the run result's addr, not the unresolvable --host
  PASS  the Sending line shows the address used
  PASS  file pushed via addr arrives intact
  PASS  no addr in the run result (older dispatcher): falls back to --host
  PASS  the fallback Sending line shows --host
  PASS  --address overrides the run result's addr
  PASS  the Sending line shows the --address value
  PASS  an IPv6 addr is bracketed for the stream
  PASS  ce-push-blob --socket completes end to end
  PASS  ce-push-blob --socket confirms receipt
  PASS  file pushed over the socket arrives intact
  PASS  CTRL_EXEC_API_SOCKET is honoured (and beats CTRL_EXEC_API_URL)
  PASS  --socket beats CTRL_EXEC_API_URL
  PASS  ce-file-transfer --socket completes end to end
  PASS  ce-file-transfer --socket confirms receipt
  PASS  ce-push-blob --api-url with --socket is refused (exit 2)
  PASS  ce-push-blob names the conflict
  PASS  ce-file-transfer --api-url with --socket is refused (exit 2)
  PASS  ce-file-transfer names the conflict
  PASS  ce-push-blob with a wrong token fails
  PASS  ce-push-blob default entry: completes
  PASS  default entry: the start run names agent-file-receive
  PASS  default entry: the status runs name agent-file-receive
  PASS  default entry: no other entry is named
  PASS  --script: push to a second entry completes
  PASS  --script: the file arrives intact
  PASS  --script: the start run names the entry
  PASS  --script: the status runs name the entry
  PASS  --script: no run names the default entry
  PASS  --script: the progress line names the entry
  PASS  --script 'a b' is refused (exit 2)
  PASS  --script 'a b': the error names the rule
  PASS  --script 'a b': one error line
  PASS  --script 'a/b' is refused (exit 2)
  PASS  --script 'a/b': the error names the rule
  PASS  --script 'a/b': one error line
  PASS  --script '../x' is refused (exit 2)
  PASS  --script '../x': the error names the rule
  PASS  --script '../x': one error line
  PASS  --script '' is refused (exit 2)
  PASS  --script '': the error names the rule
  PASS  --script '': one error line
  PASS  --script 'a;b' is refused (exit 2)
  PASS  --script 'a;b': the error names the rule
  PASS  --script 'a;b': one error line
  PASS  --script 'a\nb' is refused (exit 2)
  PASS  --script 'a\nb': the error names the rule
  PASS  --script 'a\nb': one error line
  PASS  refused names: no run reached the API
  PASS  usage text lists --script
  PASS  sender: no args -> exit 2
  PASS  sender: missing --cert-fingerprint -> exit 2
  PASS  sender: short fingerprint -> exit 2
  PASS  sender: --dest without a port -> exit 2
  PASS  sender: --dest host starting with '-' -> exit 2
  PASS  sender: unknown argument -> exit 2
  PASS  receiver: --bind with a bad value -> exit 2
  PASS  sender: fingerprint mismatch -> exit 1
  PASS  sender: the mismatch is named
  PASS  sender: a mismatch sends no byte to the receiver
  PASS  sender: a path outside the map -> exit 1
  PASS  sender: a path outside the map is named as not permitted
  PASS  sender: a file outside the map -> exit 1
  PASS  sender: a file outside the map is named as not permitted
  PASS  sender: a .. escape from a permitted root -> exit 1
  PASS  sender: a .. escape from a permitted root is named as not permitted
  PASS  sender: a sibling that shares the root's prefix -> exit 1
  PASS  sender: a sibling that shares the root's prefix is named as not permitted
  PASS  sender: a symlink inside the root pointing out -> exit 1
  PASS  sender: a symlink inside the root pointing out is named as not permitted
  PASS  sender: a symlinked directory pointing out -> exit 1
  PASS  sender: a symlinked directory pointing out is named as not permitted
  PASS  sender: a relative path -> exit 1
  PASS  sender: a relative path is named as not permitted
  PASS  sender: a path that does not exist -> exit 1
  PASS  sender: a path that does not exist is named as not permitted
  PASS  sender: refusals sent no byte
  PASS  sender: a group/world-writable map -> exit 1
  PASS  sender: names the writable map
  PASS  sender: a map not owned by root -> exit 1
  PASS  sender: no map -> exit 1
  PASS  sender: a map entry of '/' -> exit 1
  PASS  sender: the agent's own config directory is never sent
  PASS  sender: bad maps sent no byte
  PASS  sender: a permitted directory is sent (exit 0)
  PASS  sender: size:<bytes> matches what the receiver got
  PASS  sender: sha256 matches what the receiver got
  PASS  sender: the stream is a gzip tar archive
  PASS  sender: the archive holds the directory (named from its base)
  PASS  sender: a link inside a permitted tree is archived as a link, not followed
  PASS  sender: a file listed in the map is sent
  PASS  sender -> real receiver: --status reports received
  PASS  raw: a regular file is sent (exit 0)
  PASS  raw: the receiver reports the file's size
  PASS  raw: the receiver reports the file's sha256
  PASS  raw: the bytes that land are the file's, unwrapped
  PASS  raw: size:<bytes> is the file's size
  PASS  raw: sha256:<hex> is the file's sha256
  PASS  raw: a matching sha256sum sidecar -> sidecar:ok
  PASS  raw: sidecar form 'star' is accepted (exit 0)
  PASS  raw: sidecar form 'star' -> sidecar:ok
  PASS  raw: sidecar form 'bare' is accepted (exit 0)
  PASS  raw: sidecar form 'bare' -> sidecar:ok
  PASS  raw: sidecar form 'path' is accepted (exit 0)
  PASS  raw: sidecar form 'path' -> sidecar:ok
  PASS  raw: no sidecar -> exit 0
  PASS  raw: no sidecar -> sidecar:absent
  PASS  raw: a sidecar that does not match -> exit 1
  PASS  raw: a sidecar that does not match -> sidecar:mismatch
  PASS  raw: the mismatch is named
  PASS  raw: invalid sidecar 'hex' -> exit 1
  PASS  raw: invalid sidecar 'hex' -> sidecar:invalid
  PASS  raw: invalid sidecar 'hex' -> nothing sent
  PASS  raw: invalid sidecar 'other' -> exit 1
  PASS  raw: invalid sidecar 'other' -> sidecar:invalid
  PASS  raw: invalid sidecar 'other' -> nothing sent
  PASS  raw: invalid sidecar 'big' -> exit 1
  PASS  raw: invalid sidecar 'big' -> sidecar:invalid
  PASS  raw: invalid sidecar 'big' -> nothing sent
  PASS  raw: invalid sidecar 'two' -> exit 1
  PASS  raw: invalid sidecar 'two' -> sidecar:invalid
  PASS  raw: invalid sidecar 'two' -> nothing sent
  PASS  raw: invalid sidecar 'lnk' -> exit 1
  PASS  raw: invalid sidecar 'lnk' -> sidecar:invalid
  PASS  raw: invalid sidecar 'lnk' -> nothing sent
  PASS  raw: invalid sidecar 'sdir' -> exit 1
  PASS  raw: invalid sidecar 'sdir' -> sidecar:invalid
  PASS  raw: invalid sidecar 'sdir' -> nothing sent
  PASS  raw: the target of a linked sidecar is left alone
  PASS  raw: a sidecar outside the map -> sidecar:invalid
  PASS  raw: a symlink -> exit 1
  PASS  raw: a symlink is refused as 'symbolic link'
  PASS  raw: a symlink -> nothing sent
  PASS  raw: a directory -> exit 1
  PASS  raw: a directory is refused as 'not a regular file'
  PASS  raw: a directory -> nothing sent
  PASS  raw: an empty file -> exit 1
  PASS  raw: an empty file is refused as 'empty'
  PASS  raw: an empty file -> nothing sent
  PASS  raw: a path outside the map -> exit 1
  PASS  raw: a path outside the map is refused as 'not permitted'
  PASS  raw: a path outside the map -> nothing sent
  PASS  raw: a symlink pointing out of the map -> exit 1
  PASS  raw: a symlink pointing out of the map is refused as 'not permitted'
  PASS  raw: a symlink pointing out of the map -> nothing sent
  PASS  receiver --raw: data that is no archive is received
  PASS  no --raw: a single file is still sent as a one-member gzip tar
  PASS  no --raw: the sender prints no sidecar line
  PASS  sender schema: every argv flag is declared and parsed
  PASS  sender schema: read_only, not destructive
  PASS  sender schema: raw is a boolean flag --raw
  PASS  ce-collect-blob no args -> nonzero (usage)
  PASS  ce-collect-blob without --address -> exit 2
  PASS  ce-collect-blob completes against the stub API (sync)
  PASS  ce-collect-blob reports the verified size (sync)
  PASS  the collected archive holds the agent's directory (sync)
  PASS  ce-collect-blob leaves no status file behind (sync)
  PASS  the agent is given the local receiver's fingerprint (sync)
  PASS  the local listener is closed after the transfer (sync)
  PASS  ce-file-transfer with the real sender completes (sync)
  PASS  ce-file-transfer confirms the real sender's transfer (sync)
  PASS  agent-to-agent archive holds the directory (sync)
  PASS  ce-collect-blob of a path the map refuses fails (sync)
  PASS  the refusal reaches the caller (sync)
  PASS  the local listener is stopped after a failed collect (sync)
  PASS  a failed collect leaves no output file (sync)
  PASS  ce-collect-blob completes against the stub API (async)
  PASS  ce-collect-blob reports the verified size (async)
  PASS  the collected archive holds the agent's directory (async)
  PASS  ce-collect-blob leaves no status file behind (async)
  PASS  the agent is given the local receiver's fingerprint (async)
  PASS  the local listener is closed after the transfer (async)
  PASS  ce-file-transfer with the real sender completes (async)
  PASS  ce-file-transfer confirms the real sender's transfer (async)
  PASS  agent-to-agent archive holds the directory (async)
  PASS  ce-collect-blob of a path the map refuses fails (async)
  PASS  the refusal reaches the caller (async)
  PASS  the local listener is stopped after a failed collect (async)
  PASS  a failed collect leaves no output file (async)
  PASS  ce-collect-blob --raw completes
  PASS  ce-collect-blob --raw: the landed file is the agent's file, byte for byte
  PASS  ce-collect-blob --raw: reports the file's sha256
  PASS  ce-collect-blob --raw: reports the sidecar result
  PASS  ce-collect-blob --raw: the agent is asked for --raw
  PASS  ce-collect-blob --raw: no status file left behind
  PASS  ce-collect-blob --raw: a sidecar mismatch fails (exit 1)
  PASS  ce-collect-blob --raw: the mismatch is named
  PASS  ce-collect-blob --raw: no file is left at --output after a mismatch
  PASS  ce-collect-blob --raw: the landed file is kept as .failed.<epoch>
  PASS  ce-collect-blob --raw: the listener is closed after a mismatch
  PASS  ce-collect-blob --raw: an invalid sidecar fails (exit 1)
  PASS  ce-collect-blob --raw: the invalid sidecar is named
  PASS  ce-collect-blob --raw: an invalid sidecar leaves no file
  PASS  ce-collect-blob --raw of a directory fails (exit 1)
  PASS  ce-collect-blob --raw of a directory: the refusal reaches the caller
  PASS  ce-file-transfer --raw completes
  PASS  ce-file-transfer --raw: the file arrives unchanged
  PASS  ce-file-transfer --raw: reports the sidecar result
  PASS  ce-file-transfer --raw: both sides are asked for --raw
  PASS  ce-file-transfer --raw: the sender is given --timeout
  PASS  ce-file-transfer --raw: a sidecar mismatch fails (exit 1)
  PASS  ce-file-transfer --raw: the mismatch is named
  PASS  no --raw: ce-collect-blob of one file completes
  PASS  no --raw: ce-collect-blob of one file lands a gzip tar
  PASS  no --raw: no run is asked for --raw
  PASS  hold: the receive starts
  PASS  hold: pending reads as before
  PASS  hold: a commit before anything is received -> exit 1
  PASS  hold: --status reports received and the sha256 as before
  PASS  hold: the output path is not touched
  PASS  hold: the data is in the part file beside it
  PASS  commit: a wrong sha256 -> exit 1
  PASS  commit: a wrong sha256 puts nothing in place
  PASS  commit: without --sha256 -> exit 2
  PASS  commit: an id that is not hex -> exit 2
  PASS  commit: an unknown id -> exit 1
  PASS  commit: another --output than the receive call's -> exit 1
  PASS  commit: another --output gets no file
  PASS  commit: prints committed:<id>
  PASS  commit: the file is under its final name, and the part is gone
  PASS  commit: twice prints the same
  PASS  commit: twice exits 0
  PASS  commit: --status still reports received
  PASS  discard: after a commit -> exit 1
  PASS  discard: after a commit the file stays
  PASS  discard: after a half-recorded commit -> exit 1
  PASS  commit: completes a half-recorded commit
  PASS  commit: an output named [-dash]
  PASS  commit: an output named [it's]
  PASS  commit: an output named [q"uo\te]
  PASS  commit: an output named [*]
  PASS  commit: an output named [$(id)]
  PASS  commit: an output named [ends=]
  PASS  commit: an output named [  lead]
  PASS  hold: an output named [''] -> exit 2
  PASS  hold: an output named [.] -> exit 2
  PASS  hold: an output named [..] -> exit 2
  PASS  hold: an output named [.agent-file-receive.0011223344556677.status] -> exit 2
  PASS  hold: an output named [$'a\nb'] -> exit 2
  PASS  hold: an existing output is untouched while the data is held
  PASS  discard: prints discarded:<id>
  PASS  discard: the part is gone and the existing file is as it was
  PASS  discard: twice prints the same
  PASS  commit: after a discard -> exit 1
  PASS  commit: an existing file is replaced
  PASS  discard: the listener is open first
  PASS  discard: while listening
  PASS  discard: while listening closes the port and leaves no part
  PASS  discard: --status then fails
  PASS  discard: while the file is being hashed ends it at once
  PASS  discard: while the file is being hashed leaves no part
  PASS  hold: half received data is in the part
  PASS  hold: a timeout is reported as before
  PASS  hold: a timeout removes the part
  PASS  hold: --stop removes the part
  PASS  hold: a dead listener is reported as before
  PASS  hold: a dead listener's part is removed, its port closed
  PASS  hold: no .failed file after any failure
  PASS  hold: the existing file is untouched by every failure
  PASS  discard: a transfer that was not held -> exit 1
  PASS  old parts: a day-old part with no listener is removed by a later receive
  PASS  old parts: a recent part and a foreign name are kept
  PASS  old parts: a live listener's part is kept, however old
  PASS  old parts: and so are its records
  PASS  raw transfer: held, committed, and replaces an existing file
  PASS  raw transfer: the receiver is asked to hold, then to commit
  PASS  raw transfer: a sidecar mismatch -> exit 1, the existing file untouched, nothing left
  PASS  raw transfer: a sidecar mismatch says it was discarded
  PASS  raw transfer: a sidecar mismatch closes the listener
  PASS  raw transfer: a mismatching file is absent under its final name
  PASS  raw transfer: a file named [two words.bin]
  PASS  raw transfer: a file named [it's.bin]
  PASS  raw transfer: a file named [q"uo\te.bin]
  PASS  raw transfer: a file named [-rf]
  PASS  raw transfer: a file named [*]
  PASS  raw transfer: a file named [$(id)]
  PASS  no --raw: the receiver is not asked to hold
  PASS  raw transfer: an API that answers with a reqid only
  PASS  raw transfer, receipt that cannot be confirmed: exit 1, the existing file untouched, nothing left
  PASS  raw transfer, receipt that cannot be confirmed: says so
  PASS  raw transfer, receipt that cannot be confirmed: does not say complete
  PASS  raw transfer, no sha256 from the sender: exit 1, the existing file untouched, nothing left
  PASS  raw transfer, no sha256 from the sender: says so
  PASS  raw transfer, no sha256 from the sender: does not say complete
  PASS  raw transfer, another sha256 from the sender: exit 1, the existing file untouched, nothing left
  PASS  raw transfer, another sha256 from the sender: says so
  PASS  raw transfer, another sha256 from the sender: does not say complete
  PASS  raw transfer, no sidecar result: exit 1, the existing file untouched, nothing left
  PASS  raw transfer, no sidecar result: says so
  PASS  raw transfer, no sidecar result: does not say complete
  PASS  raw transfer, a run ctrl-exec ended: exit 1, the existing file untouched, nothing left
  PASS  raw transfer, a run ctrl-exec ended: says so
  PASS  raw transfer, a run ctrl-exec ended: does not say complete
  PASS  raw transfer, a sender that is busy: exit 1, the existing file untouched, nothing left
  PASS  raw transfer, a sender that is busy: says so
  PASS  raw transfer, a sender that is busy: does not say complete
  PASS  raw transfer, a sender ctrl-exec does not know: exit 1, the existing file untouched, nothing left
  PASS  raw transfer, a sender ctrl-exec does not know: says so
  PASS  raw transfer, a sender ctrl-exec does not know: does not say complete
  PASS  raw transfer, a commit that fails: exit 1, the existing file untouched, nothing left
  PASS  raw transfer, a commit that fails: says so
  PASS  raw transfer, a commit that fails: does not say complete
  PASS  raw transfer, a commit with no answer: exit 1, state unknown
  PASS  raw transfer, a commit with no answer: a file that was put in place is not removed
  PASS  raw transfer: receiver calls refused as locked are made again
  PASS  old receiver: exit 1, named
  PASS  old receiver: nothing is sent
  PASS  interrupted while sending (TERM): ends at once, exit 143
  PASS  interrupted while sending (TERM): the existing file untouched, nothing left
  PASS  interrupted while sending (TERM): the listener is closed
  PASS  interrupted while sending (INT): ends at once, exit 130
  PASS  interrupted while sending (INT): the existing file untouched, nothing left
  PASS  interrupted while sending (INT): the listener is closed
  PASS  interrupted while the receiver is being started (TERM): ends at once, exit 143
  PASS  interrupted while the receiver is being started (TERM): the existing file untouched, nothing left
  PASS  interrupted while the receiver is being started (TERM): the listener is closed
  PASS  T-175 ce-push-blob (sync): completes
  PASS  T-175 ce-push-blob (sync): no header file is left
  PASS  T-175 ce-file-transfer (sync): completes
  PASS  T-175 ce-file-transfer (sync): no header file is left
  PASS  T-175 ce-file-transfer --raw (sync): completes
  PASS  T-175 ce-file-transfer --raw (sync): no header file is left
  PASS  T-175 ce-file-transfer --raw (sync): the file arrives unchanged
  PASS  T-175 ce-collect-blob (sync): completes
  PASS  T-175 ce-collect-blob (sync): no header file is left
  PASS  T-175 (sync): curl and jq ran through the shims
  PASS  T-175 (sync): the token is in no curl or jq argv
  PASS  T-175 (sync): the token is in no command line seen while curl and jq ran
  PASS  T-175 (sync): the stub took the token from every run body
  PASS  T-175 ce-push-blob (async): completes
  PASS  T-175 ce-push-blob (async): no header file is left
  PASS  T-175 ce-file-transfer (async): completes
  PASS  T-175 ce-file-transfer (async): no header file is left
  PASS  T-175 ce-file-transfer --raw (async): completes
  PASS  T-175 ce-file-transfer --raw (async): no header file is left
  PASS  T-175 ce-file-transfer --raw (async): the file arrives unchanged
  PASS  T-175 ce-collect-blob (async): completes
  PASS  T-175 ce-collect-blob (async): no header file is left
  PASS  T-175 (async): curl and jq ran through the shims
  PASS  T-175 (async): the token is in no curl or jq argv
  PASS  T-175 (async): the token is in no command line seen while curl and jq ran
  PASS  T-175 (async): the stub took the token from every run body
  PASS  T-175 (async): status polls carry the Bearer token
  PASS  T-175 (async): no status poll goes without it
  PASS  T-175 (async): the header file is mode 600 in a mode 700 directory
  PASS  T-175 TERM while curl waits, ce-file-transfer: the header file is there, then gone
  PASS  T-175 TERM while curl waits, ce-file-transfer --raw: the header file is there, then gone
  PASS  T-175 TERM while curl waits, ce-push-blob: the header file is there, then gone
  PASS  T-175 TERM while curl waits, ce-collect-blob: the header file is there, then gone
  PASS  T-175 (TERM runs): curl and jq ran through the shims
  PASS  T-175 (TERM runs): the token is in no curl or jq argv
  PASS  T-175 (TERM runs): the token is in no command line seen while curl and jq ran
  PASS  job: nothing to send -> exit 0 and a summary
  PASS  job: new files are sent, whatever their names
  PASS  job: every file arrived whole, under its own name
  PASS  job: a file without .sha256 is left alone
  PASS  job: nothing but the files is in the directory
  PASS  job: the summary is in syslog, under the job's name
  PASS  job: a repeat sends nothing
  PASS  job: a repeat asks for no transfer
  PASS  job: a file that does not match its .sha256 fails the run, the next one is sent
  PASS  job: the mismatch is named
  PASS  job: the mismatching file is absent under its final name
  PASS  job: and leaves nothing behind
  PASS  job: same name, another size: an error, and the others are sent
  PASS  job: same name, another size: named
  PASS  job: same name, another size: not overwritten, not sent
  PASS  job: a name that cannot be listed fails the run, the others are sent
  PASS  job: a name that cannot be listed is reported
  PASS  job: the list on 'from' is [down]: exit 1, nothing sent
  PASS  job: the list on 'from' is [missing]: exit 1, nothing sent
  PASS  job: the list on 'from' is [refused]: exit 1, nothing sent
  PASS  job: the list on 'from' is [junk]: exit 1, nothing sent
  PASS  job: the list on 'from' is [{"files":{}}]: exit 1, nothing sent
  PASS  job: the list on 'from' is [{"files":[{"name":"../up","size":1}]}]: exit 1, nothing sent
  PASS  job: the list on 'from' is [{"files":[{"name":"a\u000ab","size":1}]}]: exit 1, nothing sent
  PASS  job: the list on 'from' is [{"files":[{"name":"x","size":-1}]}]: exit 1, nothing sent
  PASS  job: the list on 'to' is [down]: exit 1, nothing sent
  PASS  job: the list on 'to' is [missing]: exit 1, nothing sent
  PASS  job: the list on 'to' is [refused]: exit 1, nothing sent
  PASS  job: the list on 'to' is [junk]: exit 1, nothing sent
  PASS  job: the list on 'to' is [{"files":{}}]: exit 1, nothing sent
  PASS  job: the list on 'to' is [{"files":[{"name":"../up","size":1}]}]: exit 1, nothing sent
  PASS  job: the list on 'to' is [{"files":[{"name":"a\u000ab","size":1}]}]: exit 1, nothing sent
  PASS  job: the list on 'to' is [{"files":[{"name":"x","size":-1}]}]: exit 1, nothing sent
  PASS  job: a missing agent script is named
  PASS  job: a refused directory is named with the agent's reason
  PASS  job: a list refused because another is running is asked again
  PASS  job: a missing sender is named
  PASS  job: no from: exit 1, named, nothing called
  PASS  job: no from_dir: exit 1, named, nothing called
  PASS  job: no to: exit 1, named, nothing called
  PASS  job: no to_dir: exit 1, named, nothing called
  PASS  job: no port: exit 1, named, nothing called
  PASS  job: no timeout: exit 1, named, nothing called
  PASS  job: a relative directory: exit 1, named, nothing called
  PASS  job: a directory with ..: exit 1, named, nothing called
  PASS  job: the root directory: exit 1, named, nothing called
  PASS  job: an agent like an option: exit 1, named, nothing called
  PASS  job: a port out of range: exit 1, named, nothing called
  PASS  job: a timeout of words: exit 1, named, nothing called
  PASS  job: an unknown key: exit 1, named, nothing called
  PASS  job: a key set twice: exit 1, named
  PASS  job: a copy reads the .conf with its own name
  PASS  job: a missing tool is named
  PASS  job: told to stop, it ends at once, not as a success
  PASS  job: told to stop, it has the receiver discard the file
  PASS  job: the token is in no output and no log line
  PASS  job: the script is executable
  PASS  job: the example sets every key
  PASS  old sender: ce-collect-blob --raw fails (exit 1)
  PASS  old sender: ce-collect-blob says the agent's sender needs upgrading
  PASS  old sender: the local listener is stopped
  PASS  old sender: no output file
  PASS  old sender: ce-file-transfer --raw fails (exit 1)
  PASS  old sender: ce-file-transfer says the sender needs upgrading
  PASS  ce-collect-blob --socket: a path below a permitted root completes
  PASS  ce-collect-blob --api-url with --socket is refused (exit 2)
  PASS  sender handed another receiver's fingerprint fails against the real receiver
  PASS  the real receiver is still waiting: it was sent nothing
  PASS  ce-push-blob: a receiver with the wrong certificate -> exit 1
  PASS  ce-push-blob: the mismatch is named
  PASS  ce-push-blob: the wrong-certificate receiver was sent 0 bytes
  PASS  no stat, no ss, whole-second sleep: the receiver starts
  PASS  no stat, no ss: a file is received and the listener reports done
  PASS  no stat, no ss: the received file is identical
  PASS  an unreadable size makes the receive call fail
  PASS  an unreadable size is named, not taken as 0
  PASS  stop: the listener is up first
  PASS  --stop reports stopped:<id>
  PASS  --stop closes the listener's port
  PASS  --stop leaves the transfer failed, not pending
  PASS  --stop twice is harmless
  PASS  --stop of an unknown id -> exit 1
  PASS  --stop of a non-hex id -> exit 2
  PASS  ce-push-blob: a failed send -> exit 1 (sync)
  PASS  ce-push-blob: the failed send closed the receiver's listener (sync)
  PASS  ce-push-blob: it says the receiver was closed (sync)
  PASS  ce-push-blob: a failed send -> exit 1 (async)
  PASS  ce-push-blob: the failed send closed the receiver's listener (async)
  PASS  ce-push-blob: it says the receiver was closed (async)
  PASS  the listener records its server (.srv: pid, then -accept)
  PASS  orphan: the server still holds the port after the listener is killed
  PASS  orphan: a new receive on that port is refused (exit 2)
  PASS  orphan: the first refusal line is unchanged
  PASS  orphan: the refusal names the holder pid and command
  PASS  orphan: the refusal names the transfer and the --stop call
  PASS  orphan: --status reports the dead listener
  PASS  orphan: --status exits 1 for the dead listener
  PASS  orphan: --stop closes the server
  PASS  orphan: the port is free after --stop
  PASS  orphan: the server process is gone after --stop
  PASS  orphan: --stop removes the stale pid and srv files
  PASS  orphan: the status reads failed with the reason, not pending
  PASS  orphan: --stop twice is harmless
  PASS  orphan: a new receive on the port works after --stop
  PASS  orphan: and completes a transfer
  PASS  foreign holder: the receive is refused (exit 2)
  PASS  foreign holder: the first refusal line is unchanged
  PASS  foreign holder: the refusal names its pid and command
  PASS  foreign holder: it is not called a receiver's server
  PASS  foreign holder: --stop never kills a process that is not that transfer's server
  PASS  foreign s_server: the refusal names it
  PASS  foreign s_server: it is not called an orphan of a transfer
  PASS  foreign s_server: --stop never kills a server that is not the receiver's
  PASS  foreign: the port is free once the test's own holder is stopped
  PASS  unreadable holder: still refused (exit 2)
  PASS  unreadable holder: the first line is unchanged
  PASS  unreadable holder: it says so
  PASS  restart/group-after-complete: the signal lands after the server closed, before finish()
  PASS  restart/group-after-complete: the listener is gone
  PASS  restart/group-after-complete: the port is free
  PASS  restart/group-after-complete: no server process is left
  PASS  restart/group-after-complete: the status is final (failed:stopped by --stop)
  PASS  restart/group-after-complete: no pid or srv file is left
  PASS  restart/group-after-complete: a new receive on the port works
  PASS  restart/listener-after-complete: the signal lands after the server closed, before finish()
  PASS  restart/listener-after-complete: the listener is gone
  PASS  restart/listener-after-complete: the port is free
  PASS  restart/listener-after-complete: no server process is left
  PASS  restart/listener-after-complete: the status is final (failed:stopped by --stop)
  PASS  restart/listener-after-complete: no pid or srv file is left
  PASS  restart/listener-after-complete: a new receive on the port works
  PASS  restart/group-while-waiting: the listener is gone
  PASS  restart/group-while-waiting: the port is free
  PASS  restart/group-while-waiting: no server process is left
  PASS  restart/group-while-waiting: the status is final (failed:stopped by --stop)
  PASS  restart/group-while-waiting: no pid or srv file is left
  PASS  restart/group-while-waiting: a new receive on the port works
  PASS  restart/both-while-waiting: the listener is gone
  PASS  restart/both-while-waiting: the port is free
  PASS  restart/both-while-waiting: no server process is left
  PASS  restart/both-while-waiting: the status is final (failed:stopped by --stop)
  PASS  restart/both-while-waiting: no pid or srv file is left
  PASS  restart/both-while-waiting: a new receive on the port works
  PASS  restart/sigkill-group-while-waiting: the listener is gone
  PASS  restart/sigkill-group-while-waiting: the port is free
  PASS  restart/sigkill-group-while-waiting: no server process is left
  PASS  restart/sigkill-group-while-waiting: SIGKILL leaves no orphan, and the status says the listener died
  PASS  restart/sigkill-group-while-waiting: a new receive on the port works
  PASS  teardown: no receiver listener or server of this test is left running

Results: 611 passed, 0 failed
VERDICT: PASS
