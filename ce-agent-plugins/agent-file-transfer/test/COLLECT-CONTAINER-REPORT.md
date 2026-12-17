# Container test report: collect-files.sh (agent-file-transfer)
Generated: 2026-12-17T21:19:26Z
ctrl-exec packages: ctrl-exec-agent_0.14.32_amd64.deb ctrl-exec-common_0.14.32_all.deb ctrl-exec-dispatcher_0.14.32_all.deb

  PASS  the run-jobs image builds with only ctrl-exec-cli copied in
  PASS  without it, the image has curl and no ce-file-transfer
  PASS  with it, the image has both
  PASS  the run_as users can reach the map, and not read the agent's key
  PASS  both agents answer
  PASS  tick 1: every ready file but the damaged one is sent
  PASS  tick 1: the five files are the sender's, byte for byte
  PASS  tick 1: a file without .sha256 is left alone
  PASS  tick 1: the mismatch is reported
  PASS  tick 1: the mismatching file is absent under its final name, nothing is left of it
  PASS  tick 1: the run is recorded as failed
  PASS  received files belong to the receiver's run_as user
  PASS  a repeat sends nothing
  PASS  a repeat is recorded as a success
  PASS  ced edit-agent --read-timeout
  PASS  tick 2: the long transfer is in progress
  PASS  tick 2: the state says since when
  PASS  tick 2: the short job ran on time
  PASS  tick 3: the long transfer is still in progress
  PASS  tick 3: the short job ran on time
  PASS  tick 3: the collection is not started twice
  PASS  while it is sent, the file is not under its final name
  PASS  the long transfer ends as it should
  PASS  a transfer longer than ctrl-exec's read_timeout fails, and says so
  PASS  and leaves nothing at the receiver
  PASS  the next run sends it
  PASS  same name, another size: an error, not overwritten
  NOTE  a name that is not ASCII (café.bin): exit 1, Error: failed: 'café.bin' - Error: path not permitted Error: Sender script failed on send-01 (exit 1) complete: sent 0, skipped 7, failed 1, bytes 0 
        at the receiver: 
  PASS  an agent script that is not in scripts.conf is named
  PASS  run-jobs stopped during a transfer: the file is not under its final name
  PASS  after the restart the cut run is logged
  PASS  and the file is collected by a later run
  PASS  the token is in no output, state file or log

Results: 32 passed, 0 failed
VERDICT: PASS
