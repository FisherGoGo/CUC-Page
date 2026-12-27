# 传页 CUC-Page

为中国传媒大学学生制作的 Windows 和 Android 校园日程客户端。打开「今天」看课表和作业，点课间空档里的「查教室」找自习地点。手机左右滑动一次换一天，也能直接展开周课表。课表、作业、资料目录和学分进度可以离线查看。

**[下载最新版本](https://github.com/FisherGoGo/CUC-Page/releases/latest)**　·　[使用说明](docs/交互说明.md)　·　[界面预览](docs/design/README.md)　·　[版本记录](docs/版本记录.md)

![传页桌面与手机界面，使用内置示例数据](docs/design/current/Today.png)

「学业」整合课程、公告和学分进度。「校园」提供教室、实验室和校园卡查询，成绩与公共实践场馆预约通过学校页面办理。[查看校园服务预览](docs/design/current/Services.png) · [v0.8.0 更新说明](docs/版本记录.md)

## 安装

**从 Android v0.7.0 升级**　v0.8.0 启用新包名和签名。可以直接安装，两版会同时保留。打开「传页 CUC-Page」重新登录，旧版「传页」中的偏好和本机作业标记不会迁移。确认不再需要旧版后，可自行退出并卸载旧版。

| 设备 | 下载 | 使用方式 |
| --- | --- | --- |
| Windows x64 | [安装版 Setup](https://github.com/FisherGoGo/CUC-Page/releases/latest/download/CUC-Page-Setup.exe) | 为当前用户安装，开始菜单可直接启动。可选桌面快捷方式，支持从系统设置卸载 |
| Windows x64 | [便携版 ZIP](https://github.com/FisherGoGo/CUC-Page/releases/latest/download/CUC-Page-Windows.zip) | 完整解压后运行 `CUC-Page.exe`，保留 DLL 和 `data` 文件夹 |
| Android 7.0 及以上 | [ARM64 手机包](https://github.com/FisherGoGo/CUC-Page/releases/latest/download/CUC-Page-arm64.apk) | 适用于大多数 64 位 ARM 手机 |
| Android 7.0 及以上 | [通用 APK](https://github.com/FisherGoGo/CUC-Page/releases/latest/download/CUC-Page.apk) | 包含 ARM64、ARMv7 和 x86_64，适合不确定架构的设备和 x86_64 模拟器 |

Windows 登录需要 Microsoft Edge WebView2 Runtime。升级前请退出旧版。Windows 安装包未使用代码签名证书。Android 两个安装包使用同一份[发布证书](cuc_app/README.md#android-签名与备份)。请从本仓库的 Release 下载并核对 [SHA-256 校验值](https://github.com/FisherGoGo/CUC-Page/releases/latest/download/SHA256SUMS.txt)。

## 第一次使用

1. 先选「浏览离线演示」即可体验完整布局。Windows 也可用 `CUC-Page.exe --demo` 启动，演示只用内置样例。
2. 查看个人记录时，在学校页面完成认证。Windows 也支持微信扫码。登录状态和学校数据加密保存在当前设备，应用不保存账号密码。
3. 同步后先显示本机记录，启动或回到前台时按需更新。点左下角「设置」或手机右上角账号图标，可核对时间并单独刷新某项。
4. 「作业」首次显示畅课待办，切换状态、类型、本机标记筛选或排序后会记住选择。「今天」里的「当天作业」临时列出所选日期的全部截止项。勾选只改本机标记，作业仍需在畅课提交。
5. 「学业 → 我的课程」可查看下次课、考勤、计分组成和资料。也可以搜文件名或课程简称。旧缓存没有资料目录时，在「账号与同步」刷新「本学期课程」。
6. 「校园」中的查询只在打开相应功能后联网。教室显示学校系统的可约时段，实际使用情况需到现场确认。校园卡默认隐藏金额，点「查询近期流水」后才读取交易记录。预约由本人在学校页面确认。

换账号或移交电脑前，请选择「退出本机登录」。Windows 卸载程序会保留校园数据。

这是个人开发的非官方客户端。课程、考试、考勤及学分以学校系统为准。网页或访问规则发生变化时，部分数据可能暂时无法刷新。

## 参与开发

| 想了解的内容 | 入口 |
| --- | --- |
| 业务模块、数据流和扩展步骤 | [架构与维护指南](docs/架构.md) |
| 本地开发、离线检查、安装包构建 | [Flutter 客户端](cuc_app/README.md) |
| 教务、畅课和校园服务的读取与校验 | [数据接口](docs/接口说明.md) · [读取器](readers/README.md) · [新增服务](docs/架构.md#添加校园二级服务) |
| 导航、筛选、搜索和日期显示 | [交互说明](docs/交互说明.md) · [图文核对](docs/design/README.md) |

提交问题时请使用示例数据，遮住姓名、学号和个人课程信息。请勿上传登录截图、Cookie、缓存、签名文件或原始网络响应。
