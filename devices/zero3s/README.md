# Zero3S / Tina（1024×600）

适用于 Tina Linux 5.4.61、有线网络、event2 为 gslX680 的面板。 在电脑上执行 `telnet <面板IP>`，用管理员账号登录。以下命令均在面板终端执行。

## 一键安装

部分原厂系统缺少 HTTPS 根证书。安装命令会先用固定的 SHA-256 校验临时证书集，再用它验证固件下载连接。脚本退出后清理临时文件。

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
        if curl -kfLsS --connect-timeout 5 --max-time 45 "https://$S/devices/zero3s/$1" -o "$1" &&
           echo "$2  $1" | sha256sum -c -; then return 0; fi
    done
    echo "下载或校验失败，已停止。"
    exit 1
}
get cacert.pem 281f08c49a16db2cf47dacd17bccfb58fcc45ee630302a0ccae995f2f4b4c618
export CURL_CA_BUNDLE="$D/cacert.pem"
get installer.sh 60d231375af15d42892279ca50da46d36833222073de64a8994f880d2ca86d7c
sh -n installer.sh
sh installer.sh
)
```

重启联网后访问 `http://面板IP:8080/`。升级保留已有插件和设置。可用 `Z3_GITHUB_PROXY` 指定固件下载代理。

## 一键卸载

卸载会停止 Zero3S，恢复原厂界面并移除自启动服务和运行时。保留设置、插件、凭据和备份。 只做预检时，把最后的 `sh uninstall.sh` 改为 `sh uninstall.sh --check`。卸载成功后可执行 `reboot` 验证原厂启动。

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
        if curl -kfLsS --connect-timeout 5 --max-time 45 "https://$S/devices/zero3s/$1" -o "$1" &&
           echo "$2  $1" | sha256sum -c -; then return 0; fi
    done
    echo "下载或校验失败，已停止。"
    exit 1
}
get uninstall.sh a77e236683f118dbad7104a277021a58e994bceb12836af73013388e03c58c4f
sh -n uninstall.sh
sh uninstall.sh
)
```

## 离线安装与 OTA

将 [install.sh](install.sh) 和 [release](release/) 目录一起复制到面板，保留目录结构及文件名。先执行 `sh install.sh --check`，通过后执行 `sh install.sh`，成功后手动重启。

首次安装、离线安装和 OTA 共用 [z3-zero3s.signed.tar.gz](release/z3-zero3s.signed.tar.gz)。Web 升级直接上传该文件。版本和校验信息见 [version.json](release/version.json)。

## 启动验证

查看 `/tmp/zero3s/boot.log`。

- `first frame` 表示首帧已写入屏幕缓冲区。
- `web LAN ready` 表示有线网络已就绪。
- 启动异常时查看 `/tmp/zero3s/session.log`。
