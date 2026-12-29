# Zero3 / NX5（1024×600）

本目录保存 Zero3 主平台（NX5 / Linkdora 4.4.1(12)）的 3.0 发布材料：

- `installer.sh`：设备端一键在线安装脚本（支持 `--check`、GitHub 代理）
- `install.sh`：当前版本命令行安装器（已内嵌 payload SHA256）
- `uninstall.sh`：卸载 Zero3，恢复安装前的原 2.0 启动钩子并移除 `/data/zero3`
- `release/z3-zero3-<ver>.signed.tar.gz`：当前版本签名升级包（信封：payload + 签名）
- `release/version.json`：当前版本清单（设备内 OTA 固定读取此路径；`version/release_date/file/size/md5/sig/notes` 与安装/离线包信息）

```sh
sh installer.sh --check
sh installer.sh
sh uninstall.sh --check     # 卸载：恢复原 2.0 启动钩子并移除 /data/zero3
sh uninstall.sh
```

安装 ZIP 与签名离线升级包见对应 Release 资产（`z3-zero3-<ver>-install.zip` /
`z3-zero3-<ver>.signed.tar.gz`），也可直接取本目录 `release/` 下的更新包。详细步骤见仓库根 [USAGE.md](../../USAGE.md)。
