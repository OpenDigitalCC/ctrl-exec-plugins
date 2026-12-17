#!/bin/bash
# Runs INSIDE an OpenWrt rootfs container, started by test/container.sh:
#   container-check.sh <plugin dir>
# bash and openssl are the host's, mounted at /opt/gbin and last on PATH, so
# everything else the receiver calls (stat, sleep, tar, awk, setsid, wc, ...) is
# the image's own busybox. The 24.10 and 25.12 images have no stat, no ss and a
# sleep that takes whole seconds only; the first checks say so.
set -u
PLUGIN="$1"
RECV="$PLUGIN/agent-file-receive.sh"
PORT=7450
W=/tmp/w
mkdir -p "$W/p"
echo "hello $$" > "$W/p/f.txt"
tar -czf "$W/a.tar.gz" -C "$W/p" f.txt

pass() { echo "  PASS  $1"; }
fail() { echo "  FAIL  $1${2:+ ($2)}"; }
check() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "want '$2', got '$3'"; fi; }

. /etc/openwrt_release
echo "  INFO  $DISTRIB_DESCRIPTION"

command -v stat > /dev/null 2>&1 && r=present || r=absent
check "image has no stat" absent "$r"
command -v ss > /dev/null 2>&1 && r=present || r=absent
check "image has no ss" absent "$r"
sleep 0.05 > /dev/null 2>&1 && r=accepted || r=rejected
check "image sleep rejects a fraction" rejected "$r"

listening() { awk -v p=":$(printf '%04X' "$PORT")" '$2 ~ (p "$") && $4 == "0A" { n++ } END { exit !n }' /proc/net/tcp /proc/net/tcp6 2> /dev/null; }
# await <id> <output> <seconds>: first status line that is not pending
await() {
    local n=0 o
    while [ "$n" -le "$3" ]; do
        o="$(bash "$RECV" --status "$1" --output "$2" 2> /dev/null | head -1)"
        [ "$o" != pending ] && { echo "$o"; return; }
        sleep 1
        n=$((n + 1))
    done
    echo "$o"
}

# a file is received and the listener reports done
O="$W/in.tar.gz"
out="$(bash "$RECV" --port "$PORT" --output "$O" --timeout 60 < /dev/null 2> "$W/err")"
check "the receiver starts" 0 $?
id="$(echo "$out" | sed -n 's/^id://p')"
listening && r=open || r=closed
check "the listener is up" open "$r"
openssl s_client -connect "127.0.0.1:$PORT" -quiet -no_ign_eof -nocommands < "$W/a.tar.gz" > /dev/null 2>&1
want="received:$(wc -c < "$W/a.tar.gz")"
check "the file is received and the status reports done" "$want" "$(await "$id" "$O" 30)"
cmp -s "$W/a.tar.gz" "$O" && r=same || r=differs
check "the received file is identical" same "$r"
listening && r=open || r=closed
check "the listener is closed after the transfer" closed "$r"

# T-168: --raw takes one file as it is (no gzip-tar check); 1 MiB of random
# data, which is no archive, lands unchanged and is reported with its sha256
head -c 1048576 /dev/urandom > "$W/raw.bin"
O="$W/raw-in.bin"
out="$(bash "$RECV" --port "$PORT" --output "$O" --timeout 60 --raw < /dev/null 2> "$W/err")"
check "the receiver starts with --raw" 0 $?
id="$(echo "$out" | sed -n 's/^id://p')"
openssl s_client -connect "127.0.0.1:$PORT" -quiet -no_ign_eof -nocommands < "$W/raw.bin" > /dev/null 2>&1
check "--raw: a file that is no archive is received" "received:1048576" "$(await "$id" "$O" 30)"
check "--raw: --status reports the file's sha256" "$(sha256sum "$W/raw.bin" | cut -d' ' -f1)" \
    "$(bash "$RECV" --status "$id" --output "$O" 2> /dev/null | sed -n 's/^sha256://p')"
cmp -s "$W/raw.bin" "$O" && r=same || r=differs
check "--raw: the received file is identical" same "$r"
listening && r=open || r=closed
check "--raw: the listener is closed after the transfer" closed "$r"

# T-172: --hold, --commit and --discard
hold() { # hold <name> <timeout>: sets O, id, part
    O="$W/held/$1"
    mkdir -p "$W/held"
    id="$(bash "$RECV" --port "$PORT" --output "$O" --timeout "$2" --raw --hold < /dev/null 2> "$W/err" | sed -n 's/^id://p')"
    part="$W/held/.agent-file-receive.$id.part"
}
send() { openssl s_client -connect "127.0.0.1:$PORT" -quiet -no_ign_eof -nocommands < "$W/raw.bin" > /dev/null 2>&1; }
sum="$(sha256sum "$W/raw.bin" | cut -d' ' -f1)"
hold "a file" 60
send
check "--hold: the file is received" "received:1048576" "$(await "$id" "$O" 30)"
[ ! -e "$O" ] && [ -s "$part" ] && r=held || r=other
check "--hold: it is in the part file, not at the output" held "$r"
bash "$RECV" --commit "$id" --sha256 "$(printf '%064d' 0)" --output "$O" > /dev/null 2>&1
check "--commit: a wrong sha256 is refused" 1 $?
check "--commit" "committed:$id" "$(bash "$RECV" --commit "$id" --sha256 "$sum" --output "$O" 2>&1)"
cmp -s "$W/raw.bin" "$O" && [ ! -e "$part" ] && r=same || r=differs
check "--commit: the file is in place, the part is gone" same "$r"
check "--commit twice" "committed:$id" "$(bash "$RECV" --commit "$id" --sha256 "$sum" --output "$O" 2>&1)"
hold open 60
check "--discard while listening" "discarded:$id" "$(bash "$RECV" --discard "$id" --output "$O" 2>&1)"
[ ! -e "$part" ] && ! listening && r=gone || r=left
check "--discard: no part, no listener" gone "$r"
: > "$W/held/.agent-file-receive.1111111111111111.part"
touch -d '2020-01-01 00:00:00' "$W/held/.agent-file-receive.1111111111111111.part"
hold short 2
case "$(await "$id" "$O" 20)" in timedout:*) r=timedout ;; *) r=other ;; esac
[ ! -e "$part" ] || r="$r, part left"
check "--hold: a timeout removes the part" timedout "$r"
[ -e "$W/held/.agent-file-receive.1111111111111111.part" ] && r=left || r=gone
check "an old part with no listener is removed by a later receive" gone "$r"

# --stop closes a listener nobody will send to
O="$W/stop.tar.gz"
out="$(bash "$RECV" --port "$PORT" --output "$O" --timeout 120 < /dev/null 2> /dev/null)"
id="$(echo "$out" | sed -n 's/^id://p')"
check "--stop reports stopped" "stopped:$id" "$(bash "$RECV" --stop "$id" --output "$O" 2> /dev/null)"
listening && r=open || r=closed
check "--stop closes the port" closed "$r"

# a second receive on the same port works at once (no stale listener)
out="$(bash "$RECV" --port "$PORT" --output "$W/again.tar.gz" --timeout 20 < /dev/null 2> "$W/err2")"
check "the port can be used again at once" 0 $?
id="$(echo "$out" | sed -n 's/^id://p')"
[ -z "$id" ] || bash "$RECV" --stop "$id" --output "$W/again.tar.gz" > /dev/null 2>&1

# T-141: a listener killed outright leaves its server holding the port; the
# refusal names the holder from /proc (busybox ls, awk, tr, sed, head), and
# --status and --stop deal with it
O="$W/orph.tar.gz"
out="$(bash "$RECV" --port "$PORT" --output "$O" --timeout 120 < /dev/null 2> /dev/null)"
id="$(echo "$out" | sed -n 's/^id://p')"
lpid="$(cat "$W/.agent-file-receive.$id.pid")"
spid="$(sed -n 1p "$W/.agent-file-receive.$id.srv")"
check "the server pid is recorded" "$PORT" "$(sed -n 2p "$W/.agent-file-receive.$id.srv")"
kill -9 "$lpid"
n=0
while [ -n "$(cat "/proc/$lpid/cmdline" 2> /dev/null | tr '\0' ' ')" ] && [ "$n" -lt 20 ]; do sleep 1; n=$((n + 1)); done
listening && r=held || r=free
check "an orphaned server keeps the port" held "$r"
bash "$RECV" --port "$PORT" --output "$W/next.tar.gz" < /dev/null > /dev/null 2> "$W/refused"
check "a receive on the held port is refused (exit 2)" 2 $?
check "the refusal's first line is unchanged" "Error: Port $PORT is already in use" "$(sed -n 1p "$W/refused")"
grep -q "^holder: pid=$spid command=openssl s_server " "$W/refused" && r=named || r="$(cat "$W/refused")"
check "the refusal names the holder (read from /proc)" named "$r"
grep -q "^holder: orphaned receiver server of transfer $id; close it with --stop $id --output $W/next.tar.gz\$" "$W/refused" && r=named || r="$(cat "$W/refused")"
check "the refusal names the orphaned transfer and the --stop call" named "$r"
check "--status reports the dead listener" "failed:listener died (status left pending)" "$(bash "$RECV" --status "$id" --output "$O" 2> /dev/null)"
check "--stop closes the orphaned server" "stopped:$id" "$(bash "$RECV" --stop "$id" --output "$O" 2> /dev/null)"
listening && r=held || r=free
check "the port is free after --stop" free "$r"
check "the status is final after --stop" "failed:stopped by --stop (listener had died)" "$(bash "$RECV" --status "$id" --output "$O" 2> /dev/null)"
