#!/bin/sh
# openwrt-network-confirm - keep, undo or look at the change applied with
# rollback by openwrt-network-add, openwrt-network-remove,
# openwrt-port-forward-change, openwrt-firewall-rule-change,
# openwrt-interface-change, openwrt-vpn-change, openwrt-vpn-psk or
# openwrt-config-restore (one confirm for every kind: rpcd holds one pending
# apply at a time, whoever made it, and a pending restore refuses the rest).
#
# A config restore (NAME config) has a rollback of its own, not rpcd's: the
# files it replaced are put back by a timer. confirm stops the timer and
# drops the copies; rollback puts the files back now.
#
#   openwrt-network-confirm.sh confirm NAME
#   openwrt-network-confirm.sh rollback NAME
#   openwrt-network-confirm.sh status
#
# confirm   keeps the pending change to NAME (rpcd cancels its rollback).
#           Run it after checking that the router can still be reached; no
#           confirm within the window = rpcd rolls back.
# rollback  undoes the pending change to NAME now.
# status    what is pending: ours (op, name, seconds left), another tool's
#           (LuCI), or nothing.
# NAME must be the network, port forward, rule, interface, WireGuard
# interface (or config, for a restore) the pending change is about (the APPLIED line names it), so a confirm meant for one change never
# keeps another.
#
# When rpcd has nothing pending any more, confirm says what became of the
# change by looking at the config: "ROLLED BACK" (too late, exit 1) or
# "KEPT" (the change is in place although rpcd had no rollback pending, for
# example after an rpcd restart; exit 0, and logged).
#
# Firewall: every change with rollback touches firewall sections, and fw4
# reload (procd runs it on rpcd's config.change) leaves the chains of a zone
# that is no longer configured in place, empty. So once the change is kept
# or undone (CONFIRMED, KEPT, ROLLED BACK), fw4 is reloaded and those chains
# are deleted (see fw_settle in openwrt-network.lib); a second line says so.
#
# Health check: a change that kept state "health=KIND" (openwrt-dns-serve-change
# allow: dns, see health_run in openwrt-network.lib) is checked before confirm
# keeps it: dnsmasq running steadily and answering a local name. When it fails
# the change is rolled back, as the window would, the line says
# "ROLLED BACK ...: not kept, the health check failed: WHY", exit 1.
#
# Output: one line, starting CONFIRMED, KEPT, ROLLED BACK, PENDING or NONE;
# after confirm or rollback, where fw4 runs, a second line starting
# "firewall:".
# Needs root (ubus uci confirm/rollback) and CAP_NET_ADMIN (fw4, nft).
# Exit: 0 done (status: always 0 when rpcd answers; rollback: also when the
#       window had rolled it back already), 1 too late / nothing pending /
#       rpcd cannot be asked, 2 usage, 3 the pending change is not for NAME
#       or not ours.
#
# POSIX sh for busybox ash: no bashisms. OWRT_ROOT is a test-only prefix for
# /var/run; leave it unset.
exec 0< /dev/null
HERE="${0%/*}"
[ "$HERE" = "$0" ] && HERE=.
# shellcheck source=openwrt-network.lib
. "$HERE/openwrt-network.lib"

usage() {
    echo "usage: openwrt-network-confirm.sh confirm NAME | rollback NAME | status" >&2
    exit 2
}

action="${1:-}"
case "$action" in
    confirm|rollback)
        [ $# -eq 2 ] || usage
        name_ok "$2" || cename_ok "$2" || { echo "openwrt-network-confirm: NAME: a-z first, then a-z 0-9 _, at most 20" >&2; usage; } ;;
    status) [ $# -eq 1 ] || usage ;;
    *) usage ;;
esac
name="${2:-}"

# ck_one TOKEN: 0 when the config shows what one check token says:
#   config.section=present | config.section=absent   the section is there / gone
#   config.section.option==value                     the option has this value
#                                                    ("" = unset; a list reads
#                                                    as its items, space-separated)
#   config.section.option=+item | =-item             the list has / lacks item
ck_one() {
    case "$1" in
        *==*) [ "$(uci -q get "${1%%==*}")" = "${1#*==}" ]; return ;;
        *=present) uci_has "${1%%.*}" "$(cs="${1#*.}"; echo "${cs%=*}")"; return ;;
        *=absent) ! uci_has "${1%%.*}" "$(cs="${1#*.}"; echo "${cs%=*}")"; return ;;
        *=+*) ck_v=" $(uci -q get "${1%%=*}") "; case "$ck_v" in *" ${1#*=+} "*) return 0 ;; esac; return 1 ;;
        *=-*) ck_v=" $(uci -q get "${1%%=*}") "; case "$ck_v" in *" ${1#*=-} "*) return 1 ;; esac; return 0 ;;
    esac
    return 1
}

# in_place OP NAME: 0 when the config shows the change made: the state's
# check (one or more tokens, see ck_one, space-separated; all must hold),
# else (a network change, or a state file from 0.3.15) network.NAME there
# after an add, gone after a remove
in_place() {
    if [ -n "$CHECK" ]; then
        for ck in $CHECK; do
            ck_one "$ck" || return 1
        done
        return 0
    fi
    if [ "$1" = add ]; then uci_has network "$2"; else ! uci_has network "$2"; fi
}

now="$(date +%s)"
# a config restore: its own timer, not rpcd
if state_read && [ "$OP" = config-restore ]; then
    left=$((STARTED + WINDOW - now))
    if [ "$action" = status ]; then
        if [ -f "$RESTORE_PREV" ]; then
            echo "PENDING $OP $NAME_S: rollback in $left s unless confirmed"
        else
            echo "NONE pending; the last change ($OP $NAME_S) was rolled back"
        fi
        exit 0
    fi
    if [ "$NAME_S" != "$name" ]; then
        echo "refused: the pending change is $OP $NAME_S, not $name" >&2
        exit 3
    fi
    if [ ! -f "$RESTORE_PREV" ]; then
        rm -f "$STATE"
        echo "ROLLED BACK $OP $name: the timer restored the files when the window closed"
        [ "$action" = rollback ]
        exit $?
    fi
    if [ "$action" = confirm ]; then
        restore_disarm
        log "$OP $name confirmed"
        echo "CONFIRMED $OP $name: kept"
        exit 0
    fi
    restore_timer_stop
    if restore_undo; then
        log "$OP $name rolled back on request"
        echo "ROLLED BACK $OP $name: the files are as they were before it"
        exit 0
    fi
    echo "failed: the files could not be put back; the copies are kept in $RESTORE_PREV" >&2
    exit 1
fi
if [ "$action" = status ]; then
    rpcd_pending
    rp=$?
    [ "$rp" -le 1 ] || { echo "failed: cannot ask rpcd over ubus" >&2; exit 1; }
    if state_read; then
        left=$((STARTED + WINDOW - now))
        if [ "$rp" = 0 ] && [ "$left" -gt 0 ]; then
            echo "PENDING $OP $NAME_S: rollback in $left s unless confirmed"
        elif in_place "$OP" "$NAME_S"; then
            echo "NONE pending; the last change ($OP $NAME_S) was not confirmed but is in place"
        else
            echo "NONE pending; the last change ($OP $NAME_S) was rolled back"
        fi
    elif [ "$rp" = 0 ]; then
        echo "PENDING: an apply with rollback from another tool (LuCI?), not ours"
    else
        echo "NONE pending"
    fi
    exit 0
fi

if ! state_read; then
    rpcd_pending
    case "$?" in
        0) echo "refused: the pending apply is not from openwrt-network (LuCI?); not touched" >&2; exit 3 ;;
        1) echo "NONE pending for $name: nothing to $action" ; exit 1 ;;
        *) echo "failed: cannot ask rpcd over ubus" >&2; exit 1 ;;
    esac
fi
if [ "$NAME_S" != "$name" ]; then
    echo "refused: the pending change is $OP $NAME_S, not $name" >&2
    exit 3
fi

# a change with a health check (dns-serve allow): before it is kept it must prove it left the router
# working; if not it is undone exactly as an unconfirmed one is, and the output says why
hfail=0
if [ "$action" = confirm ] && [ -n "$HEALTH" ] && rpcd_pending; then
    if ! health_run "$HEALTH"; then
        hfail=1
        action=rollback
    fi
fi
out="$(ubus call uci "$action" "{\"ubus_rpc_session\":\"$SID\"}" 2>&1)"
rc=$?
# settled (kept or undone, by us or by rpcd's timer): tidy the firewall and
# print what that did after the result line
case "$rc" in
    0|"$UBUS_NODATA"|"$UBUS_DENIED")
        fw_settle
        [ -z "$FW_NOTE" ] || trap 'echo "$FW_NOTE"' EXIT ;;
esac
case "$rc" in
    0)
        rm -f "$STATE"
        if [ "$action" = confirm ]; then
            log "$OP $name confirmed"
            echo "CONFIRMED $OP $name: kept"
            [ -z "${HEALTH_NOTE:-}" ] || echo "$HEALTH_NOTE"
        elif [ "$hfail" = 1 ]; then
            log "$OP $name rolled back: health check failed: $HEALTH_WHY"
            service_reload dnsmasq
            echo "ROLLED BACK $OP $name: not kept, the health check failed: $HEALTH_WHY. The configs are as they were before it"
            exit 1
        else
            log "$OP $name rolled back on request"
            echo "ROLLED BACK $OP $name: the configs are as they were before it"
            # a WireGuard peer change: the live peers follow the config only
            # when the interface is set up again
            case "$OP" in
                vpn-peer-*|vpn-psk*) wg_apply "$name"; echo "$WG_NOTE" ;;
            esac
        fi
        exit 0 ;;
    "$UBUS_NODATA"|"$UBUS_DENIED")
        # rpcd has nothing of ours pending: the window passed, or rpcd lost it
        rm -f "$STATE"
        if in_place "$OP" "$name"; then
            if [ "$action" = confirm ]; then
                log "$OP $name: confirm found no pending rollback, the change is in place (rpcd restarted?)"
                echo "KEPT $OP $name: rpcd had no rollback pending (restarted?), and the change is in place"
                exit 0
            fi
            log "$OP $name: rollback found no pending rollback, the change stays in place"
            echo "KEPT $OP $name: rpcd had no rollback pending, so nothing was undone; the change is in place"
            exit 1
        fi
        if [ "$action" = rollback ]; then
            echo "ROLLED BACK $OP $name: already, rpcd restored the configs when the window closed"
            exit 0
        fi
        echo "ROLLED BACK $OP $name: too late, rpcd restored the configs when the window closed"
        exit 1 ;;
    *)
        echo "failed: ubus call uci $action: $out" >&2
        exit 1 ;;
esac
