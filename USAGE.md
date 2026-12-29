# Zero3 3.0 安装与升级

本仓库 `3.0` 分支按设备平台分为 `devices/<platform>/` 目录，每个目录含本设备脚本与
版本清单（`devices/zero3/` 的清单在 `release/version.json`，其余设备在目录根
`version.json`；每台设备只有一份）；根目录 `version.json` 为汇总索引。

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

3.0 固件从 `3.0` 分支 `devices/zero3/release/version.json` 与它 `file` 字段指向的
签名升级包（`devices/zero3/release/z3-zero3-<ver>.signed.tar.gz`）检查并下载升级；
2.0 设备继续使用 `main` 分支通道。

### 卸载（恢复原 2.0）

安装 ZIP 内与 `devices/zero3/` 都带 `uninstall.sh`（`--check` 只检查）：

```sh
sh uninstall.sh --check
sh uninstall.sh          # 恢复安装前备份的 2.0 启动钩子并移除 /data/zero3
reboot                   # 或 --reboot 自动重启
```

卸载依据首次安装时生成的 `/data/zero3-backup.*/`（含原 `bin/start_app.sh` 等被替换文件
和新增文件清单）：恢复原有文件、删除 Zero3 新增的文件与 `/data/zero3` 整树。若设备没有
安装备份（例如非 `install.sh` 安装的机器），脚本会报错并保持不动。

## Zero3S（`devices/zero3s/`）

### 新机 / 重新部署（Telnet 一键安装）

在电脑终端 `telnet <面板IP>` 登录后粘贴执行（下载源自动切换；安装后 Zero3S 栈
自动重启，无需 reboot）：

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

### 命令行

```sh
sh devices/zero3s/installer-zero3s.sh --check
sh devices/zero3s/installer-zero3s.sh
```

设备端下载 `z3-zero3s-<ver>.tar.gz` 并以其 `.sha256` 校验后调用
`install-zero3-release.sh --base /data/zero3s --image ...`。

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

每个设备只有一份 `version.json`（不再在设备目录根和 `release/` 各复制一份）：

- 根 `version.json`：`version`、`release_date`、`release_tag`、`notes`、`devices`
  （各设备目录及其 `version.json` 路径）与 `sdk` 索引地址。
- `devices/zero3/release/version.json`：2.0/3.0 设备内 OTA 固定读取此路径；保留
  `version/release_date/file/size/md5/sig/notes`（`file` 为裸文件名），并附
  `install`/`offline` 资产信息。
- `devices/<platform>/version.json`（zero3s / z6 / moore4c / android720）：对应设备的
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
- NX5 安装包内含 `uninstall.sh`（同 `devices/zero3/uninstall.sh`）：恢复首次安装备份里的
  原 2.0 启动钩子并删除 Zero3；回退到上一版本用 `/data/zero3-backup.实际编号/rollback.sh`
  （安装失败时自动回滚），临时回原厂界面用系统设置「立即切换」。
- Zero3S 的 `install-zero3-release.sh --rollback [--backup PATH]` 可回退运行时镜像。
- Z6 设备侧刷写失败自动回滚原 `/res` 镜像；Moore 4c 安装不触碰原启动器。
