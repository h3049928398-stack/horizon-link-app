# 安卓 USB 真机开发

已在 M2104K10AC（Android 13，ARM64）完成 USB 安装与 Flutter 调试连接。实测基础/专业仪表全屏横屏、退出恢复竖屏、地图加载、地点选择和路线规划；热重载响应约 361 ms（无代码变更的重组验证）。截图保存为 `artifacts/android-*.png`。真实 FH6 UDP 收包和发布版性能仍需单独验证。

手机开启开发者选项与 USB 调试，使用支持数据传输的 USB 线连接电脑，并在手机上允许这台电脑调试。安装应用时如出现确认框，也需要在手机上允许安装。

双击项目根目录的 `启动安卓真机调试.cmd`，或运行：

```powershell
./scripts/run_android_debug.ps1
```

脚本自动选择唯一已授权的安卓设备；有多台设备时传入 `-DeviceId`。进入 Flutter 调试会话后，`r` 热重载、`R` 热重启、`q` 结束调试。修改 Kotlin、Gradle、清单或插件依赖时，通常需要重新构建安装。调试版用于功能验证，帧率评估应另用 profile 构建。

脚本按手机 ABI 构建，并把 APK 复制到开发工具目录的英文路径，再启动 Flutter 真机调试，避开 Windows Android 工具读取中文路径失败的问题。已有 APK 且源代码未变化时，可用 `./scripts/run_android_debug.ps1 -SkipBuild` 直接重试安装。小米手机若返回 `INSTALL_FAILED_USER_RESTRICTED`，需要用户在手机上允许 USB 安装并确认安装提示。

Android 工具位于本任务的开发工具目录；`android-env.ps1` 只为项目启动的命令设置 SDK、Java 和 Gradle 缓存，不更改系统 PATH 或手机开发者设置。使用从 Oracle 官方源下载并校验 SHA-256 的完整 JDK 25.0.5.0.3；IntelliJ 附带的运行环境缺少 `jlink`，无法完成 Android 的 Java 模块镜像任务。

本机启用了 `127.0.0.1:7890` 系统代理，Gradle 已在这个项目专用的缓存目录中配置同一代理。没有替换 Google、Maven Central 或 Gradle 的官方仓库，没有关闭 HTTPS 证书校验。首次依赖下载需要这个代理可用；全部依赖缓存之后，常规热重载不需要重复下载。

Java 下载器在部分官方依赖上仍有握手问题，因此增加了仅监听 `127.0.0.1:18765` 的本机下载缓存。它由 Windows .NET HTTPS 客户端通过已启用的代理读取固定官方仓库；Gradle 只读取本机缓存。`scripts/official-maven-cache.init.gradle` 只作用于本项目的 Gradle 缓存目录，入口脚本会自动检查并启动服务。没有开放给局域网，也不提供任意 URL 代理。

需要留存手机效果时运行 `scripts/capture_android_app.py --device <设备ID> --name home`。该脚本只在 Horizon Link 处于前台时截图，只保存本应用进程日志；输出位于 `artifacts/`。

SDK 网络安装器握手失败时，按用户批准的方案运行 `scripts/install_android_sdk.ps1`，使用官方清单的地址和校验值下载，再由 `install_android_packages.py --offline` 安全解压。下载与校验报告位于 `artifacts/android-sdk-installation.json`。

本项目要求 Android SDK Platform 36、Build Tools 36.0.0、NDK 28.2.13676358、Gradle 9.3.1；JNI 插件另需 Platform 35 和 CMake 3.22.1。Android APK 支持 Android 7.0 / API 24 及以上。

普通调试构建：

```powershell
cd flutter_app
../flutter.ps1 build apk --debug --no-pub --target-platform android-arm64
```

手机与运行 FH6 的电脑需要能通过局域网 UDP 通信。USB 用于安装与调试，不会自动把游戏遥测转发到手机。浏览器预览仍用于快速检查布局；手机安装版用于横竖屏、沉浸模式、触控、局域网 UDP 和性能验证。

参考：[Flutter Android 设置](https://docs.flutter.dev/platform-integration/android/setup)、[Android Platform Tools](https://developer.android.com/tools/releases/platform-tools)。


## 2026-11-02 发布准备更新

首次或政策版本更新后先进入隐私告知；同意前不初始化 UDP/周内容业务。设置 → 数据备份与恢复可通过系统文件选择器导出并读回校验，或确认后导入。切换正式签名之前必须完成独立恢复验证，不能卸载清数据绕过；细节见 [发行与迁移](ANDROID_RELEASE.md)。

原脚本仍默认 debug，新增 `./scripts/run_android_debug.ps1 -Mode profile`。Profile/Release 的 AOT 编译在当前 Windows SDK 无法读取中文路径下的 app.dill，故使用 `prepare_android_build_workspace.ps1` 在既有 SDK 目录的 `horizon-builds/` 下创建全新英文源码副本。只复制 App 的 lib/assets/android 与锁文件，排除构建缓存和密钥，使用 `pub get --offline` 并核对锁文件未改变。Kotlin 的跨 C/D 盘增量缓存问题仅在副本中通过 `kotlin.incremental=false` 解决，不改原项目或全局 Gradle 配置。构建后仍经 `horizon-artifacts/` 英文 APK 路径安装。

副本和产物只留本机，不提交、不上传、不自动清理；下一次构建创建新副本，不将副本反向覆盖原工程。公开发行字段从 `.tools/release/public-metadata.json` 读取，COS URL 从原配置读取。Profile 是性能检查模式，仍使用调试身份，**不是正式签名发行包**。默认 debug 的原流程不变。`-SkipBuild` 不应用新源码/配置，且不能与显式 WeeklyContentUrl 一起使用（包括显式空串）。


## 2026-11-10 仪表全屏界面验证

本轮重新检查 M2104K10AC 已授权且解锁，使用原脚本重新构建 debug、读取既有公开配置、英文 APK 暂存并同签名覆盖安装，无 `-SkipBuild`。五款仪表实际触摸全屏/恢复、返回先恢复工具栏/再退出竖屏、恢复图标避开转速灯通过；不注入遥测，不作为 FH6 校准或 Profile 性能证据。安装前实际 8 段记录，结束后完整存档和隐私同意文件逐字节不变。日志 `artifacts/dashboard-fullscreen-deploy-final.log`，截图/几何/存档一致性报告见交接第 68 节。全屏仅驾驶页临时状态；重新进入恢复工具栏。


2026-11-10 交互修正（以后续第 69 节为准）：全屏隐藏所有控件/消息/特效，无恢复图标和顶部占位。进入显示 Android 标准 Toast「长按屏幕两秒返回」，自动消失后纯仪表显示；任意区域持续长按两秒恢复，安卓返回键也可恢复。使用原脚本重新构建/英文暂存/同签名覆盖安装，最终 215 项 Flutter 回归和 Dart 静态分析通过，中文字体审计 956 字形。Toast 消失后的本机重绘补偿见第 69 节；不使用 SkipBuild 或卸载清数据。


## 2026-11-11 自定义仪表

按原脚本重新构建 ARM64 debug，带既有公开 COS 配置，经英文 APK 暂存同签名覆盖安装 M2104K10AC；最后源码修正亦重新构建，无 SkipBuild、卸载或清数据。最终部署日志 artifacts/custom-dashboard-deploy-complete.log，交互/数据报告 custom-dashboard-phone-result-final.json、最后重建包复验 custom-dashboard-phone-complete.json 及交接第 71 节。

实机验证新增/错误/预览/编辑、提示词复制、存档重启恢复、赛事目标选择、全屏与长按/退出方向、键盘弹起后检查及确认删除。测试文本/临时目标通过 VM 辅助，其余主要动作用 Android 实际触摸；无遥测注入，不是 FH6 或 Profile 验收。测试方案已移除，全部原设置键/记录采样相等，同意文件字节相同；新增 schema 扩展使整个存档字节不再相同。完整 244 项测试、同 SDK Dart 分析、969 字形及许可审计通过。


2026-11-11 自定义仪表弹窗样式更新：带文案操作统一 48 高/14 圆角/一致图标字号，次级描边、保存主色填充，说明折叠及错误/预览分组。相关 45 项测试、Dart 分析及字体审计通过，真机按钮等高/等宽/对齐和错误/预览已验，完整存档与同意文件字节不变；本轮未重跑历史 244 项全量。详见交接第 72 节。


2026-11-11 赛事仪表选择排布：设置名称左、当前选项和下拉入口右，与语言/主题行一致；说明移至名称长按提示。设置页/驾驶页共用，行为与存档不变。相关 43 项测试、静态分析和字体审计通过，真机左右排布/下拉已验，完整存档及同意字节不变，见交接第 73 节。


## 2026-11-11 性能对照

按原脚本分别重新构建优化前/后的 ARM64 Profile，英文源码副本、离线依赖和英文 APK 暂存后同 Android Debug 身份覆盖安装 M2104K10AC，未用 SkipBuild。最终手机留优化后的 Profile 包；完整设置/8 段记录全部采样/隐私文件字节一致。首页滑动、四栏切换、地图拖动、全屏/长按/方向和三次进程冷启动已测；251 项测试、静态分析及字体审计通过。详细样本和未验范围见 [性能记录](PERFORMANCE.md) 及交接第 76 节，不用 debug 帧耗时代替 Profile，也不将本轮短时场景当持续 FH6 验收。

## 2026-11-14 自动限转标定

按原脚本重新构建debug，经英文APK暂存同签名安装，原Profile包已替换为本次功能验证debug包。267项全量测试、Dart分析和974字形审计通过；手机合成帧验证学习/按挡提前/真实触摸重置/中英文/重启加载，随后清理合成标定，恢复等待真实UDP。原设置已有键及8段全部采样相等，同意文件字节相同。详见交接77及 artifacts/rev-limiter-phone-final-result.json；用户选择稍后自行真实游戏验证，不将本轮当作实际游戏或性能验收。

## 2026-11-20 驾驶仪表亮屏验收

覆盖安装包含交接第 86 节改动的包后，观察设备当前的熄屏时间。进入普通及全屏驾驶，在没有触摸且等待 UDP 的情况下各停留超过该时长。再退出驾驶或打开遥测记录，确认恢复自动熄屏。切后台并返回驾驶时再次检查。计时验收可在拔掉 USB 后进行，避免开发者选项的充电时保持唤醒影响结果。应用通过窗口的 `FLAG_KEEP_SCREEN_ON` 请求亮屏。[Android 屏幕常亮说明](https://developer.android.com/develop/background-work/background-tasks/awake/screen-on)

## 2026-11-24 问题反馈

独立验收时手机是正式签名的 `0.3.0+3`。使用英文源码副本构建 `0.3.2+5`，仅在副本中将包名改为 `com.horizonlink.horizon_link.feedbackqa`，标签为「Horizon Link QA」。APK 经英文路径暂存，安装目标已核对。手机返回 `INSTALL_FAILED_USER_RESTRICTED`，需要手机端允许 USB 安装。复查独立包未安装，正式包的版本和更新时间未变。见 `artifacts/problem-feedback/android-qa-build.log` 和 [反馈验收说明](PROBLEM_FEEDBACK.md)。

正式发行时已从 `0.3.0+3` 验证原备案签名，经英文路径覆盖安装 `0.3.2+5` 并冷启动。新版显示更新后的隐私告知。覆盖前后通过应用导出的 version 2 备份逐字节一致，设备有 0 段记录。问题反馈入口和空表单校验通过，真机送达回执待实测。见交接第 94 节。

## 2026-11-30 FH5 适配

使用根目录 `flutter.ps1` 和既有工具链构建 ARM64 调试 APK，带现有公开配置及 COS 地址。包内两款游戏的 15 个地图资源均与源码文件逐字节一致，见 `artifacts/fh5-apk-audit.json`。本轮 ADB 列表为空。设备上线后使用原调试部署和英文 APK 暂存流程，先核对已装应用签名及备份。实车收包与定位待验。[FH5 配置和地图](FH5_SUPPORT.md)

## 2026-12-03 FH5 本地覆盖安装

M2104K10AC 此次安装前为备案签名 `0.3.2+5`。以英文源码副本构建 ARM64 release `0.3.2+6`，使用原密钥签名，经英文 APK 暂存并核对证书后通过 ADB 覆盖安装。安装前后导出的 version 2 备份逐字节一致，设备当时有 0 段驾驶记录。已验 FH5 三页切换、地图总览、地标筛选和特奥蒂瓦坎定位针。参见交接第 101 节，后续安装仍须重新检查设备、签名和当时的数据。

## 2026-12-03 FH5 COS 安装验证

已在 M2104K10AC 以原备案签名从 `0.5.0+8` 覆盖安装本地 `0.5.1+9`。使用正式构建路径与两个公开周内容 URL，经英文 APK 路径暂存。安装前后 version 2 备份逐字节一致，包信息、首次安装时间、数据目录 inode 与新版隐私告知已核对。实际刷新和应用操作见交接第 106 节。


## 2026-12-04 导航修复正式覆盖

手机当前为原备案签名的正式 `0.5.2+10`，不是 debug/Profile。覆盖前后实际含 8 段记录及设置的 5,244,036 字节备份完全一致，首次安装时间与数据目录 inode 相同，实际安装 APK 读回 SHA-256 与公开附件一致。当前会话口令仅在本机 PowerShell 7 签名窗口输入并于完成后清除；不要用调试签名覆盖或卸载正式 App。独立 navigationqa 包只用于此前合成定位检查，不访问正式存档。发行与验收证据见交接第 109 节。


## 2026-12-04 公告栏独立 QA

正式包当时为原备案签名 `0.5.2+10`，本会话未加载签名口令。按已有英文源码副本/离线依赖/Flutter 工具链和英文 APK 暂存构建独立 `com.horizonlink.horizon_link.announcementqa`。首次安装被系统拒绝，用户明确要求重试后成功。原样公告模型/服务/弹窗/首页/设置源码和字体在实际手机验证：图文、稍后提醒/后台再弹、免提示、修订更新、冷启动记忆、驾驶页延后和英文。测试公告、配图和修订切换仅在忽略的 QA 构建副本注入，无遥测或生产演示入口；不是实际 COS 图文读取验收。107 项构建输入逐字节相同。验收后已停止 QA、返回正式包，正式安装版本及时间均未变，未访问正式存档。325 项 Flutter 全量、Dart 分析、15 项 Python 工具和1150中文字形/许可审计通过。细节及日志见交接第 110 节与 [公告说明](ANNOUNCEMENTS.md)。正式覆盖、真实线上 COS 和 iPhone 验收仍待分别执行。


## 2026-12-04 正式公告原签名覆盖与 COS 验收

`0.6.0+11` 已从正式 `0.5.2+10` 原签名覆盖，使用原英文构建副本及APK暂存；原数据目录和首次安装时间保留。用户本人完成新版隐私选择后，从真实COS显示FH5图文r1，未读重启再弹/已读重启不弹/设置重看通过。前后实际8段记录及设置的5,244,036字节version2备份逐字节一致；手机实际APK与GitHub发行包摘要一致。COS版本清单同步后，手机版本行「0.6.0+11 · 已是最新版本」。325项Flutter、分析、15工具及1150字形/许可审计通过。证据位于 `artifacts/github-v0.6.0-public/`，截图在根artifacts；详见交接111。此轮不改变真实游戏遥测与iPhone待验结论。


## 2026-12-06 首次驾驶说明

M2104K10AC重新确认在线授权，按原英文源码副本、离线依赖和英文APK暂存流程重新构建独立 `com.horizonlink.horizon_link.themeqa`。最终107项Dart/资产/pubspec输入与维护源码逐字节一致；APK SHA-256 `7b4bb413e0da65802b2fd462b4f9d4fea51e071f30e3a5d6fefb219b9866ff71`。首次基础仪表提示原文/按钮视觉检查、确认后横屏驾驶、另一专业仪表免提示、强停重启免提示均通过。确认后仅已读字段变化，其余QA设置/记录相等；结束后将测试前实际QA存档及同意文件原字节恢复并核对。正式0.6.3的版本和首次安装/更新时间前后相同，未访问正式存档、未卸载清数据或换签名。证据在主工作区 `artifacts/learning-notice/`（phone-result.json、build-input-audit.json、first-notice.png/XML及各阶段XML）；软件回归日志在0.6工作区 `artifacts/learning-notice-*.log`。

本轮最终352项完整Flutter测试、同SDK Dart分析、三款字体/1154所需中文字形及许可审计、差异空白检查通过。新增11项回归覆盖六种入口、全局已读序列化、实际保存/启动读取、旧备份及非法导入、英文3.2倍大字/取消、慢读取true/false与双击。原连接生命周期、横屏/全屏、长按及裁剪回归保留。最初8项新增回归先因功能缺失失败；旧入口夹具在新增说明确认后保留原断言。审查发现启动读取竞态，2项延迟读取回归先失败后通过；首次异步夹具因虚拟时钟停等，改用runAsync真实异步初始化后通过，未将中止运行算通过。复查该问题已解决。

源码改动位于现有0.6维护工作区 `C:/Users/30499/.codex/worktrees/hl-0.6/horizon-link`，主工作区0.7源码仍0.7.3+16，保留原有未提交文件及维护工作区原有docs/superpowers/。本轮未提交、推送、发布、上传COS/线上版本清单、同步ios或启动云构建；无新增联网、依赖、权限或政策主体变化，0.6政策保持2026-12-04.1，不能混入0.7待发布的2026-12-05.2。正式Android仍0.6.3+18；独立QA不代表正式包覆盖验收。iPhone原生按钮/VoiceOver及实装仍待SDK26+构建验证，真实游戏红线学习仍按原待验边界。未来0.7发行前纳入本次0.6维护更新。


### 0.6.4说明排版调整

后续用户调整：把“说明”移至弹窗标题，正文分为普通说明与单独加粗的整段“学习方法：保持同一个档位踩满油门直到转速灯出现”；英文同步拆分为Note标题和粗体Learning method段落。保持可滚动与全局一次已读规则，仍为0.6.4+19候选。

本次排版调整后实际重跑352项完整Flutter、同SDK Dart分析、三款字体/1154中文字形及许可审计、差异空白检查通过。仅更新既有文字定位，没有为简单样式新增镜像测试。

重新构建英文源码副本并经英文APK暂存，同签名覆盖独立themeqa；107项Dart/资产/pubspec输入逐字节一致。新APK SHA-256 e25ddc776f43e52e4474d75d884c75b46ca4fb0eb6a6f5e0da2f883a57705847。M2104K10AC上实际查看标题、普通正文、粗体学习方法和确认按钮，确认后进入横屏驾驶；仅已读字段变化，其余QA数据一致，结束后QA存档/同意文件原字节恢复，正式0.6.3安装状态未变且未访问正式存档。新证据artifacts/learning-notice-layout/，first-notice.png及phone-result.json；旧目录保留上一排版证据。本轮未重复真机跨游戏/重启场景，软件回归仍覆盖一次提示；iPhone仍未验证。

## 2026-12-06：0.6.5 公告复制独立 QA

0.6维护候选0.6.5+20：真实COS r5、链接长按、顶部复制提示及App内粘贴完整个人网站URL通过。全新 announcementcopyqa 与正式包隔离，109项构建输入一致，英文源码副本/离线依赖/重新构建/英文APK暂存均完成。首次安装系统阻止，用户要求重试后成功。正式0.6.4+19版本、安装时间与数据目录标识未变，未访问正式存档。最终360项Flutter、Dart无问题、1155中文字形审计通过；这不是正式签名覆盖或iPhone验收。主工作区证据 artifacts/announcement-copy-065/verified.json；实现细节见ANNOUNCEMENTS.md及交接132。

## 2026-12-06 后续：0.6.5 改为点击公告超链接

用户已弃用上一轮长按复制，最终候选改为点击URL打开系统浏览器。364项Flutter、Dart分析、1155中文字形审计通过；独立announcementcopyqa重新构建及英文APK暂存覆盖成功，109项输入一致，真实COS r5链接触发com.android.browser/.BrowserActivity和完整个人网站URL，切回App后公告仍在。QA隐私原字节保留，既有自动保存于后台生成version2/0段记录；正式0.6.4+19未覆盖或读写存档。截图去系统栏。完整证据见主工作区artifacts/announcement-hyperlink-065/verified.json及交接133；上一节复制验收已是历史，不能用于最终点击行为。
