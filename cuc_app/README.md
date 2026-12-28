# 传页 CUC-Page · Flutter 客户端

[下载](../README.md#安装) · [交互与快捷键](../docs/交互说明.md) · [架构与扩展](../docs/架构.md)

## 登录与同步

首次打开可使用离线演示，也可以在学校页面完成认证。Windows 提供微信扫码和统一认证，Android 使用统一认证。登录后会逐项更新课表、考试、学业进度、畅课待办与本学期课程。桌面左下角「设置」和手机右上角账号按钮都可以进入同步面板。

已有记录时先恢复加密缓存。启动或回到前台会根据各项的时间和上次结果决定是否访问学校。同步面板每行右侧按钮只读该项，分站按钮可单独重试教务或畅课。「全部同步」和 F5 只更新面板中的五项。详见[刷新策略](../docs/架构.md#刷新策略)。

「学业」的公告和学习进度、「校园」的教室、实验室和校园卡查询共用按需读取流程。只有打开对应页面才会发起查询，结果不写入校园快照。成绩查询与场馆预约交给系统浏览器。新功能可先按[校园二级服务的接入步骤](../docs/架构.md#添加校园二级服务)提供经过核对的学校入口，后续再增加查询页面和数据模型。

Windows 的 DPAPI、Android 的 Keystore 保护本机记录。两个端分别维护登录，业务缓存、临时会话、显示偏好分开保存。会话副本按站点独立过期，学校可能更早要求重新认证。旧版 Android WebView 缺少 `GET_COOKIE_INFO` 时仅使用 WebView 自身的登录状态。退出或确认重新认证会清除本机校园数据，保留主题、动效、任务筛选、日／周课表和学业筛选等显示偏好。[会话说明](../docs/接口说明.md#13-跨进程保持登录)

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
# 发布构建使用本机已配置的发布密钥。个人构建见下方 -Local 说明。
pwsh -NoProfile -File tool/build-android-offline.ps1 -Destination build/packages
pwsh -NoProfile -File tool/release_checksums.ps1 -Destination build/packages
```

- Windows 打包脚本会解压并逐文件核验 ZIP。Setup 由同一 ZIP 生成，默认装到 `%LOCALAPPDATA%\Programs\CUC-Page`。卸载清单来自此压缩包，只删除列出的文件和空目录。[WebView2 SDK](windows/third_party/README.md) · [安装脚本](windows/installer/setup.nsi)
- Android 离线打包需要 Android SDK 36、Build Tools 36.0.0、Android Studio 的 JBR 与 Kotlin、本机 Gradle 缓存和[项目内 AndroidX WebKit](android/app/libs/README.md)。按需要传入 `-Sdk`、`-Studio`、`-Cache`。脚本签名、校验并输出通用和 ARM64 两种 APK。
- 同一工作目录一次运行一个 Android 构建。打包结束后自动清理 `build/offline-android/work/`，会话测试复用 `build/offline-android/libs/`，`-SmokeTest` 只保留最新的 `build/offline-android/smoke.apk`。若进程被强制终止，确认没有构建在运行后再清理残留的 `work/`。
- 如需验证桌面包可执行 `.\build\packages\Windows\CUC-Page.exe --demo`。不要在同一构建目录同时运行 Windows 会话测试、截图和正式打包脚本。

## Android 签名与备份

从 v0.8.0 起，发布包的应用 ID 为 `io.github.fishergogo.cucpage`。正式构建核对下列证书 SHA-256 指纹，缺失或不匹配时停止。ARM64 和通用 APK 都使用此证书。发布后续版本时保留该应用 ID 与证书，并递增 `pubspec.yaml` 中的构建号。

```text
26B17E6E44EDF40CE95F4E8032BAADB0FB4A54A902C8F9807FFB8F0D777FE499
```

使用 Windows PowerShell 7 或更新版本，在 `cuc_app` 目录执行。若 Android Studio 未装在默认位置，可以设置 `ANDROID_STUDIO_HOME` 或给命令加上 `-Studio` 和安装目录。

**个人构建**　首次运行第一条命令建立个人密钥。之后只需执行第二条。个人包名以 `.local` 结尾，可以与发布版共存。`-SmokeTest` 也使用个人密钥。

```powershell
pwsh -NoProfile -File tool/sign-android.ps1 -Action Initialize -Local
pwsh -NoProfile -File tool/build-android-offline.ps1 -Local -Destination build/local
```

**发布者备份**　密钥和由 Windows DPAPI 保护的随机口令保存在当前用户的 `%LOCALAPPDATA%\CUC-Page\Signing\io.github.fishergogo.cucpage`。日常打包自动读取。仅复制此目录无法保证换机后可用。请在重装系统、删除账户或换电脑前导出加密备份。

```powershell
# 原电脑。在本机提示中输入并确认独立的备份口令，文件名须尚未使用。
$backup = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'CUC-Page-release.p12'
pwsh -NoProfile -File tool/sign-android.ps1 -Action Export -Backup $backup
```

备份口令至少 16 位，使用英文字母、数字和符号，避免空格。请用密码管理器保存口令，将加密的 `.p12` 文件另存到安全位置。不要提交密钥、口令或备份文件，也不要把它们作为 Release 附件。

```powershell
# 新电脑。先把备份复制到下面指定的位置，然后按提示输入同一备份口令。
$backup = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'CUC-Page-release.p12'
pwsh -NoProfile -File tool/sign-android.ps1 -Action Restore -Backup $backup
pwsh -NoProfile -File tool/sign-android.ps1 -Action Check
```

恢复会核对证书，并在新机上生成由当前账户保护的新随机口令。工具拒绝覆盖已有密钥。为个人构建备份或恢复时，在命令末尾追加 `-Local`。
