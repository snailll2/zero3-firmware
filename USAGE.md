# Zero3 3.0 安装与升级

## NX5 / Zero3（1024×600）

### 一键安装（设备联网）

在设备 telnet/串口 shell 执行：

```sh
sh installer.sh --check   # 只下载并校验，不安装
sh installer.sh           # 下载、校验、安装并重启
```

可通过 `Z3_GITHUB_PROXY`（单个）或 `Z3_GITHUB_PROXIES`（空格分隔多个，按顺序优先）
指定 GitHub 反代；默认依次尝试 ghfast.top、gh-proxy.org、jsDelivr、raw GitHub。

### 离线安装 ZIP

下载 Release 中的 `Zero3-NX5-<ver>-install.zip`，解压后传至设备可执行读取的目录：

```sh
sh install.sh --check
sh install.sh
sync
reboot
```

安装器保留现有 `/data/zero3` 设置、插件与用户配置，备份位于 `/data/zero3-backup.*`；
必要时执行备份目录内的 `rollback.sh` 后重启即可回退。

### Web 离线升级包

将 Release 中的 `Zero3-NX5-<ver>.signed.tar.gz` 原文件上传到 Web「备份与升级 → 离线升级」，
设备校验签名、型号与空间后安装并重启。不要解压或改名为 ZIP。

### 在线升级

3.0 固件从本仓库 `3.0` 分支的 `release/version.json` 与 `release/nx5gui_latest.tar.gz`
检查并下载升级。2.0 设备继续使用 `main` 分支通道。

## Z6

在主机（已连接设备 adb）执行一键升级：

```sh
sh installer-z6.sh --check
sh installer-z6.sh --latest
```

脚本从 `snailll2/zero3-firmware` 的 `v3.0.*` Release 获取 `zero3-z6-mtd4-<ver>.img`
及 `.img.sha256`，推送到设备后由 `z6-update.sh` 校验、备份并刷写 mtd4；失败自动回滚。
离线可用 `sh installer-z6.sh --image zero3-z6-mtd4-<ver>.img`。

## Moore 4c

在设备上执行：

```sh
sh installer-moore4c.sh --check
sh installer-moore4c.sh
```

脚本下载 `zero3-moore4c-<ver>.tar.gz` 并调用 `install-inactive.sh` 校验收包、进行只读
回环验证并安装到 `/data/zero3-moore4c/releases/`，不切换启动链；激活仍按既有流程。

## Android 720

主机执行：

```sh
sh installer-android720.sh --check
sh installer-android720.sh
```

下载 `zero3-android720-<ver>.apk` 并 `adb install -r`。

## Zero3S

下载 `zero3-zero3s-<ver>.tar.gz`，使用 `install-zero3-release.sh --image ... --base /data/zero3s`
（与现有运行时升级流程一致）。Zero3S 真机到位前产物按候选镜像发布。

## 版本清单字段

`version.json` 保留 `version`、`release_date`、`file`、`size`、`md5`、`sig`、`notes`
（供 2.0/3.0 在线升级验签），并附带：

- `release_tag`：对应 GitHub Release 标签；
- `install` / `offline`：NX5 安装 ZIP 与签名离线包的文件名、大小、SHA256；
- `platforms.<platform>`：zero3 / zero3s / z6 / moore4c / android720 的文件名与校验信息；
- `sdk`：插件开发 SDK 索引地址（`snailll2/zero3-plugins/sdk/latest.json`）。

## 回退与安全

- 升级前导出配置并保留上一版安装包；保持供电稳定。
- NX5 安装器在失败时自动执行本次备份回滚；也可手动执行
  `sh /data/zero3-backup.实际编号/rollback.sh` 后重启。
- Z6 设备侧刷写失败自动回滚原 `/res` 镜像；Moore 4c 安装不触碰原启动器。
