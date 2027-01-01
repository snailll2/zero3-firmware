#!/bin/sh
# Zero3 S Tina, initial provisioning or repair of a stopped installation.
set -eu
umask 077
fail(){ echo "Zero3 S: $*" >&2; exit 1; }
[ "$(readlink -f /data)" = /mnt/UDISK ] &&
[ "$(cat /sys/class/input/event2/device/name)" = gslX680 ] &&
[ "$(cat /sys/class/graphics/fb0/virtual_size)" = 1024,1200 ] &&
[ -x /usr/bin/aciga_lvgl ] || fail "unsupported board"
base=/mnt/UDISK/zero3s
[ ! -L "$base" ] && [ ! -e "$base/disabled" ] && [ ! -e "$base/boot.pending" ] || fail "check existing installation"
tmp=$(mktemp -d /tmp/z3setup.XXXXXX)
trap 'rm -rf "$tmp"' EXIT
url=${Z3S_SOURCE:-https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/zero3s/release}
curl -fsSL --max-time 60 "$url/version.json?t=$(date +%s)" -o "$tmp/version.json"
# 通道 version.json 同时服务设备 OTA(签名信封清单)与整机装机:整机包校验值
# 固定放 tina_sha256;旧版通道(裸 sha256 字段)仍兼容。
hash=$(sed -n 's/.*"tina_sha256":[[:space:]]*"\([0-9a-f]\{64\}\)".*/\1/p' "$tmp/version.json" | head -n 1)
[ -n "$hash" ] || hash=$(sed -n 's/^[[:space:]]*"sha256":[[:space:]]*"\([0-9a-f]\{64\}\)".*/\1/p' "$tmp/version.json" | head -n 1)
pkg=z3-zero3s.tar.gz
printf "%s\n" "$hash" | grep -Eq "^[0-9a-f]{64}$" && [ "${#hash}" = 64 ] || fail "invalid Tina manifest"
echo "Zero3 S $pkg"
curl -fsSL --max-time 180 "$url/$pkg?sha=$hash" -o "$tmp/image"
printf '%s  image\n' "$hash" | (cd "$tmp" && sha256sum -c -) || fail "image checksum"
case ${1:-} in --check) echo "Board and image verified"; exit 0;; '') ;; *) fail "usage: installer-zero3s.sh [--check]";; esac
if pidof zero3-supervisor >/dev/null || pidof zero3-ui >/dev/null; then fail "stop the running stack first"; fi
[ ! -e /etc/init.d/zero3s ] && [ ! -L /etc/rc.d/S99zero3s ] && [ ! -e /etc/rc.d/S99zero3s ] || fail "existing service"
mkdir -p "$base"
cd "$base"
stage=$(mktemp -d "$base/.stage.XXXXXX")
trap 'rm -rf "$tmp" "$stage"' EXIT
tar xzf "$tmp/image" -C "$stage"
sh -n "$stage/start.sh"
sh -n "$stage/zero3s.init"
chmod 600 "$stage/runtime/config/board.json"
backup=$(mktemp -d "$base/backup.XXXXXX")
echo "backup=$backup"
mkdir -p gate settings packages credentials
for path in gate settings packages credentials runtime start.sh; do
    [ ! -L "$path" ] || fail "unexpected symlink: $path"
done
chmod 700 gate settings packages credentials
cp -a settings packages "$backup/"
[ ! -f start.sh ] || cp -p start.sh "$backup/"
if [ -d runtime ]; then mv runtime "$backup/"; fi
rollback(){
    trap - EXIT
    echo "Restoring previous installation"
    if [ -e /etc/init.d/zero3s ]; then /etc/init.d/zero3s stop || :; sleep 2; fi
    rm -f /etc/init.d/zero3s /etc/rc.d/S99zero3s
    if ! pidof zero3-supervisor >/dev/null; then
        for path in runtime start.sh settings packages; do
            [ ! -e "$path" ] || mv "$path" "$stage/failed-$path"
            [ ! -e "$backup/$path" ] || mv "$backup/$path" "$path"
        done
        rm -f boot.pending
    fi
    rm -rf "$tmp" "$stage"
    exit 1
}
trap rollback EXIT
mv "$stage/runtime" runtime
mv "$stage/start.sh" start.sh
if [ ! -f packages/.trusted-publisher.pem ]; then
    mv "$stage/publisher.pem" packages/.trusted-publisher.pem
    chmod 600 packages/.trusted-publisher.pem
fi
[ -f settings/platform-locale ] || echo zh-CN >settings/platform-locale
[ -f settings/platform-timezone ] || echo 480 >settings/platform-timezone
export Z3_PLATFORM_ID=zero3s
for file in "$stage"/plugins/*.z3pkg; do
    id=$(basename "$file" | sed 's/-[0-9][0-9.]*\.z3pkg$//')
    [ ! -e "packages/$id" ] || continue
    chmod 600 "$file"
    runtime/bin/zero3-pkg "$base/gate" "$base/packages" inspect "$file"
    runtime/bin/zero3-pkg "$base/gate" "$base/packages" install "$file"
done
for file in "$stage"/defaults/*.json; do
    dest=settings/$(basename "$file")
    [ -e "$dest" ] || { chmod 600 "$file"; mv "$file" "$dest"; }
done
cp "$stage/zero3s.init" /etc/init.d/zero3s
chmod 755 /etc/init.d/zero3s
ln -s ../init.d/zero3s /etc/rc.d/S99zero3s
/etc/init.d/zero3s start
i=0
while [ "$i" -lt 90 ]; do
    if [ ! -f boot.pending ] && pidof zero3-ui >/dev/null &&
        curl -fsSm3 http://127.0.0.1:8080/api/v3/panel/layout-status 2>/dev/null | grep -q '"ui_online":true'; then
        sync
        trap 'rm -rf "$tmp" "$stage"' EXIT
        echo "Zero3 S ready"
        exit 0
    fi
    sleep 1
    i=$((i+1))
done
fail "panel health check failed"
