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
#   --raw              Take the data as it is: no gzip-tar check (the sender's
#                      --raw, one file sent unchanged). Everything else is the
#                      same: size and sha256 are reported by --status.
#   --hold             Keep the data in .agent-file-receive.<id>.part beside the
#                      output. The output path is not touched until --commit;
#                      --discard, or any failure, removes the part (there is no
#                      .failed file).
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
#                      it finished. When the listener itself has died (killed
#                      outright, so it could not clean up) but its openssl
#                      s_server is still holding the port, --stop closes that
#                      server too - only a process positively identified as
#                      that transfer's server (recorded pid, an s_server
#                      command line with the recorded -accept) - and marks a
#                      status left pending as failed.
#
# Commit and discard (a transfer started with --hold):
#   --commit <id> --sha256 <hex>
#                      Put the received file in place: renames the part to the
#                      output, replacing a file that is there. Only for a
#                      received transfer whose sha256 is the one given. Prints
#                      committed:<id>, and the same again when repeated.
#   --discard <id>     Remove the part, and close the listener when it is still
#                      open. Prints discarded:<id>, and the same again when
#                      repeated. Refused once the transfer is committed.
#   --output must be the receive call's path in both.
#
# Stdout of a receive call (consumed by coordinator):
#   fingerprint:<hex>   SHA-256 fingerprint of the throwaway cert
#   id:<hex>            Transfer id to pass to --status
#
# Stdout of a --status call:
#   pending                 Listener running, transfer not finished
#   received:<bytes>        Archive received and verified (size on disk);
#                           with --raw, the data received (no archive check)
#   sha256:<hex>            SHA-256 of the received file (follows received:)
#   failed:<reason>         Transfer or verification error (exit 1). Also
#                           "failed:listener died (status left pending)": the
#                           listener's recorded pid is gone and the status
#                           still reads pending.
#   timedout:<reason>       No complete transfer within --timeout (exit 1)
#
# Port already in use (receive, exit 2): stderr carries the first line
#   Error: Port <n> is already in use
# followed by "holder:" lines read from /proc (no ss or lsof): the owning pid
# and command, and for an openssl s_server left behind by a receiver whose
# listener is gone, the transfer id and the --stop call that closes it. A holder
# whose /proc/<pid>/fd this user cannot read is reported as "holder: not
# readable by this user".
#
# Files beside the output, per transfer id (all removed when the listener ends):
#   .agent-file-receive.<id>.status   state of the transfer
#   .agent-file-receive.<id>.pid      the listener's pid
#   .agent-file-receive.<id>.srv      the s_server's pid, then its -accept value
#   .agent-file-receive.<id>.part     the data of a --hold transfer, until it is
#                                     committed or discarded
# A part whose caller never came back is removed by a later receive call in the
# same directory, once it is a day old and its listener is gone.
#
# Exit codes:
#   0   Receive: listener started. Status: pending or received.
#   1   Receive: could not start the listener. Status: failed, timed out,
#       or unknown transfer. Commit, discard: refused or failed.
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


# alive_listener <pid>: true when the pid is a running copy of this script.
alive_listener() {
    local c
    [[ "$1" =~ ^[0-9]+$ ]] || return 1
    c="$(tr '\0' ' ' < "/proc/$1/cmdline" 2>/dev/null)" || return 1
    [[ "$c" == *"$(basename "$0")"* ]]
}

# proc_cmd <pid>: the command line of a process, one line, cut to 120
# characters; its name when the command line is empty or unreadable.
proc_cmd() {
    local c
    c="$(tr '\0' ' ' < "/proc/$1/cmdline" 2>/dev/null || true)"
    c="${c%"${c##*[! ]}"}"
    [[ -n "$c" ]] || c="$(cat "/proc/$1/comm" 2>/dev/null || true)"
    (( ${#c} > 120 )) && c="${c:0:117}..."
    echo "$c"
}

# holder_pid <port>: the pid of a process with a socket listening on the port,
# read from /proc alone (no ss, no lsof, busybox will do): the socket inodes of
# the LISTEN entries in /proc/net/tcp and tcp6 are matched against the
# socket:[inode] links in /proc/<pid>/fd. Prints nothing (status 1) when no
# process this user may inspect holds the socket.
holder_pid() {
    local hex inodes out
    hex="$(printf '%04X' "$1")"
    inodes="$(cat /proc/net/tcp /proc/net/tcp6 2>/dev/null \
        | awk -v p=":${hex}" '$2 ~ (p "$") && $4 == "0A" && $10 > 0 { print $10 }' \
        | tr '\n' ' ' || true)"
    [[ "$inodes" == *[0-9]* ]] || return 1
    out="$(ls -l /proc/[0-9]*/fd/ 2>/dev/null | awk -v want="$inodes" '
        BEGIN { n = split(want, a, " "); for (i = 1; i <= n; i++) w["socket:[" a[i] "]"] = 1 }
        /^\/proc\/[0-9]+\/fd\/?:$/ { split($0, b, "/"); pid = b[3]; next }
        NF > 2 && $(NF - 1) == "->" && ($NF in w) && !done { print pid; done = 1 }' || true)"
    [[ -n "$out" ]] || return 1
    echo "$out"
}

# is_receiver_server <pid> [accept]: true when the process is an "openssl
# s_server" started by this receiver: its command line has s_server, a -cert
# ending in /recv.crt (the receiver's throwaway cert) and, when given, that
# -accept value. This is the only test --stop applies before it signals a
# server.
is_receiver_server() {
    local args
    [[ "$1" =~ ^[0-9]+$ ]] || return 1
    args="$(tr '\0' '\n' < "/proc/$1/cmdline" 2>/dev/null)" || return 1
    [[ "$(printf '%s\n' "$args" | sed -n 1p)" == *openssl* ]] || return 1
    printf '%s\n' "$args" | grep -qx 's_server' || return 1
    printf '%s\n' "$args" | grep -q '/recv\.crt$' || return 1
    [[ -z "${2:-}" ]] \
        || printf '%s\n' "$args" | grep -A1 -x -- '-accept' | grep -qxF -- "$2"
}

# srv_id_of <pid>: the transfer id whose .srv record in the output directory
# holds this pid (first line); status 1 when none does.
srv_id_of() {
    local f first id
    for f in "${OUTPUT_DIR}"/.agent-file-receive.*.srv; do
        [[ -f "$f" ]] || continue
        first="$(head -n 1 "$f" 2>/dev/null || true)"
        if [[ "$first" == "$1" ]]; then
            id="${f##*/.agent-file-receive.}"
            echo "${id%.srv}"
            return 0
        fi
    done
    return 1
}

# ---------------------------------------------------------------------------
# Arguments
# ---------------------------------------------------------------------------

usage() {
    cat >&2 <<EOF
Usage: agent-file-receive.sh --port <n> --output <file> [--timeout <seconds>] [--raw] [--hold]
       agent-file-receive.sh --status <id> --output <file>
       agent-file-receive.sh --commit <id> --sha256 <hex> --output <file>
       agent-file-receive.sh --discard <id> --output <file>

  --port <n>        TCP port to listen on (required to receive)
  --output <file>   Output file path (required)
  --timeout <n>     Seconds to wait for connection and transfer (default: 300)
  --bind <addr>     Listen on this address only (default: every address)
  --raw             Take the data as it is (no gzip-tar check)
  --hold            Leave the output path alone until --commit
  --status <id>     Report the transfer <id> started by an earlier receive call
  --stop <id>       Close the listener of transfer <id> (a send that failed)
  --commit <id>     Put a held, received file in place (needs its --sha256)
  --sha256 <hex>    The sha256 the held file must have (with --commit)
  --discard <id>    Remove a held file, closing its listener if still open
EOF
    exit 2
}

PORT=''
OUTPUT=''
TIMEOUT=300
STATUS_ID=''
STOP_ID=''
BIND=''
RAW=0
RAW_OPT=
HOLD=0
HOLD_OPT=
MODE=''
HELD_ID=''
WANT_SHA=''

# held_mode --commit|--discard <id> ...: one of them, with its id.
held_mode() {
    [[ $# -ge 2 && -z "$MODE" ]] \
        || { echo "Error: one --commit or --discard, with a transfer id" >&2; exit 2; }
    MODE="${1#--}"
    HELD_ID="$2"
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --port)    PORT="${2:-}"; shift 2 ;;
        --output)  OUTPUT="${2:-}"; shift 2 ;;
        --timeout) TIMEOUT="${2:-}"; shift 2 ;;
        --status)  STATUS_ID="${2:-}"; shift 2 ;;
        --stop)    STOP_ID="${2:-}"; shift 2 ;;
        --bind)    BIND="${2:-}"; shift 2 ;;
        --raw)     RAW=1; RAW_OPT=1; shift ;;
        --hold)    HOLD=1; HOLD_OPT=1; shift ;;
        --commit)  held_mode "$@"; shift 2 ;;
        --discard) held_mode "$@"; shift 2 ;;
        --sha256)
            [[ $# -ge 2 ]] || { echo "Error: --sha256 needs a value" >&2; exit 2; }
            WANT_SHA="$2"; shift 2 ;;
        *) echo "Error: Unknown argument: $1" >&2; usage ;;
    esac
done

[[ -n "$OUTPUT" ]] || { echo "Error: --output is required" >&2; usage; }
[[ "$TIMEOUT" =~ ^[0-9]+$ ]] || { echo "Error: --timeout must be numeric" >&2; exit 2; }

# The modes of a held transfer rename to --output, so it must name a file.
if [[ -n "$MODE" ]] || (( HOLD )); then
    if [[ -n "$STATUS_ID$STOP_ID" ]] || { [[ -n "$MODE" ]] && (( HOLD )); }; then
        echo "Error: --hold, --commit, --discard, --status and --stop do not go together" >&2
        exit 2
    fi
    [[ "$OUTPUT" == /* ]] || OUTPUT="./$OUTPUT"
    case "${OUTPUT##*/}" in
        ''|.|..|.agent-file-receive.*)
            echo "Error: --output must name a file" >&2; exit 2 ;;
        *[[:cntrl:]]*)
            echo "Error: --output must not hold a control character" >&2; exit 2 ;;
    esac
fi
[[ -z "$WANT_SHA" || "$MODE" == commit ]] \
    || { echo "Error: --sha256 goes with --commit" >&2; exit 2; }

OUTPUT_DIR="$(dirname "$OUTPUT")"

status_path() { echo "${OUTPUT_DIR}/.agent-file-receive.$1.status"; }
part_path()   { echo "${OUTPUT_DIR}/.agent-file-receive.$1.part"; }

# The lines that mark a held transfer, kept in every state it is written in.
HELD_LINES=()
(( HOLD == 0 )) || HELD_LINES=("hold=1" "output=${OUTPUT##*/}")

# Write the status file atomically: state=<state> plus any extra key=value
# lines. Returns non-zero when the directory cannot be written.
write_status() {
    local file="$1"; shift
    local tmp="${file}.tmp.$$"
    { echo "state=$1"; shift; for kv in "$@" ${HELD_LINES[@]+"${HELD_LINES[@]}"}; do echo "$kv"; done; } > "$tmp" \
        && mv -f "$tmp" "$file"
}

# read_status <file>: the fields of a status file, into s_state, s_bytes,
# s_sha, s_reason, s_hold and s_output.
read_status() {
    local line v
    s_state=''; s_bytes=''; s_sha=''; s_reason=''; s_hold=''; s_output=''
    while IFS= read -r line; do
        v="${line#*=}"
        case "${line%%=*}" in
            state)  s_state="$v" ;;
            bytes)  s_bytes="$v" ;;
            sha256) s_sha="$v" ;;
            reason) s_reason="$v" ;;
            hold)   s_hold="$v" ;;
            output) s_output="$v" ;;
        esac
    done < "$1"
    if [[ "$s_hold" == 1 ]]; then
        HELD_LINES=("hold=1" "output=${s_output}")
    fi
}

# close_listener <id>: end the listener of a transfer, and its openssl server
# when the listener died without it. Returns 1, with an error, when one of them
# does not stop.
close_listener() {
    local id="$1" pidfile srvfile lpid spid saccept stop_deadline
    pidfile="${OUTPUT_DIR}/.agent-file-receive.${id}.pid"
    srvfile="${OUTPUT_DIR}/.agent-file-receive.${id}.srv"
    lpid="$(cat "$pidfile" 2>/dev/null || true)"
    # Signal only a process that is still this script's listener.
    if alive_listener "$lpid"; then
        kill "$lpid" 2>/dev/null || true
        stop_deadline=$((SECONDS + 5))
        while [[ -e "$pidfile" ]] && alive_listener "$lpid" && (( SECONDS < stop_deadline )); do
            nap 0.1
        done
        if [[ -e "$pidfile" ]] && alive_listener "$lpid"; then
            echo "Error: listener of $id did not stop" >&2
            return 1
        fi
    fi
    # The listener is gone, or was killed without cleaning up: its pid file
    # is stale, and its openssl s_server may still hold the port. Close the
    # server only when it is positively that transfer's: the recorded pid is
    # running an "openssl s_server" whose -accept is the recorded one.
    rm -f "$pidfile"
    if [[ -f "$srvfile" ]]; then
        spid="$(sed -n 1p "$srvfile" 2>/dev/null || true)"
        saccept="$(sed -n 2p "$srvfile" 2>/dev/null || true)"
        if [[ "$spid" =~ ^[0-9]+$ && -n "$saccept" ]] && is_receiver_server "$spid" "$saccept"; then
            kill "$spid" 2>/dev/null || true
            stop_deadline=$((SECONDS + 5))
            while [[ -d "/proc/${spid}" ]] && is_receiver_server "$spid" "$saccept" \
                && (( SECONDS < stop_deadline )); do
                nap 0.1
            done
            if is_receiver_server "$spid" "$saccept"; then
                echo "Error: server of $id (pid $spid) did not stop" >&2
                return 1
            fi
        fi
        rm -f "$srvfile"
    fi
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
    read_status "$SFILE"
    case "$s_state" in
        pending)
            # A listener that was killed outright (SIGKILL, the OOM killer)
            # never writes its final state. Its pid file is still there, and
            # the pid is no longer a listener.
            lpid="$(cat "${OUTPUT_DIR}/.agent-file-receive.${STATUS_ID}.pid" 2>/dev/null || true)"
            if [[ -n "$lpid" ]] && ! alive_listener "$lpid"; then
                if [[ "$s_hold" == 1 ]]; then
                    # It may have finished between the two reads; its result
                    # is written before it ends, so it is there now.
                    read_status "$SFILE"
                    if [[ "$s_state" != pending ]]; then
                        exec "$BASH" "$0" --status "$STATUS_ID" --output "$OUTPUT"
                    fi
                    # Dead with the data half received: nothing to keep.
                    close_listener "$STATUS_ID" >&2 || true
                    rm -f -- "$(part_path "$STATUS_ID")"
                    write_status "$SFILE" failed "reason=listener died (status left pending)" || true
                fi
                echo "failed:listener died (status left pending)"
                exit 1
            fi
            echo "pending" ;;
        received|committing|committed) echo "received:${s_bytes}"; echo "sha256:${s_sha}" ;;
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
    close_listener "$STOP_ID" || exit 1
    # A transfer whose listener died still reads pending: say so.
    if grep -q '^state=pending' "$(status_path "$STOP_ID")" 2>/dev/null; then
        read_status "$(status_path "$STOP_ID")"
        [[ "$s_hold" != 1 ]] || rm -f -- "$(part_path "$STOP_ID")"
        write_status "$(status_path "$STOP_ID")" failed "reason=stopped by --stop (listener had died)" || true
    fi
    echo "stopped:${STOP_ID}"
    exit 0
fi

# ---------------------------------------------------------------------------
# --commit, --discard: the end of a held transfer
# ---------------------------------------------------------------------------

# in_place: the output is the file that was received. Asked only when the part
# is gone while the status still reads "committing": the commit renamed it and
# did not live to say so, or a discard removed it first.
in_place() {
    local sum
    [[ -f "$OUTPUT" && ! -L "$OUTPUT" ]] || return 1
    sum="$(sha256sum < "$OUTPUT" 2>/dev/null)" || return 1
    [[ -n "$s_sha" && "${sum%% *}" == "$s_sha" ]]
}

# The part leaves its name exactly once: a commit renames it, a discard unlinks
# it. Whichever succeeds decides, so a call that arrives twice, or both at the
# same time, cannot disagree about what happened.
if [[ -n "$MODE" ]]; then
    [[ "$HELD_ID" =~ ^[0-9a-f]{8,64}$ ]] \
        || { echo "Error: --$MODE id must be a hex transfer id" >&2; exit 2; }
    if [[ "$MODE" == commit && ! "$WANT_SHA" =~ ^[0-9a-f]{64}$ ]]; then
        echo "Error: --commit needs --sha256 with 64 lower-case hex digits" >&2
        exit 2
    fi
    SFILE="$(status_path "$HELD_ID")"
    PART="$(part_path "$HELD_ID")"
    [[ -f "$SFILE" && ! -L "$SFILE" ]] || {
        echo "Error: unknown transfer $HELD_ID (no status file in $OUTPUT_DIR)" >&2
        exit 1
    }
    read_status "$SFILE"
    [[ "$s_hold" == 1 ]] || {
        echo "Error: transfer $HELD_ID was not started with --hold" >&2
        exit 1
    }
    [[ "$s_output" == "${OUTPUT##*/}" ]] || {
        echo "Error: --output is not the one transfer $HELD_ID was started with" >&2
        exit 1
    }

    if [[ "$MODE" == discard ]]; then
        if [[ "$s_state" == pending ]]; then
            close_listener "$HELD_ID" || exit 1
            read_status "$SFILE"
        fi
        if ! rm -- "$PART" 2>/dev/null; then
            [[ ! -e "$PART" && ! -L "$PART" ]] || {
                echo "Error: cannot remove the held file of $HELD_ID" >&2
                exit 1
            }
            # Gone already: by an earlier discard, or by a commit.
            read_status "$SFILE"
            if [[ "$s_state" == committing ]] && in_place; then
                s_state=committed
            fi
        fi
        if [[ "$s_state" == committed ]]; then
            echo "Error: transfer $HELD_ID is already committed; its file is in place" >&2
            exit 1
        fi
        [[ "$s_state" == failed && "$s_reason" == discarded ]] \
            || write_status "$SFILE" failed "reason=discarded" || {
                echo "Error: cannot write the status file in $OUTPUT_DIR" >&2
                exit 1
            }
        echo "discarded:${HELD_ID}"
        exit 0
    fi

    case "$s_state" in
        received|committing|committed) ;;
        pending) echo "Error: transfer $HELD_ID is not received yet" >&2; exit 1 ;;
        *)       echo "Error: transfer $HELD_ID was not received (${s_state}: ${s_reason})" >&2; exit 1 ;;
    esac
    [[ "$s_sha" == "$WANT_SHA" ]] || {
        echo "Error: --sha256 is not the sha256 of what was received; nothing was put in place" >&2
        echo "  Received: $s_sha" >&2
        exit 1
    }
    if [[ "$s_state" == committing && ! -e "$PART" ]] && in_place; then
        s_state=committed
    fi
    if [[ "$s_state" != committed ]]; then
        [[ -f "$PART" && ! -L "$PART" ]] \
            || { echo "Error: the held file of $HELD_ID is gone" >&2; exit 1; }
        # mv would move the part into a directory of that name.
        [[ ! -d "$OUTPUT" ]] \
            || { echo "Error: --output is a directory; nothing was put in place" >&2; exit 1; }
        write_status "$SFILE" committing "bytes=${s_bytes}" "sha256=${s_sha}" || {
            echo "Error: cannot write the status file in $OUTPUT_DIR; nothing was put in place" >&2
            exit 1
        }
        mv -f -- "$PART" "$OUTPUT" || {
            echo "Error: cannot rename the held file of $HELD_ID to --output" >&2
            exit 1
        }
    fi
    write_status "$SFILE" committed "bytes=${s_bytes}" "sha256=${s_sha}" || true
    echo "committed:${HELD_ID}"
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
    local srv='' hasher='' finished=0 stop_reason=''
    # Where the data goes: the output, or with --hold the part beside it.
    local data="$OUTPUT"
    (( HOLD == 0 )) || data="$(part_path "$id")"
    local pidfile="${OUTPUT_DIR}/.agent-file-receive.${id}.pid"
    local srvfile="${OUTPUT_DIR}/.agent-file-receive.${id}.srv"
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
        if [[ -n "$hasher" ]]; then
            kill "$hasher" 2>/dev/null || true
            wait "$hasher" 2>/dev/null || true
            hasher=''
        fi
        rm -rf "$certdir"
        rm -f "$pidfile" "$srvfile"
        if [[ "$state" != received ]] && (( HOLD )); then
            rm -f -- "$data"
        elif [[ "$state" != received ]]; then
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

    # Create the output first: the server's redirect is made in its own
    # process, and the size read below must not run before it.
    : > "$data"
    openssl s_server -cert "$certdir/recv.crt" -key "$certdir/recv.key" \
        -accept "$ACCEPT" -quiet <&3 2>/dev/null >"$data" &
    srv=$!
    # Record the server (pid, then its -accept) so that --stop and the port
    # refusal can recognise it if this listener is ever killed outright.
    printf '%s\n%s\n' "$srv" "$ACCEPT" > "$srvfile" 2>/dev/null || true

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
        size=$(file_size "$data" 2>/dev/null) || {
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

    if (( ! RAW )) && ! tar -tzf "$data" >/dev/null 2>&1; then
        finish failed "reason=received file failed archive verification"
        return 1
    fi

    local bytes sha
    bytes=$(file_size "$data") || {
        finish failed "reason=cannot read the size of ${OUTPUT}"
        return 1
    }
    if (( HOLD )); then
        # In the background, so that a --discard or --stop ends it at once
        # instead of waiting for a large file to be read.
        sha256sum < "$data" > "$certdir/sha" &
        hasher=$!
        wait "$hasher" || {
            hasher=''
            finish failed "reason=cannot read what was received"
            return 1
        }
        hasher=''
        sha=$(cut -d' ' -f1 "$certdir/sha")
    else
        sha=$(sha256sum "$OUTPUT" | cut -d' ' -f1)
    fi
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

# report_port_in_use: the refusal. The first line is the one callers match;
# the "holder:" lines after it say who has the port, read from /proc.
report_port_in_use() {
    local hp id lpid cmd
    echo "Error: Port $PORT is already in use" >&2
    hp="$(holder_pid "$PORT" || true)"
    if [[ -z "$hp" ]]; then
        echo "holder: not readable by this user" >&2
        return 0
    fi
    cmd="$(proc_cmd "$hp")"
    echo "holder: pid=${hp} command=${cmd}" >&2
    if id="$(srv_id_of "$hp")" && is_receiver_server "$hp"; then
        lpid="$(cat "${OUTPUT_DIR}/.agent-file-receive.${id}.pid" 2>/dev/null || true)"
        if alive_listener "$lpid"; then
            echo "holder: server of transfer ${id}, still in progress (listener pid ${lpid}); close it with --stop ${id} --output ${OUTPUT}" >&2
        else
            echo "holder: orphaned receiver server of transfer ${id}; close it with --stop ${id} --output ${OUTPUT}" >&2
        fi
    elif is_receiver_server "$hp"; then
        echo "holder: looks like a receiver server with no record in ${OUTPUT_DIR}; its transfer id is in the .agent-file-receive.<id>.srv file of the --output directory it was started with" >&2
    fi
}

if tcp_has listen "$PORT"; then
    report_port_in_use
    exit 2
fi

[[ -d "$OUTPUT_DIR" ]] || mkdir -p "$OUTPUT_DIR"
if (( HOLD )) && [[ -d "$OUTPUT" ]]; then
    echo "Error: --output is a directory" >&2
    exit 2
fi

# Held data whose caller never came back: gone once it is a day old, unless its
# listener is alive, whose own records are then kept as well (a transfer may be
# given days).
KEEP=()
for f in "$OUTPUT_DIR"/.agent-file-receive.*.part; do
    [[ -f "$f" && ! -L "$f" ]] || continue
    id="${f##*/.agent-file-receive.}"
    id="${id%.part}"
    [[ "$id" =~ ^[0-9a-f]{8,64}$ ]] || continue
    if alive_listener "$(cat "${OUTPUT_DIR}/.agent-file-receive.${id}.pid" 2>/dev/null || true)"; then
        KEEP+=(! -name ".agent-file-receive.${id}.*")
    elif [[ -n "$(find "$f" -mtime +1 2>/dev/null)" ]]; then
        rm -f -- "$f"
    fi
done

# Drop status files left by transfers more than a day old.
find "$OUTPUT_DIR" -maxdepth 1 \( -name '.agent-file-receive.*.status' \
    -o -name '.agent-file-receive.*.pid' \) ${KEEP[@]+"${KEEP[@]}"} -mtime +1 -delete 2>/dev/null || true
# ... and server records a day old whose server is gone (a live one is kept: it
# is how --stop and the refusal find an orphan).
for f in "$OUTPUT_DIR"/.agent-file-receive.*.srv; do
    [[ -f "$f" ]] || continue
    [[ -n "$(find "$f" -mtime +1 2>/dev/null)" ]] || continue
    [[ -d "/proc/$(sed -n 1p "$f" 2>/dev/null)" ]] || rm -f "$f"
done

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
    ${BIND:+--bind "$BIND"} ${RAW_OPT:+--raw} ${HOLD_OPT:+--hold} </dev/null >/dev/null 2>&1 &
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
