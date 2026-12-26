# Android 会话恢复测试

仅限专用 Android 模拟器。测试 APK 使用独立包名、独立 WebView 目录和临时签名，不申请任何权限。登录页由内存中的 HTML 代替，所有 Cookie 都是合成值。不会连接学校、登录账号或触碰正式应用的数据。

在 Windows 上使用 PowerShell 7。从 `cuc_app` 目录运行，模拟器应已开机。示例使用 Android 15、WebView 124。需要 WebView 支持 `GET_COOKIE_INFO`、Android SDK 36、Build Tools 36.0.0，以及带有 Kotlin 编译器和 JBR 的 Android Studio。

```powershell
pwsh -NoProfile -File .\android\test\run.ps1 -Serial emulator-5580
```

请使用实际模拟器序列号。SDK 默认读取 `ANDROID_HOME` 或 `ANDROID_SDK_ROOT`，可用 `-Sdk` 和 `-Studio` 指定安装目录。脚本复用最近一次 `tool/build-android-offline.ps1` 构建的依赖，也可用 `-Libraries` 指向该次构建的 `libs` 目录。运行时只编译六个原生组件和测试 Activity。

| 进程 | 验证内容 |
| --- | --- |
| 1 | 按站点筛选并加密保存五条临时记录，清空 WebView 临时记录，保留其持久记录 |
| 2 | 先确定临时记录不存在，再从加密副本恢复，核对域、路径、Secure、HttpOnly、SameSite 和名称前缀，并模拟退出中断 |
| 3 | 验证中断恢复、按站点七天过期、持久记录优先，以及并发写入与退出清理 |
| 4 | 重启后确认缓存和会话都为空 |

每个阶段应打印 `PASS` 和 `DONE`，四个进程号应各不相同。最终成功提示为 `All four isolated session checks passed.`。运行结束后脚本卸载本次测试包并清理临时构建目录。测试不涉及学校服务器的会话有效期或真实登录。
