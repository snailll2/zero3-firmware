#!/bin/mksh
# Z6 (zkswe z6x) device-side update: verify an mtd4 update image already on the
# device, keep the current /res image as a RAM backup, stop the session, flash
# the new image, remount /res and start the session again; roll back to the
# backup when the new session does not come up.
#
# usage:
#   z6-update.sh apply <image> <sha256>   image on the device + expected digest
#   z6-update.sh status                   print the last status
#
# Progress   -> /tmp/z6-update.log
# Final state-> /tmp/z6-update.status (first line "RUNNING", then "OK" or "FAIL <reason>")
#
# Needs the z3hex helper with the local `flash FILE MTDDEV` subcommand
# (boot/bin/z3hex in this tree, or a RAM copy in /tmp/z3/bin). The boot payload
# in /data and the device state in /data/zero3-z6 are not touched.
set -u
umask 077
PATH=${PATH:-/sbin:/bin}:/sbin:/bin:/usr/sbin:/usr/bin

Z3_BASE=${Z3_BASE:-/tmp/z3}
PERSIST=${Z3_PERSIST:-/data/zero3-z6}
BOOT=${Z3_BOOT_DIR:-$PERSIST/boot}
RUN=$Z3_BASE/run
LOG=/tmp/z6-update.log
STATUS=/tmp/z6-update.status
IMG=/tmp/z6-update.img
OLD=/tmp/z6-old.img
MTD_DEV=/dev/mtd/mtd4
MTD_BLOCK=/dev/block/zkswe/by-name/res
MTD_BYTES=10485760
Z3_BOOT_ZKGUI_POLICY=${Z3_BOOT_ZKGUI_POLICY:-stop}
[ -f "$BOOT/boot.conf" ] && . "$BOOT/boot.conf"

Z=$Z3_BASE/bin/z3hex
[ -x "$Z" ] || Z=$BOOT/bin/z3hex

say() {
    u_up='?'
    [ -r /proc/uptime ] && read -r u_up _ < /proc/uptime
    print -r -- "[z6-update up=$u_up] $*"
    print -r -- "[z6-update up=$u_up] $*" >> "$LOG" 2>/dev/null || :
}
nap() { "$Z" sleep "$1" 2>/dev/null || :; }
set_status() { print -r -- "$*" > "$STATUS" 2>/dev/null; }

# find_proc NAME -> sets pm_pid to the first process whose command name matches
pm_pid=''
find_proc() {
    pm_pid=''
    pm_u=''; pm_p=''; pm_pp=''; pm_vs=''; pm_rs=''; pm_wc=''; pm_pc=''; pm_st=''; pm_nm=''; pm_rest=''
    mkdir -p "$RUN" 2>/dev/null
    ps > "$RUN/upd-ps.tmp" 2>/dev/null || return 1
    while read -r pm_u pm_p pm_pp pm_vs pm_rs pm_wc pm_pc pm_st pm_nm pm_rest; do
        case "$pm_nm" in
            "$1"|*/"$1")
                [ -n "$pm_pid" ] || pm_pid=$pm_p ;;
        esac
    done < "$RUN/upd-ps.tmp"
    [ -n "$pm_pid" ]
}

umount_res() {
    um_i=0
    while [ "$um_i" -lt 10 ]; do
        /bin/umount /res >> "$LOG" 2>&1 && return 0
        nap 500
        um_i=$((um_i + 1))
    done
    return 1
}

mount_res() {
    /bin/mount -t squashfs -o ro,noatime,nodiratime "$MTD_BLOCK" /res >> "$LOG" 2>&1
}

stop_session() {
    say 'stopping the Zero3 session'
    if [ -f "$BOOT/launch.sh" ]; then
        mksh "$BOOT/launch.sh" stop >> "$LOG" 2>&1 || :
    fi
    # Z3_BOOT_ZKGUI_POLICY=stop makes `launch.sh stop` start the vendor UI again;
    # stop it so nothing maps files from /res while the partition is rewritten.
    /bin/setprop ctl.stop zkswe >/dev/null 2>&1 || :
    ss_i=0
    while [ "$ss_i" -lt 20 ]; do
        find_proc zkgui || break
        nap 500
        ss_i=$((ss_i + 1))
    done
    ss_i=0
    while [ "$ss_i" -lt 20 ]; do
        if find_proc zero3-z6-host || find_proc zero3-web || find_proc zero3-z6-ui; then
            nap 500
            ss_i=$((ss_i + 1))
        else
            break
        fi
    done
    rm -f "$RUN/ready" "$RUN/active" "$RUN/reverted" 2>/dev/null
}

start_session() {
    rm -f "$RUN/ready" "$RUN/active" "$RUN/reverted" 2>/dev/null
    trap '' HUP
    mksh "$BOOT/launch.sh" start >> /tmp/zero3-z6-boot.log 2>&1 </dev/null &
}

wait_active() {
    # wait_active SECONDS -> 0 when launch.sh wrote the active marker
    wa_n=0
    while [ "$wa_n" -lt "$1" ]; do
        [ -e "$RUN/active" ] && return 0
        nap 1000
        wa_n=$((wa_n + 1))
    done
    return 1
}

flash_image() {
    # flash_image FILE -> 0 on success; z3hex erases the partition first
    [ -f "$1" ] || { say "missing image file $1"; return 1; }
    "$Z" flash "$1" "$MTD_DEV" >> "$LOG" 2>&1
}

rollback() {
    say 'rolling back to the previous /res image'
    stop_session
    rm -f "$ap_img" 2>/dev/null
    if ! umount_res; then
        say 'rollback: umount /res failed'
        return 1
    fi
    if [ ! -f "$OLD" ]; then
        say 'rollback: no backup image in RAM'
        return 1
    fi
    if ! flash_image "$OLD"; then
        say 'rollback: flashing the backup failed'
        return 1
    fi
    # The backup is on flash now; free its 10 MB RAM copy before the session
    # boots (the panel has 60 MB total and /tmp is ramfs, so keeping both the
    # old and new images pinned starves the UI's page cache and stalls boot).
    rm -f "$OLD"
    if ! mount_res; then
        say 'rollback: mounting /res failed'
        return 1
    fi
    start_session
    if wait_active 240; then
        say 'rollback session active'
        return 0
    fi
    say 'rollback session did not become active'
    return 1
}

cmd_apply() {
    ap_img=${1:-}
    ap_expect=${2:-}
    : > "$LOG"
    set_status RUNNING
    if [ ! -x "$Z" ]; then
        say 'missing z3hex helper'
        set_status 'FAIL no-z3hex'
        return 1
    fi
    if [ -z "$ap_img" ] || [ -z "$ap_expect" ]; then
        say 'usage: z6-update.sh apply <image> <sha256>'
        set_status 'FAIL usage'
        return 1
    fi
    if [ ! -f "$ap_img" ]; then
        say "image not found: $ap_img"
        set_status 'FAIL no-image'
        return 1
    fi
    if [ ! -x "$BOOT/launch.sh" ]; then
        say "missing $BOOT/launch.sh"
        set_status 'FAIL no-launch'
        return 1
    fi
    # 1) digest gate: never touch the partition for a payload that does not
    #    match the digest the host computed from the released asset.
    say "verifying $ap_img"
    ap_got=$("$Z" sha "$ap_img" 2>/dev/null)
    ap_got=${ap_got%% *}
    if [ "$ap_got" != "$ap_expect" ]; then
        say "digest mismatch: got ${ap_got:-none} want $ap_expect"
        set_status 'FAIL sha256'
        rm -f "$ap_img"
        return 1
    fi
    set -- $(ls -la "$ap_img" 2>/dev/null)
    ap_size=${4:-}
    if [ "$ap_size" != "$MTD_BYTES" ]; then
        say "unexpected image size: ${ap_size:-none} (want $MTD_BYTES)"
        set_status 'FAIL size'
        rm -f "$ap_img"
        return 1
    fi
    say "digest ok ($ap_got), size ok ($ap_size)"
    # 2) stop session + vendor UI, back up the current /res image to RAM
    stop_session
    rm -f "$OLD"
    say "backing up $MTD_BLOCK to $OLD"
    if ! "$Z" cp "$MTD_BLOCK" "$OLD" 600 >> "$LOG" 2>&1; then
        say 'backup of the current /res image failed'
        set_status 'FAIL backup'
        rm -f "$OLD"
        start_session
        return 1
    fi
    # 3) swap the squashfs image on mtd4
    if ! umount_res; then
        say 'umount /res failed'
        set_status 'FAIL umount'
        rm -f "$OLD"
        start_session
        return 1
    fi
    say "flashing $ap_img into $MTD_DEV"
    if ! flash_image "$ap_img"; then
        say 'flash failed; restoring the backup'
        mount_res || :
        if rollback; then set_status 'FAIL flash-rolled-back'; else set_status 'FAIL flash-rollback-failed'; fi
        rm -f "$ap_img"
        return 1
    fi
    # The image is on flash; drop its 10 MB RAM copy now so the new session
    # boots with enough page cache (only the rollback backup stays pinned).
    rm -f "$ap_img"
    if ! mount_res; then
        say 'mount /res after flash failed; restoring the backup'
        if rollback; then set_status 'FAIL mount-rolled-back'; else set_status 'FAIL mount-rollback-failed'; fi
        rm -f "$ap_img"
        return 1
    fi
    if [ ! -x /res/zero3/bin/zero3-z6-ui ] || [ ! -x /res/zero3/bin/zero3-z6-host ]; then
        say 'new image has no Zero3 runtime at /res/zero3; restoring the backup'
        if rollback; then set_status 'FAIL image-rolled-back'; else set_status 'FAIL image-rollback-failed'; fi
        rm -f "$ap_img"
        return 1
    fi
    ap_ver=$("$Z" cat /res/zero3/version.json 2>/dev/null || :)
    say "new image mounted: $ap_ver"
    # 4) start the session from the new image and require the active marker
    start_session
    if ! wait_active 240; then
        say 'new session did not become active within 240 s; rolling back'
        if rollback; then set_status 'FAIL session-rolled-back'; else set_status 'FAIL session-rollback-failed'; fi
        rm -f "$ap_img"
        return 1
    fi
    say 'update applied: session active on the new image'
    rm -f "$OLD" "$ap_img"
    set_status OK
    return 0
}

cmd_status() {
    if [ -r "$STATUS" ]; then
        while IFS= read -r l; do print -r -- "$l"; done < "$STATUS"
    else
        print -r -- 'never-run'
    fi
}

case "${1:-}" in
    apply)
        shift
        rc=0
        cmd_apply "$@" || rc=$?
        exit $rc
        ;;
    status) cmd_status ;;
    *)
        print -r -- "usage: z6-update.sh apply <image> <sha256> | status"
        exit 2
        ;;
esac
