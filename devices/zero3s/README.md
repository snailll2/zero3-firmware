# Zero3S

- `version.json`：Zero3S 当前版本镜像与校验信息
- `installer-zero3s.sh`：设备端一键下载并安装（`--check` 只检查）
- `install-zero3-release.sh`：运行时镜像安装/回滚工具（默认 `--base /data/zero3s`）

```sh
sh installer-zero3s.sh --check
sh installer-zero3s.sh
```

镜像产物为 Release 中的 `zero3-zero3s-<ver>.tar.gz`。
