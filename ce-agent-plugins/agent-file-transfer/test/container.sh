#!/bin/bash
# Container check for agent-file-receive on a stock OpenWrt router: the 24.10 and
# 25.12 rootfs images (busybox: no stat, no ss, whole-second sleep), no network.
#
#   bash test/container.sh [--dir <plugin dir>]
#
# The images have no bash and no openssl, and nothing can be installed with no
# network, so the host's bash and openssl (and the glibc they need) are mounted
# read-only (with /etc/ssl for openssl.cnf) and put last on PATH: every other command is the image's busybox.
# The plugin dir (default: this plugin) is mounted read-only at /plugin. The
# images must already be present (this test never pulls); a missing docker or
# image is a SKIP.
set -u
DIR="$(cd "$(dirname "$0")/.." && pwd)"
IMAGES="openwrt/rootfs:x86-64-24.10.4 openwrt/rootfs:x86-64-25.12.6"
while [ $# -gt 0 ]; do
    case "$1" in
        --dir) DIR="$(cd "${2:-}" && pwd)"; shift 2 ;;
        *) echo "usage: container.sh [--dir <plugin dir>]" >&2; exit 2 ;;
    esac
done
echo "# Container check: agent-file-receive on OpenWrt"
command -v docker > /dev/null 2>&1 || { echo "SKIP: docker not available"; echo "VERDICT: SKIP"; exit 0; }
GL=/usr/lib/x86_64-linux-gnu
[ -x /usr/bin/bash ] && [ -x /usr/bin/openssl ] && [ -e "$GL/ld-linux-x86-64.so.2" ] \
    || { echo "SKIP: host bash, openssl or glibc loader not found"; echo "VERDICT: SKIP"; exit 0; }
CHECK="$(cd "$(dirname "$0")" && pwd)/container-check.sh"
fails=0
ran=0
for image in $IMAGES; do
    echo
    echo "## $image"
    docker image inspect "$image" > /dev/null 2>&1 || { echo "  SKIP  image not present"; continue; }
    ran=$((ran + 1))
    out="$(docker run --rm --name "${PREFIX:-ce-aft}-openwrt" --pull never --cpus 1 --memory 512m --network none \
        -v "$GL:$GL:ro" \
        -v "$GL/ld-linux-x86-64.so.2:/lib64/ld-linux-x86-64.so.2:ro" \
        -v /etc/ssl:/etc/ssl:ro -v /usr/lib/ssl:/usr/lib/ssl:ro \
        -v /usr/bin/bash:/opt/gbin/bash:ro \
        -v /usr/bin/openssl:/opt/gbin/openssl:ro \
        -v "$DIR:/plugin:ro" \
        -v "$CHECK:/check.sh:ro" \
        "$image" sh -c 'PATH="$PATH:/opt/gbin" exec bash /check.sh /plugin' 2>&1)"
    echo "$out"
    case "$out" in *"  FAIL"*) fails=$((fails + 1)) ;; esac
done
echo
if [ "$fails" -ne 0 ]; then echo "VERDICT: FAIL"; exit 1; fi
[ "$ran" -gt 0 ] && echo "VERDICT: PASS" || echo "VERDICT: SKIP"
