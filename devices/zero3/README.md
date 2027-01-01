# Zero3 / NX5（1024×600）

本目录保存 Zero3 主平台（NX5 / Linkdora 4.4.1(12)）的 3.0 发布材料：

- `installer.sh`：设备端一键在线安装脚本（支持 `--check`、GitHub 代理）
- `install.sh`：离线安装入口。将 release/latest.txt 和清单指定的签名包保存在脚本同级的 release/ 子目录中
- `uninstall.sh`：卸载 Zero3，移除 `/data/zero3`，重启后进入原厂系统。请先备份配置、插件和授权，使用本目录最新脚本，避免使用旧安装 ZIP 内的卸载脚本。
- `release/z3-zero3-<ver>.signed.tar.gz`：当前版本签名升级包（信封：payload + 签名）
- `release/version.json`：当前版本清单（设备内 OTA 固定读取此路径；`version/release_date/file/size/md5/sig/notes` 与安装/离线包信息）

## 新机 / 重新部署（Telnet 一键安装）

在电脑终端运行 `telnet <面板IP>`，使用该设备的管理员账户登录。部分原厂设备为
`root` / `123456`，以实际设备设置为准；这类设备通常没有 SSH，不要将下面的设备命令
直接粘贴到电脑终端执行。

登录面板后，只需粘贴执行以下整段命令：下载源自动切换，下载安装器与签名升级包，
校验后安装并重启进入 Zero3。适用于全新原厂机器与已装 Zero3 设备的重装/升级
（原设置、插件与布局保留；安装失败自动回滚本次改动）。需要 `/data` 约 60 MB 空闲。

```sh
(
G=snailll2/zero3-firmware
for S in "ghfast.top/https://raw.githubusercontent.com/$G/3.0" "gh-proxy.org/https://raw.githubusercontent.com/$G/3.0" "cdn.jsdelivr.net/gh/$G@3.0" "raw.githubusercontent.com/$G/3.0"; do
    echo "正在尝试下载源：https://$S"
    if curl -fkL --connect-timeout 5 --max-time 30 "https://$S/devices/zero3/installer.sh" -o /tmp/installer.sh && [ -s /tmp/installer.sh ] && sh -n /tmp/installer.sh; then
        echo '下载成功，开始执行安装脚本。'
        sh /tmp/installer.sh || { echo '安装失败，可重试或改用离线安装。'; exit 1; }
        exit 0
    fi
    echo '当前源下载或校验失败，自动切换下一个下载源……'
done
echo '所有下载源均失败，请检查网络或使用离线安装。'
exit 1
)
```

- 只想校验不安装：把 `sh /tmp/installer.sh` 换成 `sh /tmp/installer.sh --check`。
- `Z3_GITHUB_PROXY` / `Z3_GITHUB_PROXIES` 可追加自定义反代（installer.sh 下载阶段
  同样按上述源顺序自动回退）。

## 命令行（本目录）

```sh
sh installer.sh --check
sh installer.sh
```

安装 ZIP 与签名离线升级包见对应 Release 资产（`z3-zero3-<ver>-install.zip` /
`z3-zero3-<ver>.signed.tar.gz`），也可直接取本目录 `release/` 下的更新包。卸载见
上方 `uninstall.sh`。详细步骤见仓库根 [USAGE.md](../../USAGE.md)。
