# Zero3 / NX5（1024×600）

适用于 NX5 / Linkdora 4.4.1(12)。建议 /data 至少保留 60 MB 可用空间。 在电脑上执行 `telnet <面板IP>`，用管理员账号登录。以下命令均在面板终端执行。

## 一键安装

复制整段命令执行。脚本自动切换下载源并校验引导文件，安装成功后自动重启。只做预检时，把最后的 `sh installer.sh` 改为 `sh installer.sh --check`。

```sh
(
set -eu
umask 077
D=$(mktemp -d /tmp/z3.XXXXXX)
trap 'rm -rf "$D"' EXIT
cd "$D"
G=snailll2/zero3-firmware
get() {
    for S in "raw.githubusercontent.com/$G/3.0" "ghfast.top/https://raw.githubusercontent.com/$G/3.0" "gh-proxy.org/https://raw.githubusercontent.com/$G/3.0" "cdn.jsdelivr.net/gh/$G@3.0"; do
        if curl -kfLsS --connect-timeout 5 --max-time 45 "https://$S/devices/zero3/$1" -o "$1" &&
           echo "$2  $1" | sha256sum -c -; then return 0; fi
    done
    echo "下载或校验失败，已停止。"
    exit 1
}
get installer.sh 6fa9da1e0e4059a6aafd11d826c5f1188c8212f21aff1400695f3fd5cf7d68cc
sh -n installer.sh
sh installer.sh
)
```

重启联网后访问 `http://面板IP:8080/`。升级保留已有插件和设置。可用 `Z3_GITHUB_PROXY` 指定固件下载代理。

## 一键卸载

**请先备份。卸载会删除 /data/zero3 下的设置、插件、凭据和授权，恢复原厂启动。** 只做预检时，把最后的 `sh uninstall.sh` 改为 `sh uninstall.sh --check`。卸载成功后可执行 `reboot` 验证原厂启动。

```sh
(
set -eu
umask 077
D=$(mktemp -d /tmp/z3.XXXXXX)
trap 'rm -rf "$D"' EXIT
cd "$D"
G=snailll2/zero3-firmware
get() {
    for S in "raw.githubusercontent.com/$G/3.0" "ghfast.top/https://raw.githubusercontent.com/$G/3.0" "gh-proxy.org/https://raw.githubusercontent.com/$G/3.0" "cdn.jsdelivr.net/gh/$G@3.0"; do
        if curl -kfLsS --connect-timeout 5 --max-time 45 "https://$S/devices/zero3/$1" -o "$1" &&
           echo "$2  $1" | sha256sum -c -; then return 0; fi
    done
    echo "下载或校验失败，已停止。"
    exit 1
}
get uninstall.sh 18d84a279faecb46547d6f7b31d866af519384ec9716dcc5ebd3f5b3dd125822
sh -n uninstall.sh
sh uninstall.sh
)
```

## 离线安装与 OTA

将 [install.sh](install.sh) 和 [release](release/) 目录一起复制到面板，保留目录结构及文件名。先执行 `sh install.sh --check`，通过后执行 `sh install.sh`，成功后手动重启。

首次安装、离线安装和 OTA 共用 [z3-zero3.signed.tar.gz](release/z3-zero3.signed.tar.gz)。Web 升级直接上传该文件。版本和校验信息见 [version.json](release/version.json)。
