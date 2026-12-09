# Samsung SysApp Allowlist

[中文](#中文) | [English](#english)

一个 Magisk 模块：在三星 One UI 上，自动给已经「系统化」的 App 加上三星的系统应用白名单，让系统化真正生效。

A Magisk module that automatically adds systemized apps to Samsung One UI's system-app allowlist, so systemizing actually works.

---

## 中文

### 为什么会有这个模块

在三星 One UI 上用 Magisk 的系统化模块（把 APK 挂载到 `/system/priv-app` 或 `/system/app`）时，常会碰到一个怪现象：文件明明挂上去了，App 却始终不是系统应用。

原因是三星的包管理器有一份**系统预装白名单**。开机扫描时，凡是 `/system` 里包名不在名单上的 APK，都会被直接跳过。logcat 里能看到：

```
Package is not in allowed list : <包名>
```

解决办法是在 `/system/etc/sysconfig/` 放一个 xml，写上：

```xml
<allowed-system-preload package="<包名>" />
```

这个机制最早是在 [chenxiaolong/MSD issue #110](https://github.com/chenxiaolong/MSD/issues/110) 里发现的。

### 它解决了什么

- 开机时自动扫描所有已启用的 Magisk 模块，找出放在 `system/app`、`system/priv-app`（以及 `product/`、`system_ext/`、`vendor/` 下同名目录）里的 APK。
- 读出每个 APK 的包名，统一生成 `/system/etc/sysconfig/config-samsung-sysapp-allowlist.xml`。
- 以后再系统化新 App，不用每次手写白名单 xml。

注意：**这个模块本身不负责系统化**，要和你的系统化模块一起用。

### 包名怎么获取

按顺序取第一个成功的：

1. 系统化模块写的 `.systemized_meta` 里的 `package=`
2. 本模块的缓存
3. 直接解析 APK 里的二进制 AndroidManifest（文件夹名不是包名也能认）
4. 文件夹名（仅当它看起来像包名）
5. 开机后用 `pm list packages -f` 匹配

另外可以手动补充：在 `/data/adb/samsung_allowlist_extra.txt` 里一行写一个包名，`#` 开头是注释。

带 `disable`、`remove`、`skip_mount` 标记的模块会被跳过，`split_*.apk` 也会忽略。

### 兼容性

| 环境 | 状态 |
| --- | --- |
| Galaxy S25 Ultra，One UI 9（Android 17），Magisk + Zygisk Next | ✅ 实测通过（配合 priv-app 系统化模块，系统化 MiPush XMSF `com.xiaomi.xmsf`） |
| One UI 8 | 白名单机制相同，理论上支持，尚未实测，欢迎在 Issues 反馈 |
| KernelSU / APatch | 未测试；需要能提供 magic mount 的元模块（如 Magic Mount Metamodule）才能挂载 `system/` |

### 安装

在 Magisk 里刷入 [Releases](../../releases) 中的 zip，重启。

当次开机就生效（Magisk 先跑模块的 post-fs-data 脚本，再挂载模块文件）。只有开机后才认出的包会在下次重启生效，日志会标 `LIST CHANGED`。

### 验证

在 Termux 里执行：

```
su -c 'cat /data/adb/samsung_sysapp_allowlist.log'
```

```
su -c 'cat /system/etc/sysconfig/config-samsung-sysapp-allowlist.xml'
```

```
su -c 'dumpsys package <包名> | grep -E "pkgFlags|codePath"'
```

`pkgFlags` 里有 `SYSTEM` 就成功了（如果 `/data` 里还有一份，会同时显示 `UPDATED_SYSTEM_APP`）。设置里这个 App 只能「停用」、不能「卸载」，也说明成功了。

### 注意事项

- **不要删 `/data/app` 里那份 App。** 系统化模块本来就会保留它，`codePath` 停在 `/data/app` 是正常的，判断成功看 `pkgFlags`。
- 不要点「卸载更新」。
- 不要用两个系统化模块同时挂载同一个 App。
- 卸载：在 Magisk 里移除模块，然后重启。

### 免责声明

刷模块有风险，可能导致无法开机。出问题可以进 Magisk 安全模式禁用所有模块。使用风险自负。

---

## English

### Why this exists

On Samsung One UI, Magisk systemizer modules (which mount an APK into `/system/priv-app` or `/system/app`) often seem to work. The files are mounted, but the app never becomes a system app.

The cause is Samsung's PackageManager **system preload allowlist**. During the boot scan, any APK under `/system` whose package isn't on the list is skipped. logcat shows:

```
Package is not in allowed list : <package>
```

The fix is an XML file in `/system/etc/sysconfig/` containing:

```xml
<allowed-system-preload package="<package>" />
```

This mechanism was first documented in [chenxiaolong/MSD issue #110](https://github.com/chenxiaolong/MSD/issues/110).

### What it does

- At boot, it scans every enabled Magisk module for APKs under `system/app` and `system/priv-app`, plus the same folders under `product/`, `system_ext/` and `vendor/`.
- It reads each APK's package name and writes one file, `/system/etc/sysconfig/config-samsung-sysapp-allowlist.xml`.
- You no longer need to hand-write an allowlist XML each time you systemize an app.

Note: **this module does not systemize apps by itself.** Use it together with your systemizer module.

### How package names are found

It uses the first method that works:

1. The `package=` line in `.systemized_meta`, if your systemizer writes one
2. This module's cache
3. Parsing the APK's binary AndroidManifest (works even when the folder name isn't the package name)
4. The folder name, only if it looks like a package name
5. After boot, a match against `pm list packages -f`

You can add packages manually in `/data/adb/samsung_allowlist_extra.txt`, one per line. Lines starting with `#` are comments.

Modules marked `disable`, `remove` or `skip_mount` are skipped, and `split_*.apk` files are ignored.

### Compatibility

| Setup | Status |
| --- | --- |
| Galaxy S25 Ultra, One UI 9 (Android 17), Magisk + Zygisk Next | ✅ Tested and working (with a priv-app systemizer, systemizing MiPush XMSF `com.xiaomi.xmsf`) |
| One UI 8 | Same allowlist mechanism, expected to work, not yet tested. Feedback welcome in Issues |
| KernelSU / APatch | Untested. Needs a metamodule that provides magic mount (e.g. Magic Mount Metamodule) to mount `system/` |

### Install

Flash the zip from [Releases](../../releases) in Magisk, then reboot.

It takes effect on the same boot, because Magisk runs module post-fs-data scripts before mounting module files. Packages that are only recognized after boot take effect on the next reboot, and the log marks this as `LIST CHANGED`.

### Verify

Run in Termux:

```
su -c 'cat /data/adb/samsung_sysapp_allowlist.log'
```

```
su -c 'cat /system/etc/sysconfig/config-samsung-sysapp-allowlist.xml'
```

```
su -c 'dumpsys package <package> | grep -E "pkgFlags|codePath"'
```

If `pkgFlags` includes `SYSTEM`, it worked. If a copy still exists in `/data`, `UPDATED_SYSTEM_APP` also shows. Another sign of success: Settings offers only "Disable" for the app, not "Uninstall".

### Notes

- **Don't delete the app's copy in `/data/app`.** Systemizer modules keep it on purpose. A `codePath` in `/data/app` is normal, so judge success by `pkgFlags`.
- Don't tap "Uninstall updates".
- Don't mount the same app from two systemizer modules.
- To uninstall, remove the module in Magisk and reboot.

### Disclaimer

Flashing modules carries risk and may cause bootloops. If something goes wrong, boot into Magisk safe mode to disable all modules. Use at your own risk.
