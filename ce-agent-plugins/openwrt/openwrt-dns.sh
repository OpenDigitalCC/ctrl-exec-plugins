#!/bin/sh
# openwrt-dns - resolve a name as the router does; the upstream servers and
# the local host records. Changes nothing.
#
#   openwrt-dns.sh resolve NAME [--type a|aaaa] [--json]
#   openwrt-dns.sh show [--json]
#
# resolve  `nslookup [-type=T] NAME` with the router's own resolver
#          (/etc/resolv.conf: dnsmasq on 127.0.0.1 by default, the server
#          the router's clients use). NAME is a host name or an address
#          (letters, digits, . - _). Without --type both A and AAAA are
#          asked. Stopped after 15 s. The answer: the server asked, the
#          addresses, any CNAME.
# show     dnsmasq's upstream servers: the uci servers (dhcp.@dnsmasq[0]
#          server, with /domain/ forms), the resolv file it reads (unless
#          noresolv) with the interface each nameserver came from; its
#          domain and local settings. The local records: uci dhcp domain
#          (name -> ip), host (a static lease with a name), cname, and
#          dnsmasq address (/domain/ip) entries, and /etc/hosts. At most 1000
#          records; more are counted ("truncated").
#          Also the aliases of openwrt-dns-alias-change (dnsmasq cname):
#          "alias NAME target=NAME ours=yes|no", and "aliases" in --json.
#          Also each other dnsmasq section (not the main instance, not one of
#          ours): "other-instance dhcp.NAME interfaces=.. notinterfaces=..
#          listen_address=.. disabled=yes|no port=..", and "other_instances"
#          in --json. A second instance that binds a zone's address stops the
#          main instance starting when openwrt-dns-serve-change allow adds
#          the zone; allow refuses then (from 0.3.27).
#
# Text (default): plain lines, "ok: ..." (or "not found: ..."/"failed: ...")
# last. --json:
#   resolve {"name","type","server","addresses":[..],"cnames":[..],
#            "result":"ok|nxdomain|no-answer|timeout|failed"}
#   show    {"upstream":[{"server","from","interface"}],"dnsmasq":{..},
#            "records":[{"kind","name","value","mac","from"}],"truncated":N}
# --text is accepted and changes nothing.
#
# Root: none needed.
# Exit: 0 ok, 1 failed (timeout, no server), 2 usage, 4 not found
#       (NXDOMAIN, or no address of the asked type).
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /etc/hosts and the resolv file.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"
# shellcheck source=openwrt-read.lib
. "$HERE/openwrt-read.lib"

usage() {
    echo "usage: openwrt-dns.sh resolve NAME [--json] [--type a|aaaa] | show [--json]   (text by default; --text accepted)" >&2
    exit 2
}

what="${1:-}"
case "$what" in
    resolve)
        [ $# -ge 2 ] || usage
        name="$2"
        if ! target_ok "$name"; then
            echo "openwrt-dns: NAME is a host name or address: letters, digits, . - _ (and : in an IPv6 address)" >&2
            usage
        fi
        shift 2 ;;
    show) shift ;;
    *) usage ;;
esac
JSON=0
qtype=''
while [ $# -gt 0 ]; do
    case "$1" in
        --json) JSON=1; shift ;;
        --text) shift ;;
        --type)
            if [ "$what" != resolve ] || [ $# -lt 2 ]; then usage; fi
            case "$2" in
                a|aaaa) qtype="$2" ;;
                *) echo "openwrt-dns: --type is a or aaaa" >&2; usage ;;
            esac
            shift 2 ;;
        *) usage ;;
    esac
done

tmp_init openwrt-dns

if [ "$what" = resolve ]; then
    if ! command -v nslookup > /dev/null 2>&1; then
        echo "absent: nslookup (busybox)"
        exit 0
    fi
    if [ -n "$qtype" ]; then
        bg_start "$TMPD/out" nslookup "-type=$qtype" "$name"
    else
        bg_start "$TMPD/out" nslookup "$name"
    fi
    bg_wait 15
    timed=0
    [ "$BG_RC" = 124 ] && timed=1
    awk -v json="$JSON" -v name="$name" -v qt="${qtype:-a+aaaa}" -v timed="$timed" "$AWK_LIB"'
    /^Server:/ { srv = $2; next }
    /^Address:/ && !named && srv != "" && server == "" { server = $2; sub(/[#:]53$/, "", server); next }
    /^Name:/ { named = 1; next }
    /canonical name = / { c = $0; sub(/.*canonical name = /, "", c); sub(/\.$/, "", c); if (!(c in cs)) { cs[c] = 1; nc++; cn[nc] = c }; next }
    /^Address:/ && named { a = $2; if (!(a in as)) { as[a] = 1; na++; ad[na] = a }; next }
    /NXDOMAIN/ { nx = 1 }
    /timed out|no servers could be reached/ { to = 1 }
    END {
        if (na > 0) r = "ok"
        else if (timed || to) r = "timeout"
        else if (nx) r = "nxdomain"
        else if (server != "") r = "no-answer"
        else r = "failed"
        if (json != 1) {
            for (i = 1; i <= nc; i++) print "cname " cn[i]
            for (i = 1; i <= na; i++) print "address " ad[i]
            if (r == "ok") printf "ok: %s has %d address%s (server %s)\n", name, na, (na == 1 ? "" : "es"), dash(server)
            else if (r == "nxdomain") printf "not found: %s does not exist (NXDOMAIN, server %s)\n", name, dash(server)
            else if (r == "no-answer") printf "not found: %s has no %s address (server %s)\n", name, qt, dash(server)
            else if (r == "timeout") printf "failed: no answer for %s within 15 s\n", name
            else printf "failed: nslookup gave no answer for %s\n", name
        } else {
            printf "{\"name\":%s,\"type\":%s", js(name), js(qt)
            if (server != "") printf ",\"server\":%s", js(server)
            printf ",\"addresses\":["
            for (i = 1; i <= na; i++) printf "%s%s", (i > 1 ? "," : ""), js(ad[i])
            printf "],\"cnames\":["
            for (i = 1; i <= nc; i++) printf "%s%s", (i > 1 ? "," : ""), js(cn[i])
            printf "],\"result\":%s}\n", js(r)
        }
        rc = 1
        if (r == "ok") rc = 0
        if (r == "nxdomain" || r == "no-answer") rc = 4
        exit rc
    }' "$TMPD/out"
    exit $?
fi

# --- show ------------------------------------------------------------------------
REC="$TMPD/rec"
: > "$REC"
rf=/tmp/resolv.conf.d/resolv.conf.auto
if command -v uci > /dev/null 2>&1; then
    uci_rows dhcp | sed "s/^/U$TAB/" >> "$REC"
    r="$(uci -q get 'dhcp.@dnsmasq[0].resolvfile' 2> /dev/null)"
    [ -n "$r" ] && rf="$r"
fi
[ -r "$ROOT$rf" ] && sed "s/^/R$TAB/" "$ROOT$rf" >> "$REC"
[ -r "$ROOT/etc/hosts" ] && sed "s/^/H$TAB/" "$ROOT/etc/hosts" >> "$REC"

awk -F "$TAB" -v json="$JSON" -v rf="$rf" "$AWK_LIB"'
function add(arr, k, v) { if (k in arr) arr[k] = arr[k] SUBSEP v; else arr[k] = v }
function rec(kind, name, value, mac, from) {
    nr++
    if (nr > MAX) { trunc++; return }
    rk[nr] = kind; rn[nr] = name; rv[nr] = value; rm[nr] = mac; rfm[nr] = from
}
BEGIN { MAX = 1000 }
$1 == "U" {
    if ($2 == "S") { ns++; sec[ns] = $3; sty[$3] = $4; next }
    add(o, $3 SUBSEP $4, $5)
    next
}
$1 == "R" {
    l = substr($0, 3)
    if (l ~ /^# Interface /) { ifc = l; sub(/^# Interface /, "", ifc); next }
    gsub(/\t/, " ", l)
    split(l, w, " ")
    if (w[1] == "nameserver" && w[2] != "") { nu++; us[nu] = w[2]; uf[nu] = "resolvfile"; ui[nu] = ifc }
    next
}
$1 == "H" {
    l = substr($0, 3); sub(/#.*/, "", l); gsub(/\t/, " ", l)
    n = split(l, w, " ")
    for (j = 2; j <= n; j++) rec("hosts", w[j], w[1], "", "/etc/hosts")
    next
}
END {
    # the router'"'"'s own resolver: the first dnsmasq section that is not a serve instance of ours
    for (s = 1; s <= ns; s++) if (sty[sec[s]] == "dnsmasq" && o[sec[s] SUBSEP "ce_managed"] != "openwrt-dns-serve") { dm = sec[s]; break }
    nsv = split(o[dm SUBSEP "server"], sv, SUBSEP)
    noresolv = o[dm SUBSEP "noresolv"]
    for (i = 1; i <= nsv; i++) { nu2++; us2[nu2] = sv[i] }
    # uci records first, then /etc/hosts (kept in order: shift those down)
    nh = (nr > MAX) ? MAX : nr; htr = trunc
    for (i = 1; i <= nh; i++) { hk[i] = rk[i]; hn[i] = rn[i]; hv[i] = rv[i]; hf[i] = rfm[i] }
    nr = 0; trunc = 0
    for (s = 1; s <= ns; s++) {
        k = sec[s]; t = sty[k]
        if (t == "domain") rec("domain", o[k SUBSEP "name"], o[k SUBSEP "ip"], "", "uci")
        if (t == "host" && o[k SUBSEP "name"] != "") rec("host", o[k SUBSEP "name"], o[k SUBSEP "ip"], o[k SUBSEP "mac"], "uci")
        if (t == "cname") rec("cname", o[k SUBSEP "cname"], o[k SUBSEP "target"], "", "uci")
    }
    # forwarders (/domain/address items of server), rebind and the serve instances
    nfw = 0
    for (i = 1; i <= nsv; i++) {
        if (substr(sv[i], 1, 1) != "/") continue
        fm = split(substr(sv[i], 2), fp, "/")
        for (j = 1; j < fm; j++) {
            if (fp[j] == "") continue
            nfw++; fwd[nfw] = fp[j]; fws[nfw] = fp[fm]
            fwo[nfw] = (fm == 2 && index(SUBSEP o[dm SUBSEP "ce_dns_forward"] SUBSEP, SUBSEP sv[i] SUBSEP) > 0)
            # in rebind_domain in any case (DNS ignores case; LuCI keeps capitals)
            fwr[nfw] = (index(tolower(SUBSEP o[dm SUBSEP "rebind_domain"] SUBSEP), tolower(SUBSEP fp[j] SUBSEP)) > 0)
        }
    }
    rb = tolower(o[dm SUBSEP "rebind_protection"])
    rbon = !(rb == "0" || rb == "no" || rb == "off" || rb == "false")
    nrd = split(o[dm SUBSEP "rebind_domain"], rd, SUBSEP)
    nsz = 0
    for (q in o) { split(q, qq, SUBSEP); if (qq[1] == dm && index(qq[2], "ce_serve_src_") == 1) { nsz++; sz[nsz] = substr(qq[2], 14) } }
    for (i = 2; i <= nsz; i++) { v = sz[i]; for (j = i - 1; j >= 1 && sz[j] > v; j--) sz[j + 1] = sz[j]; sz[j + 1] = v }
    nal = 0
    for (s = 1; s <= ns; s++) if (sty[sec[s]] == "cname" && o[sec[s] SUBSEP "cname"] != "") { nal++; alname[nal] = o[sec[s] SUBSEP "cname"]; altg[nal] = o[sec[s] SUBSEP "target"]; alo[nal] = (o[sec[s] SUBSEP "ce_managed"] == "openwrt-dns-alias") }
    nsr = 0
    for (s = 1; s <= ns; s++) if (sty[sec[s]] == "dnsmasq" && o[sec[s] SUBSEP "ce_managed"] == "openwrt-dns-serve") { nsr++; sr[nsr] = sec[s] }
    nio = 0
    for (s = 1; s <= ns; s++) if (sty[sec[s]] == "dnsmasq" && sec[s] != dm && o[sec[s] SUBSEP "ce_managed"] != "openwrt-dns-serve") { nio++; io[nio] = sec[s] }
    na = split(o[dm SUBSEP "address"], adr, SUBSEP)
    for (i = 1; i <= na; i++) rec("address", adr[i], "", "", "uci")
    for (i = 1; i <= nh; i++) rec(hk[i], hn[i], hv[i], "", hf[i])
    trunc += htr
    if (nr > MAX) nr = MAX
    if (json != 1) {
        for (i = 1; i <= nu2; i++) print "upstream " us2[i] " from=uci"
        if (noresolv != "1") for (i = 1; i <= nu; i++) print "upstream " us[i] " from=" rf (ui[i] != "" ? " interface=" ui[i] : "")
        print "dnsmasq domain=" dash(o[dm SUBSEP "domain"]) " local=" dash(o[dm SUBSEP "local"]) " noresolv=" (noresolv == "1" ? "1" : "0") " resolvfile=" rf
        for (i = 1; i <= nfw; i++) print "forwarder " fwd[i] " server=" dash(fws[i]) " rebind_domain=" (fwr[i] ? "yes" : "no") " ours=" (fwo[i] ? "yes" : "no")
        rl = ""
        for (i = 1; i <= nrd; i++) if (rd[i] != "") rl = rl (rl == "" ? "" : ",") rd[i]
        print "rebind protection=" (rbon ? "on" : "off") " domains=" dash(rl)
        for (i = 1; i <= nsz; i++) print "serve zone=" sz[i] " src=" dash(o[dm SUBSEP "ce_serve_src_" sz[i]]) " main=dhcp." dm " ours=yes"
        for (i = 1; i <= nio; i++) {
            k = io[i]
            print "other-instance dhcp." k " interfaces=" dash(gensub_(o[k SUBSEP "interface"], SUBSEP, ",")) " notinterfaces=" dash(gensub_(o[k SUBSEP "notinterface"], SUBSEP, ",")) " listen_address=" dash(gensub_(o[k SUBSEP "listen_address"], SUBSEP, ",")) " disabled=" (o[k SUBSEP "disabled"] == "1" ? "yes" : "no") " port=" dash(o[k SUBSEP "port"])
        }
        for (i = 1; i <= nal; i++) print "alias " dash(alname[i]) " target=" dash(altg[i]) " ours=" (alo[i] ? "yes" : "no")
        for (i = 1; i <= nsr; i++) {
            k = sr[i]; il = gensub_(o[k SUBSEP "interface"], SUBSEP, ",")
            print "serve zone=" dash(o[k SUBSEP "ce_zone"]) " src=" dash(o[k SUBSEP "ce_src_ip"]) " instance=dhcp." k " interfaces=" dash(il) " forward=" dash(o[k SUBSEP "server"]) " ours=yes"
        }
        for (i = 1; i <= nr; i++) {
            v = gensub_(rv[i], SUBSEP, ",")
            print "record " rk[i] " " rn[i] (v != "" ? " " v : "") (rm[i] != "" ? " mac=" gensub_(rm[i], SUBSEP, ",") : "") " from=" rfm[i]
        }
        if (trunc > 0) printf "truncated: %d records left out (at most %d)\n", trunc, MAX
        printf "ok: %d upstream servers, %d local records\n", nu2 + (noresolv == "1" ? 0 : nu), nr
        exit
    }
    printf "{\"upstream\":["
    c = 0
    for (i = 1; i <= nu2; i++) printf "%s{\"server\":%s,\"from\":\"uci\"}", (c++ > 0 ? "," : ""), js(us2[i])
    if (noresolv != "1") for (i = 1; i <= nu; i++) printf "%s{\"server\":%s,\"from\":%s%s}", (c++ > 0 ? "," : ""), js(us[i]), js(rf), (ui[i] != "" ? ",\"interface\":" js(ui[i]) : "")
    printf "],\"dnsmasq\":{\"domain\":%s,\"local\":%s,\"noresolv\":%s,\"resolvfile\":%s}", js(o[dm SUBSEP "domain"]), js(o[dm SUBSEP "local"]), (noresolv == "1" ? "true" : "false"), js(rf)
    printf ",\"forwarders\":["
    for (i = 1; i <= nfw; i++) printf "%s{\"domain\":%s,\"server\":%s,\"rebind_domain\":%s,\"ours\":%s}", (i > 1 ? "," : ""), js(fwd[i]), js(fws[i]), (fwr[i] ? "true" : "false"), (fwo[i] ? "true" : "false")
    printf "],\"rebind\":{\"protection\":%s,\"domains\":[", (rbon ? "true" : "false")
    c = 0
    for (i = 1; i <= nrd; i++) if (rd[i] != "") printf "%s%s", (c++ > 0 ? "," : ""), js(rd[i])
    printf "]},\"serve\":["
    for (i = 1; i <= nsz; i++) printf "%s{\"zone\":%s,\"src_ip\":%s,\"main\":%s,\"ours\":true}", (i > 1 ? "," : ""), js(sz[i]), js(o[dm SUBSEP "ce_serve_src_" sz[i]]), js("dhcp." dm)
    for (i = 1; i <= nsr; i++) {
        k = sr[i]
        printf "%s{\"zone\":%s,\"src_ip\":%s,\"instance\":%s,\"interfaces\":[", (i + nsz > 1 ? "," : ""), js(o[k SUBSEP "ce_zone"]), js(o[k SUBSEP "ce_src_ip"]), js("dhcp." k)
        ni = split(o[k SUBSEP "interface"], il2, SUBSEP)
        for (j = 1; j <= ni; j++) printf "%s%s", (j > 1 ? "," : ""), js(il2[j])
        printf "],\"forward\":%s,\"ours\":true}", js(o[k SUBSEP "server"])
    }
    printf "],\"other_instances\":["
    for (i = 1; i <= nio; i++) {
        k = io[i]
        printf "%s{\"instance\":%s,\"interfaces\":%s,\"notinterfaces\":%s,\"listen_address\":%s,\"disabled\":%s,\"port\":%s}", (i > 1 ? "," : ""), js("dhcp." k), js(gensub_(o[k SUBSEP "interface"], SUBSEP, ",")), js(gensub_(o[k SUBSEP "notinterface"], SUBSEP, ",")), js(gensub_(o[k SUBSEP "listen_address"], SUBSEP, ",")), (o[k SUBSEP "disabled"] == "1" ? "true" : "false"), js(o[k SUBSEP "port"])
    }
    printf "],\"aliases\":["
    for (i = 1; i <= nal; i++) printf "%s{\"name\":%s,\"target\":%s,\"ours\":%s}", (i > 1 ? "," : ""), js(alname[i]), js(altg[i]), (alo[i] ? "true" : "false")
    printf "]"
    printf ",\"records\":["
    for (i = 1; i <= nr; i++) {
        printf "%s{\"kind\":%s,\"name\":%s", (i > 1 ? "," : ""), js(rk[i]), js(rn[i])
        if (rv[i] != "") printf ",\"value\":%s", js(gensub_(rv[i], SUBSEP, ","))
        if (rm[i] != "") printf ",\"mac\":%s", js(gensub_(rm[i], SUBSEP, ","))
        printf ",\"from\":%s}", js(rfm[i])
    }
    printf "],\"truncated\":%d}\n", trunc
}
function gensub_(s, a, b) { gsub(a, b, s); return s }' "$REC"
