#!/bin/sh
# openwrt-package-install - install one package file that was transferred
# to the router, with its dependencies from the files beside it (offline)
# or, when asked, from the feeds.
#
#   openwrt-package-install.sh install --file NAME [--deps local|feeds] [--preview]
#
# NAME is a file name, never a path: the package must be in the fixed
# incoming folder /tmp/ctrl-exec-incoming (a transfer lands it there, for
# example ce-push-blob --output /tmp/ctrl-exec-incoming/NAME; an .ipk is a
# gzip tar archive, so agent-file-receive takes it as it is). NAME: letters,
# digits and . _ + -, ending in .ipk, at most 128.
#
# Dependencies: the package's Depends (an alternative "a | b": the first
# met; version constraints are left to opkg), each met by an installed
# package (or one that provides it) or by a package file in the incoming
# folder, followed to their own dependencies.
#   --deps local (default)  only those: a dependency met by neither is
#                           refused, with the list (air-gapped use)
#   --deps feeds            what the folder lacks is left to opkg and the
#                           feed lists (opkg update must have run)
# One opkg install of the package and the folder's files it needs.
#
# Refused (exit 3, nothing changed): a package for another architecture
# (opkg print-architecture); dependencies that cannot be met (--deps local);
# not an .ipk opkg can read; apk (OpenWrt 25.12 and later) is not supported
# yet. Not found (exit 4): no such file in the folder. The same version
# installed already: "NO CHANGE" (exit 0).
#
# Apply: at once, no rollback: installing a package changes no network or
# firewall configuration. A package whose install script needs more than
# the profile's capabilities (a kernel module: CAP_SYS_MODULE) fails in
# that script: opkg says so (exit 1).
# --preview prints the files opkg would be given under "PREVIEW - nothing
# changed", exits 10.
#
# Output (stdout): a heading line, then "install NAME VERSION (FILE)" per
# package, then opkg's own lines when it ran.
#   INSTALLED - <package> <version>
#   PREVIEW - nothing changed
#   NO CHANGE - <package> <version> is installed
#
# Needs root (opkg).
# Exit: 0 installed or no change; 1 opkg failed; 2 usage; 3 refused;
#       4 not found; 10 preview.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# the incoming folder and /usr/lib/opkg/status.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

INCOMING="$ROOT/tmp/ctrl-exec-incoming"
STATUS="$ROOT/usr/lib/opkg/status"

usage() {
    echo "usage: openwrt-package-install.sh install --file NAME [--deps local|feeds] [--preview]   (NAME in /tmp/ctrl-exec-incoming)" >&2
    exit 2
}
bad() { echo "openwrt-package-install: $1" >&2; usage; }
log() { logger -t openwrt-package-install -- "$*" 2> /dev/null || true; }

[ "${1:-}" = install ] || usage
shift
file='' deps=local preview=0
while [ $# -gt 0 ]; do
    case "$1" in
        --preview) preview=1; shift ;;
        --file|--deps)
            [ $# -ge 2 ] || bad "$1 needs a value"
            case "$1" in
                --file)
                    case "$2" in
                        [A-Za-z0-9]*.ipk) ;;
                        *) bad "--file: a file name ending in .ipk" ;;
                    esac
                    case "$2" in *[!A-Za-z0-9._+-]*) bad "--file: letters, digits and . _ + - only, no path" ;; esac
                    [ "${#2}" -le 128 ] || bad "--file: at most 128 characters"
                    file="$2" ;;
                --deps)
                    case "$2" in local|feeds) deps="$2" ;; *) bad "--deps: local or feeds" ;; esac ;;
            esac
            shift 2 ;;
        *) bad "unknown argument" ;;
    esac
done
[ -n "$file" ] || bad "--file is required"

if ! command -v opkg > /dev/null 2>&1; then
    if command -v apk > /dev/null 2>&1; then
        echo "refused, nothing changed: this router uses apk (OpenWrt 25.12 or later); installing a package file is supported for opkg only so far" >&2
        exit 3
    fi
    echo "failed: no opkg; nothing changed" >&2
    exit 1
fi
if [ ! -f "$INCOMING/$file" ] || [ -L "$INCOMING/$file" ]; then
    echo "not found: no file $file in /tmp/ctrl-exec-incoming; nothing changed" >&2
    exit 4
fi

tmp_init openwrt-package-install
T="$TMPD"
# control_of FILE: the control fields of an .ipk (a gzip tar holding
# control.tar.gz) as "Field: value" lines
control_of() {
    tar -xzOf "$1" ./control.tar.gz 2> /dev/null | tar -xzOf - ./control 2> /dev/null ||
        tar -xzOf "$1" control.tar.gz 2> /dev/null | tar -xzOf - control 2> /dev/null
}
# the folder's packages: "package<TAB>version<TAB>arch<TAB>file<TAB>depends<TAB>provides"
: > "$T/index"
for f in "$INCOMING"/*.ipk; do
    if [ ! -f "$f" ] || [ -L "$f" ]; then continue; fi
    control_of "$f" > "$T/ctl" || continue
    awk -F ': ' -v OFS="$TAB" -v f="${f##*/}" '
        $1 == "Package" { p = $2 } $1 == "Version" { v = $2 } $1 == "Architecture" { a = $2 }
        $1 == "Depends" { d = $2 } $1 == "Provides" { pr = $2 }
        END { if (p != "") print p, v, a, f, d, pr }' "$T/ctl" >> "$T/index"
done
self="$(awk -F "$TAB" -v f="$file" '$4 == f' "$T/index")"
[ -n "$self" ] || { echo "refused, nothing changed: $file is not a package opkg can read (no control file)" >&2; exit 3; }
pkg="$(printf '%s\n' "$self" | cut -f 1)"
ver="$(printf '%s\n' "$self" | cut -f 2)"
arch="$(printf '%s\n' "$self" | cut -f 3)"
if [ "$arch" != all ] && ! opkg print-architecture 2> /dev/null | awk -v a="$arch" '$1 == "arch" && $2 == a { f = 1 } END { exit !f }'; then
    echo "refused, nothing changed: $pkg is for architecture $arch, which this router does not take" >&2
    exit 3
fi
# installed: "name<TAB>version<TAB>provides" from opkg's status file
awk -F ': ' -v OFS="$TAB" '
    $1 == "Package" { p = $2; v = ""; pr = ""; ok = 0 }
    $1 == "Version" { v = $2 } $1 == "Provides" { pr = $2 }
    $1 == "Status" && $2 ~ / installed$/ { ok = 1 }
    /^$/ { if (p != "" && ok) print p, v, pr; p = "" }
    END { if (p != "" && ok) print p, v, pr }' "$STATUS" 2> /dev/null > "$T/installed"
if awk -F "$TAB" -v p="$pkg" -v v="$ver" '$1 == p && $2 == v { f = 1 } END { exit !f }' "$T/installed"; then
    echo "NO CHANGE - $pkg $ver is installed"
    exit 0
fi

# the closure of what the folder must give: "install<TAB>pkg<TAB>ver<TAB>file"
# and "missing<TAB>dep" lines
awk -F "$TAB" -v root="$pkg" '
    FNR == 1 { fi++ }
    fi == 1 { inst[$1] = 1; n = split($3, pr, /, */); for (i = 1; i <= n; i++) { x = pr[i]; sub(/ .*/, "", x); if (x != "") inst[x] = 1 }; next }
    fi == 2 {
        if (!($1 in file)) { file[$1] = $4; ver[$1] = $2; dep[$1] = $5 }
        n = split($6, pr, /, */); for (i = 1; i <= n; i++) { x = pr[i]; sub(/ .*/, "", x); if (x != "" && !(x in prov)) prov[x] = $1 }
        next
    }
    function want(p,    n, d, i, alt, k, j, a, got) {
        if (p in done) return
        done[p] = 1
        printf "install\t%s\t%s\t%s\n", p, ver[p], file[p]
        n = split(dep[p], d, /, */)
        for (i = 1; i <= n; i++) {
            k = split(d[i], alt, / *\| */); got = ""
            for (j = 1; j <= k; j++) {
                a = alt[j]; sub(/ *\(.*$/, "", a); sub(/^ +/, "", a); sub(/ +$/, "", a)
                if (a == "") continue
                if (a in inst) { got = "-"; break }
                if (a in file) { got = a; break }
                if (a in prov) { got = prov[a]; break }
            }
            if (got == "-") continue
            if (got != "") { want(got); continue }
            a = alt[1]; sub(/ *\(.*$/, "", a); sub(/^ +/, "", a)
            if (!(a in miss)) { miss[a] = 1; printf "missing\t%s\n", a }
        }
    }
    END { want(root) }' "$T/installed" "$T/index" > "$T/closure"
if grep -q '^missing' "$T/closure" && [ "$deps" = local ]; then
    echo "refused, nothing changed: dependencies neither installed nor in /tmp/ctrl-exec-incoming (or use --deps feeds):" >&2
    sed -n 's/^missing\t/  /p' "$T/closure" >&2
    exit 3
fi
if [ "$preview" = 1 ]; then
    echo "PREVIEW - nothing changed"
    awk -F "$TAB" '$1 == "install" { print "install " $2 " " $3 " (" $4 ")" } $1 == "missing" { print "from the feeds: " $2 }' "$T/closure"
    exit 10
fi
# the files, the package's own last; opkg orders the install itself
awk -F "$TAB" -v d="$INCOMING" '$1 == "install" { print d "/" $4 }' "$T/closure" | awk '{ l[NR] = $0 } END { for (i = NR; i >= 1; i--) print l[i] }' > "$T/files"
set --
while IFS= read -r f; do set -- "$@" "$f"; done < "$T/files"
if opkg install "$@" > "$T/out" 2>&1; then
    echo "INSTALLED - $pkg $ver"
    awk -F "$TAB" '$1 == "install" { print "install " $2 " " $3 " (" $4 ")" }' "$T/closure"
    sed 's/^/opkg: /' "$T/out"
    log "installed $pkg $ver from $file"
    exit 0
fi
echo "failed: opkg install of $pkg $ver failed:" >&2
sed 's/^/  opkg: /' "$T/out" >&2
log "install of $pkg $ver from $file failed"
exit 1
