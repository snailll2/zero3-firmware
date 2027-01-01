#!/bin/sh
# Remove the Tina service and runtime only. Preserve settings, plugins and backups.
set -eu
umask 077
fail() { echo "Zero3 S: $*" >&2; exit 1; }
case "$#:${1:-}" in 0:|1:--check) ;; *) fail "usage: sh uninstall.sh [--check]";; esac
base=/mnt/UDISK/zero3s
init=/etc/init.d/zero3s
hook=/etc/rc.d/S99zero3s
[ "$(readlink -f /data/zero3s)" = "$base" ] && [ ! -L "$base" ] &&
[ "$(cat /sys/class/input/event2/device/name)" = gslX680 ] &&
[ -x /usr/bin/aciga_lvgl ] || fail "unsupported board or data path"
cd "$base"
[ ! -L "$init" ] && [ ! -L runtime ] && [ ! -L start.sh ] || fail "unexpected symlink"
if [ ! -e "$init" ] && [ ! -L "$hook" ] && [ ! -e "$hook" ] &&
   [ ! -e runtime ] && [ ! -e start.sh ]; then
    echo "Zero3 S already uninstalled"
    exit 0
fi
[ "$(readlink -f "$hook")" = "$init" ] && [ -L "$hook" ] &&
[ -x "$init" ] && grep -q '/data/zero3s/start.sh' "$init" &&
[ -x runtime/bin/zero3-supervisor ] &&
grep -Eq '"board"[[:space:]]*:[[:space:]]*"zero3s"' runtime/config/board.json ||
    fail "unrecognized installation, no changes"
vendor=$(pidof aciga_lvgl || :)
[ -n "$vendor" ] && [ "$(readlink "/proc/$vendor/exe")" = /usr/bin/aciga_lvgl ] ||
    fail "stock UI not available"
echo "Remove Tina service, runtime and start.sh. Keep settings, packages, credentials and backups."
[ "${1:-}" != --check ] || exit 0
"$init" stop
i=0
while pidof zero3-supervisor zero3-core zero3-ui zero3-web z3_package_service >/dev/null; do
    [ "$i" -lt 20 ] || fail "stack still running, files retained"
    sleep 1
    i=$((i+1))
done
[ "$(readlink "/proc/$vendor/exe")" = /usr/bin/aciga_lvgl ] || fail "stock UI changed"
kill -CONT "$vendor"
sleep 1
grep -Eq '^State:[[:space:]]+[RSDI]' "/proc/$vendor/status" || fail "stock UI did not resume"
rm "$hook" "$init"
rm -f start.sh boot.pending
rm -rf "$base/runtime"
sync
echo "Zero3 S uninstalled. Stock UI resumed."
