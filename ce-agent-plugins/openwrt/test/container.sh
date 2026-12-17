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
# An apk variant also gets small test packages and a signed repository index
# (openwrt-package-install, openwrt-packages upgradable), made with apk-tools
# 3's mkpkg and mkndx in the image make-release.sh builds the .apk with, and
# a throwaway key from the host's openssl; without them those checks SKIP.
# Then a second container per variant boots the image's own init (procd, netifd,
# dnsmasq; CAP_NET_ADMIN, still no network) for test/container-0323-dns.sh and
# test/container-0324-dns.sh and test/container-0324-alias.sh and test/container-0327-dns.sh (a veth pair, a DHCP
# client: a real lease).
set -u

# The tested variants, one per line: <name> <image> <package format>.
# Add a line here to test another OpenWrt release, target or format.
VARIANTS="
24.10.4-x86-64 openwrt/rootfs:x86-64-24.10.4 ipk
25.12.6-x86-64 openwrt/rootfs:x86-64-25.12.6 apk
"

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

# apk_fixtures DIR: test .apk packages in DIR, and DIR/repo/packages.adb (an
# index holding cepkg-test 1.1-r1) signed with DIR/cetest.pem's private
# half. 1 (and nothing) when openssl, docker or the builder image is missing.
apk_fixtures() {
    local d="$1" img
    img="$(sed -n 's/^OPENWRT_APK_BUILD_IMAGE=//p' "$REPO/make-release.sh")"
    command -v openssl > /dev/null 2>&1 || return 1
    [ -n "$img" ] && docker image inspect "$img" > /dev/null 2>&1 || return 1
    mkdir -p "$d/key" "$d/repo"
    openssl ecparam -name prime256v1 -genkey -noout -out "$d/key/cetest.rsa" 2> /dev/null || return 1
    openssl ec -in "$d/key/cetest.rsa" -pubout -out "$d/cetest.pem" 2> /dev/null || return 1
    chmod 0644 "$d/key/cetest.rsa"
    # shellcheck disable=SC2016  # the sh -c script expands its own variables
    docker run --rm --pull never --network none --cpus 1 --memory 256m \
        -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
        -v "$d:/out" "$img" sh -c '
            set -e
            mk() {  # name version arch depends
                rm -rf /tmp/r
                mkdir -p /tmp/r/usr/share/cepkg
                echo "$1 $2" > "/tmp/r/usr/share/cepkg/$1"
                apk mkpkg --info "name:$1" --info "version:$2" --info "arch:$3" --info "depends:$4" \
                    --info "description:a test package" --files /tmp/r --output "/out/$1-$2.apk"
            }
            mk cepkg-test 1.0-r1 noarch ""
            mk cepkg-test 1.1-r1 noarch ""
            mk cepkg-needy 1.0-r0 noarch "libc cepkg-nowhere>=1.0"
            mk cepkg-alien 1.0-r0 aarch64_cortex-a53 ""
            mv /out/cepkg-test-1.1-r1.apk /out/repo/
            apk mkndx --allow-untrusted --sign-key /out/key/cetest.rsa --output /out/repo/packages.adb /out/repo/cepkg-test-1.1-r1.apk > /dev/null
            rm -rf /out/key
            chown -R "$HOST_UID:$HOST_GID" /out' > "$T/apkfix.log" 2>&1 || { cat "$T/apkfix.log"; rm -rf "$d"; return 1; }
}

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
    cp "$DIR/test/container-0323.sh" "$T/in/container-0323.sh"
    cp "$DIR/test/container-0323-dns.sh" "$T/in/container-0323-dns.sh"
    rm -rf "$T/in/apkfix"
    if [ "$fmt" = apk ] && ! apk_fixtures "$T/in/apkfix"; then
        echo "  INFO  no apk test packages (openssl, docker or the builder image missing): their checks SKIP"
    fi
    docker run --rm --pull never --cpus 1 --memory 512m --network none \
        -v "$T/in:/in:ro" "$image" /bin/sh /in/check.sh "/in/plugin.$fmt" "$fmt" > "$T/out" 2>&1
    rc=$?
    cat "$T/out"
    p="$(grep -c '^  PASS' "$T/out")"
    f="$(grep -c '^  FAIL' "$T/out")"
    s="$(grep -c '^  SKIP' "$T/out")"
    pass=$((pass + p))
    fail=$((fail + f))
    skip=$((skip + s))
    if [ "$rc" -ne 0 ] && [ "$f" -eq 0 ]; then
        echo "  FAIL  container exited $rc"
        fail=$((fail + 1))
    fi
    # The DNS scripts against the image's own init: procd, netifd and the real dnsmasq,
    # queried. Needs CAP_NET_ADMIN (dummy interfaces), still no network. One fresh
    # container per script: 0.3.23's domain, address and forward scripts, then 0.3.24's
    # one-instance serve script and its alias script.
    mkdir -p "$T/in/scripts"
    cp "$DIR"/*.sh "$DIR"/*.lib "$T/in/scripts/"
    for dnst in container-0323-dns.sh:"domain, address, host and forward scripts" container-0324-dns.sh:"serve script, one instance" container-0324-alias.sh:"alias script, an alias that follows a lease" container-0327-dns.sh:"serve script beside a second instance, the confirm health check"; do
        dnsf="${dnst%%:*}"
        dnsw="${dnst#*:}"
        echo "## $name: DNS $dnsw against running dnsmasq (CAP_NET_ADMIN, dummy interfaces)"
        echo
        cp "$DIR/test/$dnsf" "$T/in/$dnsf"
        cname="ce-openwrt-dns-$$"
        docker rm -f "$cname" > /dev/null 2>&1
        docker run -d --pull never --name "$cname" --cap-add NET_ADMIN --cpus 1 --memory 512m --network none "$image" /sbin/init > /dev/null
        sleep 10
        docker cp "$T/in/scripts" "$cname:/in-scripts" > /dev/null
        docker cp "$T/in/$dnsf" "$cname:/in-dns.sh" > /dev/null
        docker exec "$cname" /bin/sh /in-dns.sh /in-scripts > "$T/out" 2>&1
        rc=$?
        docker rm -f "$cname" > /dev/null 2>&1
        cat "$T/out"
        p="$(grep -c '^  PASS' "$T/out")"
        f="$(grep -c '^  FAIL' "$T/out")"
        s="$(grep -c '^  SKIP' "$T/out")"
        pass=$((pass + p))
        fail=$((fail + f))
        skip=$((skip + s))
        if [ "$p" -eq 0 ]; then
            echo "  FAIL  the DNS container ran no check (exit $rc)"
            fail=$((fail + 1))
        fi
        echo
    done
done <<< "$VARIANTS"

echo "Results: $pass passed, $fail failed, $skip skipped"
if [ "$fail" -gt 0 ]; then echo "VERDICT: FAIL"; exit 1; fi
if [ "$pass" -eq 0 ]; then echo "VERDICT: SKIP"; exit 0; fi
echo "VERDICT: PASS"
