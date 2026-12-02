#!/bin/bash
# agent-file-receive - Receive a file archive from a dispatcher or another agent
#
# Lightweight TLS receiver. Generates a throwaway self-signed cert, starts a
# detached listener for one inbound TLS transfer, prints the cert fingerprint
# and a transfer id to stdout (returned to the caller via ctrl-exec) and exits
# 0 at once. The listener carries on in its own session with every standard
# stream detached, so the ctrl-exec run is not held open while it waits for the
# sender. The caller learns the outcome with the --status call.
#
# The listener keeps its own --timeout. It writes the data to the output path,
# verifies the archive on completion, records the result in a status file
# beside the output, and deletes its throwaway cert itself. On failure or
# timeout the output file is renamed to <file>.failed.<epoch>.
#
# Receive (default mode):
#   --port <n>         TCP port to listen on (required)
#   --output <file>    Output path for received archive (required)
#   --timeout <n>      Seconds to wait for connection and transfer (default: 300)
#   --bind <addr>      Listen on this address only (default: every address)
#
# Status:
#   --status <id>      Report the transfer <id> started earlier (as printed by
#                      the receive call). --output must be the same path as for
#                      the receive call: the status file lives in its directory.
#
# Stop:
#   --stop <id>        Close the listener of transfer <id> at once (the sender
#                      failed or was abandoned) instead of leaving it to its
#                      --timeout. --output must be the receive call's path.
#                      Prints stopped:<id>; a transfer already over is left as
#                      it finished.
#
# Stdout of a receive call (consumed by coordinator):
#   fingerprint:<hex>   SHA-256 fingerprint of the throwaway cert
#   id:<hex>            Transfer id to pass to --status
#
# Stdout of a --status call:
#   pending                 Listener running, transfer not finished
#   received:<bytes>        Archive received and verified (size on disk)
#   sha256:<hex>            SHA-256 of the received file (follows received:)
#   failed:<reason>         Transfer or verification error (exit 1)
#   timedout:<reason>       No complete transfer within --timeout (exit 1)
#
# Exit codes:
#   0   Receive: listener started. Status: pending or received.
#   1   Receive: could not start the listener. Status: failed, timed out,
#       or unknown transfer.
#   2   Argument or dependency error
#
# Needs bash, openssl, tar, setsid and sha256sum (busybox applets will do for
# the last three); it reads /proc/net/tcp, so it needs no ss, and it falls back
# to wc -c where stat is missing and to whole-second waits where sleep takes no
# fractions, as on an OpenWrt router.
#
# The output directory must be writable by the run_as user: it holds the
# output, the status file and any .failed file. Under a profile with a
# `writable` list, that directory must be on the list.
#
# Usage via ctrl-exec (coordinator dispatches this):
#   ced run <agent> agent-file-receive -- \
#     --port 9000 --output /var/backups/in.tar.gz
#   ced run <agent> agent-file-receive -- \
#     --status <id> --output /var/backups/in.tar.gz

set -euo pipefail

# Discard stdin - context not needed
exec 0</dev/null

# ---------------------------------------------------------------------------
# Dependencies
# ---------------------------------------------------------------------------

require_cmd() {
    command -v "$1" >/dev/null 2>&1 || {
        echo "Error: '$1' not found - install $2" >&2
        exit 2
    }
}

require_cmd openssl   openssl
require_cmd tar       tar
require_cmd setsid    util-linux
require_cmd sha256sum coreutils

# Portability helpers (a busybox router has no stat, no ss, whole-second sleep).

# file_size <file>: the size in bytes; non-zero when it cannot be read. stat
# where it exists, else wc -c (busybox on OpenWrt has no stat).
if stat -c '%s' / >/dev/null 2>&1; then HAVE_STAT=1; else HAVE_STAT=0; fi
file_size() {
    if (( HAVE_STAT )); then stat -c '%s' -- "$1"; else wc -c < "$1"; fi
}

# nap <seconds>: a short wait; a sleep that rejects fractions waits a second.
if sleep 0.01 2>/dev/null; then FRAC_SLEEP=1; else FRAC_SLEEP=0; fi
nap() {
    if (( FRAC_SLEEP )); then sleep "$1"; else sleep 1; fi
}

# tcp_has <listen|conn> <port>: true when a TCP socket on that local port is
# listening, or in any state but listening and TIME-WAIT. Reads /proc/net/tcp
# and tcp6, so it needs no ss (state 0A is LISTEN, 06 is TIME_WAIT).
tcp_has() {
    local hex; hex="$(printf '%04X' "$2")"
    cat /proc/net/tcp /proc/net/tcp6 2>/dev/null \
        | awk -v p=":${hex}" -v m="$1" '
            $2 ~ (p "$") {
                if (m == "listen" ? $4 == "0A" : ($4 != "0A" && $4 != "06")) n++
            }
            END { exit !n }'
}

# ---------------------------------------------------------------------------
# Arguments
# ---------------------------------------------------------------------------

usage() {
    cat >&2 <<EOF
Usage: agent-file-receive.sh --port <n> --output <file> [--timeout <seconds>]
       agent-file-receive.sh --status <id> --output <file>

  --port <n>        TCP port to listen on (required to receive)
  --output <file>   Output file path (required)
  --timeout <n>     Seconds to wait for connection and transfer (default: 300)
  --bind <addr>     Listen on this address only (default: every address)
  --status <id>     Report the transfer <id> started by an earlier receive call
  --stop <id>       Close the listener of transfer <id> (a send that failed)
EOF
    exit 2
}

PORT=''
OUTPUT=''
TIMEOUT=300
STATUS_ID=''
STOP_ID=''
BIND=''

while [[ $# -gt 0 ]]; do
    case "$1" in
        --port)    PORT="${2:-}"; shift 2 ;;
        --output)  OUTPUT="${2:-}"; shift 2 ;;
        --timeout) TIMEOUT="${2:-}"; shift 2 ;;
        --status)  STATUS_ID="${2:-}"; shift 2 ;;
        --stop)    STOP_ID="${2:-}"; shift 2 ;;
        --bind)    BIND="${2:-}"; shift 2 ;;
        *) echo "Error: Unknown argument: $1" >&2; usage ;;
    esac
done

[[ -n "$OUTPUT" ]] || { echo "Error: --output is required" >&2; usage; }
[[ "$TIMEOUT" =~ ^[0-9]+$ ]] || { echo "Error: --timeout must be numeric" >&2; exit 2; }

OUTPUT_DIR="$(dirname "$OUTPUT")"

status_path() { echo "${OUTPUT_DIR}/.agent-file-receive.$1.status"; }

# Write the status file atomically: state=<state> plus any extra key=value
# lines. Returns non-zero when the directory cannot be written.
write_status() {
    local file="$1"; shift
    local tmp="${file}.tmp.$$"
    { echo "state=$1"; shift; for kv in "$@"; do echo "$kv"; done; } > "$tmp" \
        && mv -f "$tmp" "$file"
}

# ---------------------------------------------------------------------------
# --status: read the status file and report
# ---------------------------------------------------------------------------

if [[ -n "$STATUS_ID" ]]; then
    [[ "$STATUS_ID" =~ ^[0-9a-f]{8,64}$ ]] \
        || { echo "Error: --status id must be a hex transfer id" >&2; exit 2; }
    SFILE="$(status_path "$STATUS_ID")"
    [[ -f "$SFILE" ]] || {
        echo "Error: unknown transfer $STATUS_ID (no status file in $OUTPUT_DIR)" >&2
        exit 1
    }
    s_state=''; s_bytes=''; s_sha=''; s_reason=''
    while IFS='=' read -r k v; do
        case "$k" in
            state)  s_state="$v" ;;
            bytes)  s_bytes="$v" ;;
            sha256) s_sha="$v" ;;
            reason) s_reason="$v" ;;
        esac
    done < "$SFILE"
    case "$s_state" in
        pending)  echo "pending" ;;
        received) echo "received:${s_bytes}"; echo "sha256:${s_sha}" ;;
        failed)   echo "failed:${s_reason}"; exit 1 ;;
        timedout) echo "timedout:${s_reason}"; exit 1 ;;
        *) echo "Error: unreadable status file for $STATUS_ID" >&2; exit 1 ;;
    esac
    exit 0
fi

# ---------------------------------------------------------------------------
# --stop: close the listener of a transfer that will not be completed
# ---------------------------------------------------------------------------

if [[ -n "$STOP_ID" ]]; then
    [[ "$STOP_ID" =~ ^[0-9a-f]{8,64}$ ]] \
        || { echo "Error: --stop id must be a hex transfer id" >&2; exit 2; }
    [[ -f "$(status_path "$STOP_ID")" ]] || {
        echo "Error: unknown transfer $STOP_ID (no status file in $OUTPUT_DIR)" >&2
        exit 1
    }
    pidfile="${OUTPUT_DIR}/.agent-file-receive.${STOP_ID}.pid"
    lpid="$(cat "$pidfile" 2>/dev/null || true)"
    # Signal only a process that is still this script's listener.
    if [[ "$lpid" =~ ^[0-9]+$ ]] \
        && tr '\0' ' ' < "/proc/${lpid}/cmdline" 2>/dev/null | grep -q -- "$(basename "$0")"; then
        kill "$lpid" 2>/dev/null || true
    fi
    stop_deadline=$((SECONDS + 5))
    while [[ -e "$pidfile" ]] && (( SECONDS < stop_deadline )); do
        nap 0.1
    done
    if [[ -e "$pidfile" ]]; then
        echo "Error: listener of $STOP_ID did not stop" >&2
        exit 1
    fi
    echo "stopped:${STOP_ID}"
    exit 0
fi

# ---------------------------------------------------------------------------
# Receive: argument checks
# ---------------------------------------------------------------------------

[[ -n "$PORT" ]] || { echo "Error: --port is required" >&2; usage; }
[[ "$PORT" =~ ^[0-9]+$ ]] || { echo "Error: --port must be numeric" >&2; exit 2; }
BIND_RE='^[][A-Za-z0-9.:-]*$'
[[ "$BIND" =~ $BIND_RE && "$BIND" != -* ]] || { echo "Error: --bind must be an address" >&2; exit 2; }
# s_server -accept takes [host:]port; a bare IPv6 address is bracketed.
ACCEPT="$PORT"
if [[ -n "$BIND" ]]; then
    [[ "$BIND" == *:* && "$BIND" != \[* ]] && BIND="[${BIND}]"
    ACCEPT="${BIND}:${PORT}"
fi

# ---------------------------------------------------------------------------
# Listener (second stage, started detached by the receive call below)
# ---------------------------------------------------------------------------

run_listener() {
    local certdir="$AGENT_FILE_RECEIVE_LISTENER_DIR"
    local id="$AGENT_FILE_RECEIVE_ID"
    local sfile; sfile="$(status_path "$id")"
    local srv='' finished=0 stop_reason=''
    local pidfile="${OUTPUT_DIR}/.agent-file-receive.${id}.pid"
    echo "$$" > "$pidfile"

    # finish <state> [key=value ...]: stop the server, remove the cert, set
    # aside or remove a failed output, and only then publish the final status,
    # so a caller that sees the status can rely on the clean-up being done.
    finish() {
        local state="$1"; shift
        finished=1
        if [[ -n "$srv" ]]; then
            kill "$srv" 2>/dev/null || true
            wait "$srv" 2>/dev/null || true
            srv=''
        fi
        rm -rf "$certdir"
        rm -f "$pidfile"
        if [[ "$state" != received ]]; then
            if [[ -s "$OUTPUT" ]]; then
                mv "$OUTPUT" "${OUTPUT}.failed.$(date +%s)" 2>/dev/null || true
            else
                rm -f "$OUTPUT"
            fi
        fi
        write_status "$sfile" "$state" "$@" || true
    }
    # Never leave a transfer pending once the listener is gone.
    trap '[[ $finished -eq 1 ]] || finish failed "reason=${stop_reason:-listener exited unexpectedly}"' EXIT
    trap 'stop_reason="stopped by --stop"; exit 1' TERM
    trap 'exit 1' HUP INT

    # The server reads stdin; at EOF it drops the connection without reading
    # the data. Hold a FIFO open read-write so stdin never reaches EOF.
    mkfifo "$certdir/in"
    exec 3<>"$certdir/in"

    openssl s_server -cert "$certdir/recv.crt" -key "$certdir/recv.key" \
        -accept "$ACCEPT" -quiet <&3 2>/dev/null >"$OUTPUT" &
    srv=$!

    # Any connection on the port that is not finished (a sender that has
    # closed its side leaves ours in CLOSE_WAIT while data is still unread).
    conn_open() {
        tcp_has conn "$PORT"
    }

    # Wait for a transfer: data on disk and no connection still open on the
    # port. A connection that delivers nothing (a fingerprint probe) is not a
    # transfer, and the server keeps serving after it.
    local deadline=$((SECONDS + TIMEOUT)) size last=-1
    while :; do
        if ! kill -0 "$srv" 2>/dev/null; then
            finish failed "reason=listener could not serve on port ${PORT}"
            return 1
        fi
        size=$(file_size "$OUTPUT" 2>/dev/null) || {
            finish failed "reason=cannot read the size of ${OUTPUT}"
            return 1
        }
        if [[ "$size" -gt 0 && "$size" -eq "$last" ]] && ! conn_open; then
            break
        fi
        last="$size"
        if (( SECONDS >= deadline )); then
            finish timedout "reason=no complete transfer within ${TIMEOUT}s"
            return 1
        fi
        nap 0.2
    done

    kill "$srv" 2>/dev/null || true
    wait "$srv" 2>/dev/null || true
    srv=''

    if ! tar -tzf "$OUTPUT" >/dev/null 2>&1; then
        finish failed "reason=received file failed archive verification"
        return 1
    fi

    local bytes sha
    bytes=$(file_size "$OUTPUT") || {
        finish failed "reason=cannot read the size of ${OUTPUT}"
        return 1
    }
    sha=$(sha256sum "$OUTPUT" | cut -d' ' -f1)
    finish received "bytes=${bytes}" "sha256=${sha}"
}

if [[ -n "${AGENT_FILE_RECEIVE_LISTENER_DIR:-}" ]]; then
    [[ -f "${AGENT_FILE_RECEIVE_LISTENER_DIR}/recv.crt" && -n "${AGENT_FILE_RECEIVE_ID:-}" ]] \
        || exit 2
    run_listener
    exit $?
fi

# ---------------------------------------------------------------------------
# Preflight: check port is not already in use
# ---------------------------------------------------------------------------

if tcp_has listen "$PORT"; then
    echo "Error: Port $PORT is already in use" >&2
    exit 2
fi

[[ -d "$OUTPUT_DIR" ]] || mkdir -p "$OUTPUT_DIR"

# Drop status files left by transfers more than a day old.
find "$OUTPUT_DIR" -maxdepth 1 \( -name '.agent-file-receive.*.status' \
    -o -name '.agent-file-receive.*.pid' \) -mtime +1 -delete 2>/dev/null || true

# ---------------------------------------------------------------------------
# Throwaway cert and status file. Until the listener is running, this call
# owns the cert directory and removes it on any failure; afterwards the
# listener owns it.
# ---------------------------------------------------------------------------

TMPDIR_CERT=$(mktemp -d)
CERT="$TMPDIR_CERT/recv.crt"
KEY="$TMPDIR_CERT/recv.key"
HANDED_OVER=0
trap '[[ $HANDED_OVER -eq 1 ]] || rm -rf "$TMPDIR_CERT"' EXIT

openssl req -x509 -newkey rsa:2048 -keyout "$KEY" -out "$CERT" \
    -days 1 -nodes -subj "/CN=agent-file-receive" \
    2>/dev/null

FINGERPRINT=$(openssl x509 -fingerprint -sha256 -noout -in "$CERT" \
    | sed 's/.*Fingerprint=//' | tr -d ':' | tr '[:lower:]' '[:upper:]')

ID=$(openssl rand -hex 8)
SFILE="$(status_path "$ID")"

write_status "$SFILE" pending 2>/dev/null || {
    echo "Error: cannot write the status file in $OUTPUT_DIR - the output directory must be writable (profile 'writable' list)" >&2
    exit 1
}

# ---------------------------------------------------------------------------
# Detach the listener: own session, every standard stream off the run
# ---------------------------------------------------------------------------

AGENT_FILE_RECEIVE_LISTENER_DIR="$TMPDIR_CERT" AGENT_FILE_RECEIVE_ID="$ID" \
    setsid "$BASH" "$0" --port "$PORT" --output "$OUTPUT" --timeout "$TIMEOUT" \
    ${BIND:+--bind "$BIND"} </dev/null >/dev/null 2>&1 &
disown
HANDED_OVER=1

# Return only once the listener is accepting (or has failed), so the sender
# never meets a closed port after reading the fingerprint.
start_deadline=$((SECONDS + 10))
while (( SECONDS < start_deadline )); do
    if tcp_has listen "$PORT"; then
        echo "fingerprint:${FINGERPRINT}"
        echo "id:${ID}"
        exit 0
    fi
    grep -q '^state=pending' "$SFILE" 2>/dev/null || break
    nap 0.05
done

reason=$(sed -n 's/^reason=//p' "$SFILE" 2>/dev/null || true)
echo "Error: listener did not start on port $PORT${reason:+ ($reason)}" >&2
exit 1
