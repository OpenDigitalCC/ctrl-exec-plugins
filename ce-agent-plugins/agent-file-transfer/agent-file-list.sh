#!/bin/bash
# agent-file-list - List the files in one directory this host's map permits:
# name, size and time only.
#
#   agent-file-list.sh --dir <absolute directory> [--all] [--json]
#
# Read-only. Not recursive. Lists regular files, never links, and never opens
# a file: size and time come from the directory entry's own attributes.
#
# Default: the files that are ready to be sent, i.e. not empty and with a
# regular, non-link <name>.sha256 beside them. The .sha256 files themselves
# are not listed.
#   --all    every regular file (for the receiving side: what it holds)
#   --json   {"files":[{"name":"...","size":n,"mtime":n}, ...]}
# The receiver's own .agent-file-receive.* files are never listed.
#
# Text output is one line per file, in name order (byte order):
#   <size in bytes> TAB <mtime, epoch seconds> TAB <name>
#
# A name that cannot be carried is left out and reported on stderr, and the
# exit is then 3; the other names are still listed. That is a name holding a
# control character, or one that is not valid UTF-8 (ctrl-exec carries output
# as UTF-8 text, so such a name would arrive changed).
#
# What may be listed: the same map and the same rules as agent-file-transfer.sh
# (its header has them in full). The directory itself must be permitted: a map
# entry, or below one. The map check below is the same code as there; the test
# suite compares the two.
#
# Exit 0 listed (an empty list included), 1 refused or failed, 2 bad usage or
# missing tool, 3 listed but with names left out.

set -euo pipefail

# Discard stdin - context not needed
exec 0</dev/null

# Names are bytes here: one byte is one character in every test below.
export LC_ALL=C

MAP="${AGENT_FILE_TRANSFER_MAP:-/etc/ctrl-exec-agent/agent-file-transfer.conf}"
PROTECTED=(/etc/ctrl-exec-agent /etc/ctrl-exec-dispatcher)

usage() {
    cat >&2 <<EOF
Usage: agent-file-list.sh --dir <dir> [--all] [--json]

  --dir <dir>   Absolute directory to list (must be permitted by the host's map)
  --all         Every regular file (default: only files with a <name>.sha256 beside them)
  --json        JSON output (default: size, mtime and name, separated by tabs)
EOF
    exit 2
}

fail() {
    echo "Error: $*" >&2
    exit 1
}

DIR=''
ALL=0
JSON=0

while [[ $# -gt 0 ]]; do
    case "$1" in
        --dir)  [[ $# -ge 2 ]] || { echo "Error: --dir needs a value" >&2; usage; }
                DIR="$2"; shift 2 ;;
        --all)  ALL=1; shift ;;
        --json) JSON=1; shift ;;
        *) printf 'Error: Unknown argument: %q\n' "$1" >&2; usage ;;
    esac
done

[[ -n "$DIR" ]] || { echo "Error: --dir is required" >&2; usage; }

for tool in realpath stat find; do
    command -v "$tool" >/dev/null 2>&1 || { echo "Error: '$tool' not found" >&2; exit 2; }
done
find / -maxdepth 0 -printf '' >/dev/null 2>&1 \
    || { echo "Error: this host's 'find' is not GNU find - install findutils" >&2; exit 2; }

# ---------------------------------------------------------------------------
# The map: is --dir permitted? (the same functions as agent-file-transfer.sh)
# ---------------------------------------------------------------------------

# check_map: refuse a map that is missing, not root-owned or writable by
# anyone else (the test suite sets AGENT_FILE_TRANSFER_ALLOW_NONROOT=1).
check_map() {
    local owner mode
    [[ -f "$MAP" ]] || fail "no map of permitted paths on this host ($MAP), or user $(id -un) cannot reach it"
    owner="$(stat -c '%u' "$MAP")"
    mode="$(stat -c '%a' "$MAP")"
    if [[ "${AGENT_FILE_TRANSFER_ALLOW_NONROOT:-}" != 1 && "$owner" != 0 ]]; then
        fail "the map of permitted paths is not owned by root"
    fi
    (( (8#$mode & 8#022) == 0 )) || fail "the map of permitted paths is group- or world-writable"
}

# is_protected <real path>: under a directory this script never sends.
is_protected() {
    local p="$1" d
    for d in "${PROTECTED[@]}"; do
        [[ "$p" == "$d" || "$p" == "$d"/* ]] && return 0
    done
    return 1
}

# permitted <real path>: 0 when the path is a map entry or below one.
permitted() {
    local real="$1" line root rroot
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line#"${line%%[![:space:]]*}"}"
        line="${line%"${line##*[![:space:]]}"}"
        [[ -n "$line" && "$line" != \#* ]] || continue
        [[ "$line" == /* && "$line" != *..* && "$line" != / ]] \
            || fail "the map of permitted paths has an entry that is not an absolute path ('/' and '..' are refused)"
        rroot="$(realpath -e -- "$line" 2>/dev/null)" || continue
        is_protected "$rroot" && fail "the map of permitted paths names a protected directory"
        root="${rroot%/}"
        if [[ "$real" == "$rroot" || "$real" == "$root"/* ]]; then
            return 0
        fi
    done < "$MAP"
    return 1
}

check_map

[[ "$DIR" == /* ]] || fail "path not permitted"
REAL="$(realpath -e -- "$DIR" 2>/dev/null)" || fail "path not permitted"
is_protected "$REAL" && fail "path not permitted"
permitted "$REAL" || fail "path not permitted"
[[ -d "$REAL" ]] || fail "not a directory"

# Go there and confirm it is still the directory that was checked: from here
# on everything is relative to it, so swapping the path for a link changes
# nothing.
{ cd -P -- "$REAL"; } 2>/dev/null || fail "cannot enter the directory"
[[ "$(pwd -P)" == "$REAL" ]] || fail "the directory changed while it was being opened"

# ---------------------------------------------------------------------------
# Names
# ---------------------------------------------------------------------------

# utf8_ok <string>: every byte above 0x7f is part of a valid UTF-8 character.
utf8_ok() {
    local s="$1"
    while [[ "$s" == *[$'\x80'-$'\xff']* ]]; do
        s="${s#"${s%%[$'\x80'-$'\xff']*}"}"
        case "$s" in
            [$'\xc2'-$'\xdf'][$'\x80'-$'\xbf']*)                              s="${s:2}" ;;
            $'\xe0'[$'\xa0'-$'\xbf'][$'\x80'-$'\xbf']*)                       s="${s:3}" ;;
            $'\xed'[$'\x80'-$'\x9f'][$'\x80'-$'\xbf']*)                       s="${s:3}" ;;
            $'\xed'*)                                                         return 1 ;;
            [$'\xe1'-$'\xef'][$'\x80'-$'\xbf'][$'\x80'-$'\xbf']*)             s="${s:3}" ;;
            $'\xf0'[$'\x90'-$'\xbf'][$'\x80'-$'\xbf'][$'\x80'-$'\xbf']*)      s="${s:4}" ;;
            [$'\xf1'-$'\xf3'][$'\x80'-$'\xbf'][$'\x80'-$'\xbf'][$'\x80'-$'\xbf']*) s="${s:4}" ;;
            $'\xf4'[$'\x80'-$'\x8f'][$'\x80'-$'\xbf'][$'\x80'-$'\xbf']*)      s="${s:4}" ;;
            *) return 1 ;;
        esac
    done
    return 0
}

LEFT_OUT=0
# left_out <name> <why>: report a name that cannot be listed, quoted so that
# the report itself is plain text.
left_out() {
    local q
    printf -v q '%q' "$1"
    echo "Error: a name was left out ($2): ${q:0:300}" >&2
    LEFT_OUT=1
}

# ---------------------------------------------------------------------------
# List
# ---------------------------------------------------------------------------

# One read of the directory: regular files only (-type f is false for a link),
# NUL-separated because a name may hold anything else. A directory that cannot
# be read is a failure, never an empty list.
mapfile -d '' -t ENTRIES < <(
    exec find . -ignore_readdir_race -mindepth 1 -maxdepth 1 -type f -printf '%s %Ts %f\0'
)
wait "$!" || fail "cannot read the directory"

# Keyed by "/<name>": a file may be called "@" or "*", which are not plain keys.
declare -A SIZE=() MTIME=()
NAMES=()
for e in ${ENTRIES[@]+"${ENTRIES[@]}"}; do
    size="${e%% *}"; e="${e#* }"
    mtime="${e%% *}"; name="${e#* }"
    [[ "$size" =~ ^[0-9]+$ && "$mtime" =~ ^-?[0-9]+$ ]] || fail "cannot read the directory"
    [[ "$name" != .agent-file-receive.* ]] || continue
    SIZE["/$name"]="$size"
    MTIME["/$name"]="$mtime"
    NAMES+=("$name")
done

PICKED=()
for name in ${NAMES[@]+"${NAMES[@]}"}; do
    if (( ! ALL )); then
        [[ "$name" != *.sha256 ]] || continue
        [[ "${SIZE["/$name"]}" != 0 && -n "${SIZE["/${name}.sha256"]:-}" ]] || continue
    fi
    # (0xC2 is only ever the first byte of U+0080-U+00BF.)
    if [[ "$name" == *[[:cntrl:]]* || "$name" == *$'\xc2'[$'\x80'-$'\x9f']* ]]; then
        left_out "$name" "it holds a control character"
    elif ! utf8_ok "$name"; then
        left_out "$name" "it is not valid UTF-8 text"
    else
        PICKED+=("$name")
    fi
done

# No name holds a newline now, so sort's lines are whole names.
if (( ${#PICKED[@]} > 1 )); then
    mapfile -t PICKED < <(printf '%s\n' "${PICKED[@]}" | sort)
fi

json_text() {
    local s="$1"
    s="${s//\\/\\\\}"
    s="${s//\"/\\\"}"
    printf '"%s"' "$s"
}

if (( JSON )); then
    printf '{"files":['
    sep=''
    for name in ${PICKED[@]+"${PICKED[@]}"}; do
        printf '%s\n{"name":' "$sep"
        json_text "$name"
        printf ',"size":%s,"mtime":%s}' "${SIZE["/$name"]}" "${MTIME["/$name"]}"
        sep=','
    done
    printf ']}\n'
else
    for name in ${PICKED[@]+"${PICKED[@]}"}; do
        printf '%s\t%s\t%s\n' "${SIZE["/$name"]}" "${MTIME["/$name"]}" "$name"
    done
fi

(( LEFT_OUT == 0 )) || exit 3
exit 0
