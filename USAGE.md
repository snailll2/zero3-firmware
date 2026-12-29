# Zero3 3.0 安装与升级

本仓库 `3.0` 分支按设备平台分为 `devices/<platform>/` 目录，每个目录含本设备脚本与
`version.json`；根目录 `version.json` 为汇总索引。

## Zero3 / NX5（`devices/zero3/`）

### 一键安装（设备联网）

在设备 telnet/串口 shell 进入或拉取 `devices/zero3/` 后执行：

```sh
sh devices/zero3/installer.sh --check   # 只下载并校验，不安装
sh devices/zero3/installer.sh           # 下载、校验、安装并重启
```

可通过 `Z3_GITHUB_PROXY`（单个）或 `Z3_GITHUB_PROXIES`（空格分隔多个，按顺序优先）
指定 GitHub 反代；默认依次尝试 ghfast.top、gh-proxy.org、jsDelivr、raw GitHub。
默认暂存目录为 `/data/zero3/staging/installer`。

### 离线安装 ZIP

下载 Release 中的 `z3-zero3-<ver>-install.zip`，解压后传至设备可执行读取的目录：

```sh
sh install.sh --check
sh install.sh
sync
reboot
```

安装器保留现有 `/data/zero3` 设置、插件与用户配置，备份位于 `/data/zero3-backup.*`；
必要时执行备份目录内的 `rollback.sh` 后重启即可回退。

### Web 离线升级包

将 Release 中的 `z3-zero3-<ver>.signed.tar.gz` 原文件上传（或直接用分支 `devices/zero3/release/version.json` 指向的负载）到 Web「备份与升级 → 离线升级」，
设备校验签名、型号与空间后安装并重启。不要解压或改名为 ZIP。

### 在线升级

3.0 固件从 `3.0` 分支 `devices/zero3/release/version.json` 与
`devices/zero3/release/nx5gui_latest.tar.gz` 检查并下载升级；2.0 设备继续使用 `main` 分支通道。

## Zero3S（`devices/zero3s/`）

```sh
sh devices/zero3s/installer-zero3s.sh --check
sh devices/zero3s/installer-zero3s.sh
```

设备端下载 `z3-zero3s-<ver>.tar.gz` 并以其 `.sha256` 校验后调用
`install-zero3-release.sh --base /data/zero3s --image ...`。

## Z6（`devices/z6/`）

在主机（已连接设备 adb）执行：

```sh
sh devices/z6/installer-z6.sh --check
sh devices/z6/installer-z6.sh --latest
```

脚本从 `snailll2/zero3-firmware` 的 `v3.0.*` Release 获取 `z3-z6-mtd4-<ver>.img`
及 `.img.sha256`，推送到设备后由 `z6-update.sh` 校验、备份并刷写 mtd4；失败自动回滚。
离线可用 `sh devices/z6/installer-z6.sh --image z3-z6-mtd4-<ver>.img`。

## Moore 4c（`devices/moore4c/`）

在设备上执行：

```sh
sh devices/moore4c/installer-moore4c.sh --check
sh devices/moore4c/installer-moore4c.sh
```

脚本下载 `z3-moore4c-<ver>.tar.gz` 并调用 `install-inactive.sh` 校验收包、进行
只读回环验证并安装到 `/data/zero3-moore4c/releases/`，不切换启动链；激活仍按既有流程。

## Android 720（`devices/android720/`）

主机执行：

```sh
sh devices/android720/installer-android720.sh --check
sh devices/android720/installer-android720.sh
```

下载 `z3-android720-<ver>.apk` 并 `adb install -r`。

## 版本清单

- 根 `version.json`：`version`、`release_date`、`release_tag`、`notes`、`devices`
  （各设备目录及其 `version.json` 路径）与 `sdk` 索引地址。
- `devices/zero3/version.json` 与 `devices/zero3/release/version.json`：保留 2.0/3.0 OTA
  所需 `version/release_date/file/size/md5/sig/notes`，并附 `install`/`offline` 资产信息。
- `devices/<platform>/version.json`：各平台的 Release 资产文件名、大小、SHA256、下载 URL
  与配套脚本名。

## 回退与安全

- 升级前导出配置并保留上一版安装包；保持供电稳定。
- NX5 安装器在失败时自动执行本次备份回滚；也可手动执行
  `sh /data/zero3-backup.实际编号/rollback.sh` 后重启。
- Z6 设备侧刷写失败自动回滚原 `/res` 镜像；Moore 4c 安装不触碰原启动器。
