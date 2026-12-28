# Z6

- `installer-z6.sh`：主机侧一键升级脚本（通过 adb 推送并刷写 mtd4）
- `z6-update.sh`：设备侧镜像校验、备份与回滚脚本
- `version.json`：当前版本 mtd4 镜像/校验信息与下载地址

```sh
sh installer-z6.sh --check
sh installer-z6.sh --latest
# 离线：sh installer-z6.sh --image zero3-z6-mtd4-<ver>.img
```

镜像产物为 Release 中的 `zero3-z6-mtd4-<ver>.img` 与其 `.sha256`。
