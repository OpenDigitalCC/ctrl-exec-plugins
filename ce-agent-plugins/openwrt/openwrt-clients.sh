#!/bin/sh
# openwrt-clients - the clients a router sees, as text (default) or JSON.
#
#   openwrt-clients.sh list [--json]
#
# Text is the default since plugins 0.3.15 (JSON was before): --json gives
# the JSON object; --text is still accepted and changes nothing.
#
# Merges three sources, keyed by MAC address (lower case):
#   dhcp   the dnsmasq lease file (uci dhcp.@dnsmasq[0].leasefile, default
#          /tmp/dhcp.leases): ip, hostname
#   wifi   each hostapd ubus object (`ubus list 'hostapd.*'`, then
#          `ubus call <obj> get_clients`): interface, ssid (get_status)
#   neigh  the neighbour table (`ip neigh`, busybox or iproute2 form): ip,
#          interface; entries without a link-layer address are skipped
# A source the router does not have (no wifi, no dnsmasq) is not an error:
# "sources" reports each as ok, absent or failed.
#
# --json: {"clients":[{"mac","ip","hostname","interface","ssid","sources":[..]}],
#        "sources":{"dhcp":..,"wifi":..,"neigh":..}}
# Fields that no source knows are left out. Text: one line per client,
# tab-separated: mac ip hostname interface ssid sources ("-" when unknown).
#
# JSON is written by awk with full string escaping, so one code path runs on
# the router and in the host test suite (jshn needs its C helper).
#
# Root: the leases and `ip neigh` are readable by any user; hostapd's
# get_clients is reachable over ubus only for root under OpenWrt's default
# ACLs, so wifi reports "failed" when run unprivileged.
# Exit: 0 ok, 2 usage.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# the lease file; leave it unset.
exec 0< /dev/null
ROOT="${OWRT_ROOT:-}"

usage() {
    echo "usage: openwrt-clients.sh list [--json]   (text by default; --text accepted)" >&2
    exit 2
}

[ "${1:-}" = list ] || usage
text=1
shift
for a in "$@"; do
    case "$a" in
        --json) text=0 ;;
        --text) ;;
        *) usage ;;
    esac
done

TAB="$(printf '\t')"
REC="${TMPDIR:-/tmp}/openwrt-clients.$$"
trap 'rm -f "$REC"' EXIT
trap 'exit 130' INT TERM
: > "$REC" || exit 1

# clean VALUE: one line, no tabs (the record separator)
clean() { printf '%s' "$1" | tr '\t\r\n' '   '; }

# --- dhcp: "<expiry> <mac> <ip> <hostname> <clientid>" ---
st_dhcp=absent
lf=''
command -v uci > /dev/null 2>&1 && lf="$(uci -q get 'dhcp.@dnsmasq[0].leasefile' 2> /dev/null)"
[ -n "$lf" ] || lf=/tmp/dhcp.leases
if [ -f "$ROOT$lf" ]; then
    if [ -r "$ROOT$lf" ]; then
        st_dhcp=ok
        while read -r _exp mac ip host _rest; do
            [ -n "$mac" ] || continue
            [ "$host" = '*' ] && host=''
            printf 'dhcp\t%s\t%s\t%s\t\t\n' "$mac" "$(clean "$ip")" "$(clean "$host")" >> "$REC"
        done < "$ROOT$lf"
    else
        st_dhcp=failed
    fi
fi

# --- wifi: hostapd objects over ubus ---
st_wifi=absent
if command -v ubus > /dev/null 2>&1; then
    objs="$(ubus list 'hostapd.*' 2> /dev/null)"
    for obj in $objs; do
        case "$obj" in hostapd.*) ;; *) continue ;; esac
        iface="${obj#hostapd.}"
        if ! cl="$(ubus call "$obj" get_clients 2> /dev/null)"; then
            st_wifi=failed
            continue
        fi
        [ "$st_wifi" = failed ] || st_wifi=ok
        ssid="$(ubus call "$obj" get_status 2> /dev/null | sed -n 's/.*"ssid"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
        printf '%s\n' "$cl" | grep -oE '"[0-9A-Fa-f]{2}(:[0-9A-Fa-f]{2}){5}"[[:space:]]*:' |
            sed 's/^"//; s/"[[:space:]]*:$//' | while read -r mac; do
                printf 'wifi\t%s\t\t\t%s\t%s\n' "$mac" "$(clean "$iface")" "$(clean "$ssid")" >> "$REC"
            done
    done
fi

# --- neigh: "<ip> dev <if> lladdr <mac> ..." (busybox and iproute2 alike) ---
st_neigh=absent
if command -v ip > /dev/null 2>&1; then
    if nb="$(ip neigh 2> /dev/null)"; then
        st_neigh=ok
        printf '%s\n' "$nb" | awk '{
            ip = $1; dev = ""; mac = ""
            for (i = 2; i < NF; i++) {
                if ($i == "dev") dev = $(i + 1)
                if ($i == "lladdr") mac = $(i + 1)
            }
            if (mac != "") printf "neigh\t%s\t%s\t\t%s\t\n", mac, ip, dev
        }' >> "$REC"
    else
        st_neigh=failed
    fi
fi

awk -F "$TAB" -v text="$text" -v sd="$st_dhcp" -v sw="$st_wifi" -v sn="$st_neigh" '
function esc(s,    out, i, c, n) {
    out = ""; n = length(s)
    for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (c == "\\") out = out "\\\\"
        else if (c == "\"") out = out "\\\""
        else if (c < " ") out = out sprintf("\\u%04x", index(ctl, c))
        else out = out c
    }
    return out
}
function field(name, v) { return (v == "") ? "" : sprintf(",\"%s\":\"%s\"", name, esc(v)) }
function dash(v) { return (v == "") ? "-" : v }
BEGIN {
    ctl = ""
    for (i = 1; i < 32; i++) ctl = ctl sprintf("%c", i)
}
{
    mac = tolower($2)
    if (mac !~ /^[0-9a-f][0-9a-f](:[0-9a-f][0-9a-f])+$/) next
    if (!(mac in seen)) { seen[mac] = 1; order[++n] = mac }
    src = $1
    if (src == "dhcp") { if ($3 != "") ip[mac] = $3; if ($4 != "") host[mac] = $4 }
    if (src == "neigh") {
        if (ip[mac] == "" && $3 != "") ip[mac] = $3
        if (ifc[mac] == "" && $5 != "") ifc[mac] = $5
    }
    if (src == "wifi") { if ($5 != "") ifc[mac] = $5; if ($6 != "") ssid[mac] = $6 }
    if (index("," srcs[mac] ",", "," src ",") == 0) srcs[mac] = (srcs[mac] == "") ? src : srcs[mac] "," src
}
END {
    if (text == 1) {
        for (i = 1; i <= n; i++) {
            m = order[i]
            printf "%s\t%s\t%s\t%s\t%s\t%s\n", m, dash(ip[m]), dash(host[m]), dash(ifc[m]), dash(ssid[m]), srcs[m]
        }
        exit
    }
    printf "{\"clients\":["
    for (i = 1; i <= n; i++) {
        m = order[i]
        k = split(srcs[m], s, ",")
        sl = ""
        for (j = 1; j <= k; j++) sl = sl (j > 1 ? "," : "") "\"" s[j] "\""
        printf "%s{\"mac\":\"%s\"%s%s%s%s,\"sources\":[%s]}", (i > 1 ? "," : ""), m,
            field("ip", ip[m]), field("hostname", host[m]), field("interface", ifc[m]), field("ssid", ssid[m]), sl
    }
    printf "],\"sources\":{\"dhcp\":\"%s\",\"wifi\":\"%s\",\"neigh\":\"%s\"}}\n", sd, sw, sn
}' "$REC"
