#!/usr/bin/env bash
# collect-files.sh
# Collects finished files from a directory of one ctrl-exec agent into a
# directory of another. The files go straight from agent to agent; nothing
# passes through this host.
#
# One collection is one copy of this script and its .conf, under a name of
# their own: exports-nightly.sh reads exports-nightly.conf beside it. The
# script is the same in every copy.
#
# conf keys (all but schedule and background are required):
#   schedule   = <cron expression>   read by run-jobs
#   background = yes                 read by run-jobs: do not hold up other jobs
#   from       = <agent>             the agent that has the files
#   from_dir   = <directory>         where they are
#   to         = <agent>             the agent that gets them, by a name or
#                                    address the sending agent can connect to
#   to_dir     = <directory>         where they go
#   port       = <port>              the receiver's port for this collection
#   timeout    = <seconds>           for one file; enough for the largest
#
# A run:
#   1. asks <from> for the files that are ready: not empty, with a <name>.sha256
#      beside them;
#   2. asks <to> for every file it has in to_dir;
#   3. takes the ready files in name order. One that <to> has, with the same
#      size, is skipped. One that <to> has with another size is an error: it is
#      not sent, and nothing is overwritten. Any other is sent with
#      ce-file-transfer --raw, which puts it under its final name only when it
#      arrived whole and matches its .sha256.
# One file that fails does not stop the others.
#
# Exits 0 when every ready file is at <to> (also when there is none), 1 when
# anything failed: a list call, a name that could not be listed, or a file.
# Details are in syslog, errors also on stderr; the last line on stdout is the
# summary.
#
# Reaches the API as ctrl-exec-cli and ce-file-transfer do, from the
# environment they share: CTRL_EXEC_API_URL or CTRL_EXEC_API_SOCKET,
# CTRL_EXEC_TOKEN, CTRL_EXEC_USERNAME.
#
# Environment overrides:
#   CE_LIST_SCRIPT  agent script that lists a directory (default: agent-file-list)
#   LOCK_TRIES      attempts at a list call refused because the script is
#                   already running on that agent (default: 15, 2 s apart)

set -euo pipefail

JOB="$(basename "$0" .sh)"
CONF_FILE="$(dirname "$0")/${JOB}.conf"
SYSLOG_TAG="run-jobs.${JOB}"
CE_LIST_SCRIPT="${CE_LIST_SCRIPT:-agent-file-list}"
LOCK_TRIES="${LOCK_TRIES:-15}"

sent=0
skipped=0
failed=0
bytes=0

# No line may carry the token, whatever a tool printed.
clean() {
    local text="$1"
    [[ -z "${CTRL_EXEC_TOKEN:-}" ]] || text="${text//"$CTRL_EXEC_TOKEN"/<token>}"
    printf '%s' "$text"
}

log_info()  { logger -t "$SYSLOG_TAG" -p local0.info -- "$(clean "$1")" 2>/dev/null || true; }
log_error() {
    local line
    line="$(clean "$1")"
    logger -t "$SYSLOG_TAG" -p local0.err -- "$line" 2>/dev/null || true
    printf 'Error: %s\n' "$line" >&2
}

finish() {
    local summary="complete: sent $sent, skipped $skipped, failed $failed, bytes $bytes"
    log_info "$summary"
    echo "$summary"
    if (( failed > 0 )); then
        exit 1
    fi
    exit 0
}

# ---------------------------------------------------------------------------
# Configuration: every key is checked before anything is called
# ---------------------------------------------------------------------------

conf_error() {
    log_error "$1 in $CONF_FILE"
    (( ++failed ))
}

if [[ ! -r "$CONF_FILE" ]]; then
    log_error "cannot read $CONF_FILE (the job reads the .conf that has its own name)"
    failed=1
    finish
fi

declare -A conf=()
while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ ! "$line" =~ ^[[:space:]]*(#|$) ]] || continue
    if [[ ! "$line" =~ ^[[:space:]]*([A-Za-z_]+)[[:space:]]*=[[:space:]]*(.*)$ ]]; then
        conf_error "bad line '$line'"
        continue
    fi
    key="${BASH_REMATCH[1]}"
    value="${BASH_REMATCH[2]}"
    value="${value%"${value##*[![:space:]]}"}"
    case "$key" in
        schedule|runat|background) ;;   # for run-jobs
        from|from_dir|to|to_dir|port|timeout)
            [[ -z "${conf[$key]+set}" ]] || conf_error "$key is set more than once"
            conf[$key]="$value"
            ;;
        *)  conf_error "unknown key '$key'" ;;
    esac
done < "$CONF_FILE"

for key in from from_dir to to_dir port timeout; do
    [[ -n "${conf[$key]:-}" ]] || conf_error "no $key"
done

# check_agent KEY, check_dir KEY
check_agent() {
    [[ -z "${conf[$1]:-}" || "${conf[$1]}" =~ ^[A-Za-z0-9][A-Za-z0-9._:-]*$ ]] \
        || conf_error "$1 '${conf[$1]}' is not an agent name"
}
check_dir() {
    local d="${conf[$1]:-}"
    [[ -n "$d" ]] || return 0
    if [[ "$d" != /* || "$d" == *[[:cntrl:]]* || "$d/" == */../* || "$d/" == */./* ]]; then
        conf_error "$1 '$d' is not a plain absolute path"
        return 0
    fi
    while [[ "$d" == */ ]]; do d="${d%/}"; done
    [[ -n "$d" ]] || conf_error "$1 must not be /"
    conf[$1]="$d"
}
check_agent from
check_agent to
check_dir from_dir
check_dir to_dir
if [[ -n "${conf[port]:-}" ]] \
    && { [[ ! "${conf[port]}" =~ ^[1-9][0-9]{0,4}$ ]] || (( conf[port] > 65535 )); }; then
    conf_error "port '${conf[port]}' is not a port (1-65535)"
fi
if [[ -n "${conf[timeout]:-}" && ! "${conf[timeout]}" =~ ^[1-9][0-9]{0,6}$ ]]; then
    conf_error "timeout '${conf[timeout]}' is not a number of seconds"
fi

for tool in ctrl-exec-cli ce-file-transfer jq curl; do
    command -v "$tool" > /dev/null 2>&1 || {
        log_error "$tool not found in PATH on this host"
        (( ++failed ))
    }
done

(( failed == 0 )) || finish

from="${conf[from]}"
from_dir="${conf[from_dir]}"
to="${conf[to]}"
to_dir="${conf[to_dir]}"

# ---------------------------------------------------------------------------
# Calls
# ---------------------------------------------------------------------------

WORK="$(mktemp -d)"
CHILD=''
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

# Told to stop: pass it on, and let ce-file-transfer discard what it was sending
stop() {
    trap '' TERM INT
    if [[ -n "$CHILD" ]]; then
        kill -TERM "$CHILD" 2>/dev/null || true
        wait "$CHILD" 2>/dev/null || true
    fi
    log_error "stopped before the end"
    echo "complete: stopped; sent $sent, skipped $skipped, failed $failed, bytes $bytes"
    exit 143
}
trap stop TERM INT

# call COMMAND...: run it with stdout in $WORK/out and stderr in $WORK/err.
# In the background, so that a signal is acted on while it runs.
call() {
    local rc=0
    "$@" < /dev/null > "$WORK/out" 2> "$WORK/err" &
    CHILD=$!
    wait "$CHILD" || rc=$?
    CHILD=''
    return "$rc"
}

# reason FILE...: the last lines of the files as one line
reason() {
    cat -- "$@" 2>/dev/null | grep -v '^[[:space:]]*$' | grep -v '^==> ' | tail -n 4 \
        | cut -c1-300 | tr '\n' ' ' | tr -d '\000-\037' | sed 's/ *$//' || true
}

# explain_missing AGENT TEXT: name the agent script that ctrl-exec would not run
explain_missing() {
    local script
    [[ "$2" == *"script not permitted"* ]] || return 0
    for script in "$CE_LIST_SCRIPT" agent-file-transfer agent-file-receive; do
        if [[ "$2" == *"$script"* ]]; then
            log_error "$script is missing on $1: install it there and add it to that agent's scripts.conf"
            return 0
        fi
    done
}

# list AGENT DIR FILE [ARG]: the files in DIR of AGENT, as "<size> TAB <name>"
# lines in FILE. Returns 1 when there is no list. Names that the agent had to
# leave out are a failure of the run, but the others are listed.
list() {
    local agent="$1" dir="$2" file="$3" why ex try rc
    shift 3
    for (( try = 1; ; try++ )); do
        rc=0
        call ctrl-exec-cli run "$agent" --script "$CE_LIST_SCRIPT" --json -- \
            --dir "$dir" --json "$@" || rc=$?
        # One script of an agent runs at a time; another collection may be asking
        if (( rc != 0 && try < LOCK_TRIES )) && grep -q '^Lock conflict' "$WORK/err"; then
            sleep 2 &
            CHILD=$!
            wait "$CHILD" || true
            CHILD=''
            continue
        fi
        break
    done
    ex="$(jq -r '.results[0].exit // ""' "$WORK/out" 2>/dev/null)" || ex=''
    if (( rc != 0 )) || [[ "$ex" != 0 && "$ex" != 3 ]]; then
        why="$(jq -r '.results[0] | (.stderr // ""), (.error // "")' "$WORK/out" 2>/dev/null)" || why=''
        printf '%s\n' "$why" > "$WORK/why"
        why="$(reason "$WORK/why" "$WORK/err")"
        log_error "cannot list $dir on $agent: ${why:-no answer (exit ${ex:-unknown})}"
        explain_missing "$agent" "$CE_LIST_SCRIPT $why"
        return 1
    fi
    # What an agent answers is input like any other: a name that is not a plain
    # file name must not become part of a path.
    if ! jq -e -r '.results[0].stdout | fromjson | .files
            | if type != "array" then error("no list") else . end
            | (.[] | if (.name | type) == "string" and (.size | type) == "number"
                        and .size >= 0 and .size == (.size | floor)
                        and (.name | test("^$|^\\.\\.?$|/|[\u0000-\u001f\u007f-\u009f]") | not)
                     then "\(.size)\t\(.name)" else error("bad entry") end), "end"' \
            "$WORK/out" > "$file" 2>/dev/null; then
        log_error "cannot list $dir on $agent: its answer is not a list of files"
        return 1
    fi
    if [[ "$ex" == 3 ]]; then
        jq -r '.results[0].stderr // ""' "$WORK/out" > "$WORK/why" 2>/dev/null || true
        log_error "some names in $dir on $agent cannot be listed and were left out: $(reason "$WORK/why")"
        (( ++failed ))
    fi
}

# ---------------------------------------------------------------------------
# The run
# ---------------------------------------------------------------------------

log_info "collecting: $from:$from_dir to $to:$to_dir"

if ! list "$from" "$from_dir" "$WORK/ready"; then
    (( ++failed ))
    finish
fi
if ! list "$to" "$to_dir" "$WORK/held" --all; then
    (( ++failed ))
    finish
fi

# Keyed by "/<name>": a file may be called "@" or "*", which are not plain keys.
# The last line of a list is "end", without a tab.
declare -A held=()
while IFS= read -r line; do
    [[ "$line" == *$'\t'* ]] || continue
    held["/${line#*$'\t'}"]="${line%%$'\t'*}"
done < "$WORK/held"

while IFS= read -r line <&3; do
    [[ "$line" == *$'\t'* ]] || continue
    size="${line%%$'\t'*}"
    name="${line#*$'\t'}"
    have="${held["/$name"]:-}"

    if [[ "$have" == "$size" ]]; then
        (( ++skipped ))
        continue
    fi
    if [[ -n "$have" ]]; then
        log_error "not sent: '$name' is already in $to_dir on $to with another size ($have bytes there, $size on $from)"
        (( ++failed ))
        continue
    fi

    log_info "sending: '$name' ($size bytes)"
    if call ce-file-transfer --raw --from "$from" --to "$to" \
        --path "$from_dir/$name" --output "$to_dir/$name" \
        --port "${conf[port]}" --timeout "${conf[timeout]}"; then
        log_info "sent: '$name' ($size bytes)"
        (( ++sent ))
        (( bytes += size ))
        continue
    fi
    why="$(reason "$WORK/err")"
    log_error "failed: '$name' - ${why:-ce-file-transfer gave no reason}"
    case "$why" in
        *"agent-file-receive on "*) explain_missing "$to" "$why" ;;
        *) explain_missing "$from" "$why" ;;
    esac
    (( ++failed ))
done 3< "$WORK/ready"

finish
