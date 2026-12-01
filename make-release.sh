#!/bin/bash
# make-release.sh - Build and publish versioned category bundles
#
# For each category ("bundle") it produces, in dist/:
#   <category>-<version>.tar.gz                 source tarball
#   <category>-<version>.tar.gz.sha256          checksum
#   ctrl-exec-<cat>-plugins_<version>_all.deb   Debian package
#   ctrl-exec-<cat>-plugins_<version>_all.deb.sha256
#
# and, with ce-agent-plugins, one OpenWrt package of the openwrt plugin per
# format in OPENWRT_FORMATS (see OPENWRT PACKAGES below):
#   ctrl-exec-plugin-openwrt_<version>_all.ipk  (+ .sha256)  OpenWrt 24.10 (opkg)
#   ctrl-exec-plugin-openwrt_<version>_all.apk  (+ .sha256)  OpenWrt 25.12+ (apk)
#
# The three bundles:
#   ce-agent-plugins   -> ctrl-exec-agent-plugins
#   ce-auth-plugins    -> ctrl-exec-auth-plugins
#   ce-api-plugins     -> ctrl-exec-api-plugins
#
# Each .deb stages its category tree read-only under
#   /usr/share/ctrl-exec/plugins/<category>/
# Installing a bundle never activates a script or wires in an auth hook -
# deployment stays a deliberate operator step (see each plugin's README).
#
# Packaging is dispatched through build_packages(): deb for every bundle, and
# the OpenWrt formats for the openwrt agent plugin. rpm and alpine (apk) are
# planned for all bundles - see the PACKAGE FORMATS stubs below.
#
# Usage:
#   ./make-release.sh [--auto] [--dry-run] [--category <n>] [--no-deb] [--no-openwrt]
#   ./make-release.sh --tag
#   ./make-release.sh --open-next
#
#   --auto           Build, commit dist/, tag that commit, open the next
#                    version in a second commit, and push all of it
#   --tag            Tag the release: HEAD must be the release commit, i.e.
#                    its VERSION equals the release and it carries dist/
#                    for it. Refuses (and tags nothing) otherwise
#   --open-next      After the tag: bump VERSION to the next patch and commit
#                    it ("chore: open <next>"). Refuses unless v<VERSION> exists
#   --dry-run        Show what would be built; no files written, no git changes
#   --category <n>   Build only one category: ce-agent-plugins, ce-auth-plugins, or ce-api-plugins
#                    Single-category builds do not touch VERSION or git
#   --no-deb         Skip Debian package builds
#   --no-openwrt     Skip the OpenWrt packages of the openwrt plugin
#                    (the .apk is also skipped, with a warning, when docker
#                    or its builder image is not here)
#
# Environment:
#   DIST_DIR         Output directory (default: <repo>/dist). The release test
#                    (tools/test-release.sh) points it at a scratch directory.
#
# Version stamping: the scripts listed in STAMPED carry a placeholder
# "our $VERSION" in the tree. Every tarball and package is built from a copy
# in which that line is set to the VERSION file, so the shipped ctrl-exec-cli
# reports the package version. The build dies if a listed script has no such line.
#
# Reads version from VERSION file in the repo root.
# Run from the repo root.
#
# Release order (the tag must carry the release, not the next version):
#   1. VERSION holds the version being released; the run builds dist/ from it
#      and does NOT change VERSION.
#   2. commit dist/                 -> "release: <version>"
#   3. --tag                        -> v<version> on that commit
#   4. --open-next                  -> VERSION = next patch, "chore: open <next>"
# so `git show v<version>:VERSION` is the release and the tag holds dist/.

set -euo pipefail

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

info() { echo -e "${GREEN}[INFO]${NC}  $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC}  $*"; }
die()  { echo -e "${RED}[ERROR]${NC} $*" >&2; exit 1; }

# ---------------------------------------------------------------------------
# Argument parsing
# ---------------------------------------------------------------------------

AUTO=0
DRY_RUN=0
ONLY_CATEGORY=''
BUILD_DEB=1
BUILD_OPENWRT=1
MODE=release

while [[ $# -gt 0 ]]; do
    case "$1" in
        --auto)      AUTO=1; shift ;;
        --dry-run)   DRY_RUN=1; shift ;;
        --no-deb)    BUILD_DEB=0; shift ;;
        --no-openwrt) BUILD_OPENWRT=0; shift ;;
        --tag)       MODE=tag; shift ;;
        --open-next) MODE=open-next; shift ;;
        --category)  ONLY_CATEGORY="${2:-}"; shift 2 ;;
        --help|-h)
            sed -n '2,/^$/p' "$0" | grep '^#' | sed 's/^# \?//'
            exit 0 ;;
        *) die "Unknown option: $1" ;;
    esac
done

# ---------------------------------------------------------------------------
# Version
# ---------------------------------------------------------------------------

REPO_ROOT="$(cd "$(dirname "$0")" && pwd)"
VERSION_FILE="$REPO_ROOT/VERSION"

[[ -f "$VERSION_FILE" ]] || die "VERSION file not found."
VERSION="$(tr -d '[:space:]' < "$VERSION_FILE")"
[[ -n "$VERSION" ]] || die "VERSION file is empty."
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] \
    || die "VERSION must be semver n.n.n, got: $VERSION"

# ---------------------------------------------------------------------------
# Tag and next-version steps (git only; no build)
# ---------------------------------------------------------------------------

TAG="v${VERSION}"

# Tag HEAD as the release, but only if HEAD really is the release: clean tree,
# VERSION at HEAD equals the release, and HEAD carries dist/ for it. Tagging
# any other commit (the commit before the release commit, or one that already
# opened the next version) is refused.
tag_release() {
    git -C "$REPO_ROOT" rev-parse --git-dir &>/dev/null || die "Not a git repository."
    git -C "$REPO_ROOT" diff --quiet && git -C "$REPO_ROOT" diff --cached --quiet \
        || die "Working tree has uncommitted changes. Commit the release first."
    local at_head
    at_head="$(git -C "$REPO_ROOT" show HEAD:VERSION 2>/dev/null | tr -d '[:space:]')"
    [[ "$at_head" == "$VERSION" ]] \
        || die "Refusing to tag: VERSION at HEAD is '${at_head:-missing}', the release is $VERSION."
    git -C "$REPO_ROOT" cat-file -e "HEAD:dist/ce-agent-plugins-${VERSION}.tar.gz" 2>/dev/null \
        || die "Refusing to tag: HEAD has no dist/ for $VERSION. Commit the built dist/ first."
    if git -C "$REPO_ROOT" rev-parse -q --verify "refs/tags/$TAG" >/dev/null; then
        die "Tag $TAG already exists."
    fi
    git -C "$REPO_ROOT" tag -a "$TAG" -m "release: $VERSION"
    info "Tagged: $TAG ($(git -C "$REPO_ROOT" rev-parse --short HEAD))"
}

# Bump VERSION to the next patch and commit it. Only after the release is
# tagged, so the tagged commit keeps the release version.
open_next() {
    git -C "$REPO_ROOT" rev-parse -q --verify "refs/tags/$TAG" >/dev/null \
        || die "Tag $TAG does not exist. Tag the release (--tag) before opening the next version."
    git -C "$REPO_ROOT" diff --quiet && git -C "$REPO_ROOT" diff --cached --quiet \
        || die "Working tree has uncommitted changes."
    local major rest minor patch next
    major="${VERSION%%.*}"; rest="${VERSION#*.}"; minor="${rest%%.*}"; patch="${rest#*.}"
    next="${major}.${minor}.$((patch + 1))"
    echo "$next" > "$VERSION_FILE"
    git -C "$REPO_ROOT" add VERSION
    git -C "$REPO_ROOT" commit -q -m "chore: open $next"
    NEXT_VERSION="$next"
    info "Opened $next (VERSION: $VERSION -> $next)"
}

if [[ "$MODE" == tag ]]; then
    tag_release
    exit 0
fi
if [[ "$MODE" == open-next ]]; then
    open_next
    exit 0
fi

# ---------------------------------------------------------------------------
# Category definitions
# ---------------------------------------------------------------------------

declare -A TARBALL_NAME=(
    [ce-agent-plugins]="ce-agent-plugins"
    [ce-auth-plugins]="ce-auth-plugins"
    [ce-api-plugins]="ce-api-plugins"
)

declare -A CATEGORY_DIR=(
    [ce-agent-plugins]="ce-agent-plugins"
    [ce-auth-plugins]="ce-auth-plugins"
    [ce-api-plugins]="ce-api-plugins"
)

CATEGORIES=(ce-agent-plugins ce-auth-plugins ce-api-plugins)

# Debian package name per category (the bundle's installable name).
declare -A DEB_NAME=(
    [ce-agent-plugins]="ctrl-exec-agent-plugins"
    [ce-auth-plugins]="ctrl-exec-auth-plugins"
    [ce-api-plugins]="ctrl-exec-api-plugins"
)

# Short (synopsis) description per package.
declare -A DEB_SYNOPSIS=(
    [ce-agent-plugins]="ctrl-exec agent script plugins (bundle)"
    [ce-auth-plugins]="ctrl-exec authentication-hook plugins (bundle)"
    [ce-api-plugins]="ctrl-exec API client and viewer plugins (bundle)"
)

# Extended description per package (each continuation line gets a leading space
# when written to the control file).
declare -A DEB_DESCRIPTION=(
    [ce-agent-plugins]="Curated agent-side scripts for ctrl-exec: read-only system audits and
file-transfer helpers that an agent exposes through its allowlist.
The plugin tree is staged read-only under
/usr/share/ctrl-exec/plugins/ce-agent-plugins; deploy the scripts you
need into the agent script directory and add them to scripts.conf.
Installing this package does not activate any script."
    [ce-auth-plugins]="Authentication hooks for ctrl-exec (htpasswd, unix-user,
api-key-registry, rest-query, text-file) that gate requests by exit
code (0 authorised / 1 denied / 2 bad credentials / 3 insufficient
privilege). The plugin tree is staged read-only under
/usr/share/ctrl-exec/plugins/ce-auth-plugins; deploy the hook you need
and reference it as auth_hook in ctrl-exec.conf or agent.conf.
Installing this package does not wire in any hook."
    [ce-api-plugins]="Client tooling for the ctrl-exec HTTP API: the ctrl-exec-cli, the
ctrl-exec MCP bridge, ready-to-import Postman/Insomnia/Bruno
collections, and single-file OpenAPI viewers (RapiDoc, Swagger UI,
ReDoc). The plugin tree is staged under
/usr/share/ctrl-exec/plugins/ce-api-plugins; copy the CLI onto your
PATH or open a viewer/collection as needed."
)

# Recommended companion package(s) per category. Soft: a bundle is useful for
# inspection without the dispatcher/agent installed.
declare -A DEB_RECOMMENDS=(
    [ce-agent-plugins]="ctrl-exec-agent"
    [ce-auth-plugins]="ctrl-exec-agent | ctrl-exec"
    [ce-api-plugins]="ctrl-exec"
)

DEB_MAINTAINER="OpenDigital CC <sjm@opendigital.cc>"
DEB_HOMEPAGE="https://github.com/OpenDigitalCC/ctrl-exec"

if [[ -n "$ONLY_CATEGORY" ]]; then
    [[ -v TARBALL_NAME[$ONLY_CATEGORY] ]] \
        || die "Unknown category '$ONLY_CATEGORY'. Valid: ce-agent-plugins, ce-auth-plugins, ce-api-plugins"
    CATEGORIES=("$ONLY_CATEGORY")
fi

# Full release: all three categories, git operations, version bump
FULL_RELEASE=0
[[ -z "$ONLY_CATEGORY" && $DRY_RUN -eq 0 ]] && FULL_RELEASE=1

# ---------------------------------------------------------------------------
# Preflight checks
# ---------------------------------------------------------------------------

for category in "${CATEGORIES[@]}"; do
    src="$REPO_ROOT/${CATEGORY_DIR[$category]}"
    [[ -d "$src" ]] || die "Category directory not found: $src"
done

if [[ $FULL_RELEASE -eq 1 ]]; then
    git rev-parse --git-dir &>/dev/null \
        || die "Not a git repository."
    git diff --quiet && git diff --cached --quiet \
        || die "Working tree has uncommitted changes. Commit or stash before releasing."
fi

if [[ $BUILD_DEB -eq 1 && $DRY_RUN -eq 0 ]]; then
    command -v dpkg-deb >/dev/null 2>&1 \
        || die "dpkg-deb not found (install dpkg-dev). Use --no-deb to skip Debian packages."
fi

DIST_DIR="${DIST_DIR:-$REPO_ROOT/dist}"

# Scripts whose "our $VERSION = '...';" line is stamped with the package
# version at build time (paths relative to the repo root).
STAMPED=(
    ce-api-plugins/ctrl-exec-cli/ctrl-exec-cli
    ce-api-plugins/ctrl-exec-mcp/ctrl-exec-mcp
)

# ---------------------------------------------------------------------------
# Packaging
# ---------------------------------------------------------------------------
#
# build_packages() is the dispatcher: for each requested output format it calls
# the matching builder for one category. Only deb is wired up today.
#
#   PACKAGE FORMATS (planned)
#     deb      build_deb       all bundles            [implemented]
#     rpm      build_rpm       all bundles            [todo]
#     apk      build_apk       all bundles (alpine)   [todo]
#     ipk      build_openwrt_ipk  openwrt plugin only [implemented, OpenWrt 24.10]
#     apk      build_openwrt_apk  openwrt plugin only [implemented, OpenWrt 25.12+]
#
# Each builder takes (category, version) and writes its artefact + .sha256 into
# dist/, echoing the artefact path on stdout. Add a new format by writing a
# build_<fmt> with the same contract and listing it in build_packages().

# Stage a category's deployable plugin tree into a package root under the given
# prefix. Unlike the source tarball, the native packages omit each plugin's
# dev-only test harness - both the new-style test/ directory (runners +
# generated reports) and the Perl-style t/ directory. Operators deploy plugins,
# not the test suites. Usage:
#   stage_plugin_tree <category> <dest-parent-dir>
stage_plugin_tree() {
    local category="$1" destparent="$2"
    mkdir -p "$destparent"
    tar -cf - \
        --exclude='*.bak' \
        --exclude='.git' \
        --exclude='.DS_Store' \
        --exclude='*/test' \
        --exclude='*/t' \
        -C "$SRC_ROOT" "${CATEGORY_DIR[$category]}" \
        | tar -xf - -C "$destparent"
}

# Write a checksum file next to an artefact (checksum lists the basename only).
write_sha256() {
    local artefact="$1" name
    name="$(basename "$artefact")"
    sha256sum "$artefact" | awk -v n="$name" '{print $1"  "n}' \
        > "${artefact}.sha256"
}

# build_deb <category> <version>  ->  echoes the .deb path
# Builds an Architecture: all Debian package that stages the category tree
# read-only under /usr/share/ctrl-exec/plugins/<category>/.
build_deb() {
    local category="$1" version="$2"
    local pkg="${DEB_NAME[$category]}"
    local deb="${pkg}_${version}_all.deb"
    local dest="$DIST_DIR/$deb"

    local root="$BUILD_TMP/$pkg"
    rm -rf "$root"
    mkdir -p "$root/DEBIAN"

    # Payload: the plugin tree, read-only reference copy.
    local share="$root/usr/share/ctrl-exec/plugins"
    stage_plugin_tree "$category" "$share"

    # Packaged docs: copyright + a native-package changelog.
    local docdir="$root/usr/share/doc/$pkg"
    mkdir -p "$docdir"
    cat > "$docdir/copyright" <<EOF
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: ctrl-exec-plugins
Source: $DEB_HOMEPAGE

Files: *
Copyright: 2026 OpenDigital CC <sjm@opendigital.cc>
License: see-individual-plugins
 This package bundles independently licensed plugins. Each plugin under
 /usr/share/ctrl-exec/plugins/$category carries its own LICENSE file; refer
 to those files for the licence terms covering each plugin.
EOF

    # Native-package changelog (Debian format), gzipped per policy.
    cat > "$docdir/changelog" <<EOF
$pkg ($version) unstable; urgency=medium

  * Bundle release $version of the $category plugins.

 -- $DEB_MAINTAINER  $(date -R)
EOF
    gzip -9n "$docdir/changelog"

    # Normalise permissions to Debian policy: 0755 dirs, 0755 executables,
    # 0644 everything else (the source tree is group-writable under the repo
    # umask, which lintian flags).
    find "$root/usr" -type d                 -exec chmod 0755 {} +
    find "$root/usr" -type f -perm /111      -exec chmod 0755 {} +
    find "$root/usr" -type f ! -perm /111    -exec chmod 0644 {} +
    chmod 0755 "$root/DEBIAN"

    # Installed-Size is in KiB, payload only (everything under the package root
    # except the DEBIAN control area).
    local isize
    isize="$(du -sk --exclude=DEBIAN "$root" | cut -f1)"

    # Control file. The extended description is indented one space per line;
    # blank lines become " .".
    {
        printf 'Package: %s\n'        "$pkg"
        printf 'Version: %s\n'        "$version"
        printf 'Architecture: all\n'
        printf 'Maintainer: %s\n'     "$DEB_MAINTAINER"
        printf 'Section: admin\n'
        printf 'Priority: optional\n'
        printf 'Homepage: %s\n'       "$DEB_HOMEPAGE"
        printf 'Recommends: %s\n'     "${DEB_RECOMMENDS[$category]}"
        printf 'Installed-Size: %s\n' "$isize"
        printf 'Description: %s\n'     "${DEB_SYNOPSIS[$category]}"
        while IFS= read -r line; do
            if [[ -z "$line" ]]; then
                printf ' .\n'
            else
                printf ' %s\n' "$line"
            fi
        done <<< "${DEB_DESCRIPTION[$category]}"
    } > "$root/DEBIAN/control"
    chmod 0644 "$root/DEBIAN/control"

    # Build with root:root ownership without needing root or fakeroot.
    dpkg-deb --root-owner-group --build "$root" "$dest" >/dev/null
    write_sha256 "$dest"
    rm -rf "$root"

    echo "$dest"
}

# ---------------------------------------------------------------------------
# OPENWRT PACKAGES
# ---------------------------------------------------------------------------
#
# The openwrt agent plugin (ce-agent-plugins/openwrt) is also shipped as an
# OpenWrt package, because an agent on a router has no dpkg. Its payload is
# staged once (stage_openwrt_payload) the way the .deb stages a category:
# read-only under /usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt/,
# without test/. Installing it activates nothing; the operator runs its
# install.sh. The scripts are POSIX sh, so every package is architecture
# independent ("all"; apk calls it "noarch"). No dependency on the
# ctrl-exec-agent package is declared: an agent installed from the core
# tarball has no package, and the package manager would then refuse the plugin.
#
# One builder per format, listed in OPENWRT_FORMATS; each takes
# (payload-root, version), writes <artefact> and <artefact>.sha256 into
# DIST_DIR and echoes the artefact path. A builder whose tooling is not on this
# host returns 3 and the format is skipped with a warning. To add a format:
# write build_openwrt_<fmt> with that contract, add <fmt> here and its file
# glob to OPENWRT_GLOBS, and add the variant to the plugin's test/container.sh
# VARIANTS list.
OPENWRT_PLUGIN=openwrt
OPENWRT_PKG=ctrl-exec-plugin-openwrt
OPENWRT_FORMATS=(ipk apk)
declare -A OPENWRT_GLOBS=(
    [ipk]="${OPENWRT_PKG}_*_all.ipk"
    [apk]="${OPENWRT_PKG}_*_all.apk"
)
# The .apk is written by apk-tools 3's `apk mkpkg`, which OpenWrt's own apk is
# built without; Alpine 3.24 ships apk-tools 3.0.8 (as core's
# openwrt/target.conf, OWRT_APK_BUILD_IMAGE). Nothing is pulled from here.
OPENWRT_APK_BUILD_IMAGE=alpine:3.24
OPENWRT_DEPENDS="busybox, ubus, uci, logd, rpcd"
OPENWRT_SYNOPSIS="ctrl-exec agent scripts for OpenWrt (network, firewall and VPN changes with rollback, backup and restore, status and diagnostics)"
OPENWRT_DESCRIPTION="Forty-five ctrl-exec agent scripts for an OpenWrt router: firewall
reload, service restart, adding or removing a network with rpcd's apply
with rollback (add, remove, confirm), port forwards and firewall rules
with rollback, DHCP pins, local DNS host records, client blocks and a
reboot that answers before the connection drops, WireGuard up/down and
peers with the pre-shared key as confidential input, interface MTU,
address and MAC with rollback, configuration backup as confidential
output and restore with rollback, installing a transferred package file,
timed egress entries and a per-address connection tracking flush, each
change with a list of its own, and reads that change nothing: clients,
the system and kernel logs, the network configuration, status,
interfaces, routes, IPv6, the firewall as applied, DHCP leases, DNS,
ping/traceroute/TCP tests, packet capture, connection tracking,
WireGuard, Wi-Fi, packages, traffic per client and VRRP state. The plugin is staged read-only under
/usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt; run its
install.sh to put the scripts in place and allowlist them. Installing
this package does not activate any script."

# stage_openwrt_payload <dest-root>: the openwrt plugin, without its tests,
# under <dest-root>/usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt.
stage_openwrt_payload() {
    local root="$1" share="$1/usr/share/ctrl-exec/plugins/ce-agent-plugins"
    mkdir -p "$share"
    tar -cf - \
        --exclude='*.bak' \
        --exclude='.git' \
        --exclude='.DS_Store' \
        --exclude="$OPENWRT_PLUGIN/test" \
        -C "$SRC_ROOT/ce-agent-plugins" "$OPENWRT_PLUGIN" \
        | tar -xf - -C "$share"
    find "$root" -type d               -exec chmod 0755 {} +
    find "$root" -type f -perm /111    -exec chmod 0755 {} +
    find "$root" -type f ! -perm /111  -exec chmod 0644 {} +
}

# owrt_tar <archive.tar.gz> <dir> <member>...: a gzip tar owned by root, the
# way OpenWrt's ipkg-build writes them (no root or fakeroot needed).
owrt_tar() {
    local out="$1" dir="$2"
    shift 2
    tar --format=gnu --numeric-owner --owner=0 --group=0 --sort=name \
        -cf - -C "$dir" "$@" | gzip -9n > "$out"
}

# openwrt_postinst: the post-install script of both packages. It only says
# where the plugin is; installing activates nothing.
openwrt_postinst() {
    cat <<'EOF'
#!/bin/sh
[ -n "$IPKG_INSTROOT" ] && exit 0
echo "ctrl-exec openwrt plugin staged in /usr/share/ctrl-exec/plugins/ce-agent-plugins/openwrt"
echo "Nothing is active yet: run its install.sh (see README.md there)."
exit 0
EOF
}

# build_openwrt_ipk <payload-root> <version>  ->  echoes the .ipk path
# The OpenWrt opkg format (24.10 and earlier), as ipkg-build writes it: a
# gzip tar holding ./debian-binary, ./control.tar.gz and ./data.tar.gz.
build_openwrt_ipk() {
    local payload="$1" version="$2"
    local ipk="${OPENWRT_PKG}_${version}_all.ipk"
    local dest="$DIST_DIR/$ipk" w="$BUILD_TMP/ipk"
    rm -rf "$w"
    mkdir -p "$w/control"
    local isize
    isize="$(du -sb "$payload" | cut -f1)"
    {
        printf 'Package: %s\n'        "$OPENWRT_PKG"
        printf 'Version: %s\n'        "$version"
        printf 'Depends: %s\n'        "$OPENWRT_DEPENDS"
        printf 'Source: %s\n'         "$DEB_HOMEPAGE"
        printf 'SourceName: %s\n'     "$OPENWRT_PKG"
        printf 'License: MIT\n'
        printf 'Section: admin\n'
        printf 'Architecture: all\n'
        printf 'Installed-Size: %s\n' "$isize"
        printf 'Maintainer: %s\n'     "$DEB_MAINTAINER"
        printf 'Description: %s\n'    "$OPENWRT_SYNOPSIS"
        while IFS= read -r line; do printf ' %s\n' "$line"; done <<< "$OPENWRT_DESCRIPTION"
    } > "$w/control/control"
    openwrt_postinst > "$w/control/postinst"
    chmod 0644 "$w/control/control"
    chmod 0755 "$w/control/postinst"
    owrt_tar "$w/control.tar.gz" "$w/control" ./control ./postinst
    owrt_tar "$w/data.tar.gz" "$payload" ./usr
    echo "2.0" > "$w/debian-binary"
    chmod 0644 "$w/debian-binary" "$w/control.tar.gz" "$w/data.tar.gz"
    owrt_tar "$dest" "$w" ./debian-binary ./data.tar.gz ./control.tar.gz
    write_sha256 "$dest"
    rm -rf "$w"
    echo "$dest"
}

# build_openwrt_apk <payload-root> <version>  ->  echoes the .apk path
# The OpenWrt apk-tools 3 format (25.12 and later), written by `apk mkpkg` in
# OPENWRT_APK_BUILD_IMAGE: the same payload, plus the file list OpenWrt's own
# packages carry in /lib/apk/packages, and the same post-install script.
# Unsigned: it installs with apk add --allow-untrusted. Returns 3, with the
# reason on stderr, when docker or the image is not here.
build_openwrt_apk() {
    local payload="$1" version="$2"
    local apk="${OPENWRT_PKG}_${version}_all.apk"
    local dest="$DIST_DIR/$apk" w="$BUILD_TMP/apk"
    if ! command -v docker >/dev/null 2>&1 || ! docker info >/dev/null 2>&1; then
        echo "docker is not here (or its daemon is not reachable)" >&2
        return 3
    fi
    if ! docker image inspect "$OPENWRT_APK_BUILD_IMAGE" >/dev/null 2>&1; then
        echo "image $OPENWRT_APK_BUILD_IMAGE is not present; pull it first: docker pull $OPENWRT_APK_BUILD_IMAGE" >&2
        return 3
    fi
    rm -rf "$w"
    mkdir -p "$w/out" "$w/scripts"
    cp -a "$payload" "$w/root"
    mkdir -p "$w/root/lib/apk/packages"
    find "$w/root" ! -type d -printf '/%P\n' | LC_ALL=C sort > "$w/list"
    mv "$w/list" "$w/root/lib/apk/packages/$OPENWRT_PKG.list"
    find "$w/root/lib" -type d -exec chmod 0755 {} +
    chmod 0644 "$w/root/lib/apk/packages/$OPENWRT_PKG.list"
    openwrt_postinst > "$w/scripts/post-install"
    chmod 0755 "$w/scripts/post-install"
    # The tree is copied inside the container and given to root there, so the
    # package records root:root without root or fakeroot on the host.
    # shellcheck disable=SC2016  # the sh -c script expands its own variables
    docker run --rm --pull never --network none --cpus 1 --memory 256m \
        -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
        -v "$w/root:/in/root:ro" -v "$w/scripts:/in/scripts:ro" -v "$w/out:/out" \
        "$OPENWRT_APK_BUILD_IMAGE" sh -c '
            set -e
            cp -a /in/root /tmp/root
            chown -R 0:0 /tmp/root
            apk mkpkg "$@" --files /tmp/root --output /out/pkg.apk
            chown "$HOST_UID:$HOST_GID" /out/pkg.apk' sh \
        --info "name:$OPENWRT_PKG" \
        --info "version:$version" \
        --info "arch:noarch" \
        --info "description:$OPENWRT_SYNOPSIS" \
        --info "license:MIT" \
        --info "origin:$OPENWRT_PKG" \
        --info "url:$DEB_HOMEPAGE" \
        --info "maintainer:$DEB_MAINTAINER" \
        --info "depends:${OPENWRT_DEPENDS//,/}" \
        --script post-install:/in/scripts/post-install \
        >&2 || die "apk mkpkg failed for $apk"
    [[ -s "$w/out/pkg.apk" ]] || die "apk mkpkg wrote no $apk"
    cp "$w/out/pkg.apk" "$dest"
    chmod 0644 "$dest"
    write_sha256 "$dest"
    rm -rf "$w"
    echo "$dest"
}

# build_openwrt_packages <version>: stage once, then each format's builder.
# A format whose tooling is not here (builder exit 3) is skipped with a
# warning; any other failure stops the release.
build_openwrt_packages() {
    local version="$1" fmt path rc payload="$BUILD_TMP/openwrt-payload"
    [[ -d "$SRC_ROOT/ce-agent-plugins/$OPENWRT_PLUGIN" ]] || return 0
    rm -rf "$payload"
    stage_openwrt_payload "$payload"
    for fmt in "${OPENWRT_FORMATS[@]}"; do
        rc=0
        path="$("build_openwrt_$fmt" "$payload" "$version")" || rc=$?
        if [[ $rc -eq 3 ]]; then
            warn "openwrt: the .$fmt package NOT built: its build tooling is not here (see above)."
            continue
        fi
        [[ $rc -eq 0 ]] || die "openwrt: the .$fmt package build failed (exit $rc)."
        BUILT_PKGS+=("$path")
        info "openwrt -> $(basename "$path")  ($(du -h "$path" | cut -f1))"
    done
    rm -rf "$payload"
}

# build_packages <category> <version>  ->  builds every enabled format for one
# bundle. Appends each artefact path to the global BUILT_PKGS array.
build_packages() {
    local category="$1" version="$2" path
    if [[ $BUILD_DEB -eq 1 ]]; then
        path="$(build_deb "$category" "$version")"
        BUILT_PKGS+=("$path")
        info "$category -> $(basename "$path")  ($(du -h "$path" | cut -f1))"
    fi
    if [[ $BUILD_OPENWRT -eq 1 && "$category" == ce-agent-plugins ]]; then
        build_openwrt_packages "$version"
    fi
    # Future: build_rpm / build_apk (alpine) here.
}

# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------

info "ctrl-exec-plugins release builder"
info "Version: $VERSION"
echo ""

# Scratch area for package staging; always cleaned up.
BUILD_TMP="${TMPDIR:-/tmp}/ce-plugins-release-$$"
trap 'rm -rf "$BUILD_TMP"' EXIT
mkdir -p "$BUILD_TMP"

if [[ $DRY_RUN -eq 0 ]]; then
    mkdir -p "$DIST_DIR"
    # Remove previous releases for the categories being built
    for category in "${CATEGORIES[@]}"; do
        prefix="${TARBALL_NAME[$category]}"
        old_count=$(find "$DIST_DIR" -maxdepth 1 -name "${prefix}-*.tar.gz" | wc -l)
        if [[ $old_count -gt 0 ]]; then
            rm -f "$DIST_DIR/${prefix}"-*.tar.gz "$DIST_DIR/${prefix}"-*.tar.gz.sha256
            info "Removed $old_count previous $prefix release(s)."
        fi
        # Remove previous Debian packages for this bundle.
        debprefix="${DEB_NAME[$category]}"
        deb_old=$(find "$DIST_DIR" -maxdepth 1 -name "${debprefix}_*_all.deb" | wc -l)
        if [[ $deb_old -gt 0 ]]; then
            rm -f "$DIST_DIR/${debprefix}"_*_all.deb "$DIST_DIR/${debprefix}"_*_all.deb.sha256
            info "Removed $deb_old previous $debprefix package(s)."
        fi
        # Remove previous OpenWrt packages with the agent bundle.
        if [[ "$category" == ce-agent-plugins ]]; then
            for fmt in "${OPENWRT_FORMATS[@]}"; do
                owrt_old=$(find "$DIST_DIR" -maxdepth 1 -name "${OPENWRT_GLOBS[$fmt]}" | wc -l)
                if [[ $owrt_old -gt 0 ]]; then
                    find "$DIST_DIR" -maxdepth 1 \( -name "${OPENWRT_GLOBS[$fmt]}" -o -name "${OPENWRT_GLOBS[$fmt]}.sha256" \) -delete
                    info "Removed $owrt_old previous $OPENWRT_PKG .$fmt package(s)."
                fi
            done
        fi
    done
fi

# Build every artefact from a stamped copy of the tree (see STAMPED above), so
# the working tree is never modified.
SRC_ROOT="$BUILD_TMP/src"
if [[ $DRY_RUN -eq 0 ]]; then
    mkdir -p "$SRC_ROOT"
    for category in "${CATEGORIES[@]}"; do
        cp -a "$REPO_ROOT/${CATEGORY_DIR[$category]}" "$SRC_ROOT/"
    done
    for rel in "${STAMPED[@]}"; do
        [[ -f "$SRC_ROOT/$rel" ]] || continue   # category not being built
        grep -q "^our \$VERSION = '[^']*';" "$SRC_ROOT/$rel" \
            || die "$rel has no \"our \$VERSION = '...';\" line to stamp."
        sed -i "s/^our \$VERSION = '[^']*';/our \$VERSION = '$VERSION';/" "$SRC_ROOT/$rel"
    done
fi

BUILT=()
BUILT_PKGS=()

for category in "${CATEGORIES[@]}"; do
    src_dir="${CATEGORY_DIR[$category]}"
    tarball="${TARBALL_NAME[$category]}-${VERSION}.tar.gz"
    dest="$DIST_DIR/$tarball"

    plugin_count=$(find "$REPO_ROOT/$src_dir" -mindepth 2 -maxdepth 2 \
        -name README.md 2>/dev/null | wc -l | tr -d ' ')

    if [[ $DRY_RUN -eq 1 ]]; then
        info "[dry-run] $category -> $tarball  ($plugin_count plugin(s))"
        if [[ $BUILD_DEB -eq 1 ]]; then
            info "[dry-run] $category -> ${DEB_NAME[$category]}_${VERSION}_all.deb"
        fi
        if [[ $BUILD_OPENWRT -eq 1 && "$category" == ce-agent-plugins ]]; then
            for fmt in "${OPENWRT_FORMATS[@]}"; do
                info "[dry-run] openwrt -> ${OPENWRT_GLOBS[$fmt]/\*/$VERSION}"
            done
        fi
        continue
    fi

    tar -czf "$dest" \
        --exclude='*.bak' \
        --exclude='.git' \
        --exclude='.DS_Store' \
        -C "$SRC_ROOT" \
        "$src_dir"

    sha256sum "$dest" | awk '{print $1"  '"$tarball"'"}' \
        > "$DIST_DIR/${tarball}.sha256"

    size=$(du -sh "$dest" | cut -f1)
    info "$category -> $tarball  ($plugin_count plugin(s), $size)"
    BUILT+=("$dest")

    # Per-bundle native packages (deb today; rpm/apk/ipk later).
    build_packages "$category" "$VERSION"
done

echo ""

# ---------------------------------------------------------------------------
# Dry run exit
# ---------------------------------------------------------------------------

if [[ $DRY_RUN -eq 1 ]]; then
    info "Dry run complete - no files written."
    exit 0
fi

# ---------------------------------------------------------------------------
# Single-category exit (no git, no version bump)
# ---------------------------------------------------------------------------

if [[ $FULL_RELEASE -eq 0 ]]; then
    info "Done. Artefacts written to dist/"
    [[ ${#BUILT_PKGS[@]} -gt 0 ]] && info "Built ${#BUILT_PKGS[@]} package(s)."
    info "VERSION untouched (single category build)."
    exit 0
fi

# ---------------------------------------------------------------------------
# Git: commit the release, tag that commit, open the next version
# ---------------------------------------------------------------------------
#
# VERSION is left as the release. The tag goes on the commit that carries
# dist/, and VERSION moves to the next patch only after the tag (open_next).

NEXT_VERSION=''

echo ""
echo "================================================================"
echo " Release $VERSION built"
echo "================================================================"
echo ""
for dest in "${BUILT[@]}"; do
    tarball=$(basename "$dest")
    echo "  Tarball:   dist/$tarball"
    echo "  Checksum:  dist/${tarball}.sha256"
done
for dest in "${BUILT_PKGS[@]}"; do
    pkg=$(basename "$dest")
    echo "  Package:   dist/$pkg"
    echo "  Checksum:  dist/${pkg}.sha256"
done
echo ""

if [[ $AUTO -eq 1 ]]; then
    git -C "$REPO_ROOT" add dist/
    git -C "$REPO_ROOT" commit -q -m "release: $VERSION"
    tag_release
    open_next
    git -C "$REPO_ROOT" push
    git -C "$REPO_ROOT" push origin "$TAG"
    info "Released $VERSION, opened $NEXT_VERSION, pushed."
else
    echo "Next steps, in this order:"
    echo ""
    echo "  1. Commit the release (VERSION stays $VERSION):"
    echo "       git add dist/"
    echo "       git commit -m 'release: $VERSION'"
    echo ""
    echo "  2. Tag that commit (refuses unless its VERSION is $VERSION and it has dist/):"
    echo "       ./make-release.sh --tag"
    echo ""
    echo "  3. Open the next version (bumps VERSION, commits 'chore: open ...'):"
    echo "       ./make-release.sh --open-next"
    echo ""
    echo "  4. Push commits and tag:"
    echo "       git push && git push origin $TAG"
    echo ""
fi

echo "================================================================"
