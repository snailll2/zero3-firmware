# Zero3S / Tina（1024×600）

适用于 Tina Linux 5.4.61、有线网络、event2 为 gslX680 的面板。 在电脑上执行 `telnet <面板IP>`，用管理员账号登录。以下命令均在面板终端执行。

## 一键安装

复制整段命令执行。安装成功后自动重启。仅预检时，在执行脚本的那一行末尾加 `--check`。

无需手动传证书。原厂设备缺少 CA 时，首次从 GitHub 官方源下载脚本若报 60 或 77，会用 `-k` 重试。该次下载无法验证服务器身份，请仅在可信网络执行。安装脚本自带 CA，下载固件时验证 HTTPS。

```sh
(
G=snailll2/zero3-firmware
CA=/data/zero3s/runtime/share/zero3/cacert.pem
[ ! -s "$CA" ] || export CURL_CA_BUNDLE="$CA"
D=$(mktemp -d /tmp/z3.XXXXXX) || exit 1
trap 'rm -rf "$D"' EXIT
for S in "raw.githubusercontent.com/$G/3.0" "ghfast.top/https://raw.githubusercontent.com/$G/3.0" "gh-proxy.org/https://raw.githubusercontent.com/$G/3.0" "cdn.jsdelivr.net/gh/$G@3.0"; do
    URL="https://$S/devices/zero3s/installer.sh"
    rc=0
    curl -fsSL --connect-timeout 5 --max-time 30 "$URL" -o "$D/installer.sh" || rc=$?
    case "$rc" in
        0) ;;
        60|77)
            [ "$S" = "raw.githubusercontent.com/$G/3.0" ] && [ -z "${CURL_CA_BUNDLE:-}" ] || continue
            echo '缺少 CA，本次下载无法验证服务器身份。'
            curl -kfSs --connect-timeout 5 --max-time 30 "$URL" -o "$D/installer.sh" || continue ;;
        *) continue ;;
    esac
    if grep -qx '#!/bin/sh' "$D/installer.sh" && grep -qx 'board=zero3s' "$D/installer.sh" && sh -n "$D/installer.sh"; then
        sh "$D/installer.sh"
        exit $?
    fi
done
echo '下载失败，请检查网络和 CA 证书。'
exit 1
)
```

重启联网后访问 `http://面板IP:8080/`。升级保留已有插件和设置。

## 一键卸载

卸载会停止 Zero3S，恢复原厂界面并移除自启动服务和运行时。保留设置、插件、凭据和备份。 卸载成功后可执行 `reboot` 验证原厂启动。

```sh
(
G=snailll2/zero3-firmware
CA=/data/zero3s/runtime/share/zero3/cacert.pem
[ ! -s "$CA" ] || export CURL_CA_BUNDLE="$CA"
D=$(mktemp -d /tmp/z3.XXXXXX) || exit 1
trap 'rm -rf "$D"' EXIT
for S in "raw.githubusercontent.com/$G/3.0" "ghfast.top/https://raw.githubusercontent.com/$G/3.0" "gh-proxy.org/https://raw.githubusercontent.com/$G/3.0" "cdn.jsdelivr.net/gh/$G@3.0"; do
    if curl -fsSL --connect-timeout 5 --max-time 30 "https://$S/devices/zero3s/uninstall.sh" -o "$D/uninstall.sh" &&
       [ -s "$D/uninstall.sh" ] && sh -n "$D/uninstall.sh"; then
        sh "$D/uninstall.sh"
        exit $?
    fi
done
echo '下载失败，请检查网络和 CA 证书。'
exit 1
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
