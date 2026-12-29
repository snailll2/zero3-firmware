# Z6

本目录保存 Z6（ARMv5TE musl）平台的 3.0 发布材料：

- `installer-z6.sh`：主机侧一键升级脚本（通过 adb 推送并刷写 mtd4）
- `z6-update.sh`：设备侧镜像校验、备份与回滚脚本
- `version.json`：当前版本 mtd4 镜像/校验信息与下载地址
- `release/`：mtd4 镜像 `z3-z6-mtd4-<ver>.img` 与其 `.sha256`

## 一键升级（主机侧）

Z6 设备没有 HTTPS 客户端：下载在电脑完成（gh 或 curl，可加 GH_TOKEN），adb 只推送
已校验的字节。把 `installer-z6.sh` 与 `z6-update.sh` 下载到同一目录后执行（需 `adb`）：

```sh
curl -fkLO "https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/z6/installer-z6.sh"
curl -fkLO "https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/z6/z6-update.sh"
sh installer-z6.sh --check
sh installer-z6.sh --latest
# 离线：sh installer-z6.sh --image z3-z6-mtd4-<ver>.img
```

镜像优先取 3.0 分支本目录 `release/`（失败回退 Release 资产）。刷写由设备侧
`z6-update.sh` 校验、备份并刷写 mtd4，失败自动回滚。
