#!/bin/sh
# Receive a trusted Zero3 bundle on stdin. Does not switch the device boot chain.
set -eu
[ "$#" -eq 1 ] || { echo 'usage: install-inactive.sh EXPECTED_SHA256 < release.tar.gz' >&2; exit 2; }
expected=$1
case "$expected" in ''|*[!0-9a-f]*) exit 2;; esac
[ "${#expected}" -eq 64 ] || exit 2
release_id=$(printf '%.16s' "$expected")
umask 077
parent=/data/zero3-moore4c
in=$(mktemp -d /tmp/z3-moore-install.XXXXXX)
tree=; host=; web=
cleanup() {
 if [ -n "$web" ]; then kill -TERM "$web" 2>/dev/null || :; wait "$web" 2>/dev/null || :; fi
 if [ -n "$host" ]; then kill -TERM "$host" 2>/dev/null || :; wait "$host" 2>/dev/null || :; fi
 [ -z "$tree" ] || rm -rf "$tree"
 rm -rf "$in"
}
trap cleanup EXIT
trap 'exit 130' INT HUP TERM
cat >"$in/release.tar.gz"
printf '%s  %s\n' "$expected" "$in/release.tar.gz" | sha256sum -c -
df -Pk /data | awk 'NR==2{exit !($4>=20000)}'
uname -m | grep -q '^armv7l$'
(getconf GNU_LIBC_VERSION || ldd --version) 2>/dev/null | head -1 | grep -q '2\.31'
for d in "$parent" "$parent/releases"; do
 [ ! -L "$d" ] || exit 1
 if [ ! -e "$d" ]; then mkdir -m 0700 "$d"; fi
 [ -d "$d" ] && [ "$(stat -c %u "$d")" = 0 ] && [ "$(stat -c %a "$d")" = 700 ]
done
dest="$parent/releases/release-$release_id"
[ ! -e "$dest" ] && [ ! -L "$dest" ]
tree=$(mktemp -d "$parent/releases/.staging.XXXXXX")
boot_sum() {
 for f in /etc/init.d/S91moore4c /data/moore4c/start.sh; do [ ! -f "$f" ] || sha256sum "$f"; done
}
boot_sum >"$in/boot-before"
tar --no-same-owner -xmzf "$in/release.tar.gz" -C "$tree"
cd "$tree"
sha256sum -c SHA256SUMS
[ "$(readlink lib/liblvgl.so.9)" = liblvgl.so.9.6.0 ]
unset LD_PRELOAD LD_LIBRARY_PATH
timeout 8 bin/zero3-moore4c-check --profile-only config/board.json
LD_LIBRARY_PATH="$tree/lib" timeout 12 bin/zero3-moore4c-ui --layout-memory-test config/board.json
if grep -Eq '"workspace_cjk"[[:space:]]*:[[:space:]]*true' manifest.json; then
 LD_LIBRARY_PATH="$tree/lib" timeout 12 bin/zero3-moore4c-ui --workspace-font-test config/board.json
fi
bin/zero3-moore4c-device-host --audio-probe "$in/core.sock" >"$in/core.log" 2>&1 </dev/null &
host=$!
i=0
while [ ! -S "$in/core.sock" ]; do
 [ "$i" -lt 4 ] && kill -0 "$host" 2>/dev/null || { cat "$in/core.log"; exit 1; }
 sleep 1; i=$((i+1))
done
workbench=
if grep -Eq '"web_workbench"[[:space:]]*:[[:space:]]*true' manifest.json; then workbench=--workbench; fi
web_bin=bin/zero3-web
[ -x "$web_bin" ] || web_bin=bin/zero3-moore4c-web
"$web_bin" "$in/core.sock" 18842 ${workbench:+"$workbench"} >"$in/web.log" 2>&1 </dev/null &
web=$!
i=0
while ! grep -q 'Web ready' "$in/web.log"; do
 [ "$i" -lt 4 ] && kill -0 "$web" 2>/dev/null || { cat "$in/web.log"; exit 1; }
 sleep 1; i=$((i+1))
done
fetch() {
 if command -v curl >/dev/null 2>&1; then curl -fsS --max-time 4 "$1"; else wget -q -T 4 -O - "$1"; fi
}
base=http://127.0.0.1:18842
if [ -n "$workbench" ]; then
 fetch "$base/" >"$in/workbench.html"
 grep -q 'defer src="assets/index/' "$in/workbench.html"
 fetch "$base/api/v3/panel/web-capabilities" | grep -q '"native_entity_jobs":true'
 fetch "$base/maintenance/" | grep -q '/device.js'
else
 fetch "$base/" | grep -q '/device.js'
fi
fetch "$base/api/v3/health" | grep -q '"mode":"native"'
j=$(fetch "$base/api/v3/catalog?0" | sed -n 's/^{"ok":true,/{/;s/^{"job_id":"\([0-9][0-9]*\)"}$/\1/p')
[ -n "$j" ]
i=0
until fetch "$base/api/v3/jobs/$j" | grep -q 'system.audio_hardware'; do
 [ "$i" -lt 4 ]; sleep 1; i=$((i+1))
done
echo "PASS loopback read-only Web from persistent staging"
kill -TERM "$web"; wait "$web"; web=
kill -TERM "$host"; wait "$host"; host=
[ ! -e "$in/core.sock" ]
boot_sum >"$in/boot-after"; cmp "$in/boot-before" "$in/boot-after"
fetch http://127.0.0.1:8080/ >"$in/old-home"
[ -s "$in/old-home" ]
echo "PASS original launchers unchanged and original Web HTTP available"
printf '%s\n' 'state=installed-inactive' 'boot_switch=not_performed' >INSTALL-STATUS
cd "$parent/releases"
mv "$tree" "$dest"
tree=
echo "INSTALLED INACTIVE $dest"

