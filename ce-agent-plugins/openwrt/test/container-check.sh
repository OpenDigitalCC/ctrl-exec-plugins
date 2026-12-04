#!/bin/sh
# shellcheck disable=SC2015,SC1091,SC2012,SC2034  # A && pass || fail is intended
# Runs INSIDE an OpenWrt rootfs container (busybox ash), started by
# test/container.sh:  container-check.sh <package> <format>
# Installs the package, checks where its files land, runs install.sh
# (--dry-run, then for real, then again) against a stand-in agent config, the
# scripts' argument handling and what they can do without procd and ubusd,
# and removes the package. POSIX sh: this is the router's own shell.
PKG="$1"
FMT="$2"
SHARE=/usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt
SD=/opt/ctrl-exec-scripts
SCRIPTS="openwrt-firewall-reload openwrt-clients openwrt-service-restart openwrt-log openwrt-network-show openwrt-network-add openwrt-network-remove openwrt-network-confirm openwrt-status openwrt-interfaces openwrt-routes openwrt-ipv6 openwrt-firewall-show openwrt-dhcp-leases openwrt-dns openwrt-reach openwrt-capture openwrt-conntrack openwrt-kernel-log openwrt-vpn openwrt-wifi openwrt-packages openwrt-dhcp-static-list openwrt-dhcp-static-change openwrt-dns-host-list openwrt-dns-host-change openwrt-port-forward-list openwrt-port-forward-change openwrt-firewall-rule-list openwrt-firewall-rule-change openwrt-block-list openwrt-block-change openwrt-reboot openwrt-vpn-change openwrt-vpn-psk openwrt-interface-config openwrt-interface-change openwrt-config-backup openwrt-config-restore openwrt-package-install openwrt-egress-list openwrt-egress-change openwrt-traffic openwrt-vrrp openwrt-conntrack-flush openwrt-dns-domain-change openwrt-dns-address-change openwrt-dns-serve-change openwrt-route-list openwrt-route-change openwrt-dns-forward-list openwrt-dns-forward-change openwrt-dns-alias-change"

pass() { echo "  PASS  $1"; }
fail() { echo "  FAIL  $1${2:+ ($2)}"; }
check() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "want '$2', got '$3'"; fi; }
has() { case "$2" in *"$3"*) pass "$1" ;; *) fail "$1" "missing '$3'" ;; esac; }
# r SCRIPT ARGS...: OUT, ERR, RC
r() {
    s="$1"
    shift
    OUT="$("$SD/$s.sh" "$@" 2> /tmp/err)"
    RC=$?
    ERR="$(cat /tmp/err)"
}

. /etc/openwrt_release
echo "  INFO  $DISTRIB_DESCRIPTION ($DISTRIB_TARGET)"

# --- install the package ----------------------------------------------------
mkdir -p /var/lock /tmp/opkg-lists
case "$FMT" in
    ipk)
        out="$(opkg install "$PKG" 2>&1)"
        rc=$?
        check "opkg install exits 0" 0 "$rc"
        has "postinst says nothing is active yet" "$out" "Nothing is active yet"
        check "opkg lists the package" "ctrl-exec-plugin-openwrt" "$(opkg list-installed | sed -n 's/^\(ctrl-exec-plugin-openwrt\) - .*/\1/p')"
        ;;
    apk)
        # Unsigned: apk refuses it without --allow-untrusted. The container has
        # no network, so apk's index refresh only warns; the dependencies are
        # in the image already.
        out="$(apk add "$PKG" 2>&1)"
        has "apk refuses the unsigned package without --allow-untrusted" "$out" "UNTRUSTED signature"
        out="$(apk add --allow-untrusted "$PKG" 2>&1)"
        rc=$?
        check "apk add --allow-untrusted exits 0" 0 "$rc"
        has "post-install says nothing is active yet" "$out" "Nothing is active yet"
        check "apk lists the package" "ctrl-exec-plugin-openwrt" "$(apk info -e ctrl-exec-plugin-openwrt 2> /dev/null)"
        [ -f /lib/apk/packages/ctrl-exec-plugin-openwrt.list ] && pass "OpenWrt's file list is installed" || fail "OpenWrt's file list is installed"
        ;;
    *) fail "unknown package format $FMT"; exit 1 ;;
esac
for f in README.md LICENSE sbom.json install.sh; do
    [ -f "$SHARE/$f" ] && pass "package has $f" || fail "package has $f"
done
for s in $SCRIPTS; do
    [ -x "$SHARE/$s.sh" ] && pass "package has $s.sh, executable" || fail "package has $s.sh, executable"
    [ -f "$SHARE/$s.sh.schema.json" ] && pass "package has $s.sh.schema.json" || fail "package has $s.sh.schema.json"
done
for l in openwrt-network.lib openwrt-read.lib; do
    [ -f "$SHARE/$l" ] && [ ! -x "$SHARE/$l" ] && pass "package has $l, not executable" || fail "package has $l, not executable"
done
[ ! -e "$SHARE/test" ] && pass "package has no test/" || fail "package has no test/"
check "files are root-owned" "root root" "$(ls -l "$SHARE/install.sh" | awk '{print $3, $4}')"
[ ! -e "$SD" ] && pass "the package activated nothing (no $SD)" || fail "the package activated nothing (no $SD)"

# --- install.sh against a stand-in agent config -------------------------------
mkdir -p /etc/ctrl-exec-agent
printf '# allowlist\n' > /etc/ctrl-exec-agent/scripts.conf
printf '[agent]\nexecutor_socket = /run/ctrl-exec-agent/exec.sock\n' > /etc/ctrl-exec-agent/agent.conf
cp /etc/ctrl-exec-agent/agent.conf /tmp/ac.before
out="$(sh "$SHARE/install.sh" --dry-run 2>&1)"
check "install.sh --dry-run exits 0" 0 "$?"
has "dry-run names the release" "$out" "ok OpenWrt: $DISTRIB_DESCRIPTION"
has "dry-run would add entries" "$out" "(dry-run: not done)"
has "dry-run prints the profile" "$out" "[profile openwrt]"
[ ! -e "$SD" ] && pass "dry-run changed nothing" || fail "dry-run changed nothing"
check "dry-run left scripts.conf" "# allowlist" "$(cat /etc/ctrl-exec-agent/scripts.conf)"
out="$(sh "$SHARE/install.sh" 2>&1)"
check "install.sh exits 0" 0 "$?"
check "a scripts.conf entry per script" "$(echo "$SCRIPTS" | wc -w)" "$(grep -cE '^openwrt-.* profile=openwrt( input=raw| output=confidential)?$' /etc/ctrl-exec-agent/scripts.conf)"
check "the backup's entry: output=confidential" 1 "$(grep -c '^openwrt-config-backup = .* profile=openwrt output=confidential$' /etc/ctrl-exec-agent/scripts.conf)"
check "the restore's entry: input=raw" 1 "$(grep -c '^openwrt-config-restore = .* profile=openwrt input=raw$' /etc/ctrl-exec-agent/scripts.conf)"
cmp -s /tmp/ac.before /etc/ctrl-exec-agent/agent.conf && pass "agent.conf untouched" || fail "agent.conf untouched"
has "installed scripts pass sh -n" "$out" "ok sh -n $SD/openwrt-log.sh"
out="$(sh "$SHARE/install.sh" 2>&1)"
has "second run changes nothing" "$out" "done: 0 changed"

# --- the scripts under this busybox -------------------------------------------
for s in $SCRIPTS; do
    r "$s"
    check "$s: no args exits 2" 2 "$RC"
done
for bad in '-x' '..' '../network' 'a b' 'x;id' ''; do
    r openwrt-service-restart "$bad"
    check "service name '$bad' refused" 2 "$RC"
done
r openwrt-service-restart dnsmasq enable
check "action enable refused" 2 "$RC"
r openwrt-service-restart no-such-service
check "unknown service exits 1" 1 "$RC"
for bad in 0 1001 abc 0100; do
    r openwrt-log tail --lines "$bad"
    check "--lines $bad refused" 2 "$RC"
done
r openwrt-log tail --grep 'a.b*'
check "logread without logd: exit 1 (no ubusd here)" 1 "$RC"
r openwrt-firewall-reload reload
case "$RC" in 0|1) pass "firewall reload runs the real init script (exit $RC without procd)" ;; *) fail "firewall reload exit" "$RC" ;; esac
has "firewall kind detected" "$OUT" "(fw4"

printf '%s\n' '1764590000 aa:bb:cc:00:00:01 192.0.2.10 odd"name\x *' > /tmp/dhcp.leases
r openwrt-clients list --json
check "clients exits 0" 0 "$RC"
check "clients JSON parses (jsonfilter): lease hostname" 'odd"name\x' "$(jsonfilter -s "$OUT" -e '@.clients[0].hostname')"
check "clients: dhcp source ok (real uci leasefile)" ok "$(jsonfilter -s "$OUT" -e '@.sources.dhcp')"
check "clients: no ubusd, wifi absent" absent "$(jsonfilter -s "$OUT" -e '@.sources.wifi')"
r openwrt-clients list
has "clients: text by default" "$OUT" "aa:bb:cc:00:00:01	192.0.2.10	odd\"name\\x	-	-	dhcp"

# --- the openwrt-network-* scripts against real uci, ubusd and rpcd ------------
if [ -f "${0%/*}/container-network.sh" ]; then
    sh "${0%/*}/container-network.sh" "$SD"
else
    fail "container-network.sh not found beside $0"
fi

# --- the 0.3.16 change scripts against real uci, ubusd and rpcd ------------------
if [ -f "${0%/*}/container-changes.sh" ]; then
    sh "${0%/*}/container-changes.sh" "$SD"
else
    fail "container-changes.sh not found beside $0"
fi

# --- the read scripts under this busybox ---------------------------------------
if [ -f "${0%/*}/container-reads.sh" ]; then
    sh "${0%/*}/container-reads.sh" "$SD"
else
    fail "container-reads.sh not found beside $0"
fi

# --- the 0.3.17 scripts against real uci, ubusd, rpcd, fw4 and opkg --------------
if [ -f "${0%/*}/container-0317.sh" ]; then
    sh "${0%/*}/container-0317.sh" "$SD"
else
    fail "container-0317.sh not found beside $0"
fi

# --- the 0.3.23 scripts against real uci, ubusd, rpcd and fw4 --------------------
if [ -f "${0%/*}/container-0323.sh" ]; then
    sh "${0%/*}/container-0323.sh" "$SD"
else
    fail "container-0323.sh not found beside $0"
fi

# --- remove the package -------------------------------------------------------
case "$FMT" in
    ipk) opkg remove ctrl-exec-plugin-openwrt > /dev/null 2>&1; check "opkg remove exits 0" 0 "$?" ;;
    apk) apk del ctrl-exec-plugin-openwrt > /dev/null 2>&1; check "apk del exits 0" 0 "$?" ;;
esac
check "package files removed (the package manager may leave empty folders)" "" "$(find "$SHARE" -type f 2> /dev/null)"
[ -x "$SD/openwrt-log.sh" ] && pass "installed scripts stay (operator's to remove)" || fail "installed scripts stay"
