# Zero3 3.0 发布仓（3.0 分支）

本仓库 `3.0` 分支是 Zero3 3.0 固件的公开发布通道。`main` 分支继续保留 2.0 发布内容，
两者互不影响。

## 新机 / 重新部署（每设备 Telnet 一键安装）

每台设备的 `devices/<platform>/README.md` 顶部都有**该设备自己的 Telnet 一键安装
粘贴块**（4 个下载源自动切换、`--check` 只校验、失败自动回滚），在设备 shell 里整段
粘贴执行即可。在电脑终端运行 `telnet <面板IP>`，使用该设备的管理员账户登录（部分
原厂设备为 `root` / `123456`，以实际设备设置为准；这类设备通常没有 SSH，不要把
设备命令粘贴到电脑终端执行）。已装 Zero3 的设备重装/升级同样适用：原设置、插件与
布局保留，安装失败自动回滚本次改动。

- Zero3 / NX5（设备侧，装完重启进 Zero3）：[devices/zero3/README.md](devices/zero3/README.md)
- Zero3S（Tina 设备端安装并启动服务）：[devices/zero3s/README.md](devices/zero3s/README.md)
- Moore 4c（设备侧，装为 inactive 副本）：[devices/moore4c/README.md](devices/moore4c/README.md)
- Z6（主机侧 adb）：[devices/z6/README.md](devices/z6/README.md)
- Android 720（主机侧 adb）：[devices/android720/README.md](devices/android720/README.md)


## 设备目录

`3.0` 分支按设备平台分子目录；每个目录包含该设备的安装/升级脚本、使用说明与版本清单：

| 目录 | 设备 | 主要产物 |
| --- | --- | --- |
| [`devices/zero3/`](devices/zero3/) | Zero3 / NX5 1024×600（Linkdora） | `installer.sh`、`install.sh`、`uninstall.sh`、`release/`（签名升级包 + `version.json`） |
| [`devices/zero3s/`](devices/zero3s/) | Zero3S | `installer-zero3s.sh`、`release/version.json`、`SHA256SUMS` |
| [`devices/z6/`](devices/z6/) | Z6 | `installer-z6.sh`、`z6-update.sh`、`version.json`、`release/`（mtd4 镜像） |
| [`devices/moore4c/`](devices/moore4c/) | Moore 4c | `installer-moore4c.sh`、`install-inactive.sh`、`version.json`、`release/`（固件包） |
| [`devices/android720/`](devices/android720/) | Android 720 | `installer-android720.sh`、`version.json`、`release/`（APK） |

## 发布固件

3.0 分支每个机型只保留一个当前固件。发布时覆盖对应文件，同步更新版本清单。历史版本可从 Git 提交或 GitHub Release 获取。

| 机型 | devices/ 下的固定路径 | 机型目录内的清单 |
| --- | --- | --- |
| Zero3 | zero3/release/z3-zero3.signed.tar.gz | release/version.json |
| Zero3S | zero3s/release/z3-zero3s.tar.gz | release/version.json |
| Z6 | z6/release/z3-z6-mtd4.img | version.json |
| Moore 4C | moore4c/release/z3-moore4c.tar.gz | version.json |
| Android720 | android720/release/z3-android720.apk | version.json |

全平台发布任务自动写入固件和清单。手工更新时，Zero3 和 Zero3S 可直接覆盖含版本信息的整机包，等待 Index firmware 成功。其余机型需同时提交对应 version.json，包含版本、日期、大小和 SHA-256。Zero3S 目录根的 version.json 仅供历史运行时 OTA 使用。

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

# Zero3S 设备端请使用 devices/zero3s/README.md 的证书校验和安装命令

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

使用 [NX5 最新卸载脚本](devices/zero3/uninstall.sh) 移除 Zero3，重启后进入原厂系统。
卸载会删除 `/data/zero3` 下的配置、插件、凭据和授权。请先备份，详见[卸载步骤](USAGE.md)。
旧安装 ZIP 内的脚本可能恢复 2.0，请使用仓库中的最新版。

## 回退与安全

- 升级前导出配置并保留上一版安装包；保持供电稳定。
- NX5 安装器失败时自动回滚本次改动；也可执行备份目录
  `/data/zero3-backup.实际编号/` 内的 `rollback.sh` 后重启恢复上一版。
- Z6 刷写失败自动回滚原镜像；Moore 4c 安装不触碰原启动器；临时回原厂界面用
  Zero3 系统设置「立即切换」。
