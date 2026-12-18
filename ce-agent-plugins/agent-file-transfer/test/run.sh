#!/bin/bash
# Test suite for agent-file-transfer. Run: bash test/run.sh
# Exercises the agent-file-receive.sh argument-validation contract, the
# schema<->argv flag consistency, a no-args usage smoke for the two
# coordinator CLIs, the detached receiver on loopback (returns at once, its
# listener is detached, --status reports pending / received / timedout), and
# end-to-end pushes through test/stub-api.py (a token-checking stand-in for
# the ctrl-exec API that runs the real receiver), and --raw (one file sent
# unchanged, checked against its .sha256 sidecar), and agent-file-list.sh (what
# it lists, its refusals, odd names), and a held transfer (--hold, --commit,
# --discard) with what ce-file-transfer --raw does with it, and the job
# run-jobs/collect-files.sh. Loopback ports only. collect-container.sh runs the
# job with real agents, in containers.
set -u
DIR="$(cd "$(dirname "$0")/.." && pwd)"
RECV="$DIR/agent-file-receive.sh"
SCHEMA="$DIR/agent-file-receive.sh.schema.json"
PASS=0; FAIL=0
ok(){ if [ "$2" = "$3" ]; then echo "  PASS  $1"; PASS=$((PASS+1)); else echo "  FAIL  $1 (want $2, got $3)"; FAIL=$((FAIL+1)); fi; }

echo "# Test report: agent-file-transfer (ce-agent-plugins)"
echo "Generated: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
echo

# --- agent-file-receive.sh: argument-validation contract (exit 2) ----------
"$RECV" </dev/null >/dev/null 2>&1;                              ok "no args -> exit 2 (--port required)"        2 $?
"$RECV" --port 9000 </dev/null >/dev/null 2>&1;                  ok "missing --output -> exit 2"                 2 $?
"$RECV" --port abc --output /tmp/x </dev/null >/dev/null 2>&1;   ok "non-numeric --port -> exit 2"               2 $?
"$RECV" --port 9000 --output /tmp/x --timeout abc </dev/null >/dev/null 2>&1; ok "non-numeric --timeout -> exit 2" 2 $?
"$RECV" --bogus </dev/null >/dev/null 2>&1;                      ok "unknown argument -> exit 2 (usage)"         2 $?
"$RECV" --status abcd1234 </dev/null >/dev/null 2>&1;            ok "--status without --output -> exit 2"        2 $?
"$RECV" --status NOT-HEX --output /tmp/x </dev/null >/dev/null 2>&1; ok "--status with a non-hex id -> exit 2"   2 $?
"$RECV" --status abcd1234 --output /nonexistent-dir/x </dev/null >/dev/null 2>&1; ok "--status unknown transfer -> exit 1" 1 $?

# --- schema <-> argv flag consistency --------------------------------------
if command -v python3 >/dev/null 2>&1; then
  drift="$(python3 - "$SCHEMA" "$RECV" <<'PY'
import json, re, sys
schema = json.load(open(sys.argv[1]))
props = set(schema["arguments"]["properties"])
flags = {a["arg"]: a.get("flag") for a in schema["argv"]}
src = open(sys.argv[2]).read()
case_flags = set(re.findall(r'^\s*(--[a-z0-9-]+)\)', src, re.M))
problems = []
for arg, flag in flags.items():
    if arg not in props:            problems.append(f"{arg}:not-in-properties")
    if flag and flag not in case_flags: problems.append(f"{flag}:not-parsed")
print(",".join(sorted(problems)))
PY
)"
  ok "every schema argv flag is declared and parsed" "" "$drift"
  dest="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("destructive"))' "$SCHEMA")"
  ok "schema marks the receiver destructive" "True" "$dest"
  rw="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["arguments"]["properties"].get("raw",{}).get("type"), [a.get("flag") for a in d["argv"] if a["arg"]=="raw"])' "$SCHEMA")"
  ok "receiver schema: raw is a boolean flag --raw" "boolean ['--raw']" "$rw"
else
  echo "  SKIP  python3 unavailable - schema consistency checks skipped"
fi

# === agent-file-list.sh: the files in one permitted directory (T-172) =======
# Needs only realpath, stat, find and (for the JSON checks) jq; no network.
LIST="$DIR/agent-file-list.sh"
LSCHEMA="$DIR/agent-file-list.sh.schema.json"
LW="$(mktemp -d)"
LD="$LW/out"
mkdir -p "$LD/sub" "$LW/empty" "$LW/other" "$LW/out2" "$LW/locked"
printf '%s\n%s\n%s\n%s\n' "$LD" "$LW/empty" "$LW/locked" "$LW/onefile" > "$LW/map"; chmod 644 "$LW/map"
printf 'one\n' > "$LW/onefile"
lst(){ AGENT_FILE_TRANSFER_MAP="${LMAP:-$LW/map}" AGENT_FILE_TRANSFER_ALLOW_NONROOT="${LNR-1}" "$LIST" "$@" </dev/null 2>"$LW/err"; }
ready(){ printf '%s' "$2" > "$LD/$1"; printf 'x\n' > "$LD/$1.sha256"; }   # ready <name> <content>
names(){ cut -f3- ; }

lst >/dev/null;                       ok "list: no args -> exit 2" 2 $?
lst --dir >/dev/null;                 ok "list: --dir without a value -> exit 2" 2 $?
lst --dir "$LD" --bogus >/dev/null;   ok "list: unknown argument -> exit 2" 2 $?
out="$(lst --dir "$LW/empty")"; rc=$?
ok "list: an empty directory -> exit 0" 0 "$rc"
ok "list: an empty directory -> no output" "" "$out"
ok "list: an empty directory with --json -> an empty list" '{"files":[]}' "$(lst --dir "$LW/empty" --json)"

ready b.bin 12345
ready a.bin 123
printf 'no sidecar' > "$LD/plain.bin"
: > "$LD/zero.bin"; printf 'x\n' > "$LD/zero.bin.sha256"
printf 'x' > "$LD/lonely.sha256"
ln -s "$LD/a.bin" "$LD/link.bin"; printf 'x\n' > "$LD/link.bin.sha256"
printf 'linked sidecar' > "$LD/ls.bin"; ln -s "$LD/a.bin.sha256" "$LD/ls.bin.sha256"
printf 'dir sidecar' > "$LD/ds.bin"; mkdir "$LD/ds.bin.sha256"
printf 'below' > "$LD/sub/deep.bin"; printf 'x\n' > "$LD/sub/deep.bin.sha256"
printf 'part' > "$LD/.agent-file-receive.0011223344556677.part"; printf 'x\n' > "$LD/.agent-file-receive.0011223344556677.part.sha256"
mkfifo "$LD/fifo.bin"; printf 'x\n' > "$LD/fifo.bin.sha256"
touch -d '@1700000000' "$LD/a.bin"
out="$(lst --dir "$LD")"; rc=$?
ok "list: ready files -> exit 0" 0 "$rc"
ok "list: only files with a regular .sha256 beside them, in name order" "a.bin b.bin" "$(echo "$out" | names | tr '\n' ' ' | sed 's/ $//')"
ok "list: a line is size, mtime and name" "$(printf '3\t1700000000\ta.bin')" "$(echo "$out" | head -1)"
out="$(lst --dir "$LD" --all)"; rc=$?
ok "list --all: exit 0" 0 "$rc"
ok "list --all: every regular file, no link, no directory, no receiver's own file" \
   "a.bin a.bin.sha256 b.bin b.bin.sha256 ds.bin fifo.bin.sha256 link.bin.sha256 lonely.sha256 ls.bin plain.bin zero.bin zero.bin.sha256" \
   "$(echo "$out" | names | tr '\n' ' ' | sed 's/ $//')"
# never opens a file: one that cannot be read is listed all the same
chmod 000 "$LD/a.bin"
ok "list: an unreadable file is listed (its contents are never opened)" a.bin "$(lst --dir "$LD" | names | head -1)"
chmod 644 "$LD/a.bin"

# hostile names travel as they are, and JSON is escaped
for n in 'two words' "it's" 'q"uo\te' '-rf' '*' '@' '$(id)' '[x]' ' lead' $'caf\xc3\xa9'; do ready "$n" hello; done
if command -v jq >/dev/null 2>&1; then
  out="$(lst --dir "$LD" --json)"; rc=$?
  ok "list --json: odd names -> exit 0" 0 "$rc"
  ok "list --json: valid JSON with every name exact" \
     "$(printf '%s\n' ' lead' '$(id)' '*' '-rf' '@' '[x]' a.bin b.bin $'caf\xc3\xa9' "it's" 'q"uo\te' 'two words')" \
     "$(echo "$out" | jq -r '.files[].name' 2>/dev/null)"
  ok "list --json: name, size and mtime only" "mtime,name,size" "$(echo "$out" | jq -r '.files[0] | keys | join(",")' 2>/dev/null)"
  ok "list --json: size and mtime are numbers" "3 1700000000" "$(echo "$out" | jq -r '.files[] | select(.name == "a.bin") | "\(.size) \(.mtime)"' 2>/dev/null)"
else
  echo "  SKIP  jq unavailable - JSON checks of agent-file-list skipped"
fi
ok "list: text output keeps the names exact" "$(printf '5\t')" "$(lst --dir "$LD" | grep -F 'two words' | cut -f1)$(printf '\t')"

# a name that cannot be carried is left out and reported; the rest is listed
before="$(lst --dir "$LD" | wc -l)"
ready $'new\nline' hello
out="$(lst --dir "$LD" --json)"; rc=$?
ok "list: a name with a control character -> exit 3" 3 "$rc"
grep -q "left out (it holds a control character)" "$LW/err" && r=named || r="$(cat "$LW/err")"
ok "list: the control character is reported on stderr" named "$r"
ok "list: the report is one line" 1 "$(wc -l < "$LW/err")"
ok "list: the other names are still listed" "$before" "$(echo "$out" | grep -c '"name":')"
rm -f "$LD/"$'new\nline' "$LD/"$'new\nline.sha256'
ready $'bad\xff' hello
lst --dir "$LD" >/dev/null; ok "list: a name that is not UTF-8 -> exit 3" 3 $?
grep -q "not valid UTF-8" "$LW/err" && r=named || r="$(cat "$LW/err")"
ok "list: the name that is not UTF-8 is reported" named "$r"
rm -f "$LD/"$'bad\xff' "$LD/"$'bad\xff.sha256'

# refusals: the same map rules as the sender
lrefuse(){ # <label> <dir>
  out="$(lst --dir "$2")"; rc=$?
  ok "list: $1 -> exit 1" 1 "$rc"
  grep -q '^Error: path not permitted$' "$LW/err" && r=named || r="$(cat "$LW/err")"
  ok "list: $1 -> path not permitted" named "$r"
  ok "list: $1 -> nothing listed" "" "$out"
}
ln -s "$LW/other" "$LD/dir-out"
lrefuse "a directory outside the map"          "$LW/other"
lrefuse "the parent of a mapped directory"     "$LW"
lrefuse "a .. escape"                          "$LD/../other"
lrefuse "a sibling that shares the prefix"     "$LW/out2"
lrefuse "a link pointing out of the map"       "$LD/dir-out"
lrefuse "a relative path"                      "out"
lrefuse "a directory that does not exist"      "$LD/missing"
lst --dir "$LW/onefile" >/dev/null; ok "list: a mapped file is not a directory -> exit 1" 1 $?
lst --dir "$LD/sub" >/dev/null;     ok "list: a directory below a map entry -> exit 0" 0 $?
LMAP="$LW/none" lst --dir "$LD" >/dev/null;         ok "list: no map -> exit 1" 1 $?
chmod 666 "$LW/map"; lst --dir "$LD" >/dev/null;    ok "list: a map others may write -> exit 1" 1 $?
chmod 644 "$LW/map"
[ "$(id -u)" = 0 ] || { LNR='' lst --dir "$LD" >/dev/null; ok "list: a map not owned by root -> exit 1" 1 $?; }
printf '/\n' > "$LW/map-root"; chmod 644 "$LW/map-root"
LMAP="$LW/map-root" lst --dir "$LD" >/dev/null;     ok "list: a map entry of '/' -> exit 1" 1 $?
if [ "$(id -u)" != 0 ]; then
  chmod 311 "$LW/locked"
  out="$(lst --dir "$LW/locked")"; rc=$?
  ok "list: a directory that cannot be read -> exit 1, not an empty list" 1 "$rc"
  chmod 755 "$LW/locked"
  mkdir "$LW/shut"; cp "$LW/map" "$LW/shut/map"; chmod 600 "$LW/shut"
  LMAP="$LW/shut/map" lst --dir "$LD" >/dev/null; rc=$?; out="$(cat "$LW/err")"
  ok "list: a map its user cannot reach -> exit 1, and says so" "1 said" \
     "$rc $([[ "$out" == *"or user $(id -un) cannot reach it"* ]] && echo said || echo "$out")"
  chmod 755 "$LW/shut"
fi
# the map rules are one text in both scripts
rules(){ sed -n '/^check_map() {/,/^}/p; /^is_protected() {/,/^}/p; /^permitted() {/,/^}/p; /^PROTECTED=/p; /^MAP=/p' "$1"; }
ok "list: the map rules are the sender's, word for word" "$(rules "$DIR/agent-file-transfer.sh")" "$(rules "$LIST" 2>/dev/null)"
ok "list: the rules compared are not empty" ge30 "$([ "$(rules "$LIST" 2>/dev/null | wc -l)" -ge 30 ] && echo ge30 || echo less)"
if command -v python3 >/dev/null 2>&1; then
  ls_schema="$(python3 - "$LSCHEMA" "$LIST" <<'PY'
import json, re, sys
d = json.load(open(sys.argv[1]))
src = open(sys.argv[2]).read()
parsed = set(re.findall(r'^\s*(--[a-z0-9-]+)\)', src, re.M))
declared = {a["flag"] for a in d["argv"]}
props = set(d["arguments"]["properties"])
print(d["read_only"], d["destructive"], sorted(declared ^ parsed), sorted(props ^ {a["arg"] for a in d["argv"]}), d["arguments"]["required"])
PY
)"
  ok "list schema: read_only, and its flags are the ones parsed" "True False [] [] ['dir']" "$ls_schema"
fi
rm -rf "$LW"

# --- coordinator CLIs: no-args usage smoke ---------------------------------
for c in ce-file-transfer ce-push-blob; do
  "$DIR/$c" </dev/null >/dev/null 2>&1; ok "$c no args -> nonzero (usage)" nonzero "$([ $? -ne 0 ] && echo nonzero || echo zero)"
done


# --- helpers for the live tests ---------------------------------------------
have_all=1
for c in python3 curl jq openssl ss setsid tar sha256sum; do
  command -v "$c" >/dev/null 2>&1 || { have_all=0; echo "  SKIP  $c unavailable - live receiver and push tests skipped"; break; }
done

now_ms(){ echo $(( $(date +%s%N) / 1000000 )); }
freeport(){ python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])'; }
# status_of <id> <output>: print the --status stdout
status_of(){ "$RECV" --status "$1" --output "$2" 2>/dev/null; }
# await_state <id> <output> <seconds>: poll until the status is not pending
await_state(){
  local end=$(( $(now_ms) + $3 * 1000 )) o
  while :; do
    o="$(status_of "$1" "$2")"
    [ "$o" != "pending" ] && { echo "$o"; return; }
    [ "$(now_ms)" -gt "$end" ] && { echo "$o"; return; }
    sleep 0.1
  done
}
field(){ sed -n "s/^$1://p" | head -1; }

if [ "$have_all" = 1 ]; then
  W="$(mktemp -d)"
  trap 'kill "${STUB:-}" 2>/dev/null; pkill -u "$(id -u)" -f "openssl s_server .*-accept ($PORTS)" 2>/dev/null; rm -rf "$W"' EXIT
  PORTS=0
  mkdir "$W/payload"; echo "hello $$" > "$W/payload/f.txt"
  tar -czf "$W/a.tar.gz" -C "$W/payload" f.txt
  ASIZE="$(stat -c %s "$W/a.tar.gz")"; ASHA="$(sha256sum "$W/a.tar.gz" | cut -d' ' -f1)"

  # --- receiver: returns at once, listener detached -------------------------
  P="$(freeport)"; PORTS="$P"; O="$W/r1/in.tar.gz"
  t0="$(now_ms)"
  out="$(timeout 30 "$RECV" --port "$P" --output "$O" --timeout 60 </dev/null 2>"$W/r1.err")"; rc=$?
  t1="$(now_ms)"
  ok "receiver exits 0 once the listener is up" 0 "$rc"
  # the substitution above only returns when no process holds its stdout, so
  # a listener that kept the fds would have run it for the whole --timeout
  [ $(( t1 - t0 )) -lt 10000 ] && r=fast || r="slow ($(( t1 - t0 )) ms)"
  ok "receiver returns at once, not after --timeout" fast "$r"
  FP="$(echo "$out" | field fingerprint)"; ID="$(echo "$out" | field id)"
  case "$FP" in [0-9A-F]*) [ "${#FP}" = 64 ] && r=ok || r=bad;; *) r=bad;; esac
  ok "stdout carries a 64-hex fingerprint:" ok "$r"
  case "$ID" in *[!0-9a-f]*|"") r=bad;; *) r=ok;; esac
  ok "stdout carries a hex id:" ok "$r"
  SPID="$(pgrep -f "^openssl s_server .*-accept $P " | head -1)"
  [ -n "$SPID" ] && r=running || r=gone
  ok "listener still running after the receiver exited" running "$r"
  bad=''
  for fd in 1 2; do
    l="$(readlink "/proc/$SPID/fd/$fd" 2>/dev/null)"
    case "$l" in pipe:*|socket:*) bad="$bad fd$fd=$l";; esac
  done
  ok "listener holds no pipe on stdout/stderr" "" "$bad"
  [ "$(ps -o sid= -p "$SPID" | tr -d ' ')" != "$(ps -o sid= -p $$ | tr -d ' ')" ] && r=own || r=same
  ok "listener runs in its own session" own "$r"
  CERTDIR="$(tr '\0' ' ' < "/proc/$SPID/cmdline" | sed -n 's/.*-cert \(.*\)\/recv\.crt.*/\1/p')"
  [ -f "$CERTDIR/recv.key" ] && r=present || r=missing
  ok "throwaway cert exists while listening" present "$r"
  ok "--status reports pending before the transfer" pending "$(status_of "$ID" "$O")"
  ok "a fingerprint probe does not end the transfer" pending \
     "$(timeout 10 openssl s_client -connect "127.0.0.1:$P" -no_ign_eof </dev/null >/dev/null 2>&1; await_state "$ID" "$O" 0)"
  openssl s_client -connect "127.0.0.1:$P" -quiet -no_ign_eof -nocommands < "$W/a.tar.gz" >/dev/null 2>&1
  st="$(await_state "$ID" "$O" 20)"
  ok "--status reports received:<bytes> after the transfer" "received:$ASIZE" "$(echo "$st" | head -1)"
  ok "--status reports the sha256" "$ASHA" "$(echo "$st" | field sha256)"
  cmp -s "$W/a.tar.gz" "$O" && r=same || r=differs
  ok "received file is identical to the sent file" same "$r"
  [ -d "$CERTDIR" ] && r=left || r=removed
  ok "listener removed its throwaway cert" removed "$r"
  kill -0 "$SPID" 2>/dev/null && r=running || r=exited
  ok "listener exits after the transfer" exited "$r"
  ls "$W"/r1/in.tar.gz.failed.* >/dev/null 2>&1 && r=present || r=none
  ok "no .failed file after a good transfer" none "$r"

  # --- receiver: timeout -----------------------------------------------------
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/r2/in.tar.gz"
  out="$(timeout 30 "$RECV" --port "$P" --output "$O" --timeout 2 </dev/null 2>/dev/null)"
  ID="$(echo "$out" | field id)"
  st="$(await_state "$ID" "$O" 30)"
  case "$st" in timedout:*) r=timedout;; *) r="$st";; esac
  ok "--status reports timedout when no sender connects" timedout "$r"
  "$RECV" --status "$ID" --output "$O" >/dev/null 2>&1; ok "--status exits 1 for timedout" 1 $?
  ls "$W"/r2/in.tar.gz* >/dev/null 2>&1 && r=left || r=none
  ok "timed-out listener leaves no output or .failed file" none "$r"

  # --- receiver: a bad archive is reported failed ---------------------------
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/r3/in.tar.gz"
  out="$(timeout 30 "$RECV" --port "$P" --output "$O" --timeout 60 </dev/null 2>/dev/null)"
  ID="$(echo "$out" | field id)"
  echo "not an archive" | openssl s_client -connect "127.0.0.1:$P" -quiet -no_ign_eof -nocommands >/dev/null 2>&1
  st="$(await_state "$ID" "$O" 20)"
  case "$st" in failed:*) r=failed;; *) r="$st";; esac
  ok "--status reports failed for a non-archive" failed "$r"
  ls "$W"/r3/in.tar.gz.failed.* >/dev/null 2>&1 && r=kept || r=missing
  ok "failed transfer keeps its data as .failed.<epoch>" kept "$r"

  # --- receiver: unwritable output directory fails clearly ------------------
  mkdir "$W/ro"; chmod 555 "$W/ro"
  if [ "$(id -u)" != 0 ]; then
    P="$(freeport)"
    "$RECV" --port "$P" --output "$W/ro/in.tar.gz" </dev/null >/dev/null 2>"$W/ro.err"; rc=$?
    ok "unwritable output directory -> exit 1" 1 "$rc"
    grep -q 'writable' "$W/ro.err" && r=named || r=silent
    ok "the error names the writable requirement" named "$r"
  fi

  # --- end to end through the stub API (token-checking) ---------------------
  start_stub(){ # mode
    : > "$W/log"; rm -f "$W/port"
    python3 "$DIR/test/stub-api.py" sekrit "$W/port" "$W/log" "$RECV" "$1" & STUB=$!
    for _ in $(seq 1 100); do [ -s "$W/port" ] && break; sleep 0.1; done
    API="http://127.0.0.1:$(cat "$W/port" 2>/dev/null)"
  }
  # start_sock_stub <addr>: the same stub on a unix socket (addr "-": send none)
  start_sock_stub(){
    : > "$W/log"; rm -f "$W/port" "$W/api.sock"
    if [ "$1" = "-" ]; then unset STUB_ADDR; else export STUB_ADDR="$1"; fi
    STUB_SOCKET="$W/api.sock" python3 "$DIR/test/stub-api.py" sekrit "$W/port" "$W/log" "$RECV" sync & STUB=$!
    unset STUB_ADDR
    for _ in $(seq 1 100); do [ -s "$W/port" ] && break; sleep 0.1; done
  }
  stop_stub(){ kill "$STUB" 2>/dev/null; wait "$STUB" 2>/dev/null; }

  for mode in sync async; do
    start_stub "$mode"
    P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/e2e-$mode/pushed.tar.gz"
    out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-push-blob" \
        --host 127.0.0.1 --file "$W/a.tar.gz" --output "$O" --port "$P" --timeout 60 2>&1)"; rc=$?
    ok "ce-push-blob completes against the stub API ($mode)" 0 "$rc"
    case "$out" in *"Recvd:   $ASIZE bytes"*) r=confirmed;; *) r="unconfirmed: $out";; esac
    ok "ce-push-blob confirms receipt through --status ($mode)" confirmed "$r"
    cmp -s "$W/a.tar.gz" "$O" && r=same || r=differs
    ok "pushed file arrives intact ($mode)" same "$r"
    grep -q '"--status"' "$W/log" && r=called || r=never
    ok "confirmation goes through the --status run call ($mode)" called "$r"
    bare="$(grep -c 'auth=\[\]' "$W/log" || true)"
    ok "ce-push-blob sends no tokenless status poll ($mode)" 0 "$bare"
    if [ "$mode" = async ]; then
      grep -q 'auth=\[Bearer sekrit\]' "$W/log" && r=bearer || r=none
      ok "async status polls carry the Bearer token" bearer "$r"
    fi

    : > "$W/log"
    P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/e2e-$mode/xfer.tar.gz"
    out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-file-transfer" \
        --from sender --to 127.0.0.1 --path /p --output "$O" --port "$P" --timeout 60 2>&1)"; rc=$?
    ok "ce-file-transfer completes against the stub API ($mode)" 0 "$rc"
    case "$out" in *"Transfer complete"*"Recvd:   $ASIZE bytes"*|*"Transfer complete"*"Recvd:   "[0-9]*" bytes"*) r=complete;; *) r="stalled: $out";; esac
    ok "ce-file-transfer confirms receipt through --status ($mode)" complete "$r"
    grep -q '"--status"' "$W/log" && r=called || r=never
    ok "ce-file-transfer confirms through the --status run call ($mode)" called "$r"
    bare="$(grep -c 'auth=\[\]' "$W/log" || true)"
    ok "ce-file-transfer sends no tokenless status poll ($mode)" 0 "$bare"
    stop_stub
  done

  # --- where the stream goes: --address > run result addr > --host ----------
  # The host name below never resolves; only an address can reach the receiver.
  NOHOST=agent-01.invalid
  push_via(){ # <label> <stub addr or -> <host> [extra ce-push-blob args]
    local label="$1" saddr="$2" host="$3"; shift 3
    if [ "$saddr" = "-" ]; then unset STUB_ADDR; else export STUB_ADDR="$saddr"; fi
    start_stub sync
    unset STUB_ADDR
    P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/addr-$label/p.tar.gz"
    out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-push-blob" \
        --host "$host" --file "$W/a.tar.gz" --output "$O" --port "$P" --timeout 60 "$@" 2>&1)"; rc=$?
    stop_stub
  }
  push_via addr 127.0.0.1 "$NOHOST"
  ok "push streams to the run result's addr, not the unresolvable --host" 0 "$rc"
  case "$out" in *"Sending $W/a.tar.gz to 127.0.0.1:$P"*) r=shown;; *) r="missing: $out";; esac
  ok "the Sending line shows the address used" shown "$r"
  cmp -s "$W/a.tar.gz" "$O" && r=same || r=differs
  ok "file pushed via addr arrives intact" same "$r"

  push_via none - 127.0.0.1
  ok "no addr in the run result (older dispatcher): falls back to --host" 0 "$rc"
  case "$out" in *"Sending $W/a.tar.gz to 127.0.0.1:$P"*) r=shown;; *) r="missing: $out";; esac
  ok "the fallback Sending line shows --host" shown "$r"

  push_via override 192.0.2.1 "$NOHOST" --address 127.0.0.1
  ok "--address overrides the run result's addr" 0 "$rc"
  case "$out" in *"to 127.0.0.1:$P"*) r=shown;; *) r="missing: $out";; esac
  ok "the Sending line shows the --address value" shown "$r"

  # IPv6 literal: bracketed for openssl; the connect itself is attempted only
  # where the loopback has ::1 (the Sending line proves the bracketing).
  push_via v6 ::1 "$NOHOST"
  case "$out" in *"to [::1]:$P"*) r=bracketed;; *) r="missing: $out";; esac
  ok "an IPv6 addr is bracketed for the stream" bracketed "$r"

  # --- the API over a unix socket (--socket / CTRL_EXEC_API_SOCKET) ---------
  start_sock_stub 127.0.0.1
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/sock/p1.tar.gz"
  out="$(CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-push-blob" --socket "$W/api.sock" \
      --host "$NOHOST" --file "$W/a.tar.gz" --output "$O" --port "$P" --timeout 60 2>&1)"; rc=$?
  ok "ce-push-blob --socket completes end to end" 0 "$rc"
  case "$out" in *"Recvd:   $ASIZE bytes"*) r=confirmed;; *) r="unconfirmed: $out";; esac
  ok "ce-push-blob --socket confirms receipt" confirmed "$r"
  cmp -s "$W/a.tar.gz" "$O" && r=same || r=differs
  ok "file pushed over the socket arrives intact" same "$r"

  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/sock/p2.tar.gz"
  CTRL_EXEC_API_SOCKET="$W/api.sock" CTRL_EXEC_API_URL=http://127.0.0.1:1 CTRL_EXEC_TOKEN=sekrit \
      timeout 60 "$DIR/ce-push-blob" --host "$NOHOST" --file "$W/a.tar.gz" --output "$O" --port "$P" >/dev/null 2>&1
  ok "CTRL_EXEC_API_SOCKET is honoured (and beats CTRL_EXEC_API_URL)" 0 $?

  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/sock/p3.tar.gz"
  CTRL_EXEC_API_URL=http://127.0.0.1:1 CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-push-blob" \
      --socket "$W/api.sock" --host "$NOHOST" --file "$W/a.tar.gz" --output "$O" --port "$P" >/dev/null 2>&1
  ok "--socket beats CTRL_EXEC_API_URL" 0 $?

  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/sock/x1.tar.gz"
  out="$(CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-file-transfer" --socket "$W/api.sock" \
      --from sender --to 127.0.0.1 --path /p --output "$O" --port "$P" --timeout 60 2>&1)"; rc=$?
  ok "ce-file-transfer --socket completes end to end" 0 "$rc"
  case "$out" in *"Transfer complete"*"Recvd:   "[0-9]*" bytes"*) r=complete;; *) r="stalled: $out";; esac
  ok "ce-file-transfer --socket confirms receipt" complete "$r"

  for c in ce-push-blob ce-file-transfer; do
    if [ "$c" = ce-push-blob ]; then req=(--host h --file "$W/a.tar.gz"); else req=(--from a --to b --path /p); fi
    out="$("$DIR/$c" "${req[@]}" --output /o --port 9 --api-url http://127.0.0.1:1 --socket "$W/api.sock" 2>&1)"; rc=$?
    ok "$c --api-url with --socket is refused (exit 2)" 2 "$rc"
    case "$out" in *"--api-url and --socket are mutually exclusive"*) r=named;; *) r="$out";; esac
    ok "$c names the conflict" named "$r"
  done
  stop_stub

  # wrong token: refused at /run, no listener left behind
  start_stub sync
  P="$(freeport)"; PORTS="$PORTS|$P"
  CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=wrong timeout 30 "$DIR/ce-push-blob" \
      --host 127.0.0.1 --file "$W/a.tar.gz" --output "$W/bad/x.tar.gz" --port "$P" >/dev/null 2>&1
  ok "ce-push-blob with a wrong token fails" nonzero "$([ $? -ne 0 ] && echo nonzero || echo zero)"
  stop_stub

  # --- --script <entry>: the receiver's scripts.conf entry (all runs) --------
  # default: the three runs (start, status, final check) name agent-file-receive
  start_stub sync
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/script/d.tar.gz"
  CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-push-blob" \
      --host 127.0.0.1 --file "$W/a.tar.gz" --output "$O" --port "$P" --timeout 60 >/dev/null 2>&1; rc=$?
  ok "ce-push-blob default entry: completes" 0 "$rc"
  ok "default entry: the start run names agent-file-receive" 1 "$(grep -c 'run script=agent-file-receive args=\["--port"' "$W/log" || true)"
  ok "default entry: the status runs name agent-file-receive" ge1 "$([ "$(grep -c 'run script=agent-file-receive args=\["--status"' "$W/log" || true)" -ge 2 ] && echo ge1 || echo less)"
  ok "default entry: no other entry is named" 0 "$(grep -c 'run script=' "$W/log" | awk -v t="$(grep -c 'run script=agent-file-receive' "$W/log")" '{print $1-t}')"
  stop_stub

  # --script x-y: the same three runs name x-y, and none names the default
  export STUB_RECV_NAME=agent-file-receive-boomlab
  start_stub sync
  unset STUB_RECV_NAME
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/script/b.tar.gz"
  out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-push-blob" \
      --host 127.0.0.1 --file "$W/a.tar.gz" --output "$O" --port "$P" --timeout 60 \
      --script agent-file-receive-boomlab 2>&1)"; rc=$?
  ok "--script: push to a second entry completes" 0 "$rc"
  cmp -s "$W/a.tar.gz" "$O" && r=same || r=differs
  ok "--script: the file arrives intact" same "$r"
  ok "--script: the start run names the entry" 1 "$(grep -c 'run script=agent-file-receive-boomlab args=\["--port"' "$W/log" || true)"
  ok "--script: the status runs name the entry" ge1 "$([ "$(grep -c 'run script=agent-file-receive-boomlab args=\["--status"' "$W/log" || true)" -ge 2 ] && echo ge1 || echo less)"
  ok "--script: no run names the default entry" 0 "$(grep -c 'run script=agent-file-receive args=' "$W/log" || true)"
  case "$out" in *"Dispatching agent-file-receive-boomlab to"*) r=named;; *) r="missing: $out";; esac
  ok "--script: the progress line names the entry" named "$r"
  stop_stub

  # a bad name is refused (exit 2, one error line) before any run
  start_stub sync
  for bad in "a b" "a/b" "../x" "" 'a;b' 'a
b'; do
    P="$(freeport)"; PORTS="$PORTS|$P"
    out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 30 "$DIR/ce-push-blob" \
        --host 127.0.0.1 --file "$W/a.tar.gz" --output "$W/script/bad.tar.gz" --port "$P" \
        --script "$bad" 2>&1)"; rc=$?
    ok "--script '${bad//$'\n'/\\n}' is refused (exit 2)" 2 "$rc"
    case "$out" in *"--script must be a scripts.conf entry name"*) r=named;; *) r="$out";; esac
    ok "--script '${bad//$'\n'/\\n}': the error names the rule" named "$r"
    ok "--script '${bad//$'\n'/\\n}': one error line" 1 "$(printf '%s\n' "$out" | wc -l)"
  done
  ok "refused names: no run reached the API" 0 "$(grep -c 'run script=' "$W/log" || true)"
  stop_stub
  "$DIR/ce-push-blob" --help 2>&1 | grep -q -- '--script <entry>'
  ok "usage text lists --script" 0 $?

  # === the agent-side sender (agent-file-transfer.sh) =======================
  SEND="$DIR/agent-file-transfer.sh"
  SSCHEMA="$DIR/agent-file-transfer.sh.schema.json"
  mkdir -p "$W/s/tree/sub" "$W/s/other" "$W/s/tree2"
  head -c 200000 /dev/urandom > "$W/s/tree/sub/big.bin"
  echo "inside $$" > "$W/s/tree/a.txt"
  echo "secret $$" > "$W/s/other/secret.txt"
  echo "sibling" > "$W/s/tree2/x.txt"
  ln -s "$W/s/other/secret.txt" "$W/s/tree/link-out"
  ln -s "$W/s/other" "$W/s/tree/dir-out"
  printf '# permitted roots\n\n%s\n' "$W/s/tree" > "$W/s/map"
  chmod 644 "$W/s/map"
  export AGENT_FILE_TRANSFER_MAP="$W/s/map" AGENT_FILE_TRANSFER_ALLOW_NONROOT=1

  # --- argument contract ---
  "$SEND" </dev/null >/dev/null 2>&1;                                              ok "sender: no args -> exit 2" 2 $?
  "$SEND" --path /x --dest 127.0.0.1:9 </dev/null >/dev/null 2>&1;                 ok "sender: missing --cert-fingerprint -> exit 2" 2 $?
  "$SEND" --path /x --dest 127.0.0.1:9 --cert-fingerprint abc </dev/null >/dev/null 2>&1; ok "sender: short fingerprint -> exit 2" 2 $?
  "$SEND" --path /x --dest nocolon --cert-fingerprint "$(printf 'A%.0s' $(seq 64))" </dev/null >/dev/null 2>&1; ok "sender: --dest without a port -> exit 2" 2 $?
  "$SEND" --path /x --dest -evil:9 --cert-fingerprint "$(printf 'A%.0s' $(seq 64))" </dev/null >/dev/null 2>&1; ok "sender: --dest host starting with '-' -> exit 2" 2 $?
  "$SEND" --bogus </dev/null >/dev/null 2>&1;                                      ok "sender: unknown argument -> exit 2" 2 $?
  "$RECV" --port 9 --output /tmp/x --bind "bad host" </dev/null >/dev/null 2>&1;   ok "receiver: --bind with a bad value -> exit 2" 2 $?

  # --- a receiver of our own that records every byte it is sent ---
  # (a self-made cert and s_server writing what it receives to a file: the
  # proof that a refusal or a mismatch sends nothing)
  openssl req -x509 -newkey rsa:2048 -keyout "$W/rec.key" -out "$W/rec.crt" -days 1 -nodes -subj "/CN=t" 2>/dev/null
  RFP="$(openssl x509 -fingerprint -sha256 -noout -in "$W/rec.crt" | sed 's/.*Fingerprint=//' | tr -d ':')"
  WRONG="$(printf 'AB%.0s' $(seq 32))"
  RP="$(freeport)"
  mkfifo "$W/rec.in"; exec 7<>"$W/rec.in"
  openssl s_server -cert "$W/rec.crt" -key "$W/rec.key" -accept "127.0.0.1:$RP" -quiet <&7 >"$W/rec.got" 2>/dev/null & RPID=$!
  trap 'kill "${STUB:-}" "${RPID:-}" 2>/dev/null; pkill -u "$(id -u)" -f "openssl s_server .*-accept ($PORTS)" 2>/dev/null; rm -rf "$W"' EXIT
  for _ in $(seq 1 50); do ss -tlnH "sport = :$RP" | grep -q . && break; sleep 0.1; done
  got(){ stat -c %s "$W/rec.got"; }

  "$SEND" --path "$W/s/tree" --dest "127.0.0.1:$RP" --cert-fingerprint "$WRONG" </dev/null >/dev/null 2>"$W/err"; rc=$?
  ok "sender: fingerprint mismatch -> exit 1" 1 "$rc"
  grep -q "mismatch - nothing sent" "$W/err" && r=named || r=silent
  ok "sender: the mismatch is named" named "$r"
  sleep 0.5
  ok "sender: a mismatch sends no byte to the receiver" 0 "$(got)"

  # refusals: no byte reaches the receiver, whatever the path
  refuse(){ # <label> <path> [map]
    "$SEND" --path "$2" --dest "127.0.0.1:$RP" --cert-fingerprint "$RFP" </dev/null >/dev/null 2>"$W/err"; rc=$?
    ok "sender: $1 -> exit 1" 1 "$rc"
    grep -q "not permitted" "$W/err" && r=named || r="$(cat "$W/err")"
    ok "sender: $1 is named as not permitted" named "$r"
  }
  refuse "a path outside the map"                 "$W/s/other"
  refuse "a file outside the map"                 "$W/s/other/secret.txt"
  refuse "a .. escape from a permitted root"      "$W/s/tree/../other"
  refuse "a sibling that shares the root's prefix" "$W/s/tree2"
  refuse "a symlink inside the root pointing out" "$W/s/tree/link-out"
  refuse "a symlinked directory pointing out"     "$W/s/tree/dir-out/secret.txt"
  refuse "a relative path"                        "s/tree"
  refuse "a path that does not exist"             "$W/s/tree/missing"
  sleep 0.5
  ok "sender: refusals sent no byte" 0 "$(got)"

  # a map that cannot be trusted refuses every call
  chmod 666 "$W/s/map"
  "$SEND" --path "$W/s/tree" --dest "127.0.0.1:$RP" --cert-fingerprint "$RFP" </dev/null >/dev/null 2>"$W/err"; rc=$?
  ok "sender: a group/world-writable map -> exit 1" 1 "$rc"
  grep -q "writable" "$W/err" && r=named || r=silent
  ok "sender: names the writable map" named "$r"
  chmod 644 "$W/s/map"
  AGENT_FILE_TRANSFER_ALLOW_NONROOT= "$SEND" --path "$W/s/tree" --dest "127.0.0.1:$RP" --cert-fingerprint "$RFP" </dev/null >/dev/null 2>"$W/err"; rc=$?
  ok "sender: a map not owned by root -> exit 1" 1 "$rc"
  AGENT_FILE_TRANSFER_MAP="$W/s/none" "$SEND" --path "$W/s/tree" --dest "127.0.0.1:$RP" --cert-fingerprint "$RFP" </dev/null >/dev/null 2>&1; rc=$?
  ok "sender: no map -> exit 1" 1 "$rc"
  printf '/\n' > "$W/s/map-root"; chmod 644 "$W/s/map-root"
  AGENT_FILE_TRANSFER_MAP="$W/s/map-root" "$SEND" --path "$W/s/tree" --dest "127.0.0.1:$RP" --cert-fingerprint "$RFP" </dev/null >/dev/null 2>&1; rc=$?
  ok "sender: a map entry of '/' -> exit 1" 1 "$rc"
  printf '/etc/ctrl-exec-agent\n' > "$W/s/map-prot"; chmod 644 "$W/s/map-prot"
  AGENT_FILE_TRANSFER_MAP="$W/s/map-prot" "$SEND" --path /etc/ctrl-exec-agent --dest "127.0.0.1:$RP" --cert-fingerprint "$RFP" </dev/null >/dev/null 2>&1; rc=$?
  ok "sender: the agent's own config directory is never sent" 1 "$rc"
  sleep 0.3
  ok "sender: bad maps sent no byte" 0 "$(got)"

  # a permitted path with the right fingerprint arrives intact
  out="$("$SEND" --path "$W/s/tree" --dest "127.0.0.1:$RP" --cert-fingerprint "$RFP" </dev/null 2>"$W/err")"; rc=$?
  ok "sender: a permitted directory is sent (exit 0)" 0 "$rc"
  sleep 0.5
  GSZ="$(echo "$out" | field size)"; GSHA="$(echo "$out" | field sha256)"
  ok "sender: size:<bytes> matches what the receiver got" "$(got)" "$GSZ"
  ok "sender: sha256 matches what the receiver got" "$(sha256sum "$W/rec.got" | cut -d' ' -f1)" "$GSHA"
  tar -tzf "$W/rec.got" > "$W/rec.list" 2>/dev/null; ok "sender: the stream is a gzip tar archive" 0 $?
  grep -q '^tree/a.txt$' "$W/rec.list" && grep -q '^tree/sub/big.bin$' "$W/rec.list" && r=whole || r=partial
  ok "sender: the archive holds the directory (named from its base)" whole "$r"
  mkdir "$W/x1"; tar -xzf "$W/rec.got" -C "$W/x1"
  [ -L "$W/x1/tree/link-out" ] && [ ! -e "$W/x1/tree/other" ] && ! grep -rq "secret $$" "$W/x1" && r=link-kept || r=followed
  ok "sender: a link inside a permitted tree is archived as a link, not followed" link-kept "$r"
  kill "$RPID" 2>/dev/null

  # a single permitted file
  printf '%s\n%s\n' "$W/s/tree" "$W/s/other/secret.txt" > "$W/s/map"
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/f1/in.tar.gz"
  out="$(timeout 30 "$RECV" --port "$P" --output "$O" --timeout 30 </dev/null)"
  FP1="$(echo "$out" | field fingerprint)"; ID1="$(echo "$out" | field id)"
  "$SEND" --path "$W/s/other/secret.txt" --dest "127.0.0.1:$P" --cert-fingerprint "$FP1" </dev/null >/dev/null 2>&1
  ok "sender: a file listed in the map is sent" 0 $?
  st="$(await_state "$ID1" "$O" 20)"
  case "$st" in received:*) r=received;; *) r="$st";; esac
  ok "sender -> real receiver: --status reports received" received "$r"
  printf '%s\n' "$W/s/tree" > "$W/s/map"

  # === --raw: one regular file sent unchanged, checked against its sidecar (T-168)
  R="$W/s/tree/out"; mkdir -p "$R/dir"
  head -c 200000 /dev/urandom > "$R/dump.bin"
  RSHA="$(sha256sum "$R/dump.bin" | cut -d' ' -f1)"
  ( cd "$R" && sha256sum dump.bin > dump.bin.sha256 )
  cp "$R/dump.bin" "$R/star.bin"; printf '%s *star.bin\n' "$RSHA" > "$R/star.bin.sha256"
  cp "$R/dump.bin" "$R/bare.bin"; printf '%s\n' "$RSHA" | tr 'a-f' 'A-F' > "$R/bare.bin.sha256"
  cp "$R/dump.bin" "$R/path.bin"; printf '%s  /elsewhere/out/path.bin\n' "$RSHA" > "$R/path.bin.sha256"
  cp "$R/dump.bin" "$R/none.bin"
  head -c 1000 /dev/urandom > "$R/bad.bin"; printf '%s  bad.bin\n' "$RSHA" > "$R/bad.bin.sha256"
  cp "$R/dump.bin" "$R/hex.bin"; printf 'not-a-sha256  hex.bin\n' > "$R/hex.bin.sha256"
  cp "$R/dump.bin" "$R/other.bin"; printf '%s  dump.bin\n' "$RSHA" > "$R/other.bin.sha256"
  cp "$R/dump.bin" "$R/big.bin"; { printf '%s  big.bin\n' "$RSHA"; head -c 5000 /dev/zero | tr '\0' '#'; } > "$R/big.bin.sha256"
  cp "$R/dump.bin" "$R/two.bin"; printf '%s  two.bin\n%s  two.bin\n' "$RSHA" "$RSHA" > "$R/two.bin.sha256"
  cp "$R/dump.bin" "$R/lnk.bin"; printf '%s  lnk.bin\n' "$RSHA" > "$W/s/other/lnk.sha256"
  ln -s "$W/s/other/lnk.sha256" "$R/lnk.bin.sha256"
  cp "$R/dump.bin" "$R/sdir.bin"; mkdir "$R/sdir.bin.sha256"
  ln -s "$R/dump.bin" "$R/link.bin"
  : > "$R/empty.bin"
  printf 'plain\n' > "$W/s/other/out.bin"

  # raw_send <label> <path> [sender]: a real receiver with --raw, then the
  # sender with --raw; sets rc, out (sender stdout), err, RID, RO (output)
  RN=0
  raw_send(){
    RN=$((RN+1)); P="$(freeport)"; PORTS="$PORTS|$P"; RO="$W/raw/$RN/got.bin"
    local o; o="$(timeout 30 "$RECV" --port "$P" --output "$RO" --timeout 30 --raw </dev/null 2>/dev/null)"
    local fp; fp="$(echo "$o" | field fingerprint)"; RID="$(echo "$o" | field id)"
    out="$(timeout 60 "${3:-$SEND}" --path "$2" --dest "127.0.0.1:$P" --cert-fingerprint "${fp:-$WRONG}" --raw </dev/null 2>"$W/err")"; rc=$?
    err="$(cat "$W/err")"
  }
  raw_stop(){ [ -z "${RID:-}" ] || "$RECV" --stop "$RID" --output "$RO" >/dev/null 2>&1; }

  raw_send ok "$R/dump.bin"
  ok "raw: a regular file is sent (exit 0)" 0 "$rc"
  st="$(await_state "$RID" "$RO" 20)"
  ok "raw: the receiver reports the file's size" "received:200000" "$(echo "$st" | head -1)"
  ok "raw: the receiver reports the file's sha256" "$RSHA" "$(echo "$st" | field sha256)"
  cmp -s "$R/dump.bin" "$RO" && r=same || r=differs
  ok "raw: the bytes that land are the file's, unwrapped" same "$r"
  ok "raw: size:<bytes> is the file's size" 200000 "$(echo "$out" | field size)"
  ok "raw: sha256:<hex> is the file's sha256" "$RSHA" "$(echo "$out" | field sha256)"
  ok "raw: a matching sha256sum sidecar -> sidecar:ok" ok "$(echo "$out" | field sidecar)"

  for c in star bare path; do
    raw_send "$c" "$R/$c.bin"
    ok "raw: sidecar form '$c' is accepted (exit 0)" 0 "$rc"
    ok "raw: sidecar form '$c' -> sidecar:ok" ok "$(echo "$out" | field sidecar)"
    await_state "$RID" "$RO" 20 >/dev/null
  done

  raw_send none "$R/none.bin"
  ok "raw: no sidecar -> exit 0" 0 "$rc"
  ok "raw: no sidecar -> sidecar:absent" absent "$(echo "$out" | field sidecar)"
  await_state "$RID" "$RO" 20 >/dev/null

  raw_send mismatch "$R/bad.bin"
  ok "raw: a sidecar that does not match -> exit 1" 1 "$rc"
  ok "raw: a sidecar that does not match -> sidecar:mismatch" mismatch "$(echo "$out" | field sidecar)"
  case "$err" in *"does not match its sidecar"*) r=named;; *) r="$err";; esac
  ok "raw: the mismatch is named" named "$r"
  await_state "$RID" "$RO" 20 >/dev/null

  # invalid sidecars: refused before the connection, so nothing is sent
  for c in hex other big two lnk sdir; do
    raw_send "$c" "$R/$c.bin"
    ok "raw: invalid sidecar '$c' -> exit 1" 1 "$rc"
    ok "raw: invalid sidecar '$c' -> sidecar:invalid" invalid "$(echo "$out" | field sidecar)"
    ok "raw: invalid sidecar '$c' -> nothing sent" pending "$(status_of "$RID" "$RO")"
    raw_stop
  done
  [ "$(cat "$W/s/other/lnk.sha256")" = "$RSHA  lnk.bin" ] && r=untouched || r=changed
  ok "raw: the target of a linked sidecar is left alone" untouched "$r"

  # a sidecar the map does not permit (the map lists the file alone) is invalid
  printf '%s\n' "$R/dump.bin" > "$W/s/map-one"; chmod 644 "$W/s/map-one"
  AGENT_FILE_TRANSFER_MAP="$W/s/map-one" raw_send maponly "$R/dump.bin"
  ok "raw: a sidecar outside the map -> sidecar:invalid" invalid "$(echo "$out" | field sidecar)"
  raw_stop

  # refusals with --raw: nothing sent
  for c in "a symlink:$R/link.bin:symbolic link" "a directory:$R/dir:not a regular file" \
           "an empty file:$R/empty.bin:empty" "a path outside the map:$W/s/other/out.bin:not permitted" \
           "a symlink pointing out of the map:$W/s/tree/link-out:not permitted"; do
    lbl="${c%%:*}"; rest="${c#*:}"; pth="${rest%%:*}"; why="${rest#*:}"
    raw_send "$lbl" "$pth"
    ok "raw: $lbl -> exit 1" 1 "$rc"
    case "$err" in *"$why"*) r=named;; *) r="$err";; esac
    ok "raw: $lbl is refused as '$why'" named "$r"
    ok "raw: $lbl -> nothing sent" pending "$(status_of "$RID" "$RO")"
    raw_stop
  done

  # the receiver with --raw takes data that is no archive; without it, refuses it
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/raw/plain/got.bin"
  out="$(timeout 30 "$RECV" --port "$P" --output "$O" --timeout 30 --raw </dev/null 2>/dev/null)"
  ID="$(echo "$out" | field id)"
  echo "not an archive" | openssl s_client -connect "127.0.0.1:$P" -quiet -no_ign_eof -nocommands >/dev/null 2>&1
  st="$(await_state "$ID" "$O" 20)"
  ok "receiver --raw: data that is no archive is received" "received:15" "$(echo "$st" | head -1)"

  # without --raw a single file still goes as a gzip tar archive
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/raw/tar/got.tar.gz"
  o="$(timeout 30 "$RECV" --port "$P" --output "$O" --timeout 30 </dev/null 2>/dev/null)"
  ID="$(echo "$o" | field id)"
  out="$("$SEND" --path "$R/dump.bin" --dest "127.0.0.1:$P" --cert-fingerprint "$(echo "$o" | field fingerprint)" </dev/null 2>/dev/null)"
  await_state "$ID" "$O" 20 >/dev/null
  [ "$(tar -tzf "$O" 2>/dev/null)" = dump.bin ] && r=archive || r=other
  ok "no --raw: a single file is still sent as a one-member gzip tar" archive "$r"
  case "$out" in *sidecar:*) r=reported;; *) r=none;; esac
  ok "no --raw: the sender prints no sidecar line" none "$r"

  # --- schema sidecar of the sender ---
  if command -v python3 >/dev/null 2>&1; then
    drift="$(python3 - "$SSCHEMA" "$SEND" <<'PY'
import json, re, sys
schema = json.load(open(sys.argv[1]))
props = set(schema["arguments"]["properties"])
flags = {a["arg"]: a.get("flag") for a in schema["argv"]}
src = open(sys.argv[2]).read()
case_flags = set(re.findall(r'^\s*(--[a-z0-9-]+)\)', src, re.M))
problems = []
for arg, flag in flags.items():
    if arg not in props:                problems.append(arg + ":not-in-properties")
    if flag and flag not in case_flags: problems.append(flag + ":not-parsed")
for r in schema["arguments"].get("required", []):
    if r not in flags: problems.append(r + ":required-but-unmapped")
print(",".join(sorted(problems)))
PY
)"
    ok "sender schema: every argv flag is declared and parsed" "" "$drift"
    ro="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d.get("read_only"), d.get("destructive"))' "$SSCHEMA")"
    ok "sender schema: read_only, not destructive" "True False" "$ro"
    rw="$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(d["arguments"]["properties"].get("raw",{}).get("type"), [a.get("flag") for a in d["argv"] if a["arg"]=="raw"])' "$SSCHEMA")"
    ok "sender schema: raw is a boolean flag --raw" "boolean ['--raw']" "$rw"
  fi

  # === ce-collect-blob and the real sender through the stub API ============
  "$DIR/ce-collect-blob" </dev/null >/dev/null 2>&1; ok "ce-collect-blob no args -> nonzero (usage)" nonzero "$([ $? -ne 0 ] && echo nonzero || echo zero)"
  "$DIR/ce-collect-blob" --host a --path /p --output /o --port 9 </dev/null >/dev/null 2>&1; ok "ce-collect-blob without --address -> exit 2" 2 $?
  start_real(){ # mode: the stub runs the real sender
    export STUB_SENDER="$SEND"
    if [ "${1:-}" = sock ]; then start_sock_stub -; else start_stub "$1"; fi
    unset STUB_SENDER
  }
  for mode in sync async; do
    start_real "$mode"
    P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/c-$mode/got.tar.gz"
    out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-collect-blob" \
        --host agent-01 --path "$W/s/tree" --output "$O" --address 127.0.0.1 --port "$P" --timeout 60 2>&1)"; rc=$?
    ok "ce-collect-blob completes against the stub API ($mode)" 0 "$rc"
    case "$out" in *"Collect complete"*"Size:    "[0-9]*" bytes"*) r=complete;; *) r="stalled: $out";; esac
    ok "ce-collect-blob reports the verified size ($mode)" complete "$r"
    tar -tzf "$O" 2>/dev/null | grep -q '^tree/sub/big.bin$' && r=arrived || r=missing
    ok "the collected archive holds the agent's directory ($mode)" arrived "$r"
    ls -A "$W/c-$mode" | grep -q 'agent-file-receive' && r=left || r=tidy
    ok "ce-collect-blob leaves no status file behind ($mode)" tidy "$r"
    grep -q '"--cert-fingerprint"' "$W/log" && r=sent || r=missing
    ok "the agent is given the local receiver's fingerprint ($mode)" sent "$r"
    ss -tlnH "sport = :$P" | grep -q . && r=open || r=closed
    ok "the local listener is closed after the transfer ($mode)" closed "$r"

    # agent -> agent through ce-file-transfer, with the real sender
    : > "$W/log"
    P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/c-$mode/a2a.tar.gz"
    out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-file-transfer" \
        --from agent-01 --to 127.0.0.1 --path "$W/s/tree" --output "$O" --port "$P" --timeout 60 2>&1)"; rc=$?
    ok "ce-file-transfer with the real sender completes ($mode)" 0 "$rc"
    case "$out" in *"Transfer complete"*"Recvd:   "[0-9]*" bytes"*) r=complete;; *) r="stalled: $out";; esac
    ok "ce-file-transfer confirms the real sender's transfer ($mode)" complete "$r"
    tar -tzf "$O" 2>/dev/null | grep -q '^tree/a.txt$' && r=arrived || r=missing
    ok "agent-to-agent archive holds the directory ($mode)" arrived "$r"

    # a refused path: the sender fails, the local listener is stopped, nothing is left
    P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/c-$mode/refused.tar.gz"
    out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-collect-blob" \
        --host agent-01 --path "$W/s/other" --output "$O" --address 127.0.0.1 --port "$P" --timeout 60 2>&1)"; rc=$?
    ok "ce-collect-blob of a path the map refuses fails ($mode)" 1 "$rc"
    case "$out" in *"not permitted"*) r=named;; *) r="$out";; esac
    ok "the refusal reaches the caller ($mode)" named "$r"
    sleep 1
    ss -tlnH "sport = :$P" | grep -q . && r=open || r=closed
    ok "the local listener is stopped after a failed collect ($mode)" closed "$r"
    [ -e "$O" ] && r=left || r=none
    ok "a failed collect leaves no output file ($mode)" none "$r"
    stop_stub
  done

  # === --raw through the coordinators (T-168) ================================
  start_real sync
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/craw/dump.bin"
  out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-collect-blob" --raw \
      --host agent-01 --path "$R/dump.bin" --output "$O" --address 127.0.0.1 --port "$P" --timeout 60 2>&1)"; rc=$?
  ok "ce-collect-blob --raw completes" 0 "$rc"
  cmp -s "$R/dump.bin" "$O" && r=same || r=differs
  ok "ce-collect-blob --raw: the landed file is the agent's file, byte for byte" same "$r"
  case "$out" in *"SHA-256: $RSHA"*) r=verified;; *) r="$out";; esac
  ok "ce-collect-blob --raw: reports the file's sha256" verified "$r"
  case "$out" in *"Sidecar: ok"*) r=ok;; *) r="$out";; esac
  ok "ce-collect-blob --raw: reports the sidecar result" ok "$r"
  grep -q '"--raw"' "$W/log" && r=passed || r=missing
  ok "ce-collect-blob --raw: the agent is asked for --raw" passed "$r"
  ls -A "$W/craw" | grep -q 'agent-file-receive' && r=left || r=tidy
  ok "ce-collect-blob --raw: no status file left behind" tidy "$r"

  : > "$W/log"
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/craw/bad.bin"
  out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-collect-blob" --raw \
      --host agent-01 --path "$R/bad.bin" --output "$O" --address 127.0.0.1 --port "$P" --timeout 60 2>&1)"; rc=$?
  ok "ce-collect-blob --raw: a sidecar mismatch fails (exit 1)" 1 "$rc"
  case "$out" in *"sidecar check (sidecar: mismatch)"*) r=named;; *) r="$out";; esac
  ok "ce-collect-blob --raw: the mismatch is named" named "$r"
  [ -e "$O" ] && r=left || r=none
  ok "ce-collect-blob --raw: no file is left at --output after a mismatch" none "$r"
  ls "$O".failed.* >/dev/null 2>&1 && r=kept || r=missing
  ok "ce-collect-blob --raw: the landed file is kept as .failed.<epoch>" kept "$r"
  sleep 1
  ss -tlnH "sport = :$P" | grep -q . && r=open || r=closed
  ok "ce-collect-blob --raw: the listener is closed after a mismatch" closed "$r"

  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/craw/hex.bin"
  out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-collect-blob" --raw \
      --host agent-01 --path "$R/hex.bin" --output "$O" --address 127.0.0.1 --port "$P" --timeout 60 2>&1)"; rc=$?
  ok "ce-collect-blob --raw: an invalid sidecar fails (exit 1)" 1 "$rc"
  case "$out" in *"sidecar: invalid"*) r=named;; *) r="$out";; esac
  ok "ce-collect-blob --raw: the invalid sidecar is named" named "$r"
  sleep 1
  ls "$O"* >/dev/null 2>&1 && r=left || r=none
  ok "ce-collect-blob --raw: an invalid sidecar leaves no file" none "$r"

  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/craw/dir.bin"
  out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-collect-blob" --raw \
      --host agent-01 --path "$R/dir" --output "$O" --address 127.0.0.1 --port "$P" --timeout 60 2>&1)"; rc=$?
  ok "ce-collect-blob --raw of a directory fails (exit 1)" 1 "$rc"
  case "$out" in *"not a regular file"*) r=named;; *) r="$out";; esac
  ok "ce-collect-blob --raw of a directory: the refusal reaches the caller" named "$r"

  # agent -> agent with --raw
  : > "$W/log"
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/craw/a2a.bin"
  out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-file-transfer" --raw \
      --from agent-01 --to 127.0.0.1 --path "$R/dump.bin" --output "$O" --port "$P" --timeout 60 2>&1)"; rc=$?
  ok "ce-file-transfer --raw completes" 0 "$rc"
  cmp -s "$R/dump.bin" "$O" && r=same || r=differs
  ok "ce-file-transfer --raw: the file arrives unchanged" same "$r"
  case "$out" in *"Sidecar: ok"*) r=ok;; *) r="$out";; esac
  ok "ce-file-transfer --raw: reports the sidecar result" ok "$r"
  [ "$(grep -c '"--raw"' "$W/log")" -ge 2 ] && r=both || r=missing
  ok "ce-file-transfer --raw: both sides are asked for --raw" both "$r"
  grep 'run script=agent-file-transfer ' "$W/log" | grep -q '"--timeout", "60"' && r=passed || r=missing
  ok "ce-file-transfer --raw: the sender is given --timeout" passed "$r"
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/craw/a2a-bad.bin"
  out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-file-transfer" --raw \
      --from agent-01 --to 127.0.0.1 --path "$R/bad.bin" --output "$O" --port "$P" --timeout 60 2>&1)"; rc=$?
  ok "ce-file-transfer --raw: a sidecar mismatch fails (exit 1)" 1 "$rc"
  case "$out" in *"sidecar check (sidecar: mismatch)"*) r=named;; *) r="$out";; esac
  ok "ce-file-transfer --raw: the mismatch is named" named "$r"

  # without --raw the coordinators ask for no raw mode
  : > "$W/log"
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/craw/plain.tar.gz"
  CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-collect-blob" \
      --host agent-01 --path "$R/dump.bin" --output "$O" --address 127.0.0.1 --port "$P" --timeout 60 >/dev/null 2>&1
  ok "no --raw: ce-collect-blob of one file completes" 0 $?
  [ "$(tar -tzf "$O" 2>/dev/null)" = dump.bin ] && r=archive || r=other
  ok "no --raw: ce-collect-blob of one file lands a gzip tar" archive "$r"
  grep -q '"--raw"' "$W/log" && r=asked || r=none
  ok "no --raw: no run is asked for --raw" none "$r"
  stop_stub

  # === --hold, --commit, --discard on the receiver (T-172) ===================
  # hold_start <dir> <name> <timeout>: a held --raw receive; sets HP, HO, HID, HPART
  hold_start(){
    HP="$(freeport)"; PORTS="$PORTS|$HP"; HO="$W/hold/$1/$2"; mkdir -p "$W/hold/$1"
    HID="$(timeout 30 "$RECV" --port "$HP" --output "$HO" --timeout "$3" --raw --hold </dev/null 2>"$W/hold.err" | field id)"
    HPART="$W/hold/$1/.agent-file-receive.$HID.part"
  }
  hold_send(){ openssl s_client -connect "127.0.0.1:$HP" -quiet -no_ign_eof -nocommands < "$1" >/dev/null 2>&1; }
  rr(){ "$RECV" "$@" --output "$HO" </dev/null 2>"$W/hold.err"; }
  has(){ [ -e "$1" ] || [ -L "$1" ] && echo there || echo absent; }
  listening(){ ss -tlnH "sport = :$1" | grep -q . && echo open || echo closed; }
  NOSHA="$(printf '%064d' 0)"

  hold_start ok "new file.bin" 60
  ok "hold: the receive starts" 16 "${#HID}"
  ok "hold: pending reads as before" pending "$(rr --status "$HID")"
  rr --commit "$HID" --sha256 "$RSHA" >/dev/null; ok "hold: a commit before anything is received -> exit 1" 1 $?
  hold_send "$R/dump.bin"
  st="$(await_state "$HID" "$HO" 20)"
  ok "hold: --status reports received and the sha256 as before" "received:200000 sha256:$RSHA" "$(echo "$st" | tr '\n' ' ' | sed 's/ $//')"
  ok "hold: the output path is not touched" absent "$(has "$HO")"
  cmp -s "$R/dump.bin" "$HPART" && r=same || r=differs
  ok "hold: the data is in the part file beside it" same "$r"
  rr --commit "$HID" --sha256 "$NOSHA" >/dev/null; ok "commit: a wrong sha256 -> exit 1" 1 $?
  ok "commit: a wrong sha256 puts nothing in place" "absent there" "$(has "$HO") $(has "$HPART")"
  rr --commit "$HID" >/dev/null;                       ok "commit: without --sha256 -> exit 2" 2 $?
  rr --commit ../x --sha256 "$RSHA" >/dev/null;        ok "commit: an id that is not hex -> exit 2" 2 $?
  rr --commit 0123456789abcdef --sha256 "$RSHA" >/dev/null; ok "commit: an unknown id -> exit 1" 1 $?
  "$RECV" --commit "$HID" --sha256 "$RSHA" --output "$W/hold/ok/other.bin" >/dev/null 2>&1; ok "commit: another --output than the receive call's -> exit 1" 1 $?
  ok "commit: another --output gets no file" absent "$(has "$W/hold/ok/other.bin")"
  ok "commit: prints committed:<id>" "committed:$HID" "$(rr --commit "$HID" --sha256 "$RSHA")"
  cmp -s "$R/dump.bin" "$HO" && r=same || r=differs
  ok "commit: the file is under its final name, and the part is gone" "same absent" "$r $(has "$HPART")"
  ok "commit: twice prints the same" "committed:$HID" "$(rr --commit "$HID" --sha256 "$RSHA")"
  rr --commit "$HID" --sha256 "$RSHA" >/dev/null;      ok "commit: twice exits 0" 0 $?
  ok "commit: --status still reports received" "received:200000" "$(rr --status "$HID" | head -1)"
  rr --discard "$HID" >/dev/null; ok "discard: after a commit -> exit 1" 1 $?
  cmp -s "$R/dump.bin" "$HO" && r=same || r=gone
  ok "discard: after a commit the file stays" same "$r"
  # a commit that renamed and did not live to record it
  sed -i 's/^state=.*/state=committing/' "$W/hold/ok/.agent-file-receive.$HID.status"
  rr --discard "$HID" >/dev/null; ok "discard: after a half-recorded commit -> exit 1" 1 $?
  ok "commit: completes a half-recorded commit" "committed:$HID" "$(rr --commit "$HID" --sha256 "$RSHA")"

  for n in '-dash' "it's" 'q"uo\te' '*' '$(id)' 'ends=' '  lead'; do
    hold_start names "$n" 60; hold_send "$R/dump.bin"; await_state "$HID" "$HO" 20 >/dev/null
    r="$(rr --commit "$HID" --sha256 "$RSHA")"
    cmp -s "$R/dump.bin" "$HO" && r="$r same"
    ok "commit: an output named [$n]" "committed:$HID same" "$r"
  done
  for n in '' . .. .agent-file-receive.0011223344556677.status $'a\nb'; do
    "$RECV" --port 9 --output "$W/hold/ok/$n" --raw --hold </dev/null >/dev/null 2>&1; rc=$?
    ok "hold: an output named [$(printf %q "$n")] -> exit 2" 2 "$rc"
  done

  # an existing file: replaced on commit, untouched by a discard
  printf 'old contents' > "$W/hold/ok/have.bin"
  hold_start ok have.bin 60; hold_send "$R/dump.bin"; await_state "$HID" "$HO" 20 >/dev/null
  ok "hold: an existing output is untouched while the data is held" "old contents" "$(cat "$HO" | tr -d '\0')"
  ok "discard: prints discarded:<id>" "discarded:$HID" "$(rr --discard "$HID")"
  ok "discard: the part is gone and the existing file is as it was" "absent old contents" "$(has "$HPART") $(cat "$HO" | tr -d '\0')"
  ok "discard: twice prints the same" "discarded:$HID" "$(rr --discard "$HID")"
  rr --commit "$HID" --sha256 "$RSHA" >/dev/null; ok "commit: after a discard -> exit 1" 1 $?
  hold_start ok have.bin 60; hold_send "$R/dump.bin"; await_state "$HID" "$HO" 20 >/dev/null
  rr --commit "$HID" --sha256 "$RSHA" >/dev/null
  cmp -s "$R/dump.bin" "$HO" && r=same || r=differs
  ok "commit: an existing file is replaced" same "$r"

  # discard while listening, and while the received file is being hashed
  hold_start open x.bin 60
  ok "discard: the listener is open first" open "$(listening "$HP")"
  ok "discard: while listening" "discarded:$HID" "$(rr --discard "$HID")"
  ok "discard: while listening closes the port and leaves no part" "closed absent" "$(listening "$HP") $(has "$HPART")"
  rr --status "$HID" >/dev/null; ok "discard: --status then fails" 1 $?
  mkdir -p "$W/slowhash"; printf '#!/bin/sh\nexec sleep 25\n' > "$W/slowhash/sha256sum"; chmod +x "$W/slowhash/sha256sum"
  OP="$PATH"; PATH="$W/slowhash:$PATH"; hold_start hash x.bin 60; PATH="$OP"
  hold_send "$R/dump.bin"; sleep 2
  t0=$SECONDS; r="$(rr --discard "$HID")"; [ $((SECONDS - t0)) -lt 5 ] && r="$r quick"
  ok "discard: while the file is being hashed ends it at once" "discarded:$HID quick" "$r"
  ok "discard: while the file is being hashed leaves no part" absent "$(has "$HPART")"

  # every failure removes the part: timeout, stop, a dead listener
  printf 'old contents' > "$W/hold/open/keep.bin"
  hold_start open keep.bin 3
  ( printf 'half a file'; sleep 8 ) | openssl s_client -connect "127.0.0.1:$HP" -quiet -no_ign_eof -nocommands >/dev/null 2>&1 &
  HALF=$!
  sleep 1; ok "hold: half received data is in the part" "half a file" "$(cat "$HPART" 2>/dev/null)"
  case "$(await_state "$HID" "$HO" 15)" in timedout:*) r=timedout;; *) r=other;; esac
  ok "hold: a timeout is reported as before" timedout "$r"
  ok "hold: a timeout removes the part" absent "$(has "$HPART")"
  kill "$HALF" 2>/dev/null; wait "$HALF" 2>/dev/null
  hold_start open keep.bin 60; rr --stop "$HID" >/dev/null
  ok "hold: --stop removes the part" absent "$(has "$HPART")"
  hold_start open keep.bin 60
  LP="$(cat "$W/hold/open/.agent-file-receive.$HID.pid")"; kill -9 "$LP"; sleep 1
  ok "hold: a dead listener is reported as before" "failed:listener died (status left pending)" "$(rr --status "$HID")"
  ok "hold: a dead listener's part is removed, its port closed" "absent closed" "$(has "$HPART") $(listening "$HP")"
  ls "$W"/hold/*/*.failed.* >/dev/null 2>&1 && r=left || r=none
  ok "hold: no .failed file after any failure" none "$r"
  ok "hold: the existing file is untouched by every failure" "old contents" "$(cat "$W/hold/open/keep.bin")"
  "$RECV" --discard "$RID" --output "$RO" >/dev/null 2>&1; ok "discard: a transfer that was not held -> exit 1" 1 $?

  # parts whose caller vanished
  hold_start old live.bin 60; LIVE="$HID"; LIVEP="$HPART"; LIVEO="$HO"
  OLD="$W/hold/old/.agent-file-receive"
  : > "$OLD.1111111111111111.part"; : > "$OLD.2222222222222222.part"; : > "$OLD.nothex.part"
  touch -d '3 days ago' "$OLD.1111111111111111.part" "$OLD.nothex.part" "$OLD.$LIVE".*
  hold_start old next.bin 60; rr --discard "$HID" >/dev/null
  ok "old parts: a day-old part with no listener is removed by a later receive" absent "$(has "$OLD.1111111111111111.part")"
  ok "old parts: a recent part and a foreign name are kept" "there there" "$(has "$OLD.2222222222222222.part") $(has "$OLD.nothex.part")"
  ok "old parts: a live listener's part is kept, however old" there "$(has "$LIVEP")"
  ok "old parts: and so are its records" pending "$("$RECV" --status "$LIVE" --output "$LIVEO" 2>/dev/null)"
  "$RECV" --discard "$LIVE" --output "$LIVEO" >/dev/null 2>&1

  # === ce-file-transfer --raw: nothing under the final name unless it is good
  # xfer <path> <output> [timeout]: sets rc, out; P is the port
  xfer(){
    : > "$W/log"; P="$(freeport)"; PORTS="$PORTS|$P"; O="$2"
    out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 100 "$DIR/ce-file-transfer" --raw \
        --from agent-01 --to 127.0.0.1 --path "$1" --output "$O" --port "$P" --timeout "${3:-60}" 2>&1)"; rc=$?
  }
  parts(){ ls -A "$(dirname "$O")" | grep -c '\.part$\|\.failed\.'; }
  said(){ case "$out" in *"$1"*) echo said;; *) echo "$out";; esac; }
  mkdir -p "$W/xf"
  start_real sync
  printf 'old contents' > "$W/xf/have.bin"
  xfer "$R/dump.bin" "$W/xf/have.bin"
  cmp -s "$R/dump.bin" "$O" && r=same || r=differs
  ok "raw transfer: held, committed, and replaces an existing file" "0 same 0" "$rc $r $(parts)"
  grep -q '"--hold"' "$W/log" && grep -q '"--commit"' "$W/log" && r=both || r=missing
  ok "raw transfer: the receiver is asked to hold, then to commit" both "$r"
  printf 'old contents' > "$W/xf/bad.bin"
  xfer "$R/bad.bin" "$W/xf/bad.bin"
  ok "raw transfer: a sidecar mismatch -> exit 1, the existing file untouched, nothing left" "1 old contents 0" "$rc $(cat "$O" | tr -d '\0') $(parts)"
  ok "raw transfer: a sidecar mismatch says it was discarded" said "$(said 'Discarded what 127.0.0.1 received')"
  ok "raw transfer: a sidecar mismatch closes the listener" closed "$(listening "$P")"
  xfer "$R/bad.bin" "$W/xf/new-bad.bin"
  ok "raw transfer: a mismatching file is absent under its final name" "1 absent" "$rc $(has "$O")"
  for n in 'two words.bin' "it's.bin" 'q"uo\te.bin' '-rf' '*' '$(id)'; do
    mkdir -p "$R/odd"; cp "$R/dump.bin" "$R/odd/$n"
    ( cd "$R/odd" && printf '%s  %s\n' "$RSHA" "$n" > "./$n.sha256" )
    xfer "$R/odd/$n" "$W/xf/odd/$n"
    cmp -s "$R/dump.bin" "$O" && r=same || r=differs
    ok "raw transfer: a file named [$n]" "0 same" "$rc $r"
  done
  : > "$W/log"; P="$(freeport)"; PORTS="$PORTS|$P"
  CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-file-transfer" --from agent-01 --to 127.0.0.1 \
      --path "$R/dump.bin" --output "$W/xf/plain.tar.gz" --port "$P" >/dev/null 2>&1; rc=$?
  grep -q -- '--hold\|--commit\|--discard' "$W/log" && r=asked || r=none
  ok "no --raw: the receiver is not asked to hold" "0 none" "$rc $r"
  stop_stub
  start_real async
  xfer "$R/dump.bin" "$W/xf/async.bin"
  cmp -s "$R/dump.bin" "$O" && r=same || r=differs
  ok "raw transfer: an API that answers with a reqid only" "0 same" "$rc $r"
  stop_stub

  # what must not be committed; have.bin holds the old contents each time
  fault(){ # <label> <expected text> <stub setting> [timeout]
    printf 'old contents' > "$W/xf/have.bin"
    export "$3"; start_real sync; unset "${3%%=*}"
    xfer "$R/dump.bin" "$W/xf/have.bin" "${4:-60}"; stop_stub
    ok "raw transfer, $1: exit 1, the existing file untouched, nothing left" "1 old contents 0" "$rc $(cat "$O" | tr -d '\0') $(parts)"
    ok "raw transfer, $1: says so" said "$(said "$2")"
    ok "raw transfer, $1: does not say complete" "$out" "${out/Transfer complete/}"
  }
  fault "receipt that cannot be confirmed" "Error: could not confirm receipt" STUB_LOSE=--status 20
  fault "no sha256 from the sender"        "no sha256 from both sides"        STUB_SEND_EDIT=nosha
  fault "another sha256 from the sender"   "is not what agent-01 sent"        STUB_SEND_EDIT=othersha
  fault "no sidecar result"                "no usable sidecar result"         STUB_SEND_EDIT=nosidecar
  fault "a run ctrl-exec ended"            "read timeout after 60s"           STUB_SEND_EDIT=readtimeout
  fault "a sender that is busy"            "is already running on agent-01"   STUB_SEND_EDIT=locked
  fault "a sender ctrl-exec does not know" "agent-file-transfer on agent-01: script not permitted" STUB_SEND_EDIT=notpermitted
  fault "a commit that fails"              "is unknown"                       STUB_REFUSE=--commit

  # the commit's answer is lost: unknown, and what is in place stays
  rm -f "$W/xf/lost.bin"
  export STUB_LOSE=--commit; start_real sync; unset STUB_LOSE
  xfer "$R/dump.bin" "$W/xf/lost.bin"; stop_stub
  ok "raw transfer, a commit with no answer: exit 1, state unknown" "1 said" "$rc $(said "The state of $O on 127.0.0.1 is unknown")"
  cmp -s "$R/dump.bin" "$O" && r=same || r=differs
  ok "raw transfer, a commit with no answer: a file that was put in place is not removed" same "$r"

  # one script of an agent runs at a time: a call that meets another is made again
  export STUB_LOCKED=3; start_real sync; unset STUB_LOCKED
  xfer "$R/dump.bin" "$W/xf/locked.bin"; stop_stub
  cmp -s "$R/dump.bin" "$O" && r=same || r=differs
  ok "raw transfer: receiver calls refused as locked are made again" "0 same" "$rc $r"

  # a receiver without --hold: named, and nothing is sent to it
  sed '/^ *--hold) /d' "$RECV" > "$W/agent-file-receive.sh"; chmod +x "$W/agent-file-receive.sh"
  RECV_NEW="$RECV"; RECV="$W/agent-file-receive.sh"; start_real sync; RECV="$RECV_NEW"
  xfer "$R/dump.bin" "$W/xf/oldrecv.bin"; stop_stub
  ok "old receiver: exit 1, named" "1 said" "$rc $(said 'the agent-file-receive on 127.0.0.1 does not support --hold, which --raw needs; upgrade the plugin there')"
  grep -q 'run script=agent-file-transfer ' "$W/log" && r=sent || r=nothing
  ok "old receiver: nothing is sent" "nothing absent" "$r $(has "$O")"

  # interrupted: while the sender runs, and while the receiver is being started
  interrupt(){ # <label> <stub setting> <signal> <exit>
    printf 'old contents' > "$W/xf/have.bin"; : > "$W/log"; O="$W/xf/have.bin"
    export "$2"; start_real sync; unset "${2%%=*}"
    P="$(freeport)"; PORTS="$PORTS|$P"
    # python gives the child default signals: a shell's background job ignores INT
    CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit python3 - "$3" "$W/xf.out" "$DIR/ce-file-transfer" --raw \
        --from agent-01 --to 127.0.0.1 --path "$R/dump.bin" --output "$O" --port "$P" --timeout 60 > "$W/xf.rc" <<'PY'
import signal, subprocess, sys, time
sig = getattr(signal, "SIG" + sys.argv[1])
signal.signal(signal.SIGINT, signal.default_int_handler)
with open(sys.argv[2], "w") as f:
    p = subprocess.Popen(sys.argv[3:], stdout=f, stderr=f, stdin=subprocess.DEVNULL, start_new_session=True)
    time.sleep(2)
    t = time.time()
    p.send_signal(sig)
    p.wait(60)
print(p.returncode, "quick" if time.time() - t < 8 else "slow")
PY
    ok "interrupted $1 ($3): ends at once, exit $4" "$4 quick" "$(cat "$W/xf.rc")"
    ok "interrupted $1 ($3): the existing file untouched, nothing left" "old contents 0" "$(cat "$O" | tr -d '\0') $(parts)"
    ok "interrupted $1 ($3): the listener is closed" closed "$(listening "$P")"
    stop_stub
  }
  interrupt "while sending"                      STUB_SEND_DELAY=20 TERM 143
  interrupt "while sending"                      STUB_SEND_DELAY=20 INT 130
  interrupt "while the receiver is being started" STUB_START_DELAY=4 TERM 143

  # === T-175: the token is on no command line ===============================
  # curl and jq are shims first on PATH: each logs its argv and the header file
  # it is given, reads the command line of every process it can, and runs the
  # real tool from the rest of PATH. The token is given in the environment only
  # (the stub too takes it from there), so a command line that holds it is one
  # a coordinator made.
  TK="t175-$$-only-in-the-environment"
  TD="$W/t175"; SH="$TD/shim"; TT="$TD/tmp"; mkdir -p "$SH" "$TT"
  cat > "$SH/curl" <<'SHIM'
#!/bin/bash
# T-175 test shim: log argv and any header file, record every command line
# that holds the token, then run the real tool found on PATH after this dir.
name="${0##*/}"
printf '%s %s\n' "$name" "$*" >> "$SHIM_LOG/argv"
prev=''
for a in "$@"; do
  if [ "$prev" = -H ] && [ "${a#@}" != "$a" ]; then
    f="${a#@}"
    printf 'header %s %s\n' "$(stat -c %a "$f" 2>/dev/null || echo none)" \
      "$(stat -c %a "${f%/*}" 2>/dev/null || echo none)" >> "$SHIM_LOG/header"
  fi
  prev="$a"
done
# mapfile, not a read loop: a process that ends while its cmdline is read
# makes read fail without clearing its variable, and the loop never ends
for c in /proc/[0-9]*/cmdline; do
  ws=()
  { mapfile -d '' -t ws < "$c"; } 2>/dev/null
  for w in ${ws[@]+"${ws[@]}"}; do
    case "$w" in *"$SHIM_TOKEN"*) printf '%s saw %s\n' "$name" "$c" >> "$SHIM_LOG/seen"; break ;; esac
  done
done
IFS=: read -ra dirs <<< "$PATH"
for d in "${dirs[@]}"; do
  [ "$d" = "${0%/*}" ] && continue
  [ -x "$d/$name" ] && exec "$d/$name" "$@"
done
echo "shim: no $name on PATH" >&2
exit 127
SHIM
  cp "$SH/curl" "$SH/jq"; chmod +x "$SH/curl" "$SH/jq"
  t175_stub(){ # mode: the stub with the real sender, its token from the environment
    : > "$W/log"; rm -f "$W/port"
    STUB_SENDER="$SEND" STUB_TOKEN="$TK" python3 "$DIR/test/stub-api.py" - "$W/port" "$W/log" "$RECV" "$1" & STUB=$!
    for _ in $(seq 1 100); do [ -s "$W/port" ] && break; sleep 0.1; done
    API="http://127.0.0.1:$(cat "$W/port" 2>/dev/null)"
  }
  t175_logs(){ : > "$TD/argv"; : > "$TD/seen"; : > "$TD/header"; }
  # t175_check <label>: the token in no argv and no command line, and the shims ran
  t175_check(){
    grep -q '^curl ' "$TD/argv" && grep -q '^jq ' "$TD/argv" && r=yes || r=no
    ok "T-175 $1: curl and jq ran through the shims" yes "$r"
    ok "T-175 $1: the token is in no curl or jq argv" 0 "$(grep -c -F -e "$TK" "$TD/argv")"
    ok "T-175 $1: the token is in no command line seen while curl and jq ran" "" "$(sort -u "$TD/seen" | tr '\n' ' ')"
  }
  # t175_run <label> <tool> [args]: one run with the token in CTRL_EXEC_TOKEN only
  t175_run(){
    local label="$1"; shift
    P="$(freeport)"; PORTS="$PORTS|$P"
    PATH="$SH:$PATH" TMPDIR="$TT" SHIM_LOG="$TD" SHIM_TOKEN="$TK" CTRL_EXEC_API_URL="$API" CTRL_EXEC_TOKEN="$TK" \
      timeout 60 "$@" --port "$P" --timeout 60 </dev/null >"$TD/out" 2>&1; rc=$?
    ok "T-175 $label: completes" 0 "$rc"
    [ -n "$(find "$TT" -name header)" ] && r=left || r=removed
    ok "T-175 $label: no header file is left" removed "$r"
  }
  for mode in sync async; do
    t175_logs; t175_stub "$mode"; mkdir -p "$TD/$mode"
    t175_run "ce-push-blob ($mode)" "$DIR/ce-push-blob" --host 127.0.0.1 --file "$W/a.tar.gz" --output "$TD/$mode/p.tar.gz"
    t175_run "ce-file-transfer ($mode)" "$DIR/ce-file-transfer" --from agent-01 --to 127.0.0.1 --path "$W/s/tree" --output "$TD/$mode/x.tar.gz"
    t175_run "ce-file-transfer --raw ($mode)" "$DIR/ce-file-transfer" --raw --from agent-01 --to 127.0.0.1 --path "$R/dump.bin" --output "$TD/$mode/x.bin"
    cmp -s "$R/dump.bin" "$TD/$mode/x.bin" && r=same || r=differs
    ok "T-175 ce-file-transfer --raw ($mode): the file arrives unchanged" same "$r"
    t175_run "ce-collect-blob ($mode)" "$DIR/ce-collect-blob" --host agent-01 --path "$W/s/tree" --output "$TD/$mode/c.tar.gz" --address 127.0.0.1
    stop_stub
    t175_check "($mode)"
    [ "$(grep -c '^run script=' "$W/log")" -ge 10 ] && r=accepted || r="only $(grep -c '^run script=' "$W/log")"
    ok "T-175 ($mode): the stub took the token from every run body" accepted "$r"
    if [ "$mode" = async ]; then
      grep -q -F -e "auth=[Bearer $TK]" "$W/log" && r=bearer || r=none
      ok "T-175 (async): status polls carry the Bearer token" bearer "$r"
      ok "T-175 (async): no status poll goes without it" 0 "$(grep -c 'auth=\[\]' "$W/log")"
      ok "T-175 (async): the header file is mode 600 in a mode 700 directory" "header 600 700" "$(sort -u "$TD/header" | tr '\n' ' ' | sed 's/ $//')"
    fi
  done

  # t175_term <label> <stub delay setting> <tool> [args]: TERM while curl waits
  # on a slow call; the header file is there before and gone after
  t175_term(){
    local label="$1" delay="$2"; shift 2
    export "$delay"; t175_stub async; unset "${delay%%=*}"
    P="$(freeport)"; PORTS="$PORTS|$P"; rm -rf "${TT:?}"/*
    r="$(PATH="$SH:$PATH" TMPDIR="$TT" SHIM_LOG="$TD" SHIM_TOKEN="$TK" CTRL_EXEC_API_URL="$API" CTRL_EXEC_TOKEN="$TK" \
      python3 - "$TD/term.out" "$TT" "$@" --port "$P" --timeout 60 <<'PY'
import glob, os, signal, subprocess, sys, time
signal.signal(signal.SIGINT, signal.default_int_handler)
out, tt = sys.argv[1], sys.argv[2]
seen = lambda: "present" if glob.glob(tt + "/*/header") else "absent"
with open(out, "w") as f:
    p = subprocess.Popen(sys.argv[3:], stdout=f, stderr=f, stdin=subprocess.DEVNULL, start_new_session=True)
    time.sleep(3)
    before = seen()
    p.send_signal(signal.SIGTERM)
    try:
        p.wait(60)
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL); p.wait()
        print(before, "hung")
        sys.exit(0)
print(before, seen())
PY
)"
    stop_stub
    ok "T-175 TERM while curl waits, $label: the header file is there, then gone" "present absent" "$r"
  }
  t175_logs; mkdir -p "$TD/term"
  t175_term "ce-file-transfer" STUB_SEND_DELAY=10 "$DIR/ce-file-transfer" --from agent-01 --to 127.0.0.1 --path "$W/s/tree" --output "$TD/term/x.tar.gz"
  t175_term "ce-file-transfer --raw" STUB_SEND_DELAY=10 "$DIR/ce-file-transfer" --raw --from agent-01 --to 127.0.0.1 --path "$R/dump.bin" --output "$TD/term/x.bin"
  t175_term "ce-push-blob" STUB_START_DELAY=10 "$DIR/ce-push-blob" --host 127.0.0.1 --file "$W/a.tar.gz" --output "$TD/term/p.tar.gz"
  t175_term "ce-collect-blob" STUB_SEND_DELAY=10 "$DIR/ce-collect-blob" --host agent-01 --path "$W/s/tree" --output "$TD/term/c.tar.gz" --address 127.0.0.1
  t175_check "(TERM runs)"

  # === run-jobs/collect-files.sh (T-172) ====================================
  # The job with the real ce-file-transfer, sender, receiver and lister, on the
  # stub API. ctrl-exec-cli is a stand-in that runs the real lister; "agents"
  # are directories of this machine.
  if command -v jq >/dev/null 2>&1; then
  J="$W/job"; mkdir -p "$J/bin" "$J/jobs" "$J/out" "$J/in"
  cp "$DIR/run-jobs/collect-files.sh" "$J/jobs/nightly.sh" 2>/dev/null
  ln -s "$DIR/ce-file-transfer" "$J/bin/ce-file-transfer"
  printf '#!/bin/bash\nprintf "%%s\\n" "$*" >> "%s"\n' "$J/syslog" > "$J/bin/logger"
  cat > "$J/bin/ctrl-exec-cli" <<CLI
#!/bin/bash
# run <agent> --script <name> --json -- <args>; FAKE_<from|to> change the answer
printf '%s\n' "\$*" >> "$J/calls"
agent="\$2"; script="\$4"; shift 6
side=from; [[ " \$* " != *" --all "* ]] || side=to
how="FAKE_\$side"; how="\${!how:-}"
case "\$how" in
  down)    echo "Connection error: Could not connect to 'api:7445' \$CTRL_EXEC_TOKEN" >&2; exit 1 ;;
  missing) jq -nc '{ok:true,results:[{exit:-1,error:"script not permitted: not in scripts.conf"}]}'; exit 0 ;;
  locked)  if [[ ! -e "$J/unlocked" ]]; then touch "$J/unlocked"; echo "Lock conflict - script already running on: \$agent:\$script" >&2; exit 1; fi ;;
  refused) jq -nc '{ok:true,results:[{exit:1,stdout:"",stderr:"Error: path not permitted\n"}]}'; exit 0 ;;
  "{"*|junk*) jq -nc --arg o "\$how" '{ok:true,results:[{exit:0,stdout:\$o,stderr:""}]}'; exit 0 ;;
esac
out="\$("$LIST" "\$@" 2>"$J/cli.err")"; rc=\$?
jq -nc --arg o "\$out" --argjson rc "\$rc" --rawfile e "$J/cli.err" '{ok:true,results:[{exit:\$rc,stdout:\$o,stderr:\$e}]}'
CLI
  chmod +x "$J/bin/"* "$J/jobs/"*.sh 2>/dev/null
  JP="$(freeport)"; PORTS="$PORTS|$JP"
  conf(){ # conf [key=value ...]: the standard .conf with these keys changed (key= drops it)
    local k v kv; local -A c=([schedule]='0 2 * * *' [background]=yes [from]=agent-01 [from_dir]="$J/out" [to]=127.0.0.1 [to_dir]="$J/in" [port]="$JP" [timeout]=60)
    for kv in "$@"; do c["${kv%%=*}"]="${kv#*=}"; done
    for k in "${!c[@]}"; do v="${c[$k]}"; [ -z "$v" ] || printf '%s = %s\n' "$k" "$v"; done
  }
  job(){ # job [name]: run it; sets rc, out (stdout), err, last
    : > "$J/calls"; : > "$J/syslog"; : > "$W/log"; rm -f "$J/unlocked"
    out="$(PATH="$J/bin:$PATH" CTRL_EXEC_API_URL="$API" CTRL_EXEC_TOKEN=sekrit timeout 120 bash "$J/jobs/${1:-nightly}.sh" </dev/null 2>"$J/err")"; rc=$?
    err="$(cat "$J/err")"; last="$(echo "$out" | tail -1)"
    ! grep -q sekrit "$J/err" "$J/syslog" <<<"$out" 2>/dev/null && [ "${out/sekrit/}" = "$out" ] || LEAK="${LEAK:-} $rc"
  }
  inerr(){ case "$err" in *"$1"*) echo said;; *) echo "$err";; esac; }
  put(){ # put <name> <content> [sha]: a ready file
    printf '%s' "$2" > "$J/out/$1"
    ( cd "$J/out" && { [ -n "${3:-}" ] && echo "$3" || sha256sum < "./$1" | cut -d' ' -f1; } > "./$1.sha256" )
  }
  sends(){ grep -c 'run script=agent-file-transfer ' "$W/log"; }
  LEAK=''
  printf '%s\n%s\n' "$J/out" "$J/in" >> "$W/s/map"
  conf > "$J/jobs/nightly.conf"
  start_real sync

  job
  ok "job: nothing to send -> exit 0 and a summary" "0 complete: sent 0, skipped 0, failed 0, bytes 0" "$rc $last"
  for n in a.bin 'two words' "it's" 'q"uo\te' '-rf' '*' '$(id)'; do put "$n" "data of $n"; done
  printf 'not finished' > "$J/out/unfinished.bin"
  job
  size="$(cd "$J/out" && cat a.bin 'two words' "it's" 'q"uo\te' ./-rf './*' '$(id)' | wc -c)"
  ok "job: new files are sent, whatever their names" "0 complete: sent 7, skipped 0, failed 0, bytes $size" "$rc $last"
  same=0; for n in a.bin 'two words' "it's" 'q"uo\te' '-rf' '*' '$(id)'; do cmp -s "$J/out/$n" "$J/in/$n" && same=$((same+1)); done
  ok "job: every file arrived whole, under its own name" 7 "$same"
  ok "job: a file without .sha256 is left alone" absent "$(has "$J/in/unfinished.bin")"
  ok "job: nothing but the files is in the directory" 7 "$(ls "$J/in" | wc -l)"
  grep -q -- '-t run-jobs.nightly -p local0.info -- complete: sent 7' "$J/syslog" && r=logged || r="$(cat "$J/syslog")"
  ok "job: the summary is in syslog, under the job's name" logged "$r"
  job
  ok "job: a repeat sends nothing" "0 complete: sent 0, skipped 7, failed 0, bytes 0" "$rc $last"
  ok "job: a repeat asks for no transfer" 0 "$(sends)"

  # one failure does not stop the others; b-bad sorts between a.bin and c.bin
  put b-bad.bin 'damaged' "$(printf '%064d' 1)"; put c.bin 'fine'
  job
  ok "job: a file that does not match its .sha256 fails the run, the next one is sent" "1 complete: sent 1, skipped 7, failed 1, bytes 4" "$rc $last"
  ok "job: the mismatch is named" said "$(inerr "failed: 'b-bad.bin'")"
  ok "job: the mismatching file is absent under its final name" "absent there" "$(has "$J/in/b-bad.bin") $(has "$J/in/c.bin")"
  ls -A "$J/in" | grep -q '\.part$\|\.failed' && r=left || r=none
  ok "job: and leaves nothing behind" none "$r"
  rm -f "$J/out/"b-bad.bin*
  printf 'another size' > "$J/in/a.bin"; put d.bin 'also fine'
  job
  ok "job: same name, another size: an error, and the others are sent" "1 complete: sent 1, skipped 7, failed 1, bytes 9" "$rc $last"
  ok "job: same name, another size: named" said "$(inerr "'a.bin' is already in $J/in on 127.0.0.1 with another size")"
  ok "job: same name, another size: not overwritten, not sent" "another size 1" "$(cat "$J/in/a.bin") $(sends)"
  rm -f "$J/in/a.bin"; job
  put $'new\nline' x; put e.bin 'fine too'
  job
  ok "job: a name that cannot be listed fails the run, the others are sent" "1 complete: sent 1, skipped 9, failed 1, bytes 8" "$rc $last"
  ok "job: a name that cannot be listed is reported" said "$(inerr "cannot be listed and were left out")"
  rm -f "$J/out/"$'new\nline'*

  # a list that failed is a failure, never "nothing to do"
  put f.bin 'waiting'
  for side in from to; do
    for how in down missing refused 'junk' '{"files":{}}' '{"files":[{"name":"../up","size":1}]}' '{"files":[{"name":"a\u000ab","size":1}]}' '{"files":[{"name":"x","size":-1}]}'; do
      export "FAKE_$side=$how"; job; unset "FAKE_$side"
      ok "job: the list on '$side' is [$how]: exit 1, nothing sent" "1 complete: sent 0, skipped 0, failed 1, bytes 0 0" "$rc $last $(sends)"
    done
  done
  export FAKE_to=missing; job; unset FAKE_to
  ok "job: a missing agent script is named" said "$(inerr "agent-file-list is missing on 127.0.0.1: install it there and add it to that agent's scripts.conf")"
  export FAKE_from=refused; job; unset FAKE_from
  ok "job: a refused directory is named with the agent's reason" said "$(inerr "cannot list $J/out on agent-01: Error: path not permitted")"
  export FAKE_from=locked; job; unset FAKE_from
  ok "job: a list refused because another is running is asked again" "0 complete: sent 1, skipped 10, failed 0, bytes 7" "$rc $last"
  stop_stub
  export STUB_SEND_EDIT=notpermitted; start_real sync; unset STUB_SEND_EDIT
  rm -f "$J/in/f.bin"; job
  ok "job: a missing sender is named" said "$(inerr "agent-file-transfer is missing on agent-01: install it there")"
  stop_stub

  # the .conf is checked before anything is called
  API=http://127.0.0.1:1
  badconf(){ # <label> <text> <conf args...>
    local l="$1" t="$2"; shift 2; conf "$@" > "$J/jobs/nightly.conf"; job
    ok "job: $l: exit 1, named, nothing called" "1 said 0" "$rc $(inerr "$t") $(wc -l < "$J/calls")"
  }
  for k in from from_dir to to_dir port timeout; do badconf "no $k" "no $k in" "$k="; done
  badconf "a relative directory"    "from_dir 'out' is not a plain absolute path" from_dir=out
  badconf "a directory with .."     "to_dir '/srv/../etc' is not a plain absolute path" to_dir=/srv/../etc
  badconf "the root directory"      "to_dir must not be /" to_dir=/
  badconf "an agent like an option" "from '--x' is not an agent name" from=--x
  badconf "a port out of range"     "port '70000' is not a port" port=70000
  badconf "a timeout of words"      "timeout '5 minutes' is not a number" "timeout=5 minutes"
  badconf "an unknown key"          "unknown key 'form'" form=agent-01
  conf > "$J/jobs/nightly.conf"; echo 'port = 9' >> "$J/jobs/nightly.conf"; job
  ok "job: a key set twice: exit 1, named" "1 said" "$rc $(inerr "port is set more than once")"
  cp "$J/jobs/nightly.sh" "$J/jobs/weekly.sh" 2>/dev/null; job weekly
  ok "job: a copy reads the .conf with its own name" "1 said" "$rc $(inerr "cannot read $J/jobs/weekly.conf")"
  conf > "$J/jobs/nightly.conf"
  mv "$J/bin/ce-file-transfer" "$J/cft"; job
  ok "job: a missing tool is named" "1 said 0" "$rc $(inerr "ce-file-transfer not found in PATH") $(wc -l < "$J/calls")"
  mv "$J/cft" "$J/bin/ce-file-transfer"

  # told to stop while a file is being sent
  export STUB_SEND_DELAY=20; start_real sync; unset STUB_SEND_DELAY
  : > "$W/log"
  PATH="$J/bin:$PATH" CTRL_EXEC_API_URL="$API" CTRL_EXEC_TOKEN=sekrit bash "$J/jobs/nightly.sh" </dev/null >"$J/stop.out" 2>&1 &
  JPID=$!
  n=0; while [ "$(sends)" = 0 ] && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n+1)); done
  t0=$SECONDS; kill -TERM "$JPID"; wait "$JPID"; rc=$?
  [ $((SECONDS - t0)) -lt 8 ] && r=quick || r=slow
  ok "job: told to stop, it ends at once, not as a success" "143 quick" "$rc $r"
  ls -A "$J/in" | grep -q '\.part$' && r=left || r=none
  ok "job: told to stop, it has the receiver discard the file" "none absent closed" "$r $(has "$J/in/f.bin") $(listening "$JP")"
  stop_stub
  ok "job: the token is in no output and no log line" "" "$LEAK"
  [ -x "$DIR/run-jobs/collect-files.sh" ] && r=yes || r=no
  ok "job: the script is executable" yes "$r"
  keys(){ sed -n 's/^\([a-z_]*\) *= .*/\1/p' "$1" 2>/dev/null | sort | tr '\n' ' '; }
  ok "job: the example sets every key" "background from from_dir port schedule timeout to to_dir " "$(keys "$DIR/run-jobs/collect-files.conf.example")"
  else
    echo "  SKIP  jq unavailable - collect-files.sh checks skipped"
  fi

  # an agent whose sender predates --raw: a clear error, nothing left behind
  sed '/^ *--raw) /d' "$SEND" > "$W/old-sender.sh"; chmod +x "$W/old-sender.sh"
  export STUB_SENDER="$W/old-sender.sh"; start_stub sync; unset STUB_SENDER
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/craw/old.bin"
  out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-collect-blob" --raw \
      --host agent-01 --path "$R/dump.bin" --output "$O" --address 127.0.0.1 --port "$P" --timeout 60 2>&1)"; rc=$?
  ok "old sender: ce-collect-blob --raw fails (exit 1)" 1 "$rc"
  case "$out" in *"agent's agent-file-transfer does not support --raw; upgrade the plugin"*) r=named;; *) r="$out";; esac
  ok "old sender: ce-collect-blob says the agent's sender needs upgrading" named "$r"
  sleep 1
  ss -tlnH "sport = :$P" | grep -q . && r=open || r=closed
  ok "old sender: the local listener is stopped" closed "$r"
  [ -e "$O" ] && r=left || r=none
  ok "old sender: no output file" none "$r"
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/craw/old-a2a.bin"
  out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-file-transfer" --raw \
      --from agent-01 --to 127.0.0.1 --path "$R/dump.bin" --output "$O" --port "$P" --timeout 60 2>&1)"; rc=$?
  ok "old sender: ce-file-transfer --raw fails (exit 1)" 1 "$rc"
  case "$out" in *"does not support --raw; upgrade the plugin"*) r=named;; *) r="$out";; esac
  ok "old sender: ce-file-transfer says the sender needs upgrading" named "$r"
  stop_stub

  start_real sock
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/c-sock/got.tar.gz"
  CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-collect-blob" --socket "$W/api.sock" \
      --host agent-01 --path "$W/s/tree/a.txt" --output "$O" --address 127.0.0.1 --port "$P" --timeout 60 >/dev/null 2>&1
  ok "ce-collect-blob --socket: a path below a permitted root completes" 0 $?
  stop_stub
  out="$("$DIR/ce-collect-blob" --host a --path /p --output /o --address 127.0.0.1 --port 9 \
      --api-url http://127.0.0.1:1 --socket "$W/api.sock" 2>&1)"; rc=$?
  ok "ce-collect-blob --api-url with --socket is refused (exit 2)" 2 "$rc"

  # a mismatch on the real path: ce-collect-blob's listener fingerprint is the
  # one given to the agent; a sender handed another one sends nothing
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/mm/in.tar.gz"
  out="$(timeout 30 "$RECV" --port "$P" --output "$O" --timeout 30 </dev/null)"
  ID2="$(echo "$out" | field id)"
  "$SEND" --path "$W/s/tree" --dest "127.0.0.1:$P" --cert-fingerprint "$WRONG" </dev/null >/dev/null 2>&1
  ok "sender handed another receiver's fingerprint fails against the real receiver" 1 $?
  ok "the real receiver is still waiting: it was sent nothing" pending "$(status_of "$ID2" "$O")"
  unset AGENT_FILE_TRANSFER_MAP AGENT_FILE_TRANSFER_ALLOW_NONROOT

  # === ce-push-blob pins the receiver on the connection it sends on =========
  # The receiver reported WRONG; the certificate answering on the port is
  # rec.crt. A recording server must receive no byte.
  openssl s_server -cert "$W/rec.crt" -key "$W/rec.key" -accept "127.0.0.1:$RP" -quiet <&7 >"$W/rec2.got" 2>/dev/null & RPID=$!
  for _ in $(seq 1 50); do ss -tlnH "sport = :$RP" | grep -q . && break; sleep 0.1; done
  export STUB_FAKE_FP="$WRONG"; start_stub sync; unset STUB_FAKE_FP
  out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-push-blob" \
      --host 127.0.0.1 --file "$W/a.tar.gz" --output "$W/pp/x.tar.gz" --port "$RP" --timeout 30 2>&1)"; rc=$?
  stop_stub
  ok "ce-push-blob: a receiver with the wrong certificate -> exit 1" 1 "$rc"
  case "$out" in *"fingerprint mismatch - nothing sent"*) r=named;; *) r="$out";; esac
  ok "ce-push-blob: the mismatch is named" named "$r"
  sleep 0.5
  ok "ce-push-blob: the wrong-certificate receiver was sent 0 bytes" 0 "$(stat -c %s "$W/rec2.got")"
  kill "$RPID" 2>/dev/null; exec 7>&-

  # === T-132: a router's busybox (no stat, no ss, whole-second sleep) =======
  SH="$W/busybox-shims"; mkdir "$SH"
  printf '#!/bin/sh\necho "stat: not found" >&2\nexit 127\n' > "$SH/stat"
  printf '#!/bin/sh\necho "ss: not found" >&2\nexit 127\n' > "$SH/ss"
  printf '#!/bin/sh\ncase "$1" in *[!0-9]*) echo "sleep: invalid number $1" >&2; exit 1;; esac\nexec /bin/sleep "$@"\n' > "$SH/sleep"
  chmod +x "$SH/stat" "$SH/ss" "$SH/sleep"
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/bb/in.tar.gz"
  out="$(PATH="$SH:$PATH" timeout 30 "$RECV" --port "$P" --output "$O" --timeout 60 </dev/null 2>"$W/bb.err")"; rc=$?
  ok "no stat, no ss, whole-second sleep: the receiver starts" 0 "$rc"
  IDB="$(echo "$out" | field id)"
  openssl s_client -connect "127.0.0.1:$P" -quiet -no_ign_eof -nocommands < "$W/a.tar.gz" >/dev/null 2>&1
  st="$(await_state "$IDB" "$O" 30)"
  ok "no stat, no ss: a file is received and the listener reports done" "received:$ASIZE" "$(echo "$st" | head -1)"
  cmp -s "$W/a.tar.gz" "$O" && r=same || r=differs
  ok "no stat, no ss: the received file is identical" same "$r"
  # a size that cannot be read is an error, not 0
  printf '#!/bin/sh\nexit 1\n' > "$SH/wc"; chmod +x "$SH/wc"
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/bb/nosize.tar.gz"
  PATH="$SH:$PATH" timeout 30 "$RECV" --port "$P" --output "$O" --timeout 60 </dev/null >/dev/null 2>"$W/bb-nosize.err"; rc=$?
  ok "an unreadable size makes the receive call fail" 1 "$rc"
  case "$(cat "$W/bb-nosize.err")" in *"cannot read the size"*) r=named;; *) r="$(cat "$W/bb-nosize.err")";; esac
  ok "an unreadable size is named, not taken as 0" named "$r"
  rm -f "$SH/wc"

  # === T-132: --stop and a failed send closes its listener ==================
  P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/stop/in.tar.gz"
  out="$(timeout 30 "$RECV" --port "$P" --output "$O" --timeout 120 </dev/null)"
  IDS="$(echo "$out" | field id)"
  ss -tlnH "sport = :$P" | grep -q . && r=open || r=closed
  ok "stop: the listener is up first" open "$r"
  ok "--stop reports stopped:<id>" "stopped:$IDS" "$("$RECV" --stop "$IDS" --output "$O" 2>/dev/null)"
  ss -tlnH "sport = :$P" | grep -q . && r=open || r=closed
  ok "--stop closes the listener's port" closed "$r"
  case "$(status_of "$IDS" "$O")" in failed:*) r=failed;; *) r=other;; esac
  ok "--stop leaves the transfer failed, not pending" failed "$r"
  ok "--stop twice is harmless" "stopped:$IDS" "$("$RECV" --stop "$IDS" --output "$O" 2>/dev/null)"
  "$RECV" --stop 0123456789abcdef --output "$O" >/dev/null 2>&1; ok "--stop of an unknown id -> exit 1" 1 $?
  "$RECV" --stop zz --output "$O" >/dev/null 2>&1; ok "--stop of a non-hex id -> exit 2" 2 $?

  for mode in sync async; do
    export STUB_REPORT_FP="$WRONG"; start_stub "$mode"; unset STUB_REPORT_FP
    P="$(freeport)"; PORTS="$PORTS|$P"; O="$W/stoppush-$mode/x.tar.gz"
    out="$(CTRL_EXEC_API_URL=$API CTRL_EXEC_TOKEN=sekrit timeout 60 "$DIR/ce-push-blob" \
        --host 127.0.0.1 --file "$W/a.tar.gz" --output "$O" --port "$P" --timeout 120 2>&1)"; rc=$?
    stop_stub
    ok "ce-push-blob: a failed send -> exit 1 ($mode)" 1 "$rc"
    ss -tlnH "sport = :$P" | grep -q . && r=open || r=closed
    ok "ce-push-blob: the failed send closed the receiver's listener ($mode)" closed "$r"
    case "$out" in *"Receiver on 127.0.0.1 closed"*) r=named;; *) r="$out";; esac
    ok "ce-push-blob: it says the receiver was closed ($mode)" named "$r"
  done

  # === T-141: the port refusal names the holder; an orphaned server is closed
  # helpers: a process is gone when its command line is empty (a zombie has none)
  gone(){ [ -z "$(cat "/proc/$1/cmdline" 2>/dev/null | tr "\0" " ")" ]; }
  await_gone(){ local n=0; while ! gone "$1" && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n+1)); done; gone "$1"; }
  port_open(){ ss -tlnH "sport = :$1" | grep -q .; }
  await_closed(){ local n=0; while port_open "$1" && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n+1)); done; port_open "$1" && echo open || echo closed; }
  MYP=99999

  # --- the listener is killed outright (SIGKILL); its server is left holding the port
  P="$(freeport)"; PORTS="$PORTS|$P"; MYP="$MYP|$P"; O="$W/orph/in.tar.gz"; O2="$W/orph/next.tar.gz"
  out="$(timeout 30 "$RECV" --port "$P" --output "$O" --timeout 120 </dev/null 2>/dev/null)"
  IDO="$(echo "$out" | field id)"
  LPID="$(cat "$W/orph/.agent-file-receive.$IDO.pid")"
  SPID="$(sed -n 1p "$W/orph/.agent-file-receive.$IDO.srv")"
  ok "the listener records its server (.srv: pid, then -accept)" "$P" "$(sed -n 2p "$W/orph/.agent-file-receive.$IDO.srv")"
  kill -9 "$LPID"; await_gone "$LPID"
  port_open "$P" && r=held || r=free
  ok "orphan: the server still holds the port after the listener is killed" held "$r"
  timeout 30 "$RECV" --port "$P" --output "$O2" --timeout 20 </dev/null >"$W/orph.out" 2>"$W/orph.err"; rc=$?
  ok "orphan: a new receive on that port is refused (exit 2)" 2 "$rc"
  ok "orphan: the first refusal line is unchanged" "Error: Port $P is already in use" "$(sed -n 1p "$W/orph.err")"
  grep -q "^holder: pid=$SPID command=openssl s_server " "$W/orph.err" && r=named || r="$(cat "$W/orph.err")"
  ok "orphan: the refusal names the holder pid and command" named "$r"
  grep -q "^holder: orphaned receiver server of transfer $IDO; close it with --stop $IDO --output $O2\$" "$W/orph.err" && r=named || r="$(cat "$W/orph.err")"
  ok "orphan: the refusal names the transfer and the --stop call" named "$r"
  ok "orphan: --status reports the dead listener" "failed:listener died (status left pending)" "$("$RECV" --status "$IDO" --output "$O" 2>/dev/null)"
  "$RECV" --status "$IDO" --output "$O" >/dev/null 2>&1; ok "orphan: --status exits 1 for the dead listener" 1 $?
  ok "orphan: --stop closes the server" "stopped:$IDO" "$("$RECV" --stop "$IDO" --output "$O" 2>/dev/null)"
  ok "orphan: the port is free after --stop" closed "$(await_closed "$P")"
  gone "$SPID" && r=gone || r=running
  ok "orphan: the server process is gone after --stop" gone "$r"
  ls "$W"/orph/.agent-file-receive.$IDO.pid "$W"/orph/.agent-file-receive.$IDO.srv >/dev/null 2>&1 && r=left || r=removed
  ok "orphan: --stop removes the stale pid and srv files" removed "$r"
  ok "orphan: the status reads failed with the reason, not pending" "failed:stopped by --stop (listener had died)" "$(status_of "$IDO" "$O")"
  ok "orphan: --stop twice is harmless" "stopped:$IDO" "$("$RECV" --stop "$IDO" --output "$O" 2>/dev/null)"
  out="$(timeout 30 "$RECV" --port "$P" --output "$O2" --timeout 60 </dev/null 2>/dev/null)"; rc=$?
  ok "orphan: a new receive on the port works after --stop" 0 "$rc"
  ID2="$(echo "$out" | field id)"
  openssl s_client -connect "127.0.0.1:$P" -quiet -no_ign_eof -nocommands < "$W/a.tar.gz" >/dev/null 2>&1
  ok "orphan: and completes a transfer" "received:$ASIZE" "$(await_state "$ID2" "$O2" 20 | head -1)"

  # --- a holder that is not a receiver is named, never killed
  P="$(freeport)"; PORTS="$PORTS|$P"; MYP="$MYP|$P"; O="$W/foreign/in.tar.gz"; mkdir -p "$W/foreign"
  python3 -c 'import socket,sys,time
s=socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", int(sys.argv[1]))); s.listen(1); time.sleep(90)' "$P" &
  HOLD=$!
  for _ in $(seq 1 50); do port_open "$P" && break; sleep 0.1; done
  timeout 30 "$RECV" --port "$P" --output "$O" </dev/null >/dev/null 2>"$W/foreign.err"; rc=$?
  ok "foreign holder: the receive is refused (exit 2)" 2 "$rc"
  ok "foreign holder: the first refusal line is unchanged" "Error: Port $P is already in use" "$(sed -n 1p "$W/foreign.err")"
  grep -q "^holder: pid=$HOLD command=python3 " "$W/foreign.err" && r=named || r="$(cat "$W/foreign.err")"
  ok "foreign holder: the refusal names its pid and command" named "$r"
  grep -q 'orphaned\|--stop' "$W/foreign.err" && r=claimed || r=plain
  ok "foreign holder: it is not called a receiver's server" plain "$r"
  # a forged record naming the foreign holder: --stop must not kill it
  IDF=00112233aabbccdd
  printf 'state=pending\n' > "$W/foreign/.agent-file-receive.$IDF.status"
  printf '%s\n%s\n' "$HOLD" "$P" > "$W/foreign/.agent-file-receive.$IDF.srv"
  timeout 30 "$RECV" --stop "$IDF" --output "$O" >/dev/null 2>&1
  gone "$HOLD" && r=killed || r=alive
  ok "foreign holder: --stop never kills a process that is not that transfer's server" alive "$r"
  # an unrelated openssl s_server on the same port, named by a forged record
  kill "$HOLD" 2>/dev/null; wait "$HOLD" 2>/dev/null
  openssl s_server -cert "$W/rec.crt" -key "$W/rec.key" -accept "127.0.0.1:$P" -quiet </dev/null >/dev/null 2>&1 &
  HOLD=$!
  for _ in $(seq 1 50); do port_open "$P" && break; sleep 0.1; done
  printf 'state=pending\n' > "$W/foreign/.agent-file-receive.$IDF.status"
  printf '%s\n127.0.0.1:%s\n' "$HOLD" "$P" > "$W/foreign/.agent-file-receive.$IDF.srv"
  timeout 30 "$RECV" --port "$P" --output "$O" </dev/null >/dev/null 2>"$W/foreign2.err"
  grep -q "^holder: pid=$HOLD command=openssl s_server " "$W/foreign2.err" && r=named || r="$(cat "$W/foreign2.err")"
  ok "foreign s_server: the refusal names it" named "$r"
  grep -q 'orphaned' "$W/foreign2.err" && r=claimed || r=plain
  ok "foreign s_server: it is not called an orphan of a transfer" plain "$r"
  timeout 30 "$RECV" --stop "$IDF" --output "$O" >/dev/null 2>&1
  gone "$HOLD" && r=killed || r=alive
  ok "foreign s_server: --stop never kills a server that is not the receiver's" alive "$r"
  kill "$HOLD" 2>/dev/null; wait "$HOLD" 2>/dev/null
  ok "foreign: the port is free once the test's own holder is stopped" closed "$(await_closed "$P")"

  # --- a holder this user cannot inspect is said to be unreadable
  if [ "$(id -u)" != 0 ]; then
    # any listener of another user would do; none is assumed. Simulate with a
    # shim ls that shows no process holding the socket (an unreadable /proc/<pid>/fd).
    SH2="$W/nols"; mkdir "$SH2"; printf '#!/bin/sh\nexit 1\n' > "$SH2/ls"; chmod +x "$SH2/ls"
    P="$(freeport)"; PORTS="$PORTS|$P"; MYP="$MYP|$P"
    python3 -c 'import socket,sys,time
s=socket.socket(); s.bind(("127.0.0.1", int(sys.argv[1]))); s.listen(1); time.sleep(60)' "$P" &
    HOLD=$!
    for _ in $(seq 1 50); do port_open "$P" && break; sleep 0.1; done
    PATH="$SH2:$PATH" timeout 30 "$RECV" --port "$P" --output "$W/foreign/u.tar.gz" </dev/null >/dev/null 2>"$W/unread.err"; rc=$?
    ok "unreadable holder: still refused (exit 2)" 2 "$rc"
    ok "unreadable holder: the first line is unchanged" "Error: Port $P is already in use" "$(sed -n 1p "$W/unread.err")"
    ok "unreadable holder: it says so" "holder: not readable by this user" "$(sed -n 2p "$W/unread.err")"
    kill "$HOLD" 2>/dev/null; wait "$HOLD" 2>/dev/null
  fi

  # --- service restarts around the end of a transfer (systemd control-group TERM)
  # A tar that waits makes the window between "transfer complete" (the server is
  # already closed) and finish() long enough to land a signal in it, with no load.
  REALTAR="$(command -v tar)"
  TS="$W/slowtar"; mkdir "$TS"
  printf '#!/bin/sh\nsleep 4\nexec %s "$@"\n' "$REALTAR" > "$TS/tar"; chmod +x "$TS/tar"
  # restart_case <label> <signal-target: group|listener|both|kill-group> <phase: verify|wait>
  restart_case(){
    local label="$1" how="$2" phase="$3" rp ro rid rl rs n=0
    rp="$(freeport)"; PORTS="$PORTS|$rp"; MYP="$MYP|$rp"; ro="$W/rst-$label/in.tar.gz"
    out="$(PATH="$TS:$PATH" timeout 30 "$RECV" --port "$rp" --output "$ro" --timeout 120 </dev/null 2>/dev/null)"
    rid="$(echo "$out" | field id)"
    rl="$(cat "$W/rst-$label/.agent-file-receive.$rid.pid")"
    rs="$(sed -n 1p "$W/rst-$label/.agent-file-receive.$rid.srv")"
    if [ "$phase" = verify ]; then
      openssl s_client -connect "127.0.0.1:$rp" -quiet -no_ign_eof -nocommands < "$W/a.tar.gz" >/dev/null 2>&1
      # wait for the server to close (transfer complete) while the listener still verifies
      while ! gone "$rs" && [ "$n" -lt 100 ]; do sleep 0.1; n=$((n+1)); done
      ok "restart/$label: the signal lands after the server closed, before finish()" "pending-listener-alive" \
         "$(status_of "$rid" "$ro" | head -1)-$(gone "$rl" && echo listener-dead || echo listener-alive)"
    fi
    case "$how" in
      group)      kill -TERM -- "-$rl" 2>/dev/null ;;
      kill-group) kill -KILL -- "-$rl" 2>/dev/null ;;
      listener)   kill -TERM "$rl" 2>/dev/null ;;
      both)       kill -TERM "$rl" "$rs" 2>/dev/null ;;
    esac
    await_gone "$rl"
    ok "restart/$label: the listener is gone" gone "$(gone "$rl" && echo gone || echo running)"
    ok "restart/$label: the port is free" closed "$(await_closed "$rp")"
    gone "$rs" && r=gone || r=running
    ok "restart/$label: no server process is left" gone "$r"
    st="$(status_of "$rid" "$ro" | head -1)"
    if [ "$how" = kill-group ]; then
      ok "restart/$label: SIGKILL leaves no orphan, and the status says the listener died" "failed:listener died (status left pending)" "$st"
    else
      case "$st" in failed:*|timedout:*|received:*) r=final;; *) r="$st";; esac
      ok "restart/$label: the status is final ($st)" final "$r"
      ls "$W/rst-$label/.agent-file-receive.$rid.pid" "$W/rst-$label/.agent-file-receive.$rid.srv" >/dev/null 2>&1 && r=left || r=removed
      ok "restart/$label: no pid or srv file is left" removed "$r"
    fi
    out="$(timeout 30 "$RECV" --port "$rp" --output "$W/rst-$label/next.tar.gz" --timeout 20 </dev/null 2>/dev/null)"; rc=$?
    ok "restart/$label: a new receive on the port works" 0 "$rc"
    "$RECV" --stop "$(echo "$out" | field id)" --output "$W/rst-$label/next.tar.gz" >/dev/null 2>&1
  }
  restart_case group-after-complete group verify
  restart_case listener-after-complete listener verify
  restart_case group-while-waiting group wait
  restart_case both-while-waiting both wait
  restart_case sigkill-group-while-waiting kill-group wait

  # --- no process of this test is left running
  sleep 0.5
  left="$(pgrep -u "$(id -u)" -f "agent-file-receive.sh .*$W/(orph|foreign|rst-)|openssl s_server .*-accept .*($MYP)" | grep -v "^$$\$" | wc -l)"
  [ "$left" != 0 ] && pgrep -u "$(id -u)" -af "agent-file-receive.sh .*$W/(orph|foreign|rst-)|openssl s_server .*-accept .*($MYP)"
  ok "teardown: no receiver listener or server of this test is left running" 0 "$left"
fi

echo
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ] && echo "VERDICT: PASS" || echo "VERDICT: FAIL"
[ "$FAIL" -eq 0 ]
