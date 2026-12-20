#!/bin/bash
# Container test for a scheduled collection: run-jobs (its own image) runs
# collect-files.sh against a real ctrl-exec dispatcher and API, and two real
# agents with the real agent scripts, each in its own container.
#
#   collect-container.sh <dir>    <dir> holds the ctrl-exec debs: -common,
#                                 -agent (amd64) and -dispatcher
#
# Nothing is stubbed. A slow transfer is made with a pause before the sender
# runs, never with volume. Small constrained containers on a private network;
# containers, images, volumes and the network are removed at the end. Takes
# 12 to 18 minutes, nearly all of it waiting for run-jobs' five-minute ticks.
# Needs docker, and the network for apt while the images are built.
#
#   PREFIX   start of every name made here (default ce-collect)
set -uo pipefail

HERE="$(readlink -f "$(dirname "$0")")"
DIR="$(readlink -f "$HERE/..")"
RJDIR="$(readlink -f "$DIR/../../ce-api-plugins/ctrl-exec-cli")"
DEBS="${1:?usage: collect-container.sh <directory with the ctrl-exec debs>}"
P="${PREFIX:-ce-collect}"
NET="$P-net"; DISP="$P-dispatcher"; SEND="$P-send"; RECV="$P-recv"; RJ="$P-run-jobs"
LIMITS=(--pull never --cpus 1 --memory 256m --pids-limit 200)
CTX="$(mktemp -d)"

PASS=0; FAIL=0
ok() { # ok <what> <want> <got>
    if [[ "$2" == "$3" ]]; then PASS=$((PASS+1)); echo "  PASS  $1"
    else FAIL=$((FAIL+1)); echo "  FAIL  $1 (want '$2', got '$3')"; fi
}
has() { [[ "$2" == *"$1"* ]] && echo yes || echo "no: $2"; }

# shellcheck disable=SC2329  # called by the trap
cleanup() {
    docker rm -f "$RJ" "$SEND" "$RECV" "$DISP" >/dev/null 2>&1
    docker volume rm "$P-scripts" "$P-state" >/dev/null 2>&1
    docker network rm "$NET" >/dev/null 2>&1
    docker rmi "$P-node" "$P-rj" "$P-rj-plain" >/dev/null 2>&1
    rm -rf "$CTX"
}
trap cleanup EXIT
stop_test() { echo "  FAIL  $1"; echo "Results: $PASS passed, $((FAIL+1)) failed"; echo "VERDICT: FAIL"; exit 1; }

echo "# Container test report: collect-files.sh (agent-file-transfer)"
echo "Generated: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
echo "ctrl-exec packages: $(cd "$DEBS" && echo ctrl-exec-*.deb)"
echo

# --- images -------------------------------------------------------------------
mkdir -p "$CTX/node" "$CTX/rj"
cp "$DEBS"/ctrl-exec-common_*.deb "$DEBS"/ctrl-exec-agent_*_amd64.deb "$DEBS"/ctrl-exec-dispatcher_*.deb "$CTX/node/"
cp "$DIR/agent-file-transfer.sh" "$DIR/agent-file-receive.sh" "$DIR/agent-file-list.sh" "$CTX/node/"
cat > "$CTX/node/slow-send.sh" <<'EOS'
#!/bin/bash
# The real sender, after the pause the test asked for
sleep "$(cat /srv/pause 2>/dev/null || echo 0)"
exec /opt/ctrl-exec-scripts/agent-file-transfer.sh "$@"
EOS
cat > "$CTX/node/agent.sh" <<'EOS'
#!/bin/bash
# Pair on first start, then the executor as root and the agent as its own user
set -eu
C=/etc/ctrl-exec-agent
[ -f "$C/agent.crt" ] || ctrl-exec-agent request-pairing --dispatcher dispatcher
mkdir -p /run/ctrl-exec-agent
ctrl-exec-executor serve /run/ctrl-exec-agent/exec.sock "$C/agent.conf" "$C/scripts.conf" ctrl-exec-agent &
while [ ! -S /run/ctrl-exec-agent/exec.sock ]; do sleep 0.1; done
exec setpriv --reuid=ctrl-exec-agent --regid=ctrl-exec-agent --init-groups ctrl-exec-agent serve
EOS
cat > "$CTX/node/Dockerfile" <<'EOS'
FROM debian:trixie-slim
COPY *.deb /tmp/
RUN apt-get update \
 && apt-get install -y --no-install-recommends /tmp/*.deb openssl acl \
 && rm -rf /var/lib/apt/lists/* /tmp/*.deb
COPY *.sh /opt/ctrl-exec-scripts/
RUN chmod 755 /opt/ctrl-exec-scripts /opt/ctrl-exec-scripts/*.sh \
 && useradd --system filesend && useradd --system filerecv
EOS
docker build -q -t "$P-node" "$CTX/node" >/dev/null || stop_test "the ctrl-exec image builds"
cp "$RJDIR"/run-jobs/{Dockerfile.run-jobs,run-jobs.sh,run-jobs-entrypoint.sh} "$RJDIR/ctrl-exec-cli" "$CTX/rj/"
docker build -q -t "$P-rj-plain" -f "$CTX/rj/Dockerfile.run-jobs" "$CTX/rj" >/dev/null; ok "the run-jobs image builds with only ctrl-exec-cli copied in" 0 $?
cp "$DIR/ce-file-transfer" "$CTX/rj/"
docker build -q -t "$P-rj" -f "$CTX/rj/Dockerfile.run-jobs" "$CTX/rj" >/dev/null || stop_test "the run-jobs image builds with ce-file-transfer"
tools() { docker run --rm "${LIMITS[@]}" --network none --name "$P-tools" --entrypoint sh "$1" -c 'for t in ctrl-exec-cli ce-file-transfer curl jq flock; do command -v $t; done | tr "\n" " "'; }
ok "without it, the image has curl and no ce-file-transfer" "/usr/local/bin/ctrl-exec-cli /usr/bin/curl /usr/bin/jq /usr/bin/flock " "$(tools "$P-rj-plain")"
ok "with it, the image has both" "/usr/local/bin/ctrl-exec-cli /usr/local/bin/ce-file-transfer /usr/bin/curl /usr/bin/jq /usr/bin/flock " "$(tools "$P-rj")"

# --- dispatcher and agents ----------------------------------------------------
docker network create "$NET" >/dev/null || stop_test "network"
docker run -d --init "${LIMITS[@]}" --network "$NET" --network-alias dispatcher --hostname dispatcher --name "$DISP" \
    "$P-node" sleep infinity >/dev/null || stop_test "the dispatcher container starts"
docker exec "$DISP" sh -c 'ced setup-ca && ced setup-ctrl-exec && printf "\napi_bind = 0.0.0.0\napi_auth_default = allow\n" >> /etc/ctrl-exec-dispatcher/ctrl-exec.conf' >/dev/null 2>&1
docker exec -d -e CTRL_EXEC_LOG=stderr "$DISP" setpriv --reuid=ctrl-exec --regid=ctrl-exec --init-groups sh -c 'exec ctrl-exec-api > /tmp/api.log 2>&1'
docker exec "$DISP" ced pairing-mode start --timeout 300 >/dev/null
agent() { # agent <container> <host name>
    docker run -d --init "${LIMITS[@]}" --cap-add SYS_ADMIN --security-opt apparmor=unconfined \
        --network "$NET" --network-alias "$2" --hostname "$2" --name "$1" \
        "$P-node" /opt/ctrl-exec-scripts/agent.sh >/dev/null || stop_test "agent $2 starts"
}
agent "$SEND" send-01
agent "$RECV" recv-01
for c in "$SEND" "$RECV"; do
    docker exec -i "$c" sh -c 'cat >> /etc/ctrl-exec-agent/agent.conf' <<'EOS'

[profile file-send]
run_as = filesend

[profile file-list]
run_as = filerecv

[profile receive]
run_as   = filerecv
writable = /srv/in
EOS
done
docker exec "$SEND" sh -c 'setfacl -m u:filesend:x /etc/ctrl-exec-agent; mkdir /srv/out; echo /srv/out > /etc/ctrl-exec-agent/agent-file-transfer.conf
    printf "%s\n" "agent-file-list = /opt/ctrl-exec-scripts/agent-file-list.sh profile=file-send" \
        "agent-file-transfer = /opt/ctrl-exec-scripts/slow-send.sh profile=file-send" >> /etc/ctrl-exec-agent/scripts.conf'
docker exec "$RECV" sh -c 'setfacl -m u:filerecv:x /etc/ctrl-exec-agent; mkdir /srv/in; chown filerecv /srv/in; echo /srv/in > /etc/ctrl-exec-agent/agent-file-transfer.conf
    printf "%s\n" "agent-file-list = /opt/ctrl-exec-scripts/agent-file-list.sh profile=file-list" \
        "agent-file-receive = /opt/ctrl-exec-scripts/agent-file-receive.sh profile=receive" >> /etc/ctrl-exec-agent/scripts.conf'
for _ in $(seq 1 60); do
    for id in $(docker exec "$DISP" ced list-requests 2>/dev/null | awk '/^[0-9a-f]{8,}/ { print $1 }'); do
        docker exec "$DISP" ced approve "$id" >/dev/null 2>&1
    done
    [[ "$(docker exec "$DISP" ced list-agents 2>/dev/null | grep -c '^\(send\|recv\)-01')" == 2 ]] && break
    sleep 1
done
for a in send-01 recv-01; do
    name="$(docker exec "$DISP" ced list-agents | awk -v a="$a" 'index($1, a) == 1 { print $1; exit }')"
    [[ -n "$name" ]] || stop_test "agent $a is paired"
    [[ "$name" == "$a" ]] || docker exec "$DISP" ced edit-agent "$name" --rename "$a" >/dev/null
done
# Restarted once, so that the profiles above are in force
docker restart -t 5 "$SEND" "$RECV" >/dev/null
sleep 5
ok "the run_as users can reach the map, and not read the agent's key" "yes no yes no" \
   "$(for x in "$SEND filesend" "$RECV filerecv"; do read -r c u <<< "$x"
      for f in agent-file-transfer.conf agent.key; do
          docker exec "$c" setpriv --reuid="$u" --regid="$u" --init-groups test -r "/etc/ctrl-exec-agent/$f" && echo yes || echo no
      done; done | tr '\n' ' ' | sed 's/ $//')"
ok "both agents answer" 2 "$(docker exec "$DISP" ced ping send-01 recv-01 2>&1 | grep -c '^\(send\|recv\)-01.*ok')"

# --- run-jobs -----------------------------------------------------------------
docker volume create "$P-scripts" >/dev/null; docker volume create "$P-state" >/dev/null
root() { docker run --rm -i "${LIMITS[@]}" --network none --user 0 --name "$P-vol" -v "$P-scripts:/s" -v "$P-state:/t" --entrypoint sh "$P-rj" -c "$1"; }
root 'cat > /s/a-collect.sh; chmod 755 /s/a-collect.sh; chown 10002:10002 /t' < "$DIR/run-jobs/collect-files.sh"
conf() { # conf <schedule>
    printf '%s\n' "schedule = $1" 'background = yes' 'from = send-01' 'from_dir = /srv/out' 'to = recv-01' \
        'to_dir = /srv/in' 'port = 9100' 'timeout = 900'
}
conf '* * * * *' | root 'cat > /s/a-collect.conf'
root 'printf "#!/bin/bash\ndate +%%s >> /var/lib/run-jobs/state/b-short.times\n" > /s/b-short.sh; chmod 755 /s/b-short.sh; echo "schedule = * * * * *" > /s/b-short.conf'

put() { # put <name> <content> [sha256 line]
    docker exec -i "$SEND" bash -c 'cd /srv/out && cat > "./$1" && { [ -n "$2" ] && echo "$2" || sha256sum < "./$1" | cut -d" " -f1; } > "./$1.sha256"' _ "$1" "${3:-}" <<< "$2"
}
pause() { docker exec "$SEND" sh -c "echo $1 > /srv/pause"; }
there() { docker exec "$RECV" test -e "/srv/in/$1" && echo there || echo absent; }
same() {
    local a b
    a="$(docker exec "$SEND" sha256sum "/srv/out/$1" | cut -c1-64)"; b="$(docker exec "$RECV" sha256sum "/srv/in/$1" 2>/dev/null | cut -c1-64)"
    [[ -n "$a" && "$a" == "$b" ]] && echo same || echo differs
}
left() { docker exec "$RECV" find /srv/in \( -name '*.part' -o -name '*.failed.*' \) | wc -l; }
st() { docker exec "$RJ" cat "/var/lib/run-jobs/state/$1" 2>/dev/null; }
last() { st a-collect.out | tail -1; }
await() { # await <seconds> <command...>: until it succeeds
    local n="$1"; shift
    while ! "$@" >/dev/null 2>&1; do (( n-- > 0 )) || return 1; sleep 1; done
}
running() { docker exec "$RJ" test -e /var/lib/run-jobs/state/a-collect.running; }
idle()    { ! running && docker exec "$RJ" test -e /var/lib/run-jobs/state/a-collect.state; }

put one.bin 'first file'; put 'two words.bin' 'second'; put "it's.bin" 'third'; put '-rf' 'fourth'; put '*' 'fifth'
put bad.bin 'damaged on the way' "$(printf '%064d' 1)"
docker exec "$SEND" sh -c 'echo "still being written" > /srv/out/unfinished.bin'

# Start well before a tick, so that the first one ends before the next
now="$(date +%s)"; (( now % 300 < 240 )) || sleep $(( 300 - now % 300 + 5 ))
docker run -d --init "${LIMITS[@]}" --read-only --tmpfs /tmp --tmpfs /run --cap-drop ALL \
    --security-opt no-new-privileges:true --network "$NET" --name "$RJ" \
    -e CTRL_EXEC_API_URL=http://dispatcher:7445 -e CTRL_EXEC_TOKEN=s3krit-token -e CTRL_EXEC_USERNAME=run-jobs \
    -v "$P-scripts:/etc/run-jobs/scripts:ro" -v "$P-state:/var/lib/run-jobs/state" "$P-rj" >/dev/null || stop_test "run-jobs starts"
await 120 idle || echo "  (the first collection did not end in 120 s)"
ok "tick 1: every ready file but the damaged one is sent" "complete: sent 5, skipped 0, failed 1, bytes 37" "$(last)"
n=0; for f in one.bin 'two words.bin' "it's.bin" '-rf' '*'; do [[ "$(same "$f")" == same ]] && n=$((n+1)); done
ok "tick 1: the five files are the sender's, byte for byte" 5 "$n"
ok "tick 1: a file without .sha256 is left alone" absent "$(there unfinished.bin)"
ok "tick 1: the mismatch is reported" yes "$(has "failed: 'bad.bin'" "$(st a-collect.out)")"
ok "tick 1: the mismatching file is absent under its final name, nothing is left of it" "absent 0" "$(there bad.bin) $(left)"
ok "tick 1: the run is recorded as failed" yes "$(has "exit_code=1" "$(st a-collect.state)")"
ok "received files belong to the receiver's run_as user" filerecv "$(docker exec "$RECV" stat -c %U /srv/in/one.bin)"

docker exec "$SEND" sh -c 'rm /srv/out/bad.bin*'
tick() { # one more tick by hand, a minute after the last
    local l; l="$(st .last-tick)"
    docker exec -e RUN_JOBS_NOW=$(( l + 60 )) "$RJ" run-jobs.sh
    await 120 idle
}
tick >/dev/null 2>&1
ok "a repeat sends nothing" "complete: sent 0, skipped 5, failed 0, bytes 0" "$(last)"
ok "a repeat is recorded as a success" yes "$(has "exit_code=0" "$(st a-collect.state)")"

# --- a long transfer over two real ticks --------------------------------------
docker exec "$DISP" ced edit-agent send-01 --read-timeout 900 >/dev/null 2>&1; ok "ced edit-agent --read-timeout" 0 $?
pause 330
put slow.bin 'takes its time'
b1=$(( ($(date +%s) / 300 + 1) * 300 )); b2=$(( b1 + 300 ))
late() { # seconds after a tick that the short job ran, or "never"
    local t; t="$(st b-short.times | awk -v b="$1" '$1 >= b && $1 < b + 60 { print $1 - b; exit }')"
    [[ -n "$t" ]] && (( t <= 10 )) && echo "on time" || echo "${t:-never}"
}
sleep $(( b1 + 20 - $(date +%s) ))
running && r=running || r=ended
ok "tick 2: the long transfer is in progress" running "$r"
ok "tick 2: the state says since when" yes "$(has "started=20" "$(st a-collect.running)")"
ok "tick 2: the short job ran on time" "on time" "$(late "$b1")"
sleep $(( b2 + 15 - $(date +%s) ))
running && r=running || r=ended
ok "tick 3: the long transfer is still in progress" running "$r"
ok "tick 3: the short job ran on time" "on time" "$(late "$b2")"
ok "tick 3: the collection is not started twice" yes "$(has "skipping: a-collect trigger=schedule (its previous run is still going, since 20" "$(docker logs "$RJ" 2>&1)")"
ok "while it is sent, the file is not under its final name" absent "$(there slow.bin)"
pause 0
await 120 idle
ok "the long transfer ends as it should" "complete: sent 1, skipped 5, failed 0, bytes 15 same" "$(last) $(same slow.bin)"

# --- by hand from here: the job itself, not on the schedule ---------------------
conf '0 0 1 1 *' | root 'cat > /s/a-collect.conf'
job() { OUT="$(docker exec "$RJ" bash /etc/run-jobs/scripts/a-collect.sh 2>&1)"; RC=$?; }

docker exec "$DISP" ced edit-agent send-01 --read-timeout 60 >/dev/null 2>&1
pause 75; put cut.bin 'longer than the limit'; job; pause 0
ok "a transfer longer than ctrl-exec's read_timeout fails, and says so" "1 yes" "$RC $(has "read timeout after 60s" "$OUT")"
sleep 20
ok "and leaves nothing at the receiver" "absent 0" "$(there cut.bin) $(left)"
job
ok "the next run sends it" "0 complete: sent 1, skipped 6, failed 0, bytes 22" "$RC $(echo "$OUT" | tail -1)"

docker exec "$RECV" sh -c 'echo "something else" > /srv/in/clash.bin'
put clash.bin 'the new one'; job
ok "same name, another size: an error, not overwritten" "1 yes something else" \
   "$RC $(has "'clash.bin' is already in /srv/in on recv-01 with another size" "$OUT") $(docker exec "$RECV" cat /srv/in/clash.bin)"
docker exec "$SEND" sh -c 'rm /srv/out/clash.bin*'

put $'caf\xc3\xa9.bin' 'an accent in its name'; job
ok "a name that is not ASCII (café.bin) is sent, with the same name (ctrl-exec 0.14.33 or later)" \
   "0 complete: sent 1, skipped 7, failed 0, bytes 22 same" "$RC $(echo "$OUT" | tail -1) $(same $'caf\xc3\xa9.bin')"
docker exec "$SEND" sh -c 'rm /srv/out/caf*'

docker exec "$RECV" sed -i 's/^agent-file-list/#&/' /etc/ctrl-exec-agent/scripts.conf
job
ok "an agent script that is not in scripts.conf is named" "1 yes" "$RC $(has "agent-file-list is missing on recv-01" "$OUT")"
docker exec "$RECV" sed -i 's/^#agent-file-list/agent-file-list/' /etc/ctrl-exec-agent/scripts.conf

# --- the run-jobs container is stopped during a transfer -------------------------
conf '* * * * *' | root 'cat > /s/a-collect.conf'
pause 30; put stopped.bin 'cut by a container stop'
l="$(st .last-tick)"
docker exec -e RUN_JOBS_NOW=$(( l + 60 )) "$RJ" run-jobs.sh >/dev/null 2>&1
sleep 5
docker stop -t 5 "$RJ" >/dev/null
sleep 35; pause 0
ok "run-jobs stopped during a transfer: the file is not under its final name" absent "$(there stopped.bin)"
docker start "$RJ" >/dev/null
sleep 5
ok "after the restart the cut run is logged" yes "$(has "interrupted: a-collect started=20" "$(docker logs "$RJ" 2>&1)")"
conf '0 0 1 1 *' | root 'cat > /s/a-collect.conf'
await 60 idle; job
ok "and the file is collected by a later run" same "$(same stopped.bin)"

ok "the token is in no output, state file or log" 0 \
   "$( { docker logs "$RJ" 2>&1; docker exec "$RJ" sh -c 'cat /var/lib/run-jobs/state/* /var/lib/run-jobs/state/.[a-z]*' 2>/dev/null; } | grep -c s3krit-token)"

echo
echo "Results: $PASS passed, $FAIL failed"
[[ "$FAIL" == 0 ]] && echo "VERDICT: PASS" || echo "VERDICT: FAIL"
[[ "$FAIL" == 0 ]]
