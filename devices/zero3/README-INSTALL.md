# Zero3 NX5 3.0.5+20261229

适用范围为 NX5/Zero3 1024×600、Linkdora、原厂 4.4.1(12)，以设备 ioctrl.ko 指纹为准。
仅用于已有完整 Linux 系统的应用安装和升级。不适用于 R528、安卓或其他板型。

## 一键安装（设备联网）

使用 `snailll2/zero3-firmware` `3.0` 分支 `devices/zero3/installer.sh`（支持 `--check` 只校验不安装）：

```sh
sh devices/zero3/installer.sh
```

脚本会从 `3.0` 分支 `devices/zero3/` 下载当前安装器与匹配 payload，校验 SHA-256 后执行
`install.sh` 并重启。可通过 `Z3_GITHUB_PROXY` / `Z3_GITHUB_PROXIES` 指定前置 GitHub 代理。

## 3.0 / 2.0.66 Web 离线升级

将同版本的 .signed.tar.gz 原文件上传至「备份与升级」。不要解压或上传 ZIP。
设备验证型号、版本、签名和空间后安装并重启。缺少离线入口或存储空间不足时使用命令行包。
升级前导出旧配置并保留原版安装包。确保供电稳定，升级期间不要断电。

## 命令行安装

在可信电脑上核对 SHA256SUMS，解压安装 ZIP，将完整目录传至设备可执行读取的文件系统。
进入该目录后执行以下命令。检查通过再安装，成功后重启。

```sh
sh install.sh --check
sh install.sh
sync
reboot
```

首次安装需要有可用的局域网 IPv4 地址。启动后访问设备 8080 端口。
安装脚本保留旧 nx5/config 和现有 Zero3 设置，跳过已有插件，缺失时补齐米家、HA、FreeLayout、文件管理和 Web 终端。文件管理与终端默认不启用。
2.0 旧账号、授权和布局不会自动转换。首次启动可能需在新版授权并重新绑定实体。
本包采用 206 已验证的启动配置，未启用音频及独立米家账号守护进程。

备份位于 /data/zero3-backup.*，请记下安装时输出的准确路径。必要时在设备上执行对应的
sh /data/zero3-backup.实际编号/rollback.sh 然后重启。回退恢复被替换的文件和启动链接，不删除用户配置。

## 临时切换到原厂界面

在系统设置的「版本与设备身份」中选择「立即切换」。确认后 Zero3 结束本次会话，
释放显示和触控设备，直接启动原厂 aciga_lvgl。无需重启，不修改开机标记。
期间 Zero3 Web 离线，未启动完整的原厂后台服务。设备下次开机自动回到 Zero3。
