#!/bin/sh
# Restore the factory boot branch on the next reboot, retaining all user data.
set -eu
[ "$(id -u)" = 0 ] || { echo '请使用设备 root 账户'; exit 1; }
# Factory/legacy programs may still use the historical resource namespace.
# Best-effort: an nx5_conf symlink can dangle when the install it points at is
# already broken/damaged — and a broken install is exactly when uninstall runs.
# Never let it abort (set -eu) before the boot takeover is actually disabled.
if [ -f /data/nx5/scripts/nx5_paths.sh ]; then
    . /data/nx5/scripts/nx5_paths.sh
    if command -v nx5_enable_legacy_links >/dev/null 2>&1; then nx5_enable_legacy_links /data || :; fi
fi
for f in /data/bin/start_app.sh /data/bin/data_app.sh; do
    [ ! -f "$f" ] || mv -f "$f" "$f.zero3-disabled"
done
rm -f /data/productionTest
[ ! -d /data/nand-1 ] || rmdir /data/nand-1 2>/dev/null || :
sync
echo '已关闭 Zero3 开机接管，账户、Wi-Fi、布局及程序备份均保留。'
echo '当前显示继续运行；请执行 reboot，恢复原厂启动流程。'
