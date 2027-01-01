# Android 720

本目录保存 Android 720 平台的 3.0 发布材料：

- `installer-android720.sh`：主机侧脚本，下载 APK 后执行 `adb install -r`
- `version.json`：当前版本 APK 与校验信息
- `release/`：APK `z3-android720.apk`，校验值见 `version.json`

## 一键安装（主机侧）

在**电脑**上执行（需 `curl` 与已连接设备的 `adb`；`Z3_GITHUB_PROXIES` 可选反代）：

```sh
curl -fkLO "https://raw.githubusercontent.com/snailll2/zero3-firmware/3.0/devices/android720/installer-android720.sh"
sh installer-android720.sh --check
sh installer-android720.sh
```

当前 APK 位于 `release/z3-android720.apk`。
