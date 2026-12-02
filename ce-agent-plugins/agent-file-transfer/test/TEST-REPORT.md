# Test report: agent-file-transfer (ce-agent-plugins)
Generated: 2026-12-02T13:00:07Z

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
  PASS  sender schema: every argv flag is declared and parsed
  PASS  sender schema: read_only, not destructive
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

Results: 171 passed, 0 failed
VERDICT: PASS
