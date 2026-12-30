#!/bin/sh
# Zero3 NX5 uninstaller: undo the Zero3 3.0 install and restore the pre-Zero3
# boot hook (the original 2.0 `/data/bin/start_app.sh` symlink kept in the first
# install backup), then remove the Zero3 tree.
# Usage: sh uninstall.sh [--check] [--root /tmp/fixture] [--reboot]
# The install ZIP ships this script next to install.sh; the 3.0 branch also
# keeps it at devices/zero3/uninstall.sh.
set -eu
umask 077
root=/data
check=0
fixture=0
reboot_after=0
fail() { echo "$*" >&2; exit 1; }
while [ "$#" -gt 0 ]; do
    case "$1" in
        --check) check=1 ;;
        --root) shift; root=$(cd "$1" && pwd -P); fixture=1
            case "$root" in /tmp/?*|/private/tmp/?*) ;; *) fail 'Test roots must be under /tmp' ;; esac ;;
        --reboot) reboot_after=1 ;;
        -h|--help) echo 'Usage: sh uninstall.sh [--check] [--root /tmp/fixture] [--reboot]'; exit 0 ;;
        *) fail 'Usage: sh uninstall.sh [--check] [--root /tmp/fixture] [--reboot]' ;;
    esac
    shift
done
if [ "$fixture" = 0 ]; then
    [ "$(id -u)" = 0 ] || fail 'Root required'
    # Board gate: the vendor kernel module must exist, any screen batch (the
    # old 4.4.1(12) md5 pin blocked second-batch panels from reverting).
    test -f /system/ko/ioctrl.ko || fail 'Unsupported NX5 board'
    [ -c /dev/fb0 ] && [ -c /dev/vo ] || fail 'Missing display devices'
fi
[ -d "$root" ] || fail "Missing root: $root"

# The oldest install backup is the pre-Zero3 snapshot: it holds the original
# files Zero3 replaced (bin/start_app.sh symlink in particular) and lists the
# files the first install added. Later upgrades only add to that set, and the
# whole Zero3 tree is removed below anyway.
backup=''
for d in "$root"/zero3-backup.*; do
    [ -f "$d/changed" ] || continue
    if [ -z "$backup" ] || [ "$d" -ot "$backup" ]; then backup=$d; fi
done
[ -n "$backup" ] || fail "No Zero3 install backup found under $root/zero3-backup.*; cannot restore the original boot hook"
count=$(wc -l < "$backup/changed" | tr -d ' ')
echo "Zero3 uninstall: restore originals from $(basename "$backup"), remove $root/zero3"
if [ "$check" = 1 ]; then
    echo "Plan: $count original/added paths from $(basename "$backup") + remove $root/zero3"
    echo 'Check passed; nothing changed.'
    exit 0
fi
while read -r rel; do
    [ -n "$rel" ] || continue
    case "$rel" in *..*|/*|*[!A-Za-z0-9_./+-]*) fail "Invalid backup path: $rel" ;; esac
    if [ -L "$backup/files/$rel" ] || [ -f "$backup/files/$rel" ]; then
        case "$rel" in */*) mkdir -p "$root/${rel%/*}" ;; esac
        cp -a "$backup/files/$rel" "$root/$rel.restore"
        mv -f "$root/$rel.restore" "$root/$rel"
    else
        rm -f "$root/$rel"
    fi
done <"$backup/changed"
rm -rf "$root/zero3"
sync
echo 'Zero3 removed; original 2.0 boot hook restored.'
if [ "$reboot_after" = 1 ] && [ "$fixture" = 0 ]; then
    echo 'Rebooting to the original 2.0 system.'
    reboot
else
    echo 'Reboot to start the original 2.0 system.'
fi
