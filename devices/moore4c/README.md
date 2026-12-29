# Moore 4c

本目录保存 Moore 4c（ARMv7 hard-float）平台的 3.0 发布材料：

- `installer-moore4c.sh`：设备端一键在线安装脚本（`--check` 只检查）——下载并校验
  release 包后调用 `install-inactive.sh`
- `install-inactive.sh`：只读回环验证并安装到 `/data/zero3-moore4c/releases/`，
  不切换启动链
- `version.json`：当前版本包与校验信息
- `release/`：固件包 `z3-moore4c-<ver>.tar.gz` 与其 `.sha256`

## 新机 / 重新部署（Telnet 一键安装）

在电脑终端运行 `telnet <面板IP>` 登录后粘贴执行以下整段命令：下载源自动切换，
下载并校验 release 包后安装为 inactive 副本（不触碰原启动链；激活按既有流程手动
进行，无需 reboot）。

```sh
(
G=snailll2/zero3-firmware
P=devices/moore4c
F=installer-moore4c.sh
for S in "ghfast.top/https://raw.githubusercontent.com/$G/3.0" "gh-proxy.org/https://raw.githubusercontent.com/$G/3.0" "cdn.jsdelivr.net/gh/$G@3.0" "raw.githubusercontent.com/$G/3.0"; do
    echo "正在尝试下载源：https://$S"
    if curl -fkL --connect-timeout 5 --max-time 30 "https://$S/$P/$F" -o "/tmp/$F" && [ -s "/tmp/$F" ] && sh -n "/tmp/$F"; then
        echo '下载成功，开始执行安装脚本。'
        sh "/tmp/$F" || { echo '安装失败，可重试或改用离线安装。'; exit 1; }
        echo '安装完成；激活仍按既有流程手动进行。'
        exit 0
    fi
    echo '当前源下载或校验失败，自动切换下一个下载源……'
done
echo '所有下载源均失败，请检查网络或使用离线安装。'
exit 1
)
```

- `--check` 只校验不安装。

固件包为本目录 `release/` 下的 `z3-moore4c-<ver>.tar.gz`（也可从 Release 资产获取）。
