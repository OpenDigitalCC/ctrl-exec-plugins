#!/bin/sh
# openwrt-status - the first look at a router: release, board, uptime, load,
# memory, free storage, clock and NTP. Changes nothing.
#
#   openwrt-status.sh show [--json]
#
# Sources: /etc/openwrt_release; `ubus call system board` (model, board
# name, hostname, kernel), else /tmp/sysinfo and uname; /proc/uptime,
# /proc/loadavg, /proc/meminfo; `df -kP` for /, /overlay and /tmp (each
# filesystem once); `date`; uci system (zonename, ntp enabled, servers); a
# running ntpd (/proc/*/comm); /var/state/dnsmasqsec, which OpenWrt's ntp
# hotplug script writes when busybox ntpd first reports a stratum: "synced
# since boot" means ntpd has had good time since the router started. busybox
# ntpd cannot be asked whether it is in sync now, so no more is claimed.
#
# Text (default): one line per topic, "ok: ..." last. --json:
#   {"release":{"description","release","revision","target"},
#    "board":{"model","board_name","hostname","kernel"},"uptime_s":N,
#    "load":[1m,5m,15m],"memory_kb":{"total","available","free"},
#    "storage":[{"mount","filesystem","size_kb","used_kb","available_kb"}],
#    "clock":{"utc","epoch","zone"},
#    "ntp":{"enabled","server":[..],"ntpd_running","synced_since_boot"}}
# A value the router does not give is left out (JSON) or "-" (text).
# --text is accepted and changes nothing.
#
# Root: none needed under OpenWrt's defaults.
# Exit: 0 ok, 2 usage.
#
# POSIX sh for busybox ash: no bashisms.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-status.sh show [--json]   (text by default; --text accepted)" >&2
    exit 2
}

[ "${1:-}" = show ] || usage
shift
JSON=0
for a in "$@"; do
    case "$a" in
        --json) JSON=1 ;;
        --text) ;;
        *) usage ;;
    esac
done

tmp_init openwrt-status
REC="$TMPD/rec"
: > "$REC"
put() { printf '%s\t%s\n' "$1" "$2" | tr -d '\r' >> "$REC"; }

# release
if [ -r "$ROOT/etc/openwrt_release" ]; then
    awk '/^DISTRIB_(DESCRIPTION|RELEASE|REVISION|TARGET)=/ {
        v = substr($0, index($0, "=") + 1); gsub(/^\047|\047$/, "", v)
        k = substr($0, 9, index($0, "=") - 9)
        print "rel_" k "\t" v
    }' "$ROOT/etc/openwrt_release" >> "$REC"
fi

# board: procd over ubus, else what base-files left in /tmp/sysinfo
if command -v ubus > /dev/null 2>&1; then
    ubus call system board 2> /dev/null | jflat | awk -F "$TAB" '
        $1 == "model" || $1 == "board_name" || $1 == "hostname" || $1 == "kernel" { print "board_" $1 "\t" $2 }' >> "$REC"
fi
grep -q '^board_model' "$REC" || { [ -r "$ROOT/tmp/sysinfo/model" ] && put board_model "$(head -n 1 "$ROOT/tmp/sysinfo/model")"; }
grep -q '^board_board_name' "$REC" || { [ -r "$ROOT/tmp/sysinfo/board_name" ] && put board_board_name "$(head -n 1 "$ROOT/tmp/sysinfo/board_name")"; }
grep -q '^board_hostname' "$REC" || { [ -r "$ROOT/proc/sys/kernel/hostname" ] && put board_hostname "$(head -n 1 "$ROOT/proc/sys/kernel/hostname")"; }
grep -q '^board_kernel' "$REC" || put board_kernel "$(uname -r 2> /dev/null)"

# uptime, load, memory
[ -r "$ROOT/proc/uptime" ] && put uptime "$(awk '{ printf "%d", $1 }' "$ROOT/proc/uptime")"
[ -r "$ROOT/proc/loadavg" ] && put load "$(awk '{ print $1 " " $2 " " $3 }' "$ROOT/proc/loadavg")"
if [ -r "$ROOT/proc/meminfo" ]; then
    awk '$1 == "MemTotal:" { print "mem_total\t" $2 } $1 == "MemAvailable:" { print "mem_available\t" $2 } $1 == "MemFree:" { print "mem_free\t" $2 }' "$ROOT/proc/meminfo" >> "$REC"
fi

# storage: each filesystem once, in the order /, /overlay, /tmp
df -kP / /overlay /tmp 2> /dev/null | awk 'NR > 1 && NF >= 6 && !seen[$6]++ { print "fs\t" $6 " " $1 " " $2 " " $3 " " $4 }' >> "$REC"

# clock and NTP
put clock_utc "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
put clock_epoch "$(date +%s)"
if command -v uci > /dev/null 2>&1; then
    z="$(uci -q get 'system.@system[0].zonename' 2> /dev/null)"
    [ -n "$z" ] || z="$(uci -q get 'system.@system[0].timezone' 2> /dev/null)"
    put clock_zone "$z"
    e="$(uci -q get system.ntp.enabled 2> /dev/null)"
    # the init script's default: enabled unless the option says 0
    if uci -q get system.ntp > /dev/null 2>&1; then put ntp_enabled "${e:-1}"; fi
    for s in $(uci -q get system.ntp.server 2> /dev/null); do put ntp_server "$s"; done
fi
running=0
for c in "$ROOT"/proc/[0-9]*/comm; do
    [ -r "$c" ] || continue
    if [ "$(cat "$c" 2> /dev/null)" = ntpd ]; then running=1; break; fi
done
put ntpd_running "$running"
synced=0
[ -f "$ROOT/var/state/dnsmasqsec" ] && synced=1
put ntp_synced "$synced"

awk -F "$TAB" -v json="$JSON" "$AWK_LIB"'
{ v[$1] = $2 }
$1 == "fs" { nfs++; fs[nfs] = $2 }
$1 == "ntp_server" { nsrv++; srv[nsrv] = $2 }
function upt(s,    d, h, m) {
    d = int(s / 86400); h = int((s % 86400) / 3600); m = int((s % 3600) / 60)
    return (d > 0 ? d "d " : "") h "h " m "m"
}
END {
    split(v["load"], ld, " ")
    if (json != 1) {
        printf "release %s target=%s\n", dash(v["rel_DESCRIPTION"]), dash(v["rel_TARGET"])
        printf "board model=%s board_name=%s hostname=%s kernel=%s\n", dash(v["board_model"]), dash(v["board_board_name"]), dash(v["board_hostname"]), dash(v["board_kernel"])
        printf "uptime %s s (%s)\n", dash(v["uptime"]), (v["uptime"] == "" ? "-" : upt(v["uptime"]))
        printf "load %s\n", dash(v["load"])
        printf "memory total_kb=%s available_kb=%s free_kb=%s\n", dash(v["mem_total"]), dash(v["mem_available"]), dash(v["mem_free"])
        for (i = 1; i <= nfs; i++) {
            split(fs[i], f, " ")
            printf "storage %s filesystem=%s size_kb=%s used_kb=%s available_kb=%s\n", f[1], f[2], f[3], f[4], f[5]
        }
        printf "clock %s epoch=%s zone=%s\n", v["clock_utc"], v["clock_epoch"], dash(v["clock_zone"])
        s = ""
        for (i = 1; i <= nsrv; i++) s = s (i > 1 ? "," : "") srv[i]
        printf "ntp enabled=%s server=%s ntpd=%s synced_since_boot=%s\n", (("ntp_enabled" in v) ? (v["ntp_enabled"] == "0" ? "no" : "yes") : "-"), dash(s), (v["ntpd_running"] == 1 ? "running" : "not-running"), (v["ntp_synced"] == 1 ? "yes" : "no")
        printf "ok: %s, up %s\n", dash(v["board_hostname"]), (v["uptime"] == "" ? "-" : upt(v["uptime"]))
        exit
    }
    printf "{\"release\":{"
    o = ""
    if (v["rel_DESCRIPTION"] != "") o = o ",\"description\":" js(v["rel_DESCRIPTION"])
    if (v["rel_RELEASE"] != "") o = o ",\"release\":" js(v["rel_RELEASE"])
    if (v["rel_REVISION"] != "") o = o ",\"revision\":" js(v["rel_REVISION"])
    if (v["rel_TARGET"] != "") o = o ",\"target\":" js(v["rel_TARGET"])
    printf "%s},\"board\":{", substr(o, 2)
    o = ""
    if (v["board_model"] != "") o = o ",\"model\":" js(v["board_model"])
    if (v["board_board_name"] != "") o = o ",\"board_name\":" js(v["board_board_name"])
    if (v["board_hostname"] != "") o = o ",\"hostname\":" js(v["board_hostname"])
    if (v["board_kernel"] != "") o = o ",\"kernel\":" js(v["board_kernel"])
    printf "%s}", substr(o, 2)
    if (v["uptime"] != "") printf ",\"uptime_s\":%s", jn(v["uptime"])
    if (v["load"] != "") printf ",\"load\":[%s,%s,%s]", jn(ld[1]), jn(ld[2]), jn(ld[3])
    printf ",\"memory_kb\":{\"total\":%s,\"available\":%s,\"free\":%s}", jn(v["mem_total"]), jn(v["mem_available"]), jn(v["mem_free"])
    printf ",\"storage\":["
    for (i = 1; i <= nfs; i++) {
        split(fs[i], f, " ")
        printf "%s{\"mount\":%s,\"filesystem\":%s,\"size_kb\":%s,\"used_kb\":%s,\"available_kb\":%s}", (i > 1 ? "," : ""), js(f[1]), js(f[2]), jn(f[3]), jn(f[4]), jn(f[5])
    }
    printf "],\"clock\":{\"utc\":%s,\"epoch\":%s", js(v["clock_utc"]), jn(v["clock_epoch"])
    if (v["clock_zone"] != "") printf ",\"zone\":%s", js(v["clock_zone"])
    printf "},\"ntp\":{"
    if ("ntp_enabled" in v) printf "\"enabled\":%s,", (v["ntp_enabled"] == "0" ? "false" : "true")
    printf "\"server\":["
    for (i = 1; i <= nsrv; i++) printf "%s%s", (i > 1 ? "," : ""), js(srv[i])
    printf "],\"ntpd_running\":%s,\"synced_since_boot\":%s}}\n", jb(v["ntpd_running"]), jb(v["ntp_synced"])
}' "$REC"
