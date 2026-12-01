#!/bin/bash
# Container check for the openwrt plugin: install the built OpenWrt package
# in an OpenWrt rootfs image and run the scripts and install.sh under that
# image's own busybox (test/container-check.sh does the work inside).
#
#   bash test/container.sh [--pkg FILE] [<variant>...]
#
# With no variant every one in VARIANTS runs. The package is built from this
# tree with make-release.sh (--category ce-agent-plugins --no-deb, into a
# scratch dist; no git change) unless --pkg names one.
# Every container: docker run --rm --cpus 1 --memory 512m, no network, removed
# afterwards. The image must already be present: this test never pulls (pull it
# yourself: docker pull <image>). A missing docker or image is a SKIP.
set -u

# The tested variants, one per line: <name> <image> <package format>.
# Add a line here to test another OpenWrt release, target or format.
VARIANTS="
24.10.4-x86-64 openwrt/rootfs:x86-64-24.10.4 ipk
"
# 25.12.6-x86-64 openwrt/rootfs:x86-64-25.12.6 apk is not listed yet: the
# .apk installs and removes there (container-check.sh has its commands), but
# some scripts' checks still assume 24.10 (README, Limitations).

DIR="$(cd "$(dirname "$0")/.." && pwd)"
REPO="$(cd "$DIR/../.." && pwd)"
PKG=''
WANT=()
while [ $# -gt 0 ]; do
    case "$1" in
        --pkg) PKG="${2:-}"; shift 2 ;;
        -h|--help) sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) WANT+=("$1"); shift ;;
    esac
done

echo "# Container check: openwrt (ce-agent-plugins)"
echo "Generated: $(date -u '+%Y-%m-%dT%H:%M:%SZ')"
echo

if ! command -v docker > /dev/null 2>&1; then
    echo "SKIP: docker not available"
    echo "VERDICT: SKIP"
    exit 0
fi

T="$(mktemp -d "${TMPDIR:-/tmp}/openwrt-container.XXXXXX")" || exit 2
trap 'rm -rf "$T"' EXIT
trap 'exit 130' INT TERM

if [ -z "$PKG" ]; then
    mkdir -p "$T/dist"
    if ! DIST_DIR="$T/dist" TMPDIR="$T" bash "$REPO/make-release.sh" --category ce-agent-plugins --no-deb > "$T/build.log" 2>&1; then
        cat "$T/build.log"
        echo "VERDICT: FAIL"
        exit 1
    fi
fi

pass=0 fail=0 skip=0
while read -r name image fmt; do
    [ -n "$name" ] || continue
    if [ ${#WANT[@]} -gt 0 ]; then
        hit=0
        for w in "${WANT[@]}"; do [ "$w" = "$name" ] && hit=1; done
        [ "$hit" = 1 ] || continue
    fi
    echo "## $name ($image, .$fmt)"
    echo
    pkg="$PKG"
    [ -n "$pkg" ] || pkg="$(find "$T/dist" -maxdepth 1 -name "*.$fmt" | head -n 1)"
    if [ -z "$pkg" ] || [ ! -f "$pkg" ]; then
        echo "  FAIL  no .$fmt package built"
        fail=$((fail + 1))
        continue
    fi
    if ! docker image inspect "$image" > /dev/null 2>&1; then
        echo "  SKIP  image $image not present (docker pull $image)"
        skip=$((skip + 1))
        continue
    fi
    mkdir -p "$T/in"
    cp "$pkg" "$T/in/plugin.$fmt"
    cp "$DIR/test/container-check.sh" "$T/in/check.sh"
    cp "$DIR/test/container-network.sh" "$T/in/container-network.sh"
    cp "$DIR/test/container-reads.sh" "$T/in/container-reads.sh"
    cp "$DIR/test/container-changes.sh" "$T/in/container-changes.sh"
    cp "$DIR/test/container-0317.sh" "$T/in/container-0317.sh"
    docker run --rm --cpus 1 --memory 512m --network none \
        -v "$T/in:/in:ro" "$image" /bin/sh /in/check.sh "/in/plugin.$fmt" "$fmt" > "$T/out" 2>&1
    rc=$?
    cat "$T/out"
    p="$(grep -c '^  PASS' "$T/out")"
    f="$(grep -c '^  FAIL' "$T/out")"
    pass=$((pass + p))
    fail=$((fail + f))
    if [ "$rc" -ne 0 ] && [ "$f" -eq 0 ]; then
        echo "  FAIL  container exited $rc"
        fail=$((fail + 1))
    fi
    echo
done <<< "$VARIANTS"

echo "Results: $pass passed, $fail failed, $skip skipped"
if [ "$fail" -gt 0 ]; then echo "VERDICT: FAIL"; exit 1; fi
if [ "$pass" -eq 0 ]; then echo "VERDICT: SKIP"; exit 0; fi
echo "VERDICT: PASS"
