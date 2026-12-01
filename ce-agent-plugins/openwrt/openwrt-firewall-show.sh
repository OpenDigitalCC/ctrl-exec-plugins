#!/bin/sh
# openwrt-firewall-show - the firewall as configured and as applied, with
# the packet counters. Changes nothing.
#
#   openwrt-firewall-show.sh show [--json]
#
# Configured: every section of uci firewall in order (defaults, zones,
# forwardings, redirects = port forwards, rules, nat, ...), anonymous ones
# named @type[n] as uci counts them, with all their options.
# Applied (fw4, `nft list table inet fw4`): whether the table is loaded;
# per configured zone whether fw4 loaded it (its chain input_<zone>
# exists), the devices and subnets it matches, its input, output and
# forward policy as loaded (the verdict its chains end on), and whether it
# masquerades; every rule that has a counter with its fw4 comment (the rule,
# redirect or zone it came from), packets and bytes. At most 20000 ruleset
# lines are read and at most 1000 counters listed; more are counted
# ("truncated"). Stale chains: the chains fw4 reload leaves behind when a
# zone is removed (empty, unreferenced, <prefix>_<zone> for a zone that is
# no longer configured; fw4 restart, or openwrt-network-confirm after one
# of our changes, deletes them).
# On fw3 (iptables, before OpenWrt 22.03) the applied part is not read.
#
# Text (default): "defaults", "zone", "forwarding", "redirect", "rule",
# "nat" (and other) lines, "counter" lines, a "stale chains:" line when
# there are any, "ok: ..." last. --json:
#   {"engine":"fw4|fw3","config":[{"name","type","anonymous","options":{..}}],
#    "applied":{"loaded","zones":[{"name","loaded","devices":[..],
#    "subnets":[..],"input","output","forward","masq"}],
#    "counters":[{"chain","rule","packets","bytes"}],"truncated":N,
#    "stale_chains":[..]},
#    "sources":{"uci","nft"}}
# A source is ok, absent (nft: package nftables-json or nftables-nojson) or
# failed. --text is accepted and changes nothing.
#
# Root: nft needs root to read the ruleset (profile without run_as).
# Exit: 0 ok, 2 usage.
#
# POSIX sh for busybox ash: no bashisms.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-firewall-show.sh show [--json]   (text by default; --text accepted)" >&2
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

tmp_init openwrt-firewall-show
REC="$TMPD/rec"
: > "$REC"

st_uci=absent
if command -v uci > /dev/null 2>&1; then
    if uci -q export firewall > /dev/null 2>&1; then
        st_uci=ok
        uci_rows firewall | sed "s/^/U$TAB/" >> "$REC"
    else
        st_uci=failed
    fi
fi

engine=fw3
command -v fw4 > /dev/null 2>&1 && engine=fw4
st_nft=absent
nlines=0
if [ "$engine" = fw4 ] && command -v nft > /dev/null 2>&1; then
    if nft list table inet fw4 > "$TMPD/nft" 2> "$TMPD/nft.err"; then
        st_nft=ok
        nlines="$(wc -l < "$TMPD/nft" | tr -d ' ')"
        head -n 20000 "$TMPD/nft" | sed "s/^/N$TAB/" >> "$REC"
        fw_stale_chains "$TMPD/nft" "$(fw_zone_names)" | sed "s/^/X$TAB/" >> "$REC"
    elif grep -q 'No such file or directory' "$TMPD/nft.err"; then
        st_nft=ok
        echo "L${TAB}notloaded" >> "$REC"
    else
        st_nft=failed
    fi
elif [ "$engine" = fw3 ]; then
    st_nft=fw3
fi

awk -F "$TAB" -v json="$JSON" -v su="$st_uci" -v sn="$st_nft" -v eng="$engine" -v nlines="$nlines" "$AWK_LIB"'
function add(arr, k, v) { if (k in arr) arr[k] = arr[k] SUBSEP v; else arr[k] = v }
function jlist(s,    a, n, i, o) {
    if (s == "") return "[]"
    n = split(s, a, SUBSEP); o = ""
    for (i = 1; i <= n; i++) o = o (i > 1 ? "," : "") js(a[i])
    return "[" o "]"
}
function tl(s) { gsub(SUBSEP, ",", s); return dash(s) }
BEGIN { MAXC = 1000; loaded = (sn == "ok") ? 1 : 0 }
$1 == "U" {
    if ($2 == "S") { ns++; sec[ns] = $3; sty[$3] = $4; san[$3] = $5; if ($4 == "zone") nzc++; next }
    k = $3
    if (!((k, $4) in isopt)) { isopt[k, $4] = 1; add(onames, k, $4) }
    islist[k, $4] = ($2 == "L")
    add(oval, k SUBSEP $4, $5)
    if (sty[k] == "zone" && $4 == "name") zname[k] = $5
    next
}
$1 == "L" { loaded = 0; next }
$1 == "X" { stale[++nst] = $2; next }
$1 == "N" {
    l = substr($0, 3)
    if (l ~ /^[ \t]*chain [^ ]+ \{/) { ch = l; sub(/^[ \t]*chain /, "", ch); sub(/ .*/, "", ch); chains[ch] = 1; next }
    if (l ~ /policy [a-z]+;/) { p = l; sub(/.*policy /, "", p); sub(/;.*/, "", p); cpol[ch] = p }
    # the zone dispatch in the base chains: devices and subnets of a zone
    if (ch == "input" && match(l, /jump input_[^ ]+/)) {
        z = substr(l, RSTART + 11, RLENGTH - 11)
        pre = substr(l, 1, RSTART - 1)
        while (match(pre, /"[^"]*"/)) { add(zdev, z, substr(pre, RSTART + 1, RLENGTH - 2)); pre = substr(pre, RSTART + RLENGTH) }
        pre = substr(l, 1, index(l, " jump "))
        while (match(pre, /[0-9a-fA-F:.]+\/[0-9]+/)) { add(zsub, z, substr(pre, RSTART, RLENGTH)); pre = substr(pre, RSTART + RLENGTH) }
    }
    if (match(l, /jump (accept|reject|drop)_(from|to)_[^ ]+/)) {
        t = substr(l, RSTART + 5, RLENGTH - 5)
        verb = t; sub(/_.*/, "", verb)
        if (ch ~ /^input_/ && t == verb "_from_" substr(ch, 7)) zin[substr(ch, 7)] = verb
        if (ch ~ /^output_/ && t == verb "_to_" substr(ch, 8)) zout[substr(ch, 8)] = verb
        if (ch ~ /^forward_/ && t == verb "_to_" substr(ch, 9)) zfwd[substr(ch, 9)] = verb
    }
    if (ch ~ /^srcnat_/ && l ~ /masquerade/) zmasq[substr(ch, 8)] = 1
    if (match(l, /counter packets [0-9]+ bytes [0-9]+/)) {
        nc++
        if (nc > MAXC) { ctrunc++; next }
        split(substr(l, RSTART, RLENGTH), cw, " ")
        cch[nc] = ch; cpk[nc] = cw[3]; cby[nc] = cw[5]
        cm = ""
        if (match(l, /comment "[^"]*"/)) { cm = substr(l, RSTART + 9, RLENGTH - 10); sub(/^!fw4: /, "", cm) }
        ccm[nc] = cm
    }
    next
}
function sopts(k, js_,    n, a, j, o, v, on) {
    o = ""
    n = split(onames[k], a, SUBSEP)
    for (j = 1; j <= n; j++) {
        on = a[j]; v = oval[k SUBSEP on]
        if (js_) o = o (j > 1 ? "," : "") js(on) ":" (islist[k, on] ? jlist(v) : js(v))
        else { gsub(SUBSEP, ",", v); o = o " " on "=" v }
    }
    return o
}
END {
    if (nc > MAXC) nc = MAXC
    trunc = ctrunc + ((nlines > 20000) ? nlines - 20000 : 0)
    zl = 0
    for (s = 1; s <= ns; s++) if (sty[sec[s]] == "zone" && ("input_" zname[sec[s]]) in chains) zl++
    if (json != 1) {
        for (s = 1; s <= ns; s++) {
            k = sec[s]
            line = sty[k] " " k sopts(k, 0)
            if (sty[k] == "zone" && sn == "ok") {
                z = zname[k]
                if (("input_" z) in chains) line = line " | applied: loaded devices=" tl(zdev[z]) (z in zsub ? " subnets=" tl(zsub[z]) : "") " input=" dash(zin[z]) " output=" dash(zout[z]) " forward=" dash(zfwd[z]) " masq=" (z in zmasq ? "yes" : "no")
                else line = line " | applied: NOT LOADED"
            }
            print line
        }
        for (i = 1; i <= nc; i++) printf "counter %s \"%s\" packets=%s bytes=%s\n", cch[i], ccm[i], cpk[i], cby[i]
        if (trunc > 0) printf "truncated: %d left out (at most %d counters, %d ruleset lines)\n", trunc, MAXC, 20000
        if (nst > 0) { s = stale[1]; for (i = 2; i <= nst; i++) s = s "," stale[i]; print "stale chains: " s " (zones no longer configured: empty, left by fw4 reload until a firewall restart)" }
        if (su != "ok") print "uci: " su
        if (eng == "fw3") printf "ok: fw3 (iptables): configuration only, the applied rules are not read; %d zones\n", nzc
        else if (sn == "absent") printf "ok: configuration only: nft absent (package nftables-json); %d zones\n", nzc
        else if (sn == "failed") printf "ok: configuration only: nft could not read the ruleset (root?); %d zones\n", nzc
        else if (!loaded) printf "ok: fw4 table NOT LOADED; %d zones configured\n", nzc
        else printf "ok: fw4 loaded, %d zones configured, %d loaded, %d counters%s\n", nzc, zl, nc, (nst > 0 ? ", " nst " stale chains" : "")
        exit
    }
    printf "{\"engine\":%s,\"config\":[", js(eng)
    for (s = 1; s <= ns; s++) {
        k = sec[s]
        printf "%s{\"name\":%s,\"type\":%s,\"anonymous\":%s,\"options\":{%s}}", (s > 1 ? "," : ""), js(k), js(sty[k]), (san[k] == 1 ? "true" : "false"), sopts(k, 1)
    }
    printf "],\"applied\":{\"loaded\":%s,\"zones\":[", ((sn == "ok" && loaded) ? "true" : "false")
    c = 0
    if (sn == "ok") for (s = 1; s <= ns; s++) {
        k = sec[s]
        if (sty[k] != "zone") continue
        z = zname[k]
        printf "%s{\"name\":%s,\"loaded\":%s", (c++ > 0 ? "," : ""), js(z), ((("input_" z) in chains) ? "true" : "false")
        if (("input_" z) in chains) printf ",\"devices\":%s,\"subnets\":%s,\"input\":%s,\"output\":%s,\"forward\":%s,\"masq\":%s", jlist(zdev[z]), jlist(zsub[z]), js(zin[z]), js(zout[z]), js(zfwd[z]), (z in zmasq ? "true" : "false")
        printf "}"
    }
    printf "],\"counters\":["
    for (i = 1; i <= nc; i++) printf "%s{\"chain\":%s,\"rule\":%s,\"packets\":%s,\"bytes\":%s}", (i > 1 ? "," : ""), js(cch[i]), js(ccm[i]), jn(cpk[i]), jn(cby[i])
    printf "],\"truncated\":%d,\"stale_chains\":[", trunc
    for (i = 1; i <= nst; i++) printf "%s%s", (i > 1 ? "," : ""), js(stale[i])
    printf "]},\"sources\":{\"uci\":%s,\"nft\":%s}}\n", js(su), js(sn)
}' "$REC"
