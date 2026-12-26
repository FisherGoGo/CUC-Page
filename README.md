# 传页 CUC-Page

为中国传媒大学学生制作的 Windows 和 Android 校园日程客户端。打开「今天」就能看到下一节课的时间和教室、当天截止的任务以及近期考试。课表、课程和学业进度可以离线查看。

**[下载最新版本](https://github.com/FisherGoGo/CUC-Page/releases/latest)**　·　[使用说明](docs/交互说明.md)　·　[界面预览](docs/design/README.md)　·　[版本记录](docs/版本记录.md)

![传页桌面与手机界面，使用内置示例数据](docs/design/v0.7.0/Today.png)

## 安装

| 设备 | 下载 | 使用方式 |
| --- | --- | --- |
| Windows x64 | [安装版 Setup](https://github.com/FisherGoGo/CUC-Page/releases/latest/download/CUC-Page-Setup.exe) | 为当前用户安装，开始菜单可直接启动。可选桌面快捷方式，支持从系统设置卸载 |
| Windows x64 | [便携版 ZIP](https://github.com/FisherGoGo/CUC-Page/releases/latest/download/CUC-Page-Windows.zip) | 完整解压后运行 `CUC-Page.exe`，保留 DLL 和 `data` 文件夹 |
| Android 7.0 及以上 | [ARM64 手机包](https://github.com/FisherGoGo/CUC-Page/releases/latest/download/CUC-Page-arm64.apk) | 适用于大多数 64 位 ARM 手机 |
| Android 7.0 及以上 | [通用 APK](https://github.com/FisherGoGo/CUC-Page/releases/latest/download/CUC-Page.apk) | 包含 ARM64、ARMv7 和 x86_64，适合不确定架构的设备和 x86_64 模拟器 |

Windows 登录需要 Microsoft Edge WebView2 Runtime。升级前请退出旧版。Windows 安装包未使用代码签名证书，Android 使用项目本地预览签名。请从本仓库的 Release 下载并核对 [SHA-256 校验值](https://github.com/FisherGoGo/CUC-Page/releases/latest/download/SHA256SUMS.txt)。

## 第一次使用

1. 先选「浏览离线演示」即可体验完整布局。Windows 也可用 `CUC-Page.exe --demo` 启动，演示只用内置样例。
2. 查看个人记录时，在学校页面完成认证。Windows 也支持微信扫码。登录状态和学校数据加密保存在当前设备，应用不保存账号密码。
3. 同步后先显示本机记录，启动或回到前台时按需更新。点左下角「设置」或手机右上角账号图标，可核对时间并单独刷新某项。
4. 勾选任务只改变本机标记，作业仍需在畅课提交。换账号或移交电脑前，请在「账号与同步」选择「退出本机登录」。Windows 卸载程序会保留校园数据。

这是个人开发的非官方客户端。课程、考试、考勤及学分以学校系统为准。网页或访问规则发生变化时，部分数据可能暂时无法刷新。

## 参与开发

| 想了解的内容 | 入口 |
| --- | --- |
| 业务模块、数据流和扩展步骤 | [架构与维护指南](docs/架构.md) |
| 本地开发、离线检查、安装包构建 | [Flutter 客户端](cuc_app/README.md) |
| 教务与畅课读取、校验和缓存 | [数据接口](docs/接口说明.md) · [读取器](readers/README.md) |
| 导航、筛选、搜索和日期显示 | [交互说明](docs/交互说明.md) · [图文核对](docs/design/README.md) |

提交问题时请使用示例数据，遮住姓名、学号和个人课程信息。请勿上传登录截图、Cookie、缓存、签名文件或原始网络响应。
