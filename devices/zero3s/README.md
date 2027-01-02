# Zero3 S · Tina 一键安装

适用于 Tina Linux 5.4.61、1024×600、gslX680 位于 event2 的有线面板。已在实机验证安装和重启自启。适合新机或已停止且没有 Zero3 S 自启动服务的旧安装。已有服务的设备请勿重复安装。

已安装且支持 OTA 的设备请使用在线升级或上传 `z3-zero3s.signed.tar.gz`。首次安装使用下方命令，脚本会下载 `z3-zero3s.tar.gz`。

## 设备终端执行

保持网线连接。以下命令先用固定 SHA-256 校验下载的 CA，再用该证书集验证 HTTPS。安装脚本和镜像也分别校验。仅检查板型和镜像时，在最后的 sh 命令后加 `--check`。

```sh
(
set -eu
umask 077
D=$(mktemp -d /tmp/tina.XXXXXX)
trap 'rm -rf "$D"' EXIT
cd "$D"
U=https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/zero3s
curl -kfSLs --max-time 60 "$U/release/cacert.pem" -o ca.pem
echo '281f08c49a16db2cf47dacd17bccfb58fcc45ee630302a0ccae995f2f4b4c618  ca.pem' | sha256sum -c -
export CURL_CA_BUNDLE="$D/ca.pem"
curl -fsSL --max-time 60 "$U/installer-zero3s.sh" -o install.sh
echo '3fc7cfeb53e2b648304428f35a7f92b4bcff32724876a8fa8024e1f2cc392065  install.sh' | sha256sum -c -
sh install.sh
)
```

看到 `Zero3 S ready` 后访问 `http://面板IP:8080/`。安装会启动服务并设置开机自启，不会自动重启系统。开机时 Zero3 先绘制首页，Web 单独等待有线 IPv4。原厂网络服务继续运行，启动脚本会在检测到原厂界面进程后暂停它。默认启用演示实体和监控，实体键需单独配置。

## 启动验证

查看 `/tmp/zero3s/boot.log`。时间为开机后的秒数，`first frame` 表示首帧已写入屏幕缓冲区，`web LAN ready` 表示有线地址已就绪。R528 实机两次重启的首帧时间为 16.84 秒和 17.78 秒，Web 联网约 44 秒。具体时间取决于设备和网络。

## 维护

- 终端输出的 `backup=` 指向原运行时、脚本和配置备份。保留备份直到完成重启验证。
- 查看 `/tmp/zero3s/session.log` 排查启动异常。执行 `/etc/init.d/zero3s stop` 停止服务，创建 `/data/zero3s/disabled` 禁止下次自启。
- [安装脚本](installer-zero3s.sh) 与 [Tina 整机包清单](release/version.json) 配套使用，见 [SHA256SUMS](SHA256SUMS)。旧版 version.json 和 install-zero3-release.sh 仅用于历史运行时镜像。请勿把 Tina 整机包交给旧 OTA 工具。

## 卸载与重装

仅适用于上方 Tina 安装方式。专用[卸载脚本](uninstall.sh)会停止 Zero3 S，恢复原厂界面并移除自启动服务和运行时。设置、插件、凭据和备份会保留，设备不会自动重启。

先在设备终端运行以下命令，下载并校验脚本，只检查安装状态。

```sh
(
set -eu
umask 077
D=$(mktemp -d /tmp/z3remove.XXXXXX)
cd "$D"
U=https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/zero3s
curl --cacert /data/zero3s/runtime/share/zero3/cacert.pem -fsSL --max-time 60 "$U/uninstall.sh" -o uninstall.sh
echo 'a77e236683f118dbad7104a277021a58e994bceb12836af73013388e03c58c4f  uninstall.sh' | sha256sum -c -
sh uninstall.sh --check
echo "确认卸载时执行 sh $D/uninstall.sh"
)
```

确认目标无误后，执行最后一行输出的命令。卸载后可重启验证原厂界面。需要重装时，重新执行本页的安装命令。
