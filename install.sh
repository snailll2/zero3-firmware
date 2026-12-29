#!/bin/sh
# Offline full application deployment on the stock NX5 / Zero3 Linux system.
# The packager replaces the archive digest; no network fetch is required.
set -eu
umask 077
BASE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
ARCHIVE="$BASE/release/nx5gui_latest.tar.gz"
EXPECTED_SHA256='e720f60b9e82845964bb16c14933c669417e17d9602a5bd0f077c58300c01415'
ROOT=/data
DIRECT_ARCHIVE=''
DIRECT_DIR=''
WORK=''
BACK=''
APPLYING=0
PENDING_WRITTEN=0
LINK_MODE=copy
restored=1
REASON=''
# fail <exit-code> <reason>:记录原因供 EXIT trap 写进 update/result.json,
# 让 GUI 看门狗/Web 状态拿到真实失败原因(2026-12-06 161:空间不足 exit 7
# 发生在旧 trap 之前,result.json 残留旧 job,UI 只能无限显示 installing)。
fail() { REASON=$2; echo "$2"; exit "$1"; }

# 板型自适应(与固件 nx5_board 一致):R528(全志 sun8iw20)交由包内 r528 安装分支处理。
# NX5_BOARD=nx5|r528 可强制(宿主沙箱测试用);否则读设备树 model。
BOARD=${NX5_BOARD:-}
if [ -z "$BOARD" ]; then
    if grep -q sun8iw20 /proc/device-tree/model 2>/dev/null; then BOARD=r528; else BOARD=nx5; fi
fi
if [ "$BOARD" = r528 ]; then
    A=${NX5_OTA_ARCHIVE:-$BASE/release/nx5gui_latest.tar.gz}
    [ -s "$A" ] || fail 3 '缺少通用负载'
    mkdir -p /data/nx5/update 2>/dev/null || :
    # 通用包把 R528 安装分支放在 r528/scripts/ 下;老的单板 R528 包在包根 scripts/。
    if tar -xzf "$A" -C /data/nx5/update r528/scripts/install_r528.sh 2>/dev/null; then
        R5INST=/data/nx5/update/r528/scripts/install_r528.sh
    elif tar -xzf "$A" -C /data/nx5/update scripts/install_r528.sh 2>/dev/null; then
        R5INST=/data/nx5/update/scripts/install_r528.sh
    else
        fail 3 '无法解出 R528 安装分支'
    fi
    # OTA 作业由安装分支自己读 NX5_OTA_ARCHIVE;手工安装则把包内负载作为位置参数传入。
    if [ -n "${NX5_OTA_ARCHIVE:-}" ]; then exec sh "$R5INST" "$@"; fi
    exec sh "$R5INST" "$A" "$@"
fi
cleanup_download() { [ -z "$DIRECT_DIR" ] || rm -rf "$DIRECT_DIR"; }
rollback() {
    [ "$APPLYING" = 1 ] || return 0
    echo '安装失败，恢复本次替换的文件...'
    restored=1
    while IFS= read -r rel; do
        rm -f "$ROOT/$rel.installing" "$ROOT/$rel.rollback"
        if [ -f "$BACK/files/$rel" ]; then
            # A failed commit may leave the original target inode untouched.
            # GNU mv rejects moving another hardlink onto that same inode;
            # no restoration is needed in this case.
            if [ "$BACK/files/$rel" -ef "$ROOT/$rel" ]; then continue; fi
            if [ "$LINK_MODE" = link ]; then
                ln "$BACK/files/$rel" "$ROOT/$rel.rollback" || { restored=0;continue; }
            else
                cp -p "$BACK/files/$rel" "$ROOT/$rel.rollback" || { restored=0;continue; }
            fi
            mv -f "$ROOT/$rel.rollback" "$ROOT/$rel" || restored=0
        else rm -f "$ROOT/$rel" || restored=0;fi
    done < "$BACK/changed-files"
    nx5_repair_legacy_keepers "$ROOT" || restored=0
    nx5_enable_legacy_links "$ROOT" || restored=0
    [ "$restored" = 1 ]
}
cleanup() {
 rc=$?; trap - EXIT
 restored=1
 if [ "$rc" != 0 ]; then
   rollback || restored=0
   message='安装失败，已恢复旧文件'
   [ -z "$REASON" ] || message="$REASON"
   if [ "$restored" != 1 ]; then message='安装失败且回退未完成，保留备份及暂存';[ -z "$WORK" ] || : > "$WORK/.nx5-stage-recovery-needed";echo "$message";fi
   if [ -n "${NX5_OTA_JOB:-}" ]; then
     mkdir -p "$ROOT/nx5/update" 2>/dev/null || :
     printf '{"job_id":"%s","version":"%s","phase":"failed","status":"FAILED","progress":0,"error":"%s"}\n' "$NX5_OTA_JOB" "${NX5_OTA_VERSION:-}" "$message" > "$ROOT/nx5/update/result.json.new" 2>/dev/null && mv -f "$ROOT/nx5/update/result.json.new" "$ROOT/nx5/update/result.json" || :
   fi
 fi
 if [ "$rc" != 0 ] && [ "$restored" = 1 ] && [ "$APPLYING" = 1 ]; then
   [ "$PENDING_WRITTEN" != 1 ] || rm -f "$ROOT/nx5/update/pending"
   # This transaction was completely restored; its own duplicate snapshot is redundant.
   [ -z "$BACK" ] || rm -rf "$BACK"
 fi
 if [ "$restored" = 1 ]; then [ -z "$WORK" ] || rm -rf "$WORK"; cleanup_download;
 elif [ -n "$DIRECT_DIR" ]; then : > "$DIRECT_DIR/.nx5-stage-recovery-needed";fi
 exit "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
CHECK=0
TEST_ROOT=0
while [ "$#" -gt 0 ]; do
    case "$1" in
        --check) CHECK=1; shift ;;
        --root) [ "$#" -ge 2 ] || exit 2; ROOT=$2; TEST_ROOT=1; shift 2 ;;
        *) fail 2 '用法: sh install.sh [--check] [--root 测试目录]' ;;
    esac
done
case "$ROOT" in /*) ;; *) fail 2 '安装目录必须是绝对路径';; esac
[ "$ROOT" != / ] || fail 2 '安装目录不能是 /'
[ "$TEST_ROOT" = 0 ] || [ "$ROOT" != /data ] || fail 2 '--root 仅供隔离目录验证'
if [ -n "${NX5_OTA_ARCHIVE:-}" ]; then
    ARCHIVE=$NX5_OTA_ARCHIVE
    [ -n "${NX5_OTA_MD5:-}" ] || fail 3 '升级包缺少 md5 校验值'
    echo "$NX5_OTA_MD5  $ARCHIVE" | md5sum -c - || fail 4 '升级包 md5 校验失败'
else
    if [ ! -f "$ARCHIVE" ]; then
        [ "$TEST_ROOT" = 0 ] || fail 3 '缺少完整部署负载'
        case "$(uname -m)" in arm*) ;; *) fail 3 '此包仅支持 ARM NX5 / Zero3 设备';; esac
        C=''
        for c in /data/nx5/bin/curl /data/nx5_conf/intercom/curl /tmp/curl /usr/bin/curl /bin/curl; do [ ! -x "$c" ] || { C=$c; break; }; done
        [ -n "$C" ] || fail 3 '首次安装请下载并传入完整离线部署包'
        [ ! -e "$ROOT/nx5/update/pending" ] && [ ! -e "$ROOT/nx5_ota/pending" ] || fail 8 '已有升级等待启动验证'
        [ ! -L "$ROOT/nx5" ] || fail 2 '应用目录不能是链接'
        mkdir -p "$ROOT/nx5/staging"
        DIRECT_DIR=$(mktemp -d "$ROOT/nx5/staging/.nx5-full-install.XXXXXX")
        download_boot=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || :)
        [ -z "$download_boot" ] || printf '%s %s\n' "$download_boot" "$$" > "$DIRECT_DIR/.nx5-stage-owner"
        DIRECT_ARCHIVE="$DIRECT_DIR/payload.tar.gz"
        ARCHIVE="$DIRECT_ARCHIVE"
        "$C" -fksSL --connect-timeout 10 --max-time 300 'https://raw.githubusercontent.com/snailll2/zero3-firmware/main/release/nx5gui_latest.tar.gz' -o "$ARCHIVE"
    fi
    [ "$EXPECTED_SHA256" != '@PAYLOAD_SHA256@' ] || fail 3 '请使用生成的完整部署包'
    echo '[1/5] 校验完整包...'
    echo "$EXPECTED_SHA256  $ARCHIVE" | sha256sum -c - || fail 4 '完整包 sha256 校验失败'
fi
# Reject unexpected paths/types before unpacking. The official package contains regular files only.
tar -tzf "$ARCHIVE" | awk '
 /^\// || /(^|\/)\.\.($|\/)/ {bad=1}
 END {exit bad}' || fail 4 '归档路径无效'
STAGING=${TMPDIR:-/tmp}
if [ "$TEST_ROOT" = 0 ]; then
    [ ! -L "$ROOT/nx5" ] || fail 2 '应用目录不能是链接'
    STAGING="$ROOT/nx5/staging"
    mkdir -p "$STAGING"
fi
# 空间门槛按本板子集算:通用包带 DEPLOY-BOARDSIZE(每板解压后字节数),本板安装
# 只解自己的子集(r528/* 在 NX5 上不解);老的单板包没有该成员,回退整包计数。
BOARD_BYTES=$(tar -xOzf "$ARCHIVE" DEPLOY-BOARDSIZE 2>/dev/null | awk '$1=="nx5"{print $2}')
if [ -n "${BOARD_BYTES:-}" ]; then
    STAGE_KB=$(( (BOARD_BYTES+1023)/1024 ))
else
    STAGE_KB=$(gzip -dc "$ARCHIVE" | wc -c | awk '{print int(($1+1023)/1024)}')
fi
# 空间不足时先清空全部升级回退备份再复测一次(2026-12-06 用户定案;
# 当前安装会自建全新备份,失败回退不受影响)
STAGE_FREE=$(df -k "$STAGING" | tail -1 | awk '{print $4}')
if [ "$STAGE_FREE" -lt "$((STAGE_KB+4096))" ] && [ "$TEST_ROOT" = 0 ]; then
    rm -rf "$ROOT/nx5/backups" "$ROOT/deployment-backups" 2>/dev/null || :
    mkdir -p "$ROOT/nx5/backups"
    echo '空间不足，已清理全部升级回退备份后重试'
    STAGE_FREE=$(df -k "$STAGING" | tail -1 | awk '{print $4}')
fi
[ "$STAGE_FREE" -ge "$((STAGE_KB+4096))" ] || fail 7 "空间不足：解压需 $STAGE_KB KB，另需 4096 KB 余量，可用 $STAGE_FREE KB"
WORK=$(mktemp -d "$STAGING/.nx5-full-install.XXXXXX")
BOOT_ID=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || :)
[ -z "$BOOT_ID" ] || printf '%s %s\n' "$BOOT_ID" "$$" > "$WORK/.nx5-stage-owner"
PENDING_WRITTEN=0
# NX5 安装不解 r528/ 子树(通用包里 R528 专属成员,本板无用;解包也是白占峰值空间)。
(umask 022; tar -xzf "$ARCHIVE" -C "$WORK" --exclude 'r528/*')
grep -v ' r528/' "$WORK/DEPLOY-SHA256SUMS" > "$WORK/DEPLOY-SHA256SUMS.board"
(cd "$WORK" && sha256sum -c DEPLOY-SHA256SUMS.board >/dev/null)
for f in nx5gui nx5vo nx5_vdec_helper start_app.sh data_app.sh uninstall.sh bin/nx5blpub \
 nx5_conf/intercom/mijia_ca.cert nx5_conf/intercom/mijia_cloud_ca.crt \
 nx5_conf/intercom/curl nx5nss/libnss_dns.so.2 nx5nss/libnss_files.so.2 nx5nss/runtime/libc.so.6 \
 nx5nss/runtime/libresolv.so.2 nx5nss/runtime/ld-linux.so.3 specs/rules.json nx5_conf/intercom/web/index.html; do
    [ -s "$WORK/$f" ] || fail 5 "完整包缺少 $f"
done
if [ "$CHECK" = 1 ]; then echo '完整包校验通过，未安装或启动任何程序。'; exit 0; fi
if [ "$TEST_ROOT" = 0 ]; then
    [ "$(id -u)" = 0 ] || fail 6 '请使用设备 root 账户安装'
    case "$(uname -m)" in arm*) ;; *) fail 6 '此包仅支持 ARM NX5 / Zero3 设备';; esac
    [ -c /dev/fb0 ] && [ -f /system/ko/ioctrl.ko ] || fail 6 '缺少 NX5 原厂显示驱动环境'
fi
mkdir -p "$ROOT"
ROOT=$(CDPATH= cd -- "$ROOT" && pwd)
[ "$ROOT" != / ] || fail 2 '安装目录不能是 /'
[ "$TEST_ROOT" = 0 ] || [ "$ROOT" != /data ] || fail 2 '--root 不能解析到实际设备目录'
[ ! -f "$ROOT/nx5/update/pending" ] && [ ! -f "$ROOT/nx5_ota/pending" ] || fail 8 '已有升级等待启动验证，请先重启完成检查'
# A same-filesystem move preserves all mutable state and its permissions. It is
# safe for running processes (old open inodes remain live). No user defaults yet.
[ -s "$WORK/bin/nx5_paths.sh" ] && [ -s "$WORK/bin/nx5_migrate.sh" ] || fail 5 '缺少存储迁移工具'
NX5_DATA_ROOT="$ROOT" sh "$WORK/bin/nx5_migrate.sh"
. "$WORK/bin/nx5_paths.sh"

# Probe on the same filesystem; reserve full copy + largest restore if hardlinks are unavailable.
LINK_MODE=copy
mkdir -p "$ROOT/nx5/staging"
: > "$ROOT/nx5/staging/.link-probe.$$"
if ln "$ROOT/nx5/staging/.link-probe.$$" "$WORK/.link-probe" 2>/dev/null; then LINK_MODE=link;fi
rm -f "$ROOT/nx5/staging/.link-probe.$$" "$WORK/.link-probe"
RESERVE=4096
if [ "$LINK_MODE" = copy ]; then
 OLD_KB=0;MAX_KB=0
 for rel in $(cat "$WORK/DEPLOY-FILES") bin/start_app.sh bin/data_app.sh bin/nx5_env.sh nx5nss/libc.so.6 nx5nss/libresolv.so.2 nx5nss/ld-linux.so.3; do
  rel=$(nx5_map_rel "$rel")
  [ -f "$ROOT/$rel" ] || continue
  n=$(du -k "$ROOT/$rel" | awk '{print $1}');OLD_KB=$((OLD_KB+n));[ "$n" -le "$MAX_KB" ] || MAX_KB=$n
 done
 RESERVE=$((RESERVE+OLD_KB+MAX_KB))
fi
AVAILABLE=$(df -k "$ROOT" | tail -1 | awk '{print $4}')
if [ "$AVAILABLE" -lt "$RESERVE" ] && [ "$TEST_ROOT" = 0 ]; then
    # 备份头寸不足:清掉上一代回退备份再复测(本次安装会新建自己的备份)
    rm -rf "$ROOT/nx5/backups" "$ROOT/deployment-backups" 2>/dev/null || :
    mkdir -p "$ROOT/nx5/backups"; BACK=''; PENDING_WRITTEN=0
    echo '备份头寸不足，已清理全部升级回退备份后重试'
    AVAILABLE=$(df -k "$ROOT" | tail -1 | awk '{print $4}')
fi
[ "$AVAILABLE" -ge "$RESERVE" ] || fail 7 "空间不足：备份及回退需 $RESERVE KB，可用 $AVAILABLE KB (模式 $LINK_MODE)"
BACK="$ROOT/nx5/backups/$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p "$BACK/files"; : > "$BACK/changed-files"
: > "$BACK/managed-v1"
sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$WORK/DEPLOY-METADATA.json" > "$BACK/target-version"
if [ -f "$ROOT/nx5/state/deploy-metadata.json" ]; then sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$ROOT/nx5/state/deploy-metadata.json" > "$BACK/source-version"; else printf 'unknown\n' > "$BACK/source-version"; fi
echo '[2/5] 备份旧程序和启动入口...'
APPLYING=1
install_file() {
    src=$1; rel=$(nx5_map_rel "$2")
    if [ -f "$ROOT/$rel" ] && cmp -s "$src" "$ROOT/$rel"; then return 0;fi
    mkdir -p "$ROOT/$(dirname "$rel")"
    if [ -f "$ROOT/$rel" ]; then
        mkdir -p "$BACK/files/$(dirname "$rel")"; if [ "$LINK_MODE" = link ]; then ln "$ROOT/$rel" "$BACK/files/$rel"; else cp -p "$ROOT/$rel" "$BACK/files/$rel"; fi
    fi
    printf '%s\n' "$rel" >> "$BACK/changed-files"
    case "$src" in
        "$WORK"/*) mv "$src" "$ROOT/$rel.installing" ;;
        *) cp -p "$src" "$ROOT/$rel.installing" ;;
    esac
    mv -f "$ROOT/$rel.installing" "$ROOT/$rel"
}
echo '[3/5] 安装依赖、规则、主题和页面...'
# All destinations come from the build-time allowlist, never from a household snapshot.
# Active rules are user/runtime data. Preserve them; package rules remain a fallback.
while IFS= read -r rel; do
    case "$rel" in nx5gui|defaults/*|r528/*) continue;; esac
    if [ "$rel" = specs/rules.json ] && [ -s "$ROOT/nx5/cache/miot-specs/rules.json" ]; then
        install_file "$WORK/$rel" nx5/share/defaults/rules.json
        continue
    fi
    # A locally selected ringtone is device configuration, not a release default.
    if [ "$rel" = nx5_conf/baresip/ring.wav ] && [ -s "$ROOT/nx5/config/baresip/ring.wav" ]; then
        continue
    fi
    install_file "$WORK/$rel" "$rel"
done < "$WORK/DEPLOY-FILES"
# Earlier full bundles put these libc files on the stock command search path.
# Retain a backup, then remove only those managed runtime names from that path.
for f in libc.so.6 libresolv.so.2 ld-linux.so.3; do
    rel=$(nx5_map_rel "nx5nss/$f")
    if [ -f "$ROOT/$rel" ]; then
        mkdir -p "$BACK/files/$(dirname "$rel")"
        if [ "$LINK_MODE" = link ]; then ln "$ROOT/$rel" "$BACK/files/$rel"; else cp -p "$ROOT/$rel" "$BACK/files/$rel"; fi
        printf '%s\n' "$rel" >> "$BACK/changed-files"
        rm -f "$ROOT/$rel"
    fi
done
# Fresh-install defaults only; never overwrite existing user configuration.
for f in home_layout.json app.json; do
    [ -e "$ROOT/nx5/config/intercom/$f" ] || install_file "$WORK/defaults/$f" "nx5_conf/intercom/$f"
done
echo '[4/5] 配置开机入口...'
printf '#!/bin/sh\nexec sh /data/nx5/scripts/start_app.sh "$@"\n' > "$WORK/boot-start.sh"
printf '#!/bin/sh\n# Presence marker for the vendor boot branch.\n' > "$WORK/boot-data.sh"
chmod 755 "$WORK/boot-start.sh" "$WORK/boot-data.sh"
install_file "$WORK/boot-start.sh" bin/start_app.sh
install_file "$WORK/boot-data.sh" bin/data_app.sh
ENV_NEW="$WORK/nx5_env.sh"
if [ -f "$ROOT/nx5/config/environment.sh" ]; then cp -p "$ROOT/nx5/config/environment.sh" "$ENV_NEW"; else
    printf '#!/bin/sh\n# Hardware-specific settings generated on the target device.\n' > "$ENV_NEW"
    IO_MD5=$(md5sum /system/ko/ioctrl.ko 2>/dev/null | cut -d' ' -f1 || :)
    case "$IO_MD5" in 432548a3*) printf 'export NX5_GPIO83FEED=1\nexport NX5_NOWDT=1\nexport NX5_BL_LINKDORA=1\n' >> "$ENV_NEW";; esac
fi
for setting in 'NX5_DIRECT_BOOT=1' 'NX5_FREE_CARD_DEFAULT_DIR=/data/nx5/share/free_cards/domains'; do
    key=${setting%%=*}
    grep -q "^[[:space:]]*export $key=" "$ENV_NEW" || printf 'export %s\n' "$setting" >> "$ENV_NEW"
done
chmod 755 "$ENV_NEW"; install_file "$ENV_NEW" bin/nx5_env.sh
nx5_normalize_managed_paths "$ROOT"
# New payload is committed last; an active GUI keeps its old inode until reboot.
install_file "$WORK/nx5gui" nx5gui
# Activate the stock production branch on the next boot. No live VO/GUI restart here.
if [ ! -e "$ROOT/productionTest" ]; then : > "$WORK/productionTest"; install_file "$WORK/productionTest" productionTest; fi
mkdir -p "$ROOT/nand-1"
sync
echo '[5/5] 完整部署完成。已有账户、Wi-Fi 和布局已保留。'
echo "本次备份：$BACK"
if [ "$TEST_ROOT" = 1 ]; then echo '隔离目录验证完成，未访问显示或重启设备。'; else
    echo '请执行 reboot，重启后由唯一显示守护程序启动界面。'
fi

if [ "$TEST_ROOT" = 0 ] || [ -n "${NX5_OTA_JOB:-}" ]; then
    AUTO_REBOOT=0
    [ -z "${NX5_OTA_JOB:-}" ] || AUTO_REBOOT=1
    NX5_OTA_JOB=${NX5_OTA_JOB:-manual-$(date +%Y%m%d%H%M%S)-$$}
    NX5_OTA_VERSION=${NX5_OTA_VERSION:-$(cat "$BACK/target-version")}
    mkdir -p "$ROOT/nx5/update"
    printf "JOB='%s'\nVERSION='%s'\nBACKUP='%s'\n" "$NX5_OTA_JOB" "$NX5_OTA_VERSION" "$BACK" > "$ROOT/nx5/update/pending.new"
    mv -f "$ROOT/nx5/update/pending.new" "$ROOT/nx5/update/pending"
    PENDING_WRITTEN=1
    printf '{"job_id":"%s","version":"%s","phase":"rebooting","status":"RUNNING","progress":90,"error":""}\n' "$NX5_OTA_JOB" "$NX5_OTA_VERSION" > "$ROOT/nx5/update/result.json.new"
    mv -f "$ROOT/nx5/update/result.json.new" "$ROOT/nx5/update/result.json"
    sync
    APPLYING=0
    if [ "$TEST_ROOT" = 0 ] && [ "$AUTO_REBOOT" = 1 ]; then sleep 2; reboot; fi
fi

APPLYING=0
