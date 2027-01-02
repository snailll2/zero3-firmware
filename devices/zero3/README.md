# Zero3 / NX5（1024×600）

适用于 NX5 / Linkdora 4.4.1(12)。建议 /data 至少保留 60 MB 可用空间。 在电脑上执行 `telnet <面板IP>`，用管理员账号登录。以下命令均在面板终端执行。

## 一键安装

复制整段命令执行。安装成功后自动重启。仅预检时，在执行脚本的那一行末尾加 `--check`。

无需手动传证书。以下命令使用 `-k`，下载脚本时不验证服务器身份。请确认网络和代理可信后再执行。安装脚本内置 CA，下载固件时验证 HTTPS。

```sh
(
G=snailll2/zero3-firmware
for S in "ghfast.top/https://raw.githubusercontent.com/$G/3.0" "gh-proxy.org/https://raw.githubusercontent.com/$G/3.0" "cdn.jsdelivr.net/gh/$G@3.0" "raw.githubusercontent.com/$G/3.0"; do
    echo "正在尝试下载源：https://$S"
    if curl -fkL --connect-timeout 5 --max-time 30 "https://$S/devices/zero3/installer.sh" -o /tmp/installer.sh && [ -s /tmp/installer.sh ] && sh -n /tmp/installer.sh; then
        echo '下载成功，开始执行安装脚本。'
        sh /tmp/installer.sh
        exit $?
    fi
    echo '当前源下载或校验失败，自动切换下一个下载源……'
done
echo '所有下载源均失败，请检查网络或使用离线安装。'
exit 1
)
```

重启联网后访问 `http://面板IP:8080/`。升级保留已有插件和设置。

## 一键卸载

**请先备份。卸载会删除 /data/zero3 下的设置、插件、凭据和授权，恢复原厂启动。** 卸载成功后可执行 `reboot` 验证原厂启动。

```sh
(
G=snailll2/zero3-firmware
CA=/data/zero3/runtime/share/zero3/cacert.pem
[ ! -s "$CA" ] || export CURL_CA_BUNDLE="$CA"
D=$(mktemp -d /tmp/z3.XXXXXX) || exit 1
trap 'rm -rf "$D"' EXIT
for S in "raw.githubusercontent.com/$G/3.0" "ghfast.top/https://raw.githubusercontent.com/$G/3.0" "gh-proxy.org/https://raw.githubusercontent.com/$G/3.0" "cdn.jsdelivr.net/gh/$G@3.0"; do
    if curl -fsSL --connect-timeout 5 --max-time 30 "https://$S/devices/zero3/uninstall.sh" -o "$D/uninstall.sh" &&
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

首次安装、离线安装和 OTA 共用 [z3-zero3.signed.tar.gz](release/z3-zero3.signed.tar.gz)。Web 升级直接上传该文件。版本和校验信息见 [version.json](release/version.json)。
