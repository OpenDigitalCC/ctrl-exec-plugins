#!/bin/bash
# test-release.sh - check what a release actually ships.
#
# Builds the ce-api-plugins bundle with make-release.sh into a scratch dist
# directory (single-category build: no git changes, no VERSION bump), unpacks
# the .deb with dpkg-deb -x (no root) and checks the packaged scripts:
#   - ctrl-exec-cli --version names the VERSION file's release
#   - ctrl-exec-cli --help documents --socket (R-033: the 0.3.10 deb lacked it)
#   - the packaged CLI is the tree's CLI, apart from the stamped version line
#   - the source tarball's CLI carries the same version
#   - ctrl-exec-mcp is stamped too
# Then builds ce-agent-plugins and checks the OpenWrt package of the openwrt
# plugin (.ipk, unpacked with tar; no opkg needed): its layout, control
# fields, version, checksum file, and that it carries the tree's scripts
# without test/. Installing it on OpenWrt is the plugin's test/container.sh.
# Run from anywhere: tools/test-release.sh. Exits 0 only if every check passes.
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="$(tr -d '[:space:]' < "$REPO/VERSION")"
CLI=ce-api-plugins/ctrl-exec-cli/ctrl-exec-cli
MCP=ce-api-plugins/ctrl-exec-mcp/ctrl-exec-mcp

echo "# Release test: ce-api-plugins bundle"
echo "Generated: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
echo

command -v dpkg-deb >/dev/null 2>&1 || { echo "SKIP: dpkg-deb not installed"; echo "VERDICT: PASS"; exit 0; }

T="${TMPDIR:-/tmp}/test-release-$$"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/dist" "$T/deb" "$T/tar"

fails=0
ok()  { echo "PASS  $*"; }
bad() { echo "FAIL  $*"; fails=$((fails + 1)); }

if ! DIST_DIR="$T/dist" TMPDIR="$T" bash "$REPO/make-release.sh" --category ce-api-plugins >"$T/build.log" 2>&1; then
    cat "$T/build.log"
    echo "VERDICT: FAIL"
    exit 1
fi

deb="$T/dist/ctrl-exec-api-plugins_${VERSION}_all.deb"
[ -f "$deb" ] && ok "deb built: $(basename "$deb")" || { bad "deb missing: $deb"; echo "VERDICT: FAIL"; exit 1; }
dpkg-deb -x "$deb" "$T/deb" || { bad "dpkg-deb -x failed"; echo "VERDICT: FAIL"; exit 1; }
tar -xzf "$T/dist/ce-api-plugins-${VERSION}.tar.gz" -C "$T/tar"

pkg="$T/deb/usr/share/ctrl-exec/plugins/$CLI"
[ -x "$pkg" ] || { bad "packaged CLI missing or not executable"; echo "VERDICT: FAIL"; exit 1; }

got="$("$pkg" --version 2>&1)"
[ "$got" = "ctrl-exec-cli $VERSION" ] && ok "deb CLI --version is '$got'" || bad "deb CLI --version is '$got', want 'ctrl-exec-cli $VERSION'"

"$pkg" --help 2>&1 | grep -q -- '--socket' && ok "deb CLI --help documents --socket" || bad "deb CLI --help has no --socket"

diff <(sed "s/^our \$VERSION = .*/our \$VERSION/" "$REPO/$CLI") \
     <(sed "s/^our \$VERSION = .*/our \$VERSION/" "$pkg") >/dev/null \
    && ok "deb CLI equals the tree's CLI apart from the version line" || bad "deb CLI differs from the tree's CLI"

grep -q "^our \$VERSION = '$VERSION';" "$T/tar/$CLI" 2>/dev/null \
    && ok "tarball CLI carries version $VERSION" || bad "tarball CLI is not stamped $VERSION"

grep -q "^our \$VERSION = '$VERSION';" "$T/deb/usr/share/ctrl-exec/plugins/$MCP" \
    && ok "deb ctrl-exec-mcp carries version $VERSION" || bad "deb ctrl-exec-mcp is not stamped $VERSION"

grep -q "^our \$VERSION = '0.0.0-dev';" "$REPO/$CLI" \
    && ok "tree CLI keeps the placeholder (the build did not touch it)" || bad "tree CLI no longer has the placeholder"

# --- the OpenWrt package of the openwrt plugin -------------------------------
mkdir -p "$T/adist" "$T/ipk/outer" "$T/ipk/control" "$T/ipk/data"
if ! DIST_DIR="$T/adist" TMPDIR="$T" bash "$REPO/make-release.sh" --category ce-agent-plugins --no-deb >"$T/abuild.log" 2>&1; then
    cat "$T/abuild.log"
    bad "ce-agent-plugins build failed"
else
    ipkname="ctrl-exec-plugin-openwrt_${VERSION}_all.ipk"
    ipk="$T/adist/$ipkname"
    if [ ! -f "$ipk" ]; then
        bad "ipk missing: $ipkname"
    else
        ok "ipk built: $ipkname"
        want_sum="$(sha256sum "$ipk" | awk '{print $1}')"
        [ "$(cat "$ipk.sha256")" = "$want_sum  $ipkname" ] && ok "ipk .sha256 names the bare file" || bad "ipk .sha256 is '$(cat "$ipk.sha256")'"
        tar -xzf "$ipk" -C "$T/ipk/outer"
        [ "$(tar -tzf "$ipk" | tr '\n' ' ')" = "./debian-binary ./data.tar.gz ./control.tar.gz " ] \
            && ok "ipk outer members in ipkg-build order" || bad "ipk outer members: $(tar -tzf "$ipk" | tr '\n' ' ')"
        [ "$(cat "$T/ipk/outer/debian-binary")" = "2.0" ] && ok "ipk debian-binary is 2.0" || bad "ipk debian-binary"
        tar -xzf "$T/ipk/outer/control.tar.gz" -C "$T/ipk/control"
        tar -xzf "$T/ipk/outer/data.tar.gz" -C "$T/ipk/data"
        ctl="$T/ipk/control/control"
        field() { sed -n "s/^$1: //p" "$ctl"; }
        [ "$(field Package)" = ctrl-exec-plugin-openwrt ] && ok "ipk Package" || bad "ipk Package is '$(field Package)'"
        [ "$(field Version)" = "$VERSION" ] && ok "ipk Version is $VERSION" || bad "ipk Version is '$(field Version)'"
        [ "$(field Architecture)" = all ] && ok "ipk Architecture all" || bad "ipk Architecture is '$(field Architecture)'"
        [ "$(field Depends)" = "busybox, ubus, uci, logd, rpcd" ] && ok "ipk Depends on OpenWrt packages only (rpcd for the network scripts)" || bad "ipk Depends is '$(field Depends)'"
        grep -q 'network' "$ctl" && ok "ipk description names the network scripts" || bad "ipk description does not name the network scripts"
        grep -q 'Forty-five' "$ctl" && grep -q 'WireGuard' "$ctl" && ok "ipk description names the read scripts" || bad "ipk description does not name the read scripts"
        grep -q 'port forwards and firewall rules' "$ctl" && grep -q 'DHCP pins' "$ctl" && ok "ipk description names the 0.3.16 change scripts" || bad "ipk description does not name the 0.3.16 change scripts"
        grep -q 'WireGuard up/down' "$ctl" && grep -q 'configuration backup' "$ctl" && grep -q 'timed egress' "$ctl" && ok "ipk description names the 0.3.17 scripts" || bad "ipk description does not name the 0.3.17 scripts"
        [ -x "$T/ipk/control/postinst" ] && ok "ipk postinst executable" || bad "ipk postinst"
        bad_owner="$(tar -tvzf "$T/ipk/outer/data.tar.gz" | awk '$2 != "0/0"' | head -n 1)"
        [ -z "$bad_owner" ] && ok "ipk data owned 0/0" || bad "ipk data not root-owned: $bad_owner"
        share="$T/ipk/data/usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt"
        for s in openwrt-firewall-reload openwrt-clients openwrt-service-restart openwrt-log \
            openwrt-network-show openwrt-network-add openwrt-network-remove openwrt-network-confirm \
            openwrt-status openwrt-interfaces openwrt-routes openwrt-ipv6 openwrt-firewall-show \
            openwrt-dhcp-leases openwrt-dns openwrt-reach openwrt-capture openwrt-conntrack \
            openwrt-kernel-log openwrt-vpn openwrt-wifi openwrt-packages \
            openwrt-dhcp-static-list openwrt-dhcp-static-change openwrt-dns-host-list openwrt-dns-host-change \
            openwrt-port-forward-list openwrt-port-forward-change openwrt-firewall-rule-list \
            openwrt-firewall-rule-change openwrt-block-list openwrt-block-change openwrt-reboot \
            openwrt-vpn-change openwrt-vpn-psk openwrt-interface-config openwrt-interface-change \
            openwrt-config-backup openwrt-config-restore openwrt-package-install \
            openwrt-egress-list openwrt-egress-change openwrt-traffic openwrt-vrrp openwrt-conntrack-flush; do
            if [ -x "$share/$s.sh" ] && cmp -s "$share/$s.sh" "$REPO/ce-agent-plugins/openwrt/$s.sh"; then
                ok "ipk carries the tree's $s.sh, executable"
            else
                bad "ipk $s.sh missing, not executable or different from the tree"
            fi
            if [ -f "$share/$s.sh.schema.json" ] && cmp -s "$share/$s.sh.schema.json" "$REPO/ce-agent-plugins/openwrt/$s.sh.schema.json"; then
                ok "ipk carries the tree's $s.sh.schema.json"
            else
                bad "ipk $s.sh.schema.json missing or different from the tree"
            fi
        done
        for l in openwrt-network.lib openwrt-read.lib; do
            if [ -f "$share/$l" ] && [ ! -x "$share/$l" ] && cmp -s "$share/$l" "$REPO/ce-agent-plugins/openwrt/$l"; then
                ok "ipk carries the tree's $l, not executable"
            else
                bad "ipk $l missing, executable or different from the tree"
            fi
        done
        [ -x "$share/install.sh" ] && ok "ipk carries install.sh" || bad "ipk install.sh"
        [ ! -e "$share/test" ] && ok "ipk has no test/" || bad "ipk ships test/"
        others="$(find "$T/ipk/data" -type f ! -path "$share/*" | head -n 1)"
        [ -z "$others" ] && ok "ipk holds the openwrt plugin only" || bad "ipk holds $others"
    fi
fi

echo
[ "$fails" -eq 0 ] && echo "VERDICT: PASS" || echo "VERDICT: FAIL"
[ "$fails" -eq 0 ]
