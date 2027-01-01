#!/bin/sh
# Zero3 NX5: leave Sinit's stock /system/user startup intact.
# Only rollback.sh restores the preceding application version.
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

# Sinit always starts /system/user/start_app.sh. Its separate /data/bin
# branch must not launch a saved 2.0 wrapper or a dangling 3.0 symlink.
[ ! -L "$root/bin" ] && [ ! -L "$root/zero3" ] || fail "Unexpected directory link"
[ -d "$root/zero3" ] || fail "No Zero3 installation"
found=0
for d in "$root"/zero3-backup.*; do
    if [ ! -L "$d" ] && [ -f "$d/changed" ]; then found=1; break; fi
done
# A low-space OTA may have reclaimed every previous journal.
if [ "$found" != 1 ]; then
    [ -s "$root/zero3/test/release-version" ] && [ -x "$root/zero3/runtime/bin/zero3-ui" ] &&
        [ -f "$root/bin/start_app.sh" ] && [ ! -L "$root/bin/start_app.sh" ] &&
        grep -Fq '/data/zero3/bin/start_app.sh' "$root/bin/start_app.sh" ||
        fail "No confirmed Zero3 installation; nothing changed"
fi
if [ "$fixture" = 0 ]; then
    [ -x /system/user/start_app.sh ] && [ -f /system/user/lingdong_app.sh ] ||
        fail "Original system startup missing"
fi
for rel in productionTest bin/data_app.sh bin/start_app.sh; do
    [ ! -d "$root/$rel" ] || fail "Unexpected directory: $rel"
done
echo "Restore stock startup and remove $root/zero3 including settings and credentials."
if [ "$check" = 1 ]; then
    echo 'Check passed; nothing changed.'
    exit 0
fi
saved=$(mktemp -d "$root/zero3-uninstall.XXXXXX")
echo "Saved boot files: $saved"
# Disarm factory test mode first. Never replay a version rollback journal here.
for rel in productionTest bin/data_app.sh bin/start_app.sh; do
    if [ -L "$root/$rel" ] || [ -f "$root/$rel" ]; then
        mv "$root/$rel" "$saved/${rel##*/}"
    fi
done
sync
if [ ! -L "$root/nx5" ] && [ ! -L "$root/nx5/bin" ] &&
   [ "$(readlink "$root/nx5/bin/nx5blpub" 2>/dev/null || :)" = /data/zero3/nx5/bin/nx5blpub ]; then
    rm -f "$root/nx5/bin/nx5blpub"
fi
# Detach the live tree first so journal writes cannot race recursive removal.
if [ -d "$root/zero3" ]; then
    retired="$root/.zero3-uninstall.$$"
    [ ! -e "$retired" ] && [ ! -L "$retired" ] || fail 'Removal path busy'
    mv "$root/zero3" "$retired"
    rm -rf "$retired"
fi
sync
echo 'Zero3 removed; stock boot selected.'
if [ "$reboot_after" = 1 ] && [ "$fixture" = 0 ]; then
    echo 'Rebooting to the original vendor system.'
    reboot
else
    echo 'Reboot to start the original vendor system.'
fi
