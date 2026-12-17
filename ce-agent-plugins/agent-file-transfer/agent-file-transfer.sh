#!/bin/bash
# agent-file-transfer - Send a file or directory as a gzip tar archive to a
# throwaway-TLS receiver (agent-file-receive), after pinning its certificate.
#
# Runs on the SENDING agent, called by ce-file-transfer or ce-collect-blob
# through ctrl-exec:
#
#   agent-file-transfer.sh --path <p> --dest <host:port> --cert-fingerprint <hex>
#                          [--timeout <seconds>] [--raw]
#
# --raw sends one regular file as it is (no tar, no gzip): --path must name a
# regular file, not a symlink and not a directory, and the map check is the
# same. Its size and sha256 are measured while it streams (one read). When
# <file>.sha256 lies beside it, that sidecar must be a regular file (not a
# link) the map permits, at most 4 KiB, holding one line: a sha256sum line
# ("<hex>  <name>" or "<hex> *<name>", the name's last component being the
# file's name) or the 64 hex digits alone. After the stream the file's
# sha256 is compared with it and the result is printed (sidecar:ok,
# sidecar:mismatch, sidecar:absent, sidecar:invalid); mismatch and invalid exit
# 1. An invalid sidecar is found before the connection is made, so nothing is
# sent. An empty file is refused (the receiver waits for data).
#
# What may be read: only what this host's map allows. The map is
#   /etc/ctrl-exec-agent/agent-file-transfer.conf   (or $AGENT_FILE_TRANSFER_MAP)
# one absolute path per line (a directory or a file), '#' comment lines and
# blank lines ignored. --path is resolved through symlinks (realpath) and
# must be one of those paths or lie below one. Anything else is refused before
# a connection is made, whatever the caller asks. The map must be owned by
# root and not group- or world-writable, or every call is refused. Paths in
# /etc/ctrl-exec-agent and /etc/ctrl-exec-dispatcher are never sent. Links
# inside a permitted directory are archived as links, never followed.
# The profile's run_as user adds a second limit (it can read only what the
# operating system lets it); the profile needs no writable list, because the
# archive is streamed and nothing is written to disk.
#
# Identity: the receiver's certificate is checked on the same TLS connection
# the archive is sent on. The handshake is made, the peer certificate's SHA-256
# fingerprint is compared with --cert-fingerprint (which the dispatcher took
# from the receiver through its authenticated ctrl-exec channel), and only a
# match lets the first byte of the archive go. A mismatch sends nothing.
#
# Output: on success, stdout carries
#   size:<bytes>       size of the archive stream
#   sha256:<hex>       SHA-256 of the archive stream
#   sidecar:<result>   with --raw only: ok, mismatch, absent or invalid
# Exit 0 sent, 1 refused or failed, 2 bad usage or missing tool.

set -euo pipefail

# Discard stdin - context not needed
exec 0</dev/null

MAP="${AGENT_FILE_TRANSFER_MAP:-/etc/ctrl-exec-agent/agent-file-transfer.conf}"
PROTECTED=(/etc/ctrl-exec-agent /etc/ctrl-exec-dispatcher)

usage() {
    cat >&2 <<EOF
Usage: agent-file-transfer.sh --path <path> --dest <host:port> --cert-fingerprint <hex> [--timeout <s>] [--raw]

  --path <path>               File or directory to send (must be permitted by the host's map)
  --dest <host:port>          The receiver (an IPv6 address in brackets: [::1]:9000)
  --cert-fingerprint <hex>    SHA-256 fingerprint of the receiver's certificate
  --timeout <s>               Seconds for the whole transfer (default 300)
  --raw                       Send one regular file as it is (no tar); check <file>.sha256 if present
EOF
    exit 2
}

fail() {
    echo "Error: $*" >&2
    exit 1
}

for tool in openssl tar realpath sha256sum timeout; do
    command -v "$tool" >/dev/null 2>&1 || { echo "Error: '$tool' not found" >&2; exit 2; }
done

SRC=''
DEST=''
WANT_FP=''
TIMEOUT=300
RAW=0
SIDECAR_MAX=4096

while [[ $# -gt 0 ]]; do
    case "$1" in
        --path)             SRC="${2:-}"; shift 2 ;;
        --dest)             DEST="${2:-}"; shift 2 ;;
        --cert-fingerprint) WANT_FP="${2:-}"; shift 2 ;;
        --timeout)          TIMEOUT="${2:-}"; shift 2 ;;
        --raw)              RAW=1; shift ;;
        *) echo "Error: Unknown argument: $1" >&2; usage ;;
    esac
done

[[ -n "$SRC" ]]     || { echo "Error: --path is required" >&2; usage; }
[[ -n "$DEST" ]]    || { echo "Error: --dest is required" >&2; usage; }
[[ -n "$WANT_FP" ]] || { echo "Error: --cert-fingerprint is required" >&2; usage; }
[[ "$TIMEOUT" =~ ^[0-9]+$ && "$TIMEOUT" -gt 0 ]] || { echo "Error: --timeout must be a positive number" >&2; exit 2; }

# --dest: host:port. The host may not start with '-'; a bare IPv6 address is
# bracketed for openssl.
DEST_RE='^([][A-Za-z0-9._:-]+):([0-9]+)$'
[[ "$DEST" =~ $DEST_RE ]] || { echo "Error: --dest must be host:port" >&2; exit 2; }
DEST_HOST="${BASH_REMATCH[1]}"
DEST_PORT="${BASH_REMATCH[2]}"
[[ "$DEST_HOST" != -* ]] || { echo "Error: --dest host must not start with '-'" >&2; exit 2; }
if [[ "$DEST_HOST" == *:* && "$DEST_HOST" != \[* ]]; then
    DEST_HOST="[${DEST_HOST}]"
fi
(( DEST_PORT >= 1 && DEST_PORT <= 65535 )) || { echo "Error: --dest port out of range" >&2; exit 2; }

WANT_FP="$(echo "$WANT_FP" | tr -d ':' | tr '[:lower:]' '[:upper:]')"
[[ "$WANT_FP" =~ ^[0-9A-F]{64}$ ]] || { echo "Error: --cert-fingerprint must be a SHA-256 fingerprint (64 hex digits)" >&2; exit 2; }

# ---------------------------------------------------------------------------
# The map: is --path permitted?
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

[[ "$SRC" == /* ]] || fail "path not permitted"
REAL="$(realpath -e -- "$SRC" 2>/dev/null)" || fail "path not permitted"
is_protected "$REAL" && fail "path not permitted"
permitted "$REAL" || fail "path not permitted"

PARENT="$(dirname "$REAL")"
BASE="$(basename "$REAL")"

# ---------------------------------------------------------------------------
# --raw: one regular file, opened once, and its sidecar
# ---------------------------------------------------------------------------

# fd_is <fd> <real path>: the open descriptor is that path (so the file was
# not swapped for a link or another file between the checks and the open)
# and a regular file.
fd_is() {
    [[ "$(readlink "/proc/$$/fd/$1" 2>/dev/null)" == "$2" && -f "/proc/$$/fd/$1" ]]
}

SIDECAR=absent
SIDE_SHA=''
if (( RAW )); then
    [[ ! -L "$SRC" ]] || fail "--raw: the path is a symbolic link; give the file itself"
    [[ -f "$REAL" ]]  || fail "--raw: the path is not a regular file (a directory is sent without --raw)"
    { exec {FILE_FD}<"$REAL"; } 2>/dev/null || fail "--raw: cannot read the file"
    fd_is "$FILE_FD" "$REAL" || fail "--raw: the file changed while it was being opened"
    [[ -s "/proc/$$/fd/$FILE_FD" ]] || fail "--raw: the file is empty; nothing to send"

    # The sidecar is read only when it is a regular file in its own right (no
    # link, and inside the map); anything else is invalid, never followed.
    side="${REAL}.sha256"
    side_bad() { echo "Error: --raw: sidecar ${side}: $*" >&2; SIDECAR=invalid; }
    if [[ -L "$side" ]]; then
        side_bad "is a symbolic link; it is not read"
    elif [[ -e "$side" ]]; then
        if [[ ! -f "$side" ]]; then
            side_bad "is not a regular file"
        elif ! permitted "$side"; then
            side_bad "is not permitted by the map of this host (list the directory, or the sidecar too)"
        elif ! { exec {SIDE_FD}<"$side"; } 2>/dev/null; then
            side_bad "cannot be read"
        elif ! fd_is "$SIDE_FD" "$side"; then
            side_bad "changed while it was being opened"
        else
            side_size="$(stat -L -c '%s' "/proc/$$/fd/$SIDE_FD" 2>/dev/null)" || side_size=''
            side_text=''
            if [[ "$side_size" =~ ^[0-9]+$ ]] && (( side_size <= SIDECAR_MAX )); then
                side_text="$(head -c "$SIDECAR_MAX" <&"$SIDE_FD" | tr -d '\r')" || side_text=''
            fi
            exec {SIDE_FD}<&-
            side_lines=()
            while IFS= read -r l; do
                [[ "$l" =~ ^[[:space:]]*$ ]] || side_lines+=("$l")
            done <<< "$side_text"
            if ! [[ "$side_size" =~ ^[0-9]+$ ]] || (( side_size > SIDECAR_MAX )); then
                side_bad "is larger than ${SIDECAR_MAX} bytes"
            elif (( ${#side_lines[@]} != 1 )); then
                side_bad "must hold exactly one line"
            elif [[ "${side_lines[0]}" =~ ^[[:space:]]*([0-9A-Fa-f]{64})[[:space:]]*$ ]]; then
                SIDE_SHA="${BASH_REMATCH[1],,}"
            elif [[ "${side_lines[0]}" =~ ^([0-9A-Fa-f]{64})\ [\ *](.+)$ ]]; then
                SIDE_SHA="${BASH_REMATCH[1],,}"
                side_name="${BASH_REMATCH[2]}"
                if [[ "${side_name##*/}" != "$BASE" ]]; then
                    SIDE_SHA=''
                    side_bad "names another file ('${side_name}', not '${BASE}')"
                fi
            else
                side_bad "is not a sha256sum line or 64 hex digits"
            fi
            [[ "$SIDECAR" == invalid ]] || SIDECAR=present
        fi
    fi
    if [[ "$SIDECAR" == invalid ]]; then
        echo "sidecar:invalid"
        exit 1
    fi
fi

# ---------------------------------------------------------------------------
# Connect, pin, stream
# ---------------------------------------------------------------------------

# One connection throughout. s_client prints the peer certificate once the
# handshake is done and reads the archive only from its stdin, so nothing is
# sent until this script has compared the fingerprint and writes to it.
coproc SC {
    exec timeout "$TIMEOUT" openssl s_client -connect "${DEST_HOST}:${DEST_PORT}" \
        -showcerts -no_ign_eof -nocommands 2>/dev/null
}
# shellcheck disable=SC2153  # SC_PID is set by coproc
S_PID="$SC_PID"
# bash closes a coproc's own descriptors in every subshell, so work on
# duplicates (substitutions and background jobs below inherit those) and drop
# the originals.
ORIG_OUT="${SC[0]}"
ORIG_IN="${SC[1]}"
exec {SC_OUT}<&"$ORIG_OUT" {SC_IN}>&"$ORIG_IN"
exec {ORIG_OUT}<&- {ORIG_IN}>&-

cleanup() {
    kill "$S_PID" 2>/dev/null || true
}
trap cleanup EXIT

CERT=''
in_cert=0
while IFS= read -r -t 15 line <&"$SC_OUT"; do
    if [[ "$line" == "-----BEGIN CERTIFICATE-----" ]]; then
        in_cert=1
    fi
    if (( in_cert )); then
        CERT+="${line}"$'\n'
        [[ "$line" == "-----END CERTIFICATE-----" ]] && break
    fi
done

[[ -n "$CERT" && "$CERT" == *"-----END CERTIFICATE-----"* ]] \
    || fail "could not retrieve the receiver's certificate from ${DEST_HOST}:${DEST_PORT}"

GOT_FP="$(printf '%s' "$CERT" | openssl x509 -fingerprint -sha256 -noout 2>/dev/null \
    | sed 's/.*Fingerprint=//' | tr -d ':' | tr '[:lower:]' '[:upper:]')" || true

if [[ "$GOT_FP" != "$WANT_FP" ]]; then
    echo "Error: receiver certificate fingerprint mismatch - nothing sent" >&2
    echo "  Expected: $WANT_FP" >&2
    echo "  Got:      ${GOT_FP:-none}" >&2
    exit 1
fi

# Keep draining the connection's output so s_client never blocks on it.
cat <&"$SC_OUT" >/dev/null 2>&1 {SC_IN}>&- &
DRAIN_PID=$!

# Stream the archive (or, with --raw, the file's own bytes, read once); fd 3
# (the capture pipe of the substitution) gets the byte count and the sha256 of
# the stream. Nothing is written to disk.
rc=0
if (( RAW )); then
    COUNTS="$( {
        tee >(wc -c >&3) >(sha256sum >&3) <&"$FILE_FD" >&"$SC_IN"
    } 3>&1 )" || rc=$?
    exec {FILE_FD}<&-
else
    COUNTS="$( {
        tar -czf - -C "$PARENT" -- "$BASE" \
            | tee >(wc -c >&3) >(sha256sum >&3) >&"$SC_IN"
    } 3>&1 )" || rc=$?
fi

# Close our side: s_client then ends the connection (-no_ign_eof).
exec {SC_IN}>&-

wait "$DRAIN_PID" 2>/dev/null || true
wait "$S_PID" 2>/dev/null || true

(( rc == 0 )) || fail "archiving or sending failed (exit $rc)"

SIZE="$(echo "$COUNTS" | grep -E '^[0-9]+$' | head -1)" || true
SHA="$(echo "$COUNTS" | grep -E '^[0-9a-f]{64} ' | head -1 | cut -d' ' -f1)" || true
[[ -n "$SIZE" && -n "$SHA" ]] || fail "could not measure the archive stream"

echo "size:${SIZE}"
echo "sha256:${SHA}"

if (( RAW )); then
    if [[ "$SIDECAR" == absent ]]; then
        echo "sidecar:absent"
    elif [[ "$SHA" == "$SIDE_SHA" ]]; then
        echo "sidecar:ok"
    else
        echo "sidecar:mismatch"
        echo "Error: --raw: the file does not match its sidecar ${REAL}.sha256 (sidecar ${SIDE_SHA}, file ${SHA})" >&2
        exit 1
    fi
fi
