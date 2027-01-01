# Zero3 S · Tina 一键安装

适用于 Tina Linux 5.4.61、1024×600、gslX680 位于 event2 的有线面板。已在实机验证安装和重启自启。适合新机或已停止且没有 Zero3 S 自启动服务的旧安装。已有服务的设备请勿重复安装。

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
echo '93ac855783482ba8f608a3867fdf2c6352be71c37be4003ab828861f71b37d33  install.sh' | sha256sum -c -
sh install.sh
)
```

看到 `Zero3 S ready` 后访问 `http://面板IP:8080/`。安装会启动服务并设置开机自启，不会自动重启系统。启动时可能短暂显示原厂界面。默认启用演示实体和监控，实体键需单独配置。

## 维护

- 终端输出的 `backup=` 指向原运行时、脚本和配置备份。保留备份直到完成重启验证。
- 查看 `/tmp/zero3s/session.log` 排查启动异常。执行 `/etc/init.d/zero3s stop` 停止服务，创建 `/data/zero3s/disabled` 禁止下次自启。
- [安装脚本](installer-zero3s.sh) 与 [Tina 整机包](release/zero3s-tina.tar.gz) 配套使用，见 [SHA256SUMS](SHA256SUMS)。旧版 version.json 和 install-zero3-release.sh 仅用于历史运行时镜像。请勿把 Tina 整机包交给旧 OTA 工具。
