# Android 720

- `installer-android720.sh`：主机侧下载 APK 后执行 `adb install -r`
- `version.json`：当前版本 APK 与校验信息

```sh
sh installer-android720.sh --check
sh installer-android720.sh
```

APK 为 Release 中的 `zero3-android720-<ver>.apk`。
