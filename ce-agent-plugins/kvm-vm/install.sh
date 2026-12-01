#!/bin/sh
# Install the kvm-vm plugin on a ctrl-exec agent on a Debian KVM host.
#
#   install.sh [--script-dir DIR] [--dry-run]
#
# Run as root on the host, from a copy of this plugin folder (the agent-plugins
# .deb puts one in /usr/share/ctrl-exec/plugins/ce-agent-plugins/kvm-vm).
# --script-dir is where the agent scripts go (default /opt/ctrl-exec-scripts).
# --dry-run checks everything and changes nothing.
#
# Nothing a host already has is overwritten without being asked: an existing
# scripts.conf entry for one of our names is never changed (only reported),
# and only our own scripts are replaced when they differ. agent.conf is never
# edited: a missing [profile kvm-vm-read] or [profile kvm-vm] is reported with
# the snippet to add. The scripts share a library, installed next to them in
# <script-dir>/kvm-vm-lib/; each script's schema sidecar
# (<script>.sh.schema.json, 644) goes beside it. The plugin's state folder
# /var/lib/ctrl-exec-kvm-vm (records/ 755, tmp/ snapshots/ import/ 700) is
# created when missing.
#
# POSIX sh. Test-only environment (the test suite uses these; leave them
# unset):
#   KVMVM_INSTALL_ROOT=DIR  prefix for /etc, /var/lib and the default script dir
#   KVMVM_ALLOW_NONROOT=1   skip the root check and do not chown to root
#   KVMVM_TOOL_PATH=DIR     look for the tools here only (and look for OVMF
#                           under KVMVM_INSTALL_ROOT)

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="${KVMVM_INSTALL_ROOT:-}"
SCRIPT_DIR_HOST=/opt/ctrl-exec-scripts
DRY=0
while [ $# -gt 0 ]; do
    case "$1" in
        --script-dir)
            [ -n "${2:-}" ] || { echo "install.sh: --script-dir needs a directory" >&2; exit 2; }
            case "$2" in /*) ;; *) echo "install.sh: --script-dir must be an absolute path" >&2; exit 2 ;; esac
            SCRIPT_DIR_HOST="${2%/}"; shift ;;
        --dry-run) DRY=1 ;;
        *) echo "usage: install.sh [--script-dir DIR] [--dry-run]" >&2; exit 2 ;;
    esac
    shift
done
SCRIPT_DIR="$ROOT$SCRIPT_DIR_HOST"
AGENT_DIR="$ROOT/etc/ctrl-exec-agent"
STATE_HOST=/var/lib/ctrl-exec-kvm-vm
STATE="$ROOT$STATE_HOST"
READS="kvm-vm-host-info kvm-vm-list kvm-vm-host-devices"
ROOTS="kvm-vm-console-log kvm-vm-define kvm-vm-power kvm-vm-autostart kvm-vm-disk-change kvm-vm-device-change"
SCRIPTS="$READS $ROOTS"
LIBDIR=kvm-vm-lib
LIB=kvm-vm-lib.sh
P_READ=kvm-vm-read
P_ROOT=kvm-vm

CHANGED=0 WARNED=0 FAILED=0
say() { printf '%s %s\n' "$1" "$2"; }
ok() { say ok "$1"; }
changed() {
    CHANGED=$((CHANGED + 1))
    if [ "$DRY" = 1 ]; then say changed "$1 (dry-run: not done)"; else say changed "$1"; fi
}
warn() { WARNED=$((WARNED + 1)); say warn "$1"; }
fail() { FAILED=$((FAILED + 1)); say FAIL "$1"; }
own_root() { [ -n "${KVMVM_ALLOW_NONROOT:-}" ] || chown root:root "$1"; }

profile_of() {
    case " $READS " in *" $1 "*) echo "$P_READ" ;; *) echo "$P_ROOT" ;; esac
}
# the scripts.conf options of a script, after its path
opts_of() {
    if [ "$1" = kvm-vm-console-log ]; then
        echo "profile=$P_ROOT output=confidential"
    else
        echo "profile=$(profile_of "$1")"
    fi
}

profile_snippet() {
    cat <<EOT
  [profile $P_READ]
  # the reads: libvirt's read-only socket is open to any local user, and
  # /sys, /proc and the plugin's records are world-readable; no root, no caps
  run_as = nobody
  no_new_privileges = yes

  [profile $P_ROOT]
  # no run_as: the changes and the console log run as root (qemu:///system
  # read-write, the root-owned console log, the plugin's state); no caps:
  # virsh asks libvirtd, which does the work
  writable = $STATE_HOST
  no_new_privileges = yes
EOT
}

# install_file SRC DEST LABEL [MODE]: copy SRC to DEST (root:root, MODE 755,
# or 644 for a file that is read, never run) unless it is already the same;
# DEST's folder exists.
install_file() {
    src="$1" dest="$2" label="$3" mode="${4:-755}"
    if [ ! -f "$src" ]; then
        fail "$src missing from this copy of the plugin"
        return
    fi
    if [ -f "$dest" ] && cmp -s "$src" "$dest" && { [ "$mode" != 755 ] || [ -x "$dest" ]; }; then
        ok "$label is current"
        return
    fi
    what="installed $label"
    [ -e "$dest" ] && what="replaced $label"
    if [ "$DRY" = 0 ]; then
        if ! { cp "$src" "$dest.new.$$" && chmod "$mode" "$dest.new.$$" && own_root "$dest.new.$$" && mv -f "$dest.new.$$" "$dest"; }; then
            rm -f "$dest.new.$$"
            fail "could not install $dest"
            return
        fi
    fi
    changed "$what"
}

# make_dir DIR MODE: create the folder (root:root) when missing
make_dir() {
    if [ -d "$1" ]; then
        return
    fi
    if [ "$DRY" = 0 ]; then
        if ! { mkdir -p "$1" && chmod "$2" "$1" && own_root "$1"; }; then
            fail "could not create ${1#"$ROOT"}"
            return
        fi
    fi
    changed "created ${1#"$ROOT"} ($2)"
}

# 1. root
if [ "$(id -u)" != 0 ] && [ -z "${KVMVM_ALLOW_NONROOT:-}" ] && [ "$DRY" = 0 ]; then
    fail "must run as root (or use --dry-run)"
    exit 1
fi

# 2. the host: Debian with libvirt and QEMU
if [ -f "$ROOT/etc/debian_version" ]; then
    ok "Debian $(cat "$ROOT/etc/debian_version")"
else
    warn "no /etc/debian_version: the scripts are written for Debian (libvirt, QEMU, OVMF)"
fi
if [ -z "$ROOT" ] || [ -n "${KVMVM_TOOL_PATH:-}" ]; then
    for t in virsh qemu-system-x86_64 flock ip lspci; do
        if PATH="${KVMVM_TOOL_PATH:-$PATH:/usr/sbin:/sbin}" command -v "$t" > /dev/null 2>&1; then
            ok "$t found"
        else
            case "$t" in
                virsh) pkg="libvirt-clients (and libvirt-daemon-system for the daemon)" ;;
                qemu-system-x86_64) pkg=qemu-system-x86 ;;
                flock) pkg="util-linux (REQUIRED: every change takes the plugin's lock)" ;;
                ip) pkg=iproute2 ;;
                lspci) pkg="pciutils (optional: device names in kvm-vm-host-devices)" ;;
            esac
            warn "$t not found: install the Debian package $pkg"
        fi
    done
    if [ -f "$ROOT/usr/share/OVMF/OVMF_CODE_4M.fd" ] && [ -f "$ROOT/usr/share/OVMF/OVMF_VARS_4M.fd" ]; then
        ok "OVMF found"
    else
        warn "OVMF_CODE_4M.fd/OVMF_VARS_4M.fd not found: install the Debian package ovmf (firmware uefi is refused without it)"
    fi
fi

# 3. script_dirs: an agent.conf that limits where scripts may live refuses
#    ours anywhere else, so stop before changing anything
AC="$AGENT_DIR/agent.conf"
SD=''
[ -f "$AC" ] && SD="$(sed -n 's/^[[:space:]]*script_dirs[[:space:]]*=[[:space:]]*\([^#[:space:]]*\).*/\1/p' "$AC" | tail -n 1)"
if [ -n "$SD" ]; then
    inside=0
    rest="$SD:"
    while [ -n "$rest" ]; do
        d="${rest%%:*}"
        rest="${rest#*:}"
        d="${d%/}"
        [ -n "$d" ] || continue
        case "$SCRIPT_DIR_HOST/" in "$d"/*) inside=1 ;; esac
    done
    if [ "$inside" = 1 ]; then
        ok "$SCRIPT_DIR_HOST is under script_dirs ($SD)"
    else
        fail "$SCRIPT_DIR_HOST is not under agent.conf script_dirs ($SD): the agent would refuse the scripts there; run again with --script-dir set to one of those folders"
        echo "done: $CHANGED changed, $WARNED warnings"
        exit 1
    fi
fi

# 4. our scripts, the library and the sidecars; folders are made only if missing
make_dir "$SCRIPT_DIR" 755
make_dir "$SCRIPT_DIR/$LIBDIR" 755
install_file "$HERE/$LIBDIR/$LIB" "$SCRIPT_DIR/$LIBDIR/$LIB" "$SCRIPT_DIR_HOST/$LIBDIR/$LIB" 644
for s in $SCRIPTS; do
    install_file "$HERE/$s.sh" "$SCRIPT_DIR/$s.sh" "$SCRIPT_DIR_HOST/$s.sh"
done
# each script's schema sidecar, where the agent looks for it: the script's
# path with .schema.json appended (typed discovery, and the argument hook)
for s in $SCRIPTS; do
    install_file "$HERE/$s.sh.schema.json" "$SCRIPT_DIR/$s.sh.schema.json" "$SCRIPT_DIR_HOST/$s.sh.schema.json" 644
done

# 5. the plugin's state
make_dir "$STATE" 755
make_dir "$STATE/records" 755
make_dir "$STATE/tmp" 700
make_dir "$STATE/snapshots" 700
make_dir "$STATE/import" 700

# 6. scripts.conf: append our entries only where there is none
SC="$AGENT_DIR/scripts.conf"
if [ ! -f "$SC" ]; then
    fail "$SC not found: ctrl-exec agent not installed?"
else
    for s in $SCRIPTS; do
        want="$SCRIPT_DIR_HOST/$s.sh"
        opts="$(opts_of "$s")"
        line="$(grep -E "^[[:space:]]*${s}[[:space:]]*=" "$SC" | head -n 1)"
        have="$(printf '%s\n' "$line" | sed -n "s/^[[:space:]]*${s}[[:space:]]*=[[:space:]]*\([^[:space:]]*\).*/\1/p")"
        if [ "$have" = "$want" ]; then
            ok "scripts.conf already has $s = $want"
            p="$(profile_of "$s")"
            case "$line" in
                *profile=$p*) ;;
                *) warn "the scripts.conf entry for $s has no profile=$p" ;;
            esac
            if [ "$s" = kvm-vm-console-log ]; then
                case "$line" in
                    *output=confidential*) ;;
                    *) warn "the scripts.conf entry for kvm-vm-console-log has no output=confidential: guest console output would be stored by the dispatcher" ;;
                esac
            fi
        elif [ -n "$have" ]; then
            warn "scripts.conf has $s = $have, left as is (this install is at $want)"
        else
            if [ "$DRY" = 0 ]; then
                [ -n "$(tail -c 1 "$SC")" ] && echo >> "$SC"
                echo "$s = $want $opts" >> "$SC"
            fi
            changed "added $s = $want $opts to scripts.conf"
        fi
    done
fi

# 7. agent.conf: report only
missing=0
for p in "$P_READ" "$P_ROOT"; do
    if [ -f "$AC" ] && grep -Eq "^\[profile $p\]" "$AC"; then
        ok "[profile $p] defined in agent.conf"
    else
        missing=1
    fi
done
if [ "$missing" = 1 ]; then
    warn "agent.conf lacks [profile $P_READ] and/or [profile $P_ROOT]; add these to $AC (the agent picks the change up by itself):"
    profile_snippet
fi
if [ -f "$AC" ] && grep -Eq "^\[profile $P_ROOT\]" "$AC" && sed -n "/^\[profile $P_ROOT\]/,/^\[/p" "$AC" | grep -Eq '^[[:space:]]*run_as[[:space:]]*='; then
    warn "[profile $P_ROOT] sets run_as: the changes and the console log need root"
fi
if [ -f "$AC" ] && grep -Eq '^[[:space:]]*executor_socket[[:space:]]*=' "$AC"; then
    ok "executor_socket is set: the profiles are applied"
else
    warn "executor_socket is not set in agent.conf: profiles are not applied and the scripts run as the agent user, so every change fails (see README, Installation)"
fi

# 8. syntax check of what is installed
for f in "$LIBDIR/$LIB" $(for s in $SCRIPTS; do echo "$s.sh"; done); do
    p="$SCRIPT_DIR/$f"
    [ -f "$p" ] || continue
    if bash -n "$p" 2> /dev/null; then ok "bash -n $SCRIPT_DIR_HOST/$f"; else fail "bash -n $SCRIPT_DIR_HOST/$f: syntax error"; fi
done

echo "done: $CHANGED changed, $WARNED warnings"
[ "$FAILED" = 0 ]
