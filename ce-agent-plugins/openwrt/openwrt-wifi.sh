#!/bin/sh
# openwrt-wifi - the radios, the Wi-Fi networks on them, their channels and
# the state of each wireless interface (an access point or a client). Wi-Fi
# keys are never printed. Changes nothing.
#
#   openwrt-wifi.sh status [--json]
#
# netifd (`ubus call network.wireless status`): per radio up, disabled,
# pending and its config (band, channel, htmode, country, txpower, ...);
# per wifi-iface its section, ifname and config (mode, ssid, encryption,
# network, ...). Options whose name holds key, password, passwd, psk or
# secret are dropped as they are read and named under "left out".
# Live, per interface with an ifname: operstate and carrier (/sys/class/net)
# and, with iwinfo (package iwinfo), ESSID, access point (the one a client
# is associated to, or Not-Associated), mode, channel, signal, link quality
# and bit rate. A router without Wi-Fi has no radios: not an error, whether
# netifd answers with none or has no network.wireless object at all (25.12
# with no /etc/config/wireless, netifd's network object there); netifd
# stays ok. Any other failure of the call is netifd failed.
#
# Text (default): "radio ..." and "wifi-iface ..." lines, the names left
# out, "ok: ..." last. --json:
#   {"radios":[{"name","up","disabled","pending","config":{..},
#     "interfaces":[{"section","ifname","config":{..},"operstate","carrier",
#     "live":{"essid","access_point","mode","channel","signal","quality",
#     "bitrate"}}]}],"left_out":[..],"sources":{"netifd","iwinfo"}}
# A source is ok, absent or failed. --text is accepted and changes nothing.
#
# Root: none needed for netifd's status; iwinfo may need root for some
# drivers.
# Exit: 0 ok, 2 usage.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /sys.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-wifi.sh status [--json]   (text by default; --text accepted)" >&2
    exit 2
}

[ "${1:-}" = status ] || usage
shift
JSON=0
for a in "$@"; do
    case "$a" in
        --json) JSON=1 ;;
        --text) ;;
        *) usage ;;
    esac
done

tmp_init openwrt-wifi
REC="$TMPD/rec"
: > "$REC"

st_netifd=absent
if command -v ubus > /dev/null 2>&1; then
    # secret options become an X row naming them, here in the pipe: the
    # status (with the keys) is held in a variable, never in a file
    ws="$(ubus call network.wireless status 2> /dev/null)"
    ws_rc=$?
    # no network.wireless object (exit 4, UBUS_STATUS_NOT_FOUND, and not
    # listed) while netifd's network object is there: netifd has no Wi-Fi
    # to manage (OpenWrt 25.12 without /etc/config/wireless), the same
    # answer as an empty status: 0 radios
    if [ "$ws_rc" = 4 ] && ! ubus list network.wireless > /dev/null 2>&1 &&
        ubus list network > /dev/null 2>&1; then
        st_netifd=ok
        ws=''
    elif [ "$ws_rc" = 0 ]; then
        st_netifd=ok
        printf '%s\n' "$ws" | jflat | awk -F "$TAB" -v OFS="$TAB" '
        {
            n = split($1, p, "/")
            o = tolower(p[n])
            if (n >= 3 && p[n - 1] == "config" && o ~ /key|password|passwd|psk|secret/ && o != "public_key") { print "X", $1; next }
            print "W", $1, $2
        }' >> "$REC"
        ws=''
    else
        st_netifd=failed
    fi
fi
st_iwinfo=absent
command -v iwinfo > /dev/null 2>&1 && st_iwinfo=ok
awk -F "$TAB" '$1 == "W" && $2 ~ /\/interfaces\/[0-9]+\/ifname$/ { print $3 }' "$REC" > "$TMPD/ifnames"
while read -r ifn; do
    ifname_ok "$ifn" || continue
    d="$ROOT/sys/class/net/$ifn"
    [ -r "$d/operstate" ] && printf 'S\t%s\toperstate\t%s\n' "$ifn" "$(cat "$d/operstate")" >> "$REC"
    c="$(cat "$d/carrier" 2> /dev/null)"
    [ -n "$c" ] && printf 'S\t%s\tcarrier\t%s\n' "$ifn" "$c" >> "$REC"
    if [ "$st_iwinfo" = ok ]; then
        iwinfo "$ifn" info 2> /dev/null | awk -v i="$ifn" '
        function put(k, v) { gsub(/^[ \t]+|[ \t]+$/, "", v); if (v != "") printf "L\t%s\t%s\t%s\n", i, k, v }
        /ESSID:/ { v = $0; sub(/.*ESSID: /, "", v); gsub(/"/, "", v); put("essid", v) }
        /Access Point:/ { v = $0; sub(/.*Access Point: /, "", v); put("access_point", v) }
        /Mode:/ && /Channel:/ { v = $0; sub(/.*Mode: /, "", v); sub(/ .*/, "", v); put("mode", v); v = $0; sub(/.*Channel: /, "", v); sub(/ .*/, "", v); put("channel", v) }
        /Signal:/ { v = $0; sub(/.*Signal: /, "", v); sub(/ dBm.*/, "", v); put("signal", v) }
        /Link Quality:/ { v = $0; sub(/.*Link Quality: /, "", v); sub(/ .*/, "", v); put("quality", v) }
        /Bit Rate:/ { v = $0; sub(/.*Bit Rate: /, "", v); put("bitrate", v) }' >> "$REC"
    fi
done < "$TMPD/ifnames"

awk -F "$TAB" -v json="$JSON" -v sn="$st_netifd" -v si="$st_iwinfo" "$AWK_LIB"'
function add(arr, k, v) { if (k in arr) arr[k] = arr[k] SUBSEP v; else arr[k] = v }
function jlist(s,    a, n, i, o) {
    if (s == "") return "[]"
    n = split(s, a, SUBSEP); o = ""
    for (i = 1; i <= n; i++) o = o (i > 1 ? "," : "") js(a[i])
    return "[" o "]"
}
function tl(s) { gsub(SUBSEP, ",", s); return dash(s) }
$1 == "X" {
    n = split($2, p, "/")
    # radio0/interfaces/0/config/key: named by the section, once netifd told it
    lo[++nlo] = $2
    next
}
$1 == "W" {
    n = split($2, p, "/")
    r = p[1]
    if (!(r in isr)) { isr[r] = 1; nr++; rad[nr] = r }
    if (n == 2) { rf[r, p[2]] = $3; next }
    if (p[2] == "config" && n >= 3) { if (!((r, p[3]) in rcs)) { rcs[r, p[3]] = 1; add(rck, r, p[3]) }; add(rcv, r SUBSEP p[3], $3); next }
    if (p[2] == "interfaces" && n >= 4) {
        i = p[3] + 1
        if (i > ni[r]) ni[r] = i
        if (n == 4) { itf[r, i, p[4]] = $3; next }
        if (p[4] == "config" && n >= 5) { if (!((r, i, p[5]) in ics)) { ics[r, i, p[5]] = 1; add(ick, r SUBSEP i, p[5]) }; add(icv, r SUBSEP i SUBSEP p[5], $3) }
    }
    next
}
$1 == "S" || $1 == "L" { lv[$2, $3] = $4; next }
function cfg(keys, vals, base, js_,    n, a, j, o, v) {
    o = ""; n = split(keys, a, SUBSEP)
    for (j = 1; j <= n; j++) {
        v = vals[base SUBSEP a[j]]
        if (js_) o = o (j > 1 ? "," : "") js(a[j]) ":" ((index(v, SUBSEP) > 0 || a[j] == "network") ? jlist(v) : js(v))
        else o = o " " a[j] "=" tl(v)
    }
    return o
}
END {
    # name each left-out option by its wifi-iface section (or radio)
    for (x = 1; x <= nlo; x++) {
        n = split(lo[x], p, "/")
        if (p[2] == "interfaces") { s = itf[p[1], p[3] + 1, "section"]; add(left, 1, "wireless." (s != "" ? s : p[1] "/" p[3]) "." p[n]) }
        else add(left, 1, "wireless." p[1] "." p[n])
    }
    up = 0; nets = 0
    for (k = 1; k <= nr; k++) if (rf[rad[k], "up"] == "true") up++
    if (json != 1) {
        for (k = 1; k <= nr; k++) {
            r = rad[k]
            print "radio " r " up=" (rf[r, "up"] == "true" ? "yes" : "no") " disabled=" (rf[r, "disabled"] == "true" ? "yes" : "no") (rf[r, "pending"] == "true" ? " pending=yes" : "") cfg(rck[r], rcv, r, 0)
            for (i = 1; i <= ni[r]; i++) {
                nets++
                f = itf[r, i, "ifname"]
                line = "wifi-iface " dash(itf[r, i, "section"]) " radio=" r " ifname=" dash(f) cfg(ick[r SUBSEP i], icv, r SUBSEP i, 0)
                if (f != "") {
                    line = line " | operstate=" dash(lv[f, "operstate"]) " carrier=" dash(lv[f, "carrier"])
                    if (si == "ok") line = line " essid=" dash(lv[f, "essid"]) " access_point=" dash(lv[f, "access_point"]) " channel=" dash(lv[f, "channel"]) " signal=" dash(lv[f, "signal"]) " quality=" dash(lv[f, "quality"]) " bitrate=" dash(lv[f, "bitrate"])
                }
                print line
            }
        }
        if (1 in left) print "left out (secret): " tl(left[1])
        if (sn != "ok") print "netifd: " sn
        if (si != "ok" && nets > 0) print "iwinfo: " si " (package iwinfo): no live radio state"
        printf "ok: %d radio%s (%d up), %d Wi-Fi network%s\n", nr, (nr == 1 ? "" : "s"), up, nets, (nets == 1 ? "" : "s")
        exit
    }
    printf "{\"radios\":["
    for (k = 1; k <= nr; k++) {
        r = rad[k]
        printf "%s{\"name\":%s,\"up\":%s,\"disabled\":%s,\"pending\":%s,\"config\":{%s},\"interfaces\":[", (k > 1 ? "," : ""), js(r), jb(rf[r, "up"]), jb(rf[r, "disabled"]), jb(rf[r, "pending"]), cfg(rck[r], rcv, r, 1)
        for (i = 1; i <= ni[r]; i++) {
            f = itf[r, i, "ifname"]
            printf "%s{\"section\":%s", (i > 1 ? "," : ""), js(itf[r, i, "section"])
            if (f != "") printf ",\"ifname\":%s", js(f)
            printf ",\"config\":{%s}", cfg(ick[r SUBSEP i], icv, r SUBSEP i, 1)
            if (lv[f, "operstate"] != "") printf ",\"operstate\":%s", js(lv[f, "operstate"])
            if (lv[f, "carrier"] != "") printf ",\"carrier\":%s", jb(lv[f, "carrier"])
            if (si == "ok" && f != "") {
                printf ",\"live\":{"
                c = 0
                nk = split("essid access_point mode channel signal quality bitrate", ks, " ")
                for (q = 1; q <= nk; q++) if (lv[f, ks[q]] != "") printf "%s%s:%s", (c++ > 0 ? "," : ""), js(ks[q]), js(lv[f, ks[q]])
                printf "}"
            }
            printf "}"
        }
        printf "]}"
    }
    printf "],\"left_out\":%s,\"sources\":{\"netifd\":%s,\"iwinfo\":%s}}\n", jlist(left[1]), js(sn), js(si)
}' "$REC"
