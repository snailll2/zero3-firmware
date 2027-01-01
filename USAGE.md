# Zero3 3.0 安装与升级

本仓库 `3.0` 分支按设备平台分为 `devices/<platform>/` 目录，每个目录包含对应设备的脚本和固件。
Zero3 和 Zero3S 一键安装读取各自的 `release/latest.txt`。根目录 `version.json` 汇总各平台入口。

## Zero3 / NX5（`devices/zero3/`）

### 新机 / 重新部署（Telnet 一键安装）

在电脑终端运行 `telnet <面板IP>`，使用该设备的管理员账户登录。部分原厂设备为
`root` / `123456`，以实际设备设置为准；这类设备通常没有 SSH，不要将下面的设备命令
直接粘贴到电脑终端执行。

登录面板后，只需粘贴执行以下整段命令：自动从 `3.0` 分支下载当前版本的安装器，
校验后下载签名升级包并安装，重启即进入 Zero3。适用于全新原厂机器与已装 Zero3
设备的重装/升级：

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

### 一键安装（设备联网）

在设备 telnet/串口 shell 进入或拉取 `devices/zero3/` 后执行：

```sh
sh devices/zero3/installer.sh --check   # 只下载并校验，不安装
sh devices/zero3/installer.sh           # 下载、校验、安装并重启
```

可通过 `Z3_GITHUB_PROXY`（单个）或 `Z3_GITHUB_PROXIES`（空格分隔多个，按顺序优先）
指定 GitHub 反代；默认依次尝试 ghfast.top、gh-proxy.org、jsDelivr、raw GitHub。
默认暂存目录为 `/data/zero3/staging/installer`。

### 离线安装

也可直接复制 devices/zero3/install.sh、release/latest.txt 和清单指定的签名包，保留 release/ 子目录后执行下列命令。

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

3.0 固件从 `3.0` 分支 `devices/zero3/release/version.json` 与它 `file` 字段指向的
签名升级包（`devices/zero3/release/z3-zero3-<ver>.signed.tar.gz`）检查并下载升级；
2.0 设备继续使用 `main` 分支通道。

### 卸载 Zero3 并恢复原厂启动

仅适用于 NX5。先备份配置、授权、凭据和插件。下载 [3.0 分支最新卸载脚本](devices/zero3/uninstall.sh)
到设备的 `/tmp/uninstall.sh`。旧安装 ZIP 内的脚本可能恢复 2.0，请勿混用。

```sh
sh /tmp/uninstall.sh --check
sh /tmp/uninstall.sh --reboot
```

脚本移走 `/data/productionTest`、`/data/bin/start_app.sh` 和 `/data/bin/data_app.sh`，
将启动文件保存在 `/data/zero3-uninstall.*`，再删除 `/data/zero3`。重启后由原厂系统接管。
卸载不会刷写系统分区或清空原厂数据。缺少安装备份时停止操作。要回退到升级前的版本，请使用升级备份中的 `rollback.sh`。

## Zero3S（`devices/zero3s/`）

请按 [Tina 安装说明](devices/zero3s/README.md) 校验证书和安装脚本。整机包包含运行时、插件、默认配置及 procd 服务，适合首次安装或修复尚未启用自启动服务的设备。

## Z6（`devices/z6/`）

主机侧（设备无 HTTPS 客户端，下载在电脑完成；需 `adb` 连接设备）。把分支上两个
脚本下载到同一目录后执行：

```sh
curl -fkLO "https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/z6/installer-z6.sh"
curl -fkLO "https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/z6/z6-update.sh"
sh installer-z6.sh --check
sh installer-z6.sh --latest
```

脚本优先从 3.0 分支 `devices/z6/release/` 获取 `z3-z6-mtd4-<ver>.img` 及
`.img.sha256`（失败回退 `v3.0.*` Release 资产），推送到设备后由 `z6-update.sh`
校验、备份并刷写 mtd4；失败自动回滚。离线可用
`sh installer-z6.sh --image z3-z6-mtd4-<ver>.img`。

## Moore 4c（`devices/moore4c/`）

### 新机 / 重新部署（Telnet 一键安装）

在电脑终端 `telnet <面板IP>` 登录后粘贴执行（下载并校验 release 包，安装为
inactive 副本，不触碰原启动链；激活按既有流程手动进行）：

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

### 命令行

```sh
sh devices/moore4c/installer-moore4c.sh --check
sh devices/moore4c/installer-moore4c.sh
```

脚本下载 `z3-moore4c-<ver>.tar.gz` 并调用 `install-inactive.sh` 校验收包、进行
只读回环验证并安装到 `/data/zero3-moore4c/releases/`，不切换启动链；激活仍按既有流程。

## Android 720（`devices/android720/`）

主机侧（需 `curl` 与 `adb` 连接设备）：

```sh
curl -fkLO "https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/android720/installer-android720.sh"
sh installer-android720.sh --check
sh installer-android720.sh
```

脚本读取分支 `devices/android720/version.json`（可加 `Z3_GITHUB_PROXIES` 反代），
下载 `z3-android720-<ver>.apk` 并 `adb install -r`。

## 版本清单

Zero3S 整机清单位于 `devices/zero3s/release/version.json`，目录根清单仅供旧运行时使用。

- 根 `version.json`：`version`、`release_date`、`release_tag`、`notes`、`devices`
  （各设备目录及其 `version.json` 路径）与 `sdk` 索引地址。
- `devices/zero3/release/version.json`：2.0/3.0 设备内 OTA 固定读取此路径；保留
  `version/release_date/file/size/md5/sig/notes`（`file` 为裸文件名），并附
  `install`/`offline` 资产信息。
- `devices/<platform>/version.json`（z6 / moore4c / android720）：对应设备的
  一键在线安装脚本读取此路径，含更新包文件名、大小、SHA256、下载 URL 与配套脚本名。

## 一键在线安装脚本（各设备）

| 设备 | 脚本（`devices/<platform>/`） | 运行位置 |
| --- | --- | --- |
| Zero3 / NX5 | `installer.sh` | 设备上（telnet/串口 shell） |
| Zero3S | `installer-zero3s.sh` | 设备上 |
| Z6 | `installer-z6.sh` | 主机（adb 连接设备） |
| Moore 4c | `installer-moore4c.sh` | 设备上 |
| Android 720 | `installer-android720.sh` | 主机（adb） |

均支持 `--check`；更新包默认从 `3.0` 分支 `devices/<platform>/release/` 读取，失败回退
GitHub Release 资产。

## 回退与安全

- 升级前导出配置并保留上一版安装包；保持供电稳定。
- NX5 卸载后进入原厂系统。回退到上一版本用 `/data/zero3-backup.实际编号/rollback.sh`，临时回原厂界面用系统设置「立即切换」。
- Zero3S 的 `install-zero3-release.sh --rollback [--backup PATH]` 可回退运行时镜像。
- Z6 设备侧刷写失败自动回滚原 `/res` 镜像；Moore 4c 安装不触碰原启动器。
