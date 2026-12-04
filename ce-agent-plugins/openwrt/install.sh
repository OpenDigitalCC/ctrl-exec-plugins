#!/bin/sh
# Install the openwrt plugin on a ctrl-exec agent running on OpenWrt.
#
#   install.sh [--script-dir DIR] [--dry-run]
#
# Run as root on the router, from a copy of this plugin folder (the .ipk puts
# one in /usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt). --script-dir
# is where the agent scripts go (default /opt/ctrl-exec-scripts). --dry-run
# checks everything and changes nothing.
#
# Nothing a host already has is overwritten without being asked: an existing
# scripts.conf entry for one of our names is never changed (only reported),
# and only our own scripts (with their libraries and schema sidecars) are
# replaced when they differ. agent.conf is never
# edited: a missing [profile openwrt] is reported with the snippet to add.
#
# POSIX sh for busybox ash (bash is not needed). Test-only environment (the
# test suite uses these; leave them unset):
#   OWRT_INSTALL_ROOT=DIR  prefix for /etc and the default script dir
#   OWRT_ALLOW_NONROOT=1   skip the root check and do not chown to root

HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="${OWRT_INSTALL_ROOT:-}"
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
SCRIPTS="openwrt-firewall-reload openwrt-clients openwrt-service-restart openwrt-log openwrt-network-show openwrt-network-add openwrt-network-remove openwrt-network-confirm openwrt-status openwrt-interfaces openwrt-routes openwrt-ipv6 openwrt-firewall-show openwrt-dhcp-leases openwrt-dns openwrt-reach openwrt-capture openwrt-conntrack openwrt-kernel-log openwrt-vpn openwrt-wifi openwrt-packages openwrt-dhcp-static-list openwrt-dhcp-static-change openwrt-dns-host-list openwrt-dns-host-change openwrt-port-forward-list openwrt-port-forward-change openwrt-firewall-rule-list openwrt-firewall-rule-change openwrt-block-list openwrt-block-change openwrt-reboot openwrt-vpn-change openwrt-vpn-psk openwrt-interface-config openwrt-interface-change openwrt-config-backup openwrt-config-restore openwrt-package-install openwrt-egress-list openwrt-egress-change openwrt-traffic openwrt-vrrp openwrt-conntrack-flush openwrt-dns-domain-change openwrt-dns-address-change openwrt-dns-serve-change openwrt-route-list openwrt-route-change openwrt-dns-forward-list openwrt-dns-forward-change openwrt-dns-alias-change"
# sourced by the scripts from their own folder (644, no scripts.conf entry:
# they are not run): openwrt-network.lib by the network scripts and some
# reads, openwrt-read.lib by the reads
LIBS="openwrt-network.lib openwrt-read.lib"
PROFILE=openwrt
CAPS="CAP_NET_ADMIN, CAP_NET_RAW, CAP_SYSLOG"

# entry_opts NAME: the scripts.conf options a script needs beside its
# profile: confidential input on stdin (input=raw: a secret or an archive
# that must never be an argument) or confidential output (never stored on
# the dispatcher)
entry_opts() {
    case "$1" in
        openwrt-vpn-psk|openwrt-config-restore) echo "input=raw" ;;
        openwrt-config-backup) echo "output=confidential" ;;
        *) echo "" ;;
    esac
}

CHANGED=0 WARNED=0 FAILED=0
say() { printf '%s %s\n' "$1" "$2"; }
ok() { say ok "$1"; }
changed() {
    CHANGED=$((CHANGED + 1))
    if [ "$DRY" = 1 ]; then say changed "$1 (dry-run: not done)"; else say changed "$1"; fi
}
warn() { WARNED=$((WARNED + 1)); say warn "$1"; }
fail() { FAILED=$((FAILED + 1)); say FAIL "$1"; }
own_root() { [ -n "${OWRT_ALLOW_NONROOT:-}" ] || chown root:root "$1"; }

profile_snippet() {
    cat <<EOF
  [profile $PROFILE]
  # no run_as: the scripts run as root (firewall reload, init scripts, the
  # ubus calls of logread, hostapd and rpcd, nft, dmesg, ping, tcpdump, wg
  # and the conntrack table need it under OpenWrt's defaults)
  # caps: the executor drops every capability of a profile that has none,
  # root's too: nft (firewall-show, the network confirm), ping, traceroute
  # and tcpdump (reach, capture) and dmesg (kernel-log) then fail with
  # "Operation not permitted". CAP_NET_ADMIN reads and loads the nftables
  # ruleset, CAP_NET_RAW opens raw sockets, CAP_SYSLOG reads the kernel log
  caps = $CAPS
  no_new_privileges = yes
EOF
}

# caps_missing: the capabilities of CAPS that the [profile openwrt] of
# agent.conf does not grant, space-separated ('' = none missing)
caps_missing() {
    have="$(sed -n "/^\[profile $PROFILE\]/,/^\[/p" "$AC" | sed -n 's/^[[:space:]]*caps[[:space:]]*=//p' | tr ',' ' ')"
    miss=''
    for c in $(echo "$CAPS" | tr ',' ' '); do
        case " $have " in
            *[[:space:]]"$c"[[:space:]]*) ;;
            *) miss="$miss $c" ;;
        esac
    done
    echo "${miss# }"
}

# 1. root
if [ "$(id -u)" != 0 ] && [ -z "${OWRT_ALLOW_NONROOT:-}" ] && [ "$DRY" = 0 ]; then
    fail "must run as root (or use --dry-run)"
    exit 1
fi

# 2. OpenWrt
if [ -f "$ROOT/etc/openwrt_release" ]; then
    rel="$(sed -n "s/^DISTRIB_DESCRIPTION='\(.*\)'$/\1/p" "$ROOT/etc/openwrt_release")"
    ok "OpenWrt: ${rel:-unknown release}"
else
    warn "no /etc/openwrt_release: this is not OpenWrt, the scripts need ubus, uci and logread"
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

# 4. our scripts (root:root 755); the folder is made only if missing
if [ ! -d "$SCRIPT_DIR" ]; then
    if [ "$DRY" = 0 ]; then
        mkdir -p "$SCRIPT_DIR" && chmod 755 "$SCRIPT_DIR" && own_root "$SCRIPT_DIR"
    fi
    changed "created $SCRIPT_DIR_HOST"
fi
for s in $SCRIPTS; do
    src="$HERE/$s.sh"
    dest="$SCRIPT_DIR/$s.sh"
    if [ ! -f "$src" ]; then
        fail "$src missing from this copy of the plugin"
        continue
    fi
    if [ -f "$dest" ] && cmp -s "$src" "$dest" && [ -x "$dest" ]; then
        ok "$SCRIPT_DIR_HOST/$s.sh is current"
        continue
    fi
    what="installed $SCRIPT_DIR_HOST/$s.sh"
    [ -e "$dest" ] && what="replaced $SCRIPT_DIR_HOST/$s.sh"
    if [ "$DRY" = 0 ]; then
        if ! { cp "$src" "$dest.new.$$" && chmod 755 "$dest.new.$$" && own_root "$dest.new.$$" && mv -f "$dest.new.$$" "$dest"; }; then
            rm -f "$dest.new.$$"
            fail "could not install $dest"
            continue
        fi
    fi
    changed "$what"
done

# install_data FILE: a file of ours that is read, never run (a library or a
# schema sidecar), beside the scripts as root:root 644; replaced when it differs
install_data() {
    src="$HERE/$1"
    dest="$SCRIPT_DIR/$1"
    if [ ! -f "$src" ]; then
        fail "$src missing from this copy of the plugin"
        return
    fi
    if [ -f "$dest" ] && cmp -s "$src" "$dest"; then
        ok "$SCRIPT_DIR_HOST/$1 is current"
        return
    fi
    what="installed $SCRIPT_DIR_HOST/$1"
    [ -e "$dest" ] && what="replaced $SCRIPT_DIR_HOST/$1"
    if [ "$DRY" = 0 ]; then
        if ! { cp "$src" "$dest.new.$$" && chmod 644 "$dest.new.$$" && own_root "$dest.new.$$" && mv -f "$dest.new.$$" "$dest"; }; then
            rm -f "$dest.new.$$"
            fail "could not install $dest"
            return
        fi
    fi
    changed "$what"
}
for l in $LIBS; do
    install_data "$l"
done
# each script's schema sidecar, where the agent looks for it: the script's
# path with .schema.json appended (typed discovery, and the argument hook)
for s in $SCRIPTS; do
    install_data "$s.sh.schema.json"
done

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
            opts="$(entry_opts "$s")"
            if [ -n "$opts" ]; then
                case " $line " in
                    *" $opts "*) ;;
                    *) warn "the scripts.conf entry for $s has no $opts: add it (see README), or the script refuses or its output is stored" ;;
                esac
            fi
        elif [ -n "$have" ]; then
            warn "scripts.conf has $s = $have, left as is (this install is at $want)"
        else
            opts="$(entry_opts "$s")"
            if [ "$DRY" = 0 ]; then
                [ -n "$(tail -c 1 "$SC")" ] && echo >> "$SC"
                echo "$s = $want profile=$PROFILE${opts:+ $opts}" >> "$SC"
            fi
            changed "added $s = $want profile=$PROFILE${opts:+ $opts} to scripts.conf"
        fi
    done
fi

# 6. agent.conf: report only
if [ -f "$AC" ] && grep -Eq "^\[profile $PROFILE\]" "$AC"; then
    ok "[profile $PROFILE] defined in agent.conf"
    if sed -n "/^\[profile $PROFILE\]/,/^\[/p" "$AC" | grep -Eq '^[[:space:]]*run_as[[:space:]]*='; then
        warn "[profile $PROFILE] sets run_as: firewall reload, service restart, the log, the Wi-Fi clients and the network changes need root"
    fi
    miss="$(caps_missing)"
    if [ -n "$miss" ]; then
        warn "[profile $PROFILE] lacks $miss: the executor drops every capability a profile does not name, so firewall-show cannot read the ruleset, reach and capture get 'permission denied' and kernel-log 'Operation not permitted'; set the line to: caps = $CAPS"
    else
        ok "[profile $PROFILE] has caps = $CAPS"
    fi
else
    warn "agent.conf has no [profile $PROFILE]; add this to $AC (the agent picks the change up by itself):"
    profile_snippet
fi
if [ -f "$AC" ] && grep -Eq '^[[:space:]]*executor_socket[[:space:]]*=' "$AC"; then
    ok "executor_socket is set: the profile is applied"
else
    warn "executor_socket is not set in agent.conf: profiles are not applied and the scripts run as the agent user, so firewall reload, service restart and the log fail (see README, Installation)"
fi

# 7. syntax check of what is installed, with the router's own shell
for f in $SCRIPTS $LIBS; do
    case "$f" in *.lib) s="$f" ;; *) s="$f.sh" ;; esac
    f="$SCRIPT_DIR/$s"
    [ -f "$f" ] || continue
    if sh -n "$f" 2> /dev/null; then ok "sh -n $SCRIPT_DIR_HOST/$s"; else fail "sh -n $SCRIPT_DIR_HOST/$s: syntax error"; fi
done

echo "done: $CHANGED changed, $WARNED warnings"
[ "$FAILED" = 0 ]
