# Zero3 3.0 发布仓（3.0 分支）

本仓库 `3.0` 分支是 Zero3 3.0 固件的公开发布通道。`main` 分支继续保留 2.0 发布内容，
两者互不影响。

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
- 插件开发 SDK 见 `snailll2/zero3-plugins` 的 `sdk/latest.json`（https://raw.githubusercontent.com/snailll2/zero3-plugins/main/sdk/latest.json）
  与 `sdk-v*` Releases。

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
