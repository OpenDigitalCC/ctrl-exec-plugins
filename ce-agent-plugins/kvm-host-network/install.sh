#!/bin/sh
# Install the kvm-host-network plugin on a ctrl-exec agent on a Debian KVM host.
#
#   install.sh [--script-dir DIR] [--dry-run]
#
# Run as root on the host, from a copy of this plugin folder (the agent-plugins
# .deb puts one in /usr/share/ctrl-exec/plugins/ce-agent-plugins/kvm-host-network).
# --script-dir is where the agent scripts go (default /opt/ctrl-exec-scripts).
# --dry-run checks everything and changes nothing.
#
# Nothing a host already has is overwritten without being asked: an existing
# scripts.conf entry for one of our names is never changed (only reported),
# and only our own scripts are replaced when they differ. agent.conf is never
# edited: a missing [profile kvm-host-network] is reported with the snippet
# to add. The scripts share a library, installed next to them in
# <script-dir>/kvm-net-lib/; each script's schema sidecar
# (<script>.sh.schema.json, 644) goes beside it. The libvirt hook goes to
# /etc/libvirt/hooks/qemu.d/kvm-host-network; it does nothing until a guest NIC
# has a VLAN record. libvirtd only sees a new hook when it starts: this script
# says so and never restarts it.
#
# POSIX sh. Test-only environment (the test suite uses these; leave them
# unset):
#   KVMNET_INSTALL_ROOT=DIR  prefix for /etc and the default script dir
#   KVMNET_ALLOW_NONROOT=1   skip the root check and do not chown to root
#   KVMNET_TOOL_PATH=DIR     look for ip, bridge, ifup, ifdown, virsh and brctl here
#                            only (and run that check under KVMNET_INSTALL_ROOT)

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="${KVMNET_INSTALL_ROOT:-}"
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
SCRIPTS="kvm-net-show kvm-net-bridge-add kvm-net-bridge-remove kvm-net-nic-attach kvm-net-nic-detach kvm-net-trunk-add kvm-net-trunk-remove kvm-net-vlan-add kvm-net-vlan-remove"
LIBDIR=kvm-net-lib
LIBS="kvm-net-lib.sh kvm-net-ports.sh"
HOOK=kvm-host-network
HOOK_DIR_HOST=/etc/libvirt/hooks/qemu.d
PROFILE=kvm-host-network

CHANGED=0 WARNED=0 FAILED=0
say() { printf '%s %s\n' "$1" "$2"; }
ok() { say ok "$1"; }
changed() {
    CHANGED=$((CHANGED + 1))
    if [ "$DRY" = 1 ]; then say changed "$1 (dry-run: not done)"; else say changed "$1"; fi
}
warn() { WARNED=$((WARNED + 1)); say warn "$1"; }
fail() { FAILED=$((FAILED + 1)); say FAIL "$1"; }
own_root() { [ -n "${KVMNET_ALLOW_NONROOT:-}" ] || chown root:root "$1"; }

profile_snippet() {
    cat <<EOT
  [profile $PROFILE]
  # no run_as: the scripts run as root (ifup, ifdown, ip and virsh against
  # qemu:///system need it)
  # caps: the executor drops every capability of a profile that has none, and
  # ifup and ip link add then fail with "Operation not permitted";
  # CAP_NET_ADMIN is what ifup, ifdown, ip link, bridge vlan and virsh
  # attach/detach need
  caps = CAP_NET_ADMIN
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

# 1. root
if [ "$(id -u)" != 0 ] && [ -z "${KVMNET_ALLOW_NONROOT:-}" ] && [ "$DRY" = 0 ]; then
    fail "must run as root (or use --dry-run)"
    exit 1
fi

# 2. the host: Debian with ifupdown and libvirt
if [ -f "$ROOT/etc/debian_version" ]; then
    ok "Debian $(cat "$ROOT/etc/debian_version")"
else
    warn "no /etc/debian_version: the scripts are written for Debian (ifupdown, libvirt)"
fi
if [ -z "$ROOT" ] || [ -n "${KVMNET_TOOL_PATH:-}" ]; then
    for t in ip bridge ifup ifdown virsh brctl; do
        if PATH="${KVMNET_TOOL_PATH:-$PATH:/usr/sbin:/sbin}" command -v "$t" > /dev/null 2>&1; then
            ok "$t found"
        else
            case "$t" in
                ip|bridge) pkg=iproute2 ;;
                ifup|ifdown) pkg=ifupdown ;;
                virsh) pkg=libvirt-clients ;;
                brctl) pkg="bridge-utils (REQUIRED: without it ifup exits 0 and creates no bridge, so kvm-net-bridge-add fails)" ;;
            esac
            warn "$t not found: install the Debian package $pkg"
        fi
    done
    if [ -d /etc/network/interfaces.d ]; then
        ok "/etc/network/interfaces.d exists"
    else
        warn "/etc/network/interfaces.d does not exist: kvm-net-bridge-add needs it"
    fi
    if grep -Eq '^[[:space:]]*(source|source-directory)[[:space:]]+/etc/network/interfaces\.d' /etc/network/interfaces 2> /dev/null; then
        ok "/etc/network/interfaces reads interfaces.d"
    else
        warn "/etc/network/interfaces has no 'source /etc/network/interfaces.d/*': ifup would not find the files kvm-net-bridge-add writes"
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

# 4. our scripts and the libraries (root:root 755); folders are made only if missing
for d in "$SCRIPT_DIR" "$SCRIPT_DIR/$LIBDIR"; do
    if [ ! -d "$d" ]; then
        if [ "$DRY" = 0 ]; then
            mkdir -p "$d" && chmod 755 "$d" && own_root "$d"
        fi
        changed "created ${d#"$ROOT"}"
    fi
done
for l in $LIBS; do
    install_file "$HERE/$LIBDIR/$l" "$SCRIPT_DIR/$LIBDIR/$l" "$SCRIPT_DIR_HOST/$LIBDIR/$l"
done
for s in $SCRIPTS; do
    install_file "$HERE/$s.sh" "$SCRIPT_DIR/$s.sh" "$SCRIPT_DIR_HOST/$s.sh"
done
# each script's schema sidecar, where the agent looks for it: the script's
# path with .schema.json appended (typed discovery, and the argument hook)
for s in $SCRIPTS; do
    install_file "$HERE/$s.sh.schema.json" "$SCRIPT_DIR/$s.sh.schema.json" "$SCRIPT_DIR_HOST/$s.sh.schema.json" 644
done

# the libvirt hook, with the script directory in use written into it
if [ -d "$ROOT/etc/libvirt" ]; then
    hookdir="$ROOT$HOOK_DIR_HOST"
    hooknew=0
    [ -e "$hookdir/$HOOK" ] || hooknew=1
    for d in "$ROOT/etc/libvirt/hooks" "$hookdir"; do
        if [ ! -d "$d" ]; then
            if [ "$DRY" = 0 ]; then
                mkdir "$d" && chmod 755 "$d" && own_root "$d"
            fi
            changed "created ${d#"$ROOT"}"
        fi
    done
    tmphook="$(mktemp)" || { fail "mktemp failed"; exit 1; }
    sed "s|^KP_LIB=.*|KP_LIB=$SCRIPT_DIR_HOST/$LIBDIR/kvm-net-ports.sh|" "$HERE/hooks/$HOOK" > "$tmphook"
    install_file "$tmphook" "$hookdir/$HOOK" "$HOOK_DIR_HOST/$HOOK (libvirt hook)"
    rm -f "$tmphook"
    if [ "$hooknew" = 1 ]; then
        warn "the libvirt hook is new: libvirtd looks for hooks when it starts, so restart it before using a trunk bridge (systemctl restart libvirtd; running guests keep running). Not done here"
    fi
else
    warn "no /etc/libvirt: the libvirt hook is not installed, and kvm-net-trunk-add and NICs with VLANs are refused; run install.sh again once libvirt is there"
fi

# 5. scripts.conf: append our entries only where there is none
SC="$AGENT_DIR/scripts.conf"
if [ ! -f "$SC" ]; then
    fail "$SC not found: ctrl-exec agent not installed?"
else
    for s in $SCRIPTS; do
        want="$SCRIPT_DIR_HOST/$s.sh"
        line="$(grep -E "^[[:space:]]*${s}[[:space:]]*=" "$SC" | head -n 1)"
        have="$(printf '%s\n' "$line" | sed -n "s/^[[:space:]]*${s}[[:space:]]*=[[:space:]]*\([^[:space:]]*\).*/\1/p")"
        if [ "$have" = "$want" ]; then
            ok "scripts.conf already has $s = $want"
            case "$line" in
                *profile=$PROFILE*) ;;
                *) warn "the scripts.conf entry for $s has no profile=$PROFILE: it runs under the default profile and may lack root" ;;
            esac
        elif [ -n "$have" ]; then
            warn "scripts.conf has $s = $have, left as is (this install is at $want)"
        else
            if [ "$DRY" = 0 ]; then
                [ -n "$(tail -c 1 "$SC")" ] && echo >> "$SC"
                echo "$s = $want profile=$PROFILE" >> "$SC"
            fi
            changed "added $s = $want profile=$PROFILE to scripts.conf"
        fi
    done
fi

# 6. agent.conf: report only
if [ -f "$AC" ] && grep -Eq "^\[profile $PROFILE\]" "$AC"; then
    ok "[profile $PROFILE] defined in agent.conf"
    if sed -n "/^\[profile $PROFILE\]/,/^\[/p" "$AC" | grep -Eq '^[[:space:]]*run_as[[:space:]]*='; then
        warn "[profile $PROFILE] sets run_as: ifup, ifdown, ip and virsh against qemu:///system need root"
    fi
    if ! sed -n "/^\[profile $PROFILE\]/,/^\[/p" "$AC" | grep -Eq '^[[:space:]]*caps[[:space:]]*=.*CAP_NET_ADMIN'; then
        warn "[profile $PROFILE] has no caps = CAP_NET_ADMIN: the executor drops every capability of a profile without caps, so ifup, ifdown, ip link and virsh attach/detach fail with 'Operation not permitted'; add the line"
    fi
else
    warn "agent.conf has no [profile $PROFILE]; add this to $AC (the agent picks the change up by itself):"
    profile_snippet
fi
if [ -f "$AC" ] && grep -Eq '^[[:space:]]*executor_socket[[:space:]]*=' "$AC"; then
    ok "executor_socket is set: the profile is applied"
else
    warn "executor_socket is not set in agent.conf: profiles are not applied and the scripts run as the agent user, so every network change fails (see README, Installation)"
fi

# 7. syntax check of what is installed
for f in $(for l in $LIBS; do echo "$LIBDIR/$l"; done) $(for s in $SCRIPTS; do echo "$s.sh"; done); do
    p="$SCRIPT_DIR/$f"
    [ -f "$p" ] || continue
    if bash -n "$p" 2> /dev/null; then ok "bash -n $SCRIPT_DIR_HOST/$f"; else fail "bash -n $SCRIPT_DIR_HOST/$f: syntax error"; fi
done

echo "done: $CHANGED changed, $WARNED warnings"
[ "$FAILED" = 0 ]
