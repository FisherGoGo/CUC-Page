# 传页 CUC-Page · Flutter 客户端

[下载](../README.md#安装) · [交互与快捷键](../docs/交互说明.md) · [架构与扩展](../docs/架构.md)

## 登录与同步

首次打开可使用离线演示，也可以在学校页面完成认证。Windows 提供微信扫码和统一认证，Android 使用统一认证。登录后会逐项更新课表、考试、学业进度、畅课待办与本学期课程。桌面左下角「设置」和手机右上角账号按钮都可以进入同步面板。

已有记录时先恢复加密缓存。启动或回到前台会根据各项的时间和上次结果决定是否访问学校。同步面板每行右侧按钮只读该项，分站按钮可单独重试教务或畅课。「全部同步」和 F5 会请求全部项目。详见[刷新策略](../docs/架构.md#刷新策略)。

Windows 的 DPAPI、Android 的 Keystore 保护本机记录。两个端分别维护登录，业务缓存、临时会话、外观偏好分开保存。会话副本按站点独立过期，学校可能更早要求重新认证。旧版 Android WebView 缺少 `GET_COOKIE_INFO` 时仅使用 WebView 自身的登录状态。退出或确认重新认证会清除本机校园数据，外观偏好保留。[会话说明](../docs/接口说明.md#13-跨进程保持登录)

## 开发和验证

在本目录运行。已验证的工具版本为 Flutter 3.50.1、Dart 3.14.0、Node.js 22.20 和 PowerShell 7。桌面构建需要安装 Visual Studio 的 C++ 桌面开发工具。

```powershell
flutter pub get --enforce-lockfile
pwsh -NoProfile -File tool/verify.ps1
flutter run -d windows
```

- 依赖已缓存时可以使用 `flutter pub get --offline`。检查脚本会核对生成文件、运行 Node 离线测试、检查 Dart 格式及静态分析，再运行 Flutter 测试。
- 在 Windows 上运行 `pwsh -NoProfile -File tool/verify.ps1 -Preview` 会额外生成 `build/design-preview/`。预览使用模拟数据和 Windows 字体。
- 修改[站点清单](tool/campus_sites.mjs)、[读取器](../readers/)或其包装脚本后，运行 `node tool/bundle_readers.mjs`。生成文件可通过 `node tool/bundle_readers.mjs --check` 检查。
- [Windows 会话测试](windows/test/run_session_smoke.ps1)与 [Android 会话测试](android/test/README.md)仅使用隔离环境和合成记录。真实账号回放工具由开发者单独执行，不进入常规测试和 CI。
- 图标素材位于 [windows/runner/resources](windows/runner/resources/)。仅重新生成图标时需要 Node 依赖 `sharp` 和 [compile_icon.cjs](tool/compile_icon.cjs)。

## 打包

在本目录执行。以下命令使用同一个输出目录，先生成 Windows ZIP，再用 NSIS 3 编译安装包。请把 `makensis.exe` 加入 PATH，或通过 `-Compiler` 提供绝对路径。

```powershell
pwsh -NoProfile -File tool/windows_package.ps1 -Destination build/packages
pwsh -NoProfile -File tool/windows_setup.ps1 -Destination build/packages
# 在当前 PowerShell 会话中输入 Android 签名口令
$env:CUC_ANDROID_STORE_PASSWORD = Read-Host -MaskInput 'Android 签名口令'
try {
    pwsh -NoProfile -File tool/build-android-offline.ps1 -Destination build/packages
} finally {
    Remove-Item Env:CUC_ANDROID_STORE_PASSWORD -ErrorAction SilentlyContinue
}
pwsh -NoProfile -File tool/release_checksums.ps1 -Destination build/packages
```

- Windows 打包脚本会解压并逐文件核验 ZIP。Setup 由同一 ZIP 生成，默认装到 `%LOCALAPPDATA%\Programs\CUC-Page`。卸载清单来自此压缩包，只删除列出的文件和空目录。[WebView2 SDK](windows/third_party/README.md) · [安装脚本](windows/installer/setup.nsi)
- Android 离线打包需要 Android SDK 36、Build Tools 36.0.0、Android Studio 的 JBR 与 Kotlin、本机 Gradle 缓存和[项目内 AndroidX WebKit](android/app/libs/README.md)。按需要传入 `-Sdk`、`-Studio`、`-Cache`。脚本签名、校验并输出通用和 ARM64 两种 APK。
- 首次在新环境构建 Android 会创建本机预览密钥，请选用独立口令并妥善备份。打包时通过环境变量 `CUC_ANDROID_STORE_PASSWORD` 传入口令。不同密钥签出的包无法互相覆盖。保管好 `android/cuc-local-preview.keystore`，不要提交到 Git。已分发版本继续使用原签名。
- 如需验证桌面包可执行 `.\build\packages\Windows\CUC-Page.exe --demo`。不要在同一构建目录同时运行 Windows 会话测试、截图和正式打包脚本。
