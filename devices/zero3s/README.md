# Zero3S

本目录保存 Zero3S 平台的 3.0 发布材料：

- `installer-zero3s.sh`：设备端一键在线安装脚本（`--check` 只检查）
- `install-zero3-release.sh`：运行时镜像安装/回滚工具（默认 `--base /data/zero3s`，
  支持 `--rollback [--backup PATH]`）
- `version.json`：当前版本镜像与校验信息
- `release/`：运行时镜像 `z3-zero3s-<ver>.tar.gz` 与其 `.sha256`

## 新机 / 重新部署（Telnet 一键安装）

在电脑终端运行 `telnet <面板IP>` 登录后粘贴执行以下整段命令：下载源自动切换，
下载并校验运行时镜像后安装，Zero3S 栈安装后自动重启（无需 reboot）。

```sh
(
G=snailll2/zero3-firmware
P=devices/zero3s
F=installer-zero3s.sh
for S in "ghfast.top/https://raw.githubusercontent.com/$G/3.0" "gh-proxy.org/https://raw.githubusercontent.com/$G/3.0" "cdn.jsdelivr.net/gh/$G@3.0" "raw.githubusercontent.com/$G/3.0"; do
    echo "正在尝试下载源：https://$S"
    if curl -fkL --connect-timeout 5 --max-time 30 "https://$S/$P/$F" -o "/tmp/$F" && [ -s "/tmp/$F" ] && sh -n "/tmp/$F"; then
        echo '下载成功，开始执行安装脚本。'
        sh "/tmp/$F" || { echo '安装失败，可重试或改用离线安装。'; exit 1; }
        exit 0
    fi
    echo '当前源下载或校验失败，自动切换下一个下载源……'
done
echo '所有下载源均失败，请检查网络或使用离线安装。'
exit 1
)
```

- `--check` 只校验不安装。
- 升级失败可用 `install-zero3-release.sh --rollback [--backup PATH]` 回退运行时镜像。

镜像产物为本目录 `release/` 下的 `z3-zero3s-<ver>.tar.gz`（也可从 Release 资产获取）。
