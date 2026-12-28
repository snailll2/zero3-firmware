# Moore 4c

- `installer-moore4c.sh`：设备端一键下载并校验 release 包后调用 `install-inactive.sh`
- `install-inactive.sh`：只读回环验证并安装到 `/data/zero3-moore4c/releases/`，不切换启动链
- `version.json`：当前版本包与校验信息

```sh
sh installer-moore4c.sh --check
sh installer-moore4c.sh
```

释放包为 Release 中的 `zero3-moore4c-<ver>.tar.gz`；激活仍按既有流程手动进行。
