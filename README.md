# Zero3 3.0 发布仓（3.0 分支）

本仓库 `3.0` 分支是 Zero3 3.0 固件的公开发布通道，保存当前 3.0 版本的安装包、
离线升级包、一键安装脚本、版本清单与使用文档。`main` 分支继续保留 2.0 发布内容，
两者互不影响。

- 最新版本：见本分支 `version.json` / `release/version.json` 与 Releases 页面。
- Release 标签：`v3.0.<patch>-<YYYYMMDD>`，清单版本：`3.0.<patch>+<YYYYMMDD>`。
- 支持平台：Zero3 / Zero3S（NX5 1024×600）、Z6、Moore 4c、Android 720。
- 插件开发 SDK：见 `snailll2/zero3-plugins` 的 `sdk/latest.json` 与 Releases（`sdk-v*`）。

## 快速入口

```sh
# NX5 / Zero3 设备上执行（--check 仅校验）
sh installer.sh
```

其他平台的安装/升级步骤、离线升级包用法和回退说明见 [USAGE.md](USAGE.md)。

## 本分支文件

| 路径 | 说明 |
| --- | --- |
| `installer.sh` / `bootstrap.sh` | NX5 / Zero3 一键安装脚本（下载当前 `install.sh` 与 payload，校验 SHA256 后安装） |
| `install.sh` | 当前版本 NX5 命令行安装器（已内嵌 payload SHA256） |
| `release/nx5gui_latest.tar.gz` | 当前版本 NX5 完整 payload（安装器与在线升级使用） |
| `version.json` / `release/version.json` | 当前版本清单（含 `version/release_date/file/size/md5/sig/notes` 及各平台资产信息） |
| `installer-z6.sh` / `z6-update.sh` | Z6 主机侧一键升级脚本与设备侧刷写脚本 |
| `installer-moore4c.sh` / `install-inactive.sh` | Moore 4c 设备侧一键下载安装脚本（不改启动链） |
| `installer-android720.sh` | Android 720 APK 下载与 `adb install` 脚本 |
| `install-zero3-release.sh` | Zero3S 运行时包安装/回滚工具 |

所有 Release 资产（安装 ZIP、`.signed.tar.gz` 离线升级包、各平台镜像/APK、插件包与
`SHA256SUMS`）统一发布在对应 `v3.0.*` Release 页面。
