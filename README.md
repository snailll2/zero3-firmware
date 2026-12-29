# Zero3 3.0 发布仓（3.0 分支）

本仓库 `3.0` 分支是 Zero3 3.0 固件的公开发布通道。`main` 分支继续保留 2.0 发布内容，
两者互不影响。

## 新机 / 重新部署（每设备一键安装）

每个设备目录都有自己的 `installer*.sh` 一键在线安装脚本（均支持 `--check` 只检查
不安装），按设备分节给出可直接粘贴的整段命令。粘贴块的下载源列表负责把安装器
拉下来（4 个源自动切换、`sh -n` 校验防 HTML 错误页）；安装器内部还会再走一次
同样的多源逻辑下载签名升级包。

### 前置说明（设备侧脚本通用）

在电脑终端运行 `telnet <面板IP>`，使用该设备的管理员账户登录。部分原厂设备为
`root` / `123456`，以实际设备设置为准；这类设备通常没有 SSH，不要将下面的设备命令
直接粘贴到电脑终端执行。已装 Zero3 的设备重装/升级同样适用：原设置、插件与布局
保留，安装失败自动回滚本次改动。

### Zero3 / NX5（`devices/zero3/`，设备侧）

登录面板后粘贴执行：下载安装器与签名升级包，安装完成自动重启进入 Zero3。
需要 `/data` 约 60 MB 空闲；首次安装约 45-60 秒完成启动接管。

```sh
(
G=snailll2/zero3-firmware
for S in "ghfast.top/https://raw.githubusercontent.com/$G/3.0" "gh-proxy.org/https://raw.githubusercontent.com/$G/3.0" "cdn.jsdelivr.net/gh/$G@3.0" "raw.githubusercontent.com/$G/3.0"; do
    echo "正在尝试下载源：https://$S"
    if curl -fkL --connect-timeout 5 --max-time 30 "https://$S/devices/zero3/installer.sh" -o /tmp/installer.sh && [ -s /tmp/installer.sh ] && sh -n /tmp/installer.sh; then
        echo '下载成功，开始执行安装脚本。'
        sh /tmp/installer.sh || { echo '安装失败，可重试或改用离线安装。'; exit 1; }
        sync
        echo '安装完成，正在重启进入 Zero3……'
        reboot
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

### Zero3S（`devices/zero3s/`，设备侧）

登录面板后粘贴执行：下载并校验运行时镜像后安装，Zero3S 栈自动重启（无需 reboot）。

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

### Moore 4c（`devices/moore4c/`，设备侧）

登录面板后粘贴执行：下载并校验 release 包，安装为 inactive 副本（不触碰原启动
链；激活按既有流程手动进行）。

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

### Z6（主机侧，adb 连接设备）

在**电脑**上执行（需 `adb`；镜像下载优先走 3.0 分支 `devices/z6/release/`，失败回退
Release 资产；刷写由设备侧 `z6-update.sh` 完成并自动回滚）：

```sh
curl -fkLO "https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/z6/installer-z6.sh"
curl -fkLO "https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/z6/z6-update.sh"
sh installer-z6.sh --check
sh installer-z6.sh --latest
```

### Android 720（主机侧，adb 连接设备）

在**电脑**上执行（需 `curl` 与 `adb`）：

```sh
curl -fkLO "https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/android720/installer-android720.sh"
sh installer-android720.sh --check
sh installer-android720.sh
```

## 设备目录

`3.0` 分支按设备平台分子目录；每个目录包含该设备的安装/升级脚本、使用说明与版本清单：

| 目录 | 设备 | 主要产物 |
| --- | --- | --- |
| [`devices/zero3/`](devices/zero3/) | Zero3 / NX5 1024×600（Linkdora） | `installer.sh`、`install.sh`、`uninstall.sh`、`release/`（签名升级包 + `version.json`） |
| [`devices/zero3s/`](devices/zero3s/) | Zero3S | `installer-zero3s.sh`、`install-zero3-release.sh`、`version.json`、`release/`（固件包 + sha256） |
| [`devices/z6/`](devices/z6/) | Z6 | `installer-z6.sh`、`z6-update.sh`、`version.json`、`release/`（mtd4 镜像 + sha256） |
| [`devices/moore4c/`](devices/moore4c/) | Moore 4c | `installer-moore4c.sh`、`install-inactive.sh`、`version.json`、`release/`（固件包 + sha256） |
| [`devices/android720/`](devices/android720/) | Android 720 | `installer-android720.sh`、`version.json`、`release/`（APK + sha256） |

每个设备只有一份 `version.json`：`devices/zero3/release/version.json`（设备内 OTA 固定
读取该路径），其余设备在各自目录根下（`devices/<platform>/version.json`，一键安装脚本
读取该路径）。更新包都放在各自 `release/` 下：安装/升级脚本优先从分支 raw 读取，
GitHub Release 资产只作为下载页与回退源。插件 `.z3pkg` 不在本仓（在
`snailll2/zero3-plugins` 的 `packages/<platform>/`，由 `catalog.json` 索引）。

根目录 `version.json` 汇总当前版本信息与各设备目录/版本文件入口；详细步骤见
[USAGE.md](USAGE.md)。

## 版本与 Release

- Release 标签：`v3.0.<patch>-<YYYYMMDD>`；清单版本：`3.0.<patch>+<YYYYMMDD>`。
- Release 页面集中上传各平台二进制与安装包（GitHub Release 资产为扁平列表，按文件名前缀
  区分设备），并附 `SHA256SUMS` 与 `version.json`。
- 插件开发 SDK 见 `snailll2/zero3-plugins` 的 `sdk/latest.json`（https://raw.githubusercontent.com/snailll2/zero3-plugins/main/sdk/latest.json），
  归档在 `sdk/archives/<版本>/`。

## 快速开始

每个设备目录都有一键在线安装脚本（均支持 `--check` 只检查不安装）：

```sh
# 设备侧（NX5 / Zero3）：
sh devices/zero3/installer.sh --check
sh devices/zero3/installer.sh

# 设备侧（Zero3S）：
sh devices/zero3s/installer-zero3s.sh --check
sh devices/zero3s/installer-zero3s.sh

# 主机侧（Z6，adb）：
sh devices/z6/installer-z6.sh --check
sh devices/z6/installer-z6.sh --latest

# 设备侧（Moore 4c）：
sh devices/moore4c/installer-moore4c.sh --check
sh devices/moore4c/installer-moore4c.sh

# 主机侧（Android 720，adb）：
sh devices/android720/installer-android720.sh --check
sh devices/android720/installer-android720.sh
```

## 升级已安装设备

- **Web 页面**：浏览器打开面板 8080 端口 →「备份与升级」→ 离线升级，上传 Release 中的
  `z3-zero3-<ver>.signed.tar.gz`（NX5）或对应平台的升级包。
- **设备内在线升级**（NX5）：系统设置 → 检查更新；或重新执行 `installer.sh`。
- **插件**：Web 工作台「插件设置 → 插件商店」按设备平台自动选择 `packages/<platform>/`
  下的对应包；支持多 GitHub 代理与按设备的更新提示。

## 卸载

`devices/zero3/uninstall.sh`（也打进了安装 ZIP）：恢复安装前备份的原 2.0 启动钩子，
移除 `/data/zero3` 整树。`--check` 只检查不改动；执行后重启回到原厂系统。

## 回退与安全

- 升级前导出配置并保留上一版安装包；保持供电稳定。
- NX5 安装器失败时自动回滚本次改动；也可执行备份目录
  `/data/zero3-backup.实际编号/` 内的 `rollback.sh` 后重启恢复上一版。
- Z6 刷写失败自动回滚原镜像；Moore 4c 安装不触碰原启动器；临时回原厂界面用
  Zero3 系统设置「立即切换」。
