#!/bin/sh
# Zero3 NX5. The 2.0 Web verifier extracts this as deploy_runtime.sh.
set -eu
umask 077
here=$(CDPATH= cd "$(dirname "$0")" && pwd)
root=/data
check=0
fixture=0
ver='3.0.12+20270101'
archive="$here/release/z3-zero3-$ver.signed.tar.gz"
expected='565a68b4158feab78843feac3145654ea278b8b60fd82dd95862f066db763725'
work=
unwrap=
backup=
active=0
ota=0
fail() { echo "$*" >&2; exit 1; }
while [ "$#" -gt 0 ]; do
    case "$1" in
        --check) check=1 ;;
        --root) shift; root=$(cd "$1" && pwd -P); fixture=1
            case "$root" in /tmp/?*|/private/tmp/?*) ;; *) fail 'Test roots must be under /tmp' ;; esac ;;
        *) fail 'Usage: sh install.sh [--check] [--root /tmp/fixture]' ;;
    esac
    shift
done
if [ -n "${NX5_OTA_ARCHIVE:-}" ]; then
    ota=1
    archive=$NX5_OTA_ARCHIVE
    [ "${NX5_OTA_VERSION:-}" = "$ver" ] || fail 'Wrong OTA version'
    case "${NX5_OTA_JOB:-}" in ''|*[!a-zA-Z0-9_-]*) fail 'Invalid OTA job' ;; esac
fi
report() {
    [ "$ota" = 1 ] || return 0
    dir=$root/nx5/update
    mkdir -p "$dir"
    printf '{"job_id":"%s","version":"%s","phase":"%s","status":"%s","progress":%s,"error":"%s"}\n' \
      "$NX5_OTA_JOB" "$ver" "$1" "$2" "$3" "$4" >"$dir/result.json.new"
    mv "$dir/result.json.new" "$dir/result.json"
}
cleanup() {
    rc=$?
    trap - EXIT INT TERM HUP
    if [ "$active" = 1 ]; then
        sh "$backup/rollback.sh" || echo "Restore manually from $backup" >&2
    fi
    if [ "$rc" != 0 ]; then report failed FAILED 0 'Zero3 installation failed; inspect upgrade log' || :; fi
    [ -z "$work" ] || rm -rf "$work"
    [ -z "$unwrap" ] || rm -f "$unwrap"
    exit "$rc"
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
if [ "$fixture" = 0 ]; then
    [ "$(id -u)" = 0 ] || fail 'Root required'
    # Board gate: the vendor kernel module must exist, any screen batch. The
    # old per-batch md5 pin (432548a3… = vendor 4.4.1(12)) also blocked
    # legitimately shipped second-batch panels (ioctrl.ko ae647381…); OTA
    # upgrades only run from a working Zero3 install and the checks below
    # already gate the hardware.
    test -f /system/ko/ioctrl.ko || fail 'Unsupported NX5 board'
    # Vendor brokers differ per firmware generation (2024.11 ships
    # linkdora_broker + aciga_devinfo; 2023.03 only aciga_broker). The boot
    # chain and the runtime tolerate missing brokers (they log and continue),
    # so the installer only warns instead of failing the upgrade.
    for f in linkdora_broker aciga_devinfo; do
        test -x "/system/user/bin/$f" || echo "note: /system/user/bin/$f missing (older vendor build); continuing" >&2
    done
    [ -c /dev/fb0 ] && [ -c /dev/vo ] || fail 'Missing display devices'
    case "$(cat /sys/class/graphics/fb0/virtual_size)" in 1024,600|1024,1200) ;; *) fail 'Unsupported panel' ;; esac
fi
if [ "$ota" = 1 ]; then
    [ "$(md5sum "$archive" | cut -d' ' -f1)" = "${NX5_OTA_MD5:?}" ] || fail 'OTA payload mismatch'
else
    # 统一升级包=签名信封(payload.tar.gz+version.json):解出负载后再按其 sha256 校验
    if tar -tzf "$archive" 2>/dev/null | grep -qx 'payload.tar.gz'; then
        # The unwrapped payload is as large as the whole envelope; /tmp is
        # tmpfs on NX5, so unwrap there when it fits instead of beside the
        # downloaded archive — tight /data partitions (plugins installed)
        # otherwise cannot hold envelope + payload at the same time.
        unwrap=$(mktemp /tmp/.z3-payload.XXXXXX 2>/dev/null) || unwrap=
        if [ -n "$unwrap" ] && [ "$(df -k /tmp | awk 'END{print $4}')" -le $(( $(du -k "$archive" | awk '{print $1}') + 512 )) ]; then
            rm -f "$unwrap"; unwrap=
        fi
        [ -n "$unwrap" ] || unwrap=$(mktemp "$(dirname "$archive")/.payload.XXXXXX")
        tar -xOzf "$archive" payload.tar.gz >"$unwrap" || fail 'Update envelope unwrapping failed'
        archive=$unwrap
    fi
    [ "$(sha256sum "$archive" | cut -d' ' -f1)" = "$expected" ] || fail 'Payload mismatch'
fi
[ ! -e "$root/zero3/test/direct-pending" ] || fail 'Wait for the active boot to finish'
for marker in autostart.disabled direct-trial memory-display; do
    [ ! -e "$root/zero3/test/$marker" ] || fail "Resolve $marker before upgrading"
done
work=$(mktemp -d "$root/.z3-stage.XXXXXX")
tar -xzf "$archive" -C "$work" DEPLOY-FILES
: >"$work/list"
: >"$work/plan"
need=4096
while read -r hash size mode rel; do
    case "$rel" in *..*|/*|''|*[!A-Za-z0-9_./+-]*) fail 'Invalid release path' ;; esac
    dest=$root/$rel
    dir=${dest%/*}
    while [ "$dir" != "$root" ]; do
        [ ! -L "$dir" ] || fail "Unexpected directory link: $dir"
        dir=${dir%/*}
    done
    case "$rel" in
        zero3/packages/*|zero3/test/board-native-zero3.json|zero3/settings/*.json)
            if [ -e "$dest" ]; then
                if [ "$rel" = zero3/packages/.trusted-publisher.pem ]; then
                    [ "$(sha256sum "$dest" | cut -d' ' -f1)" = "$hash" ] || fail 'Existing plugin publisher differs'
                fi
                continue
            fi ;;
    esac
    if [ -f "$dest" ] && [ ! -L "$dest" ] && [ "$(sha256sum "$dest" | cut -d' ' -f1)" = "$hash" ]; then
        case "$mode" in 755|700) [ ! -x "$dest" ] || continue ;; *) continue ;; esac
    fi
    if [ -e "$dest" ] && [ ! -L "$dest" ]; then
        [ -f "$dest" ] || fail "Unexpected target: $dest"
        need=$((need + $(du -k "$dest" | awk '{print $1}')))
    fi
    echo "$rel" >>"$work/list"
    echo "$hash $mode $rel" >>"$work/plan"
    need=$((need + (size+1023)/1024 + 8))
done <"$work/DEPLOY-FILES"
free=$(df -k "$root" | awk 'END{print $4}')
echo "Zero3 $ver: $(wc -l <"$work/list") payload changes, need ${need}KB, free ${free}KB"
[ "$free" -ge "$need" ] || fail 'Insufficient space; no files replaced'
if [ -s "$work/list" ]; then
    tar -xzf "$archive" -C "$work" -T "$work/list"
fi
while read -r hash mode rel; do
    [ -f "$work/$rel" ] && [ ! -L "$work/$rel" ] || fail "Missing $rel"
    [ "$(sha256sum "$work/$rel" | cut -d' ' -f1)" = "$hash" ] || fail "Hash mismatch: $rel"
    chmod "$mode" "$work/$rel"
    case "$rel" in *.sh) sh -n "$work/$rel" ;; esac
done <"$work/plan"
# Keep valid operator binding. Never ship a development IP or a loopback-only LAN value.
ipfile=zero3/test/web-lan-address
old=$(cat "$root/$ipfile" 2>/dev/null || :)
if [ -z "$old" ] || [ "$old" = 127.0.0.1 ]; then
    if [ "$fixture" = 1 ]; then
        addr=192.168.99.2
    else
        addr=$(ip -4 addr show | awk '$1=="inet" && $2 !~ /^127\./ {split($2,a,"/");if(!first)first=a[1];if($NF=="eth0"){print a[1];found=1;exit}} END{if(!found)print first}')
    fi
    case "$addr" in 10.*|192.168.*|172.1[6-9].*|172.2[0-9].*|172.3[01].*) ;; *) fail 'Configure a private IPv4 address first' ;; esac
    mkdir -p "$work/zero3/test"
    echo "$addr" >"$work/$ipfile"
    echo "$ipfile" >>"$work/list"
fi
for rel in zero3/test/direct-boot productionTest; do
    if [ ! -e "$root/$rel" ]; then
        mkdir -p "$work/$(dirname "$rel")"
        : >"$work/$rel"
        echo "$rel" >>"$work/list"
    fi
done
# Unified layout: everything lives under zero3/. The vendor Sinit keeps
# launching /data/bin/start_app.sh and /data/bin/data_app.sh, so stage thin
# entries here and let the backup loop below treat them like any other file:
# start_app.sh execs the real hook from zero3/bin/, data_app.sh is the stock
# vendor entry shipped in zero3/bin/.
mkdir -p "$work/bin"
{
    echo '#!/bin/sh'
    echo 'exec sh /data/zero3/bin/start_app.sh "$@"'
} >"$work/bin/start_app.sh"
# data_app.sh may be absent from the stage on incremental installs: unchanged
# files are skipped from the delta list and never extracted. Fall back to the
# on-device copy (it is by definition the same bytes as the payload's).
if [ -f "$work/zero3/bin/data_app.sh" ]; then
    cp "$work/zero3/bin/data_app.sh" "$work/bin/data_app.sh"
elif [ -f "$root/zero3/bin/data_app.sh" ]; then
    cp "$root/zero3/bin/data_app.sh" "$work/bin/data_app.sh"
else
    fail 'data_app.sh missing from payload and device'
fi
chmod 755 "$work/bin/start_app.sh" "$work/bin/data_app.sh"
for rel in bin/start_app.sh bin/data_app.sh; do
    grep -qxF "$rel" "$work/list" 2>/dev/null || echo "$rel" >>"$work/list"
done
[ "$check" = 0 ] || { echo 'Preflight passed'; exit 0; }
if [ -s "$work/list" ]; then
    backup=$(mktemp -d "$root/zero3-backup.XXXXXX")
    mkdir "$backup/files"
    : >"$backup/changed"
    cat >"$backup/rollback.sh" <<'ROLL'
#!/bin/sh
set -eu
cd "$(dirname "$0")"
root=$(dirname "$PWD")
while read -r f; do
    if [ -L "files/$f" ] || [ -f "files/$f" ]; then
        cp -a "files/$f" "$root/$f.restore"
        mv -f "$root/$f.restore" "$root/$f"
    else
        rm -f "$root/$f"
    fi
done <changed
sync
ROLL
    echo "Rollback before reboot: sh $backup/rollback.sh"
    active=1
    for dir in nand-1 zero3/gate zero3/settings/workspace zero3/settings/background zero3/settings/assets zero3/files zero3/mijia/store zero3/mijia/cache zero3/mijia/gate zero3/credentials/mijia zero3/native-run; do
        mkdir -p "$root/$dir"
    done
    while read -r rel; do
        target=$root/$rel
        mkdir -p "${target%/*}" "$backup/files/$(dirname "$rel")"
        if [ -f "$target" ] || [ -L "$target" ]; then cp -a "$target" "$backup/files/$rel"; fi
        echo "$rel" >>"$backup/changed"
        mv -f "$work/$rel" "$target"
    done <"$work/list"
fi
# Retire the old top-level tool trees an older install may have left behind:
# the vendor helpers now live in /data/zero3/nx5/. Archive what was found
# into the rollback backup, then remove the stale copies.
if [ -n "$backup" ]; then
    if [ -d "$root/nx5/bin" ] || [ -d "$root/nx5/scripts" ]; then
        mkdir -p "$backup/nx5-migrated"
        cp -a "$root/nx5/bin" "$root/nx5/scripts" "$backup/nx5-migrated/" 2>/dev/null || :
        rm -rf "$root/nx5/bin" "$root/nx5/scripts"
    fi
    # The Mijia worker runs its built-in account; retire the platform-side
    # daemon and helpers an older install left in runtime/bin.
    # Retire the obsolete Web executable using the same rollback journal.
    for rel in zero3/runtime/bin/zero3-web zero3/runtime/bin/mijia-account-service \
               zero3/runtime/bin/z3_mijia_cloud_provision \
               zero3/runtime/bin/z3_mijia_original_mapper; do
        if [ -f "$root/$rel" ] && [ ! -e "$work/$rel" ]; then
            mkdir -p "$backup/files/$(dirname "$rel")"
            cp -a "$root/$rel" "$backup/files/$rel"
            echo "$rel" >>"$backup/changed"
            rm -f "$root/$rel"
        fi
    done
fi
sync
report rebooting RUNNING 90 ''
active=0
echo 'Installed. Reboot to activate.'
if [ "$ota" = 1 ] && [ "$fixture" = 0 ]; then
    rm -rf "$work"; work=
    sync
    reboot
fi
