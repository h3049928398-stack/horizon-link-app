# iPhone 本地自签测试准备

2026-12-12正式发行0.7（交接150）：已合并本地0.6.8维护更新，私有0.7/ios及公开main已快进至App-only提交1976f4d，公开标签v0.7/Release已发布；包内0.7.0+24，原生产证书三ABI APK。452项Flutter、36项工具、10项原生替身、分析及1227中文字形/许可审计通过，匿名APK与校验文件摘要相同。线上政策2026-12-12.1正文与包内对应文本一致，网站下载入口已更新。COS版本清单因腾讯云需重新登录仍是android0.6.5+20，待上传已准备的app-version.json（android0.7.0+24，ios仍0.2.0+2）；不将GitHub发行等同应用内检查更新已同步。手机只完成原有开发签名身份Profile覆盖保留实际数据；正式签名覆盖、真实UDP/推送送达及iPhone未验。iOS仅源码同步，无Actions/Xcode/IPA/商店送审。

2026-12-12本地新增右上文字ShaderMask斜向循环扫光，6100ms后1000ms一轮；减少动态/辅助导航静态。400项Flutter/分析及Android独立QA标准模式通过，未同步ios或进行Xcode/IPA/iPhone验收。iPhone后续检查字形裁切、深浅对比、大字/VoiceOver、减少动态、全屏手势及退场；真实设备持续性能另验，见交接148。

## 2026-12-07：0.7.6+23车标动画源码已同步ios

用户要求后，私有ios从2fea934非强制快进至App-only **130397621dd8db97c14f337aa0dff528de0839eb**。包含近满屏车标开场/缩至左上/原后半段、95个原生L高清车标与浅色可见性、减少动态及独立元数据回退。451路径/111变更和完整干净父历史审核，flutter_app与本地d260ce7快照完全相同；iOS原生/Bundle ID/签名/手动工作流、config均不变。本地随后9752f4f仅加入计划文档，已保留，App内容相同，计划没有上传；远端0.7仍e7a8b5d，其他私有/公开引用未改。以下“未同步0.7.6”是本轮推送前历史，以本条为准。

本轮同步前重新398项完整Flutter、同SDK分析无问题及36项Python工具通过；未重复Android或字体检查。这里只同步源码，未运行Actions、Xcode、IPA、签名或iPhone实装；iOS15/SDK26+及真实设备渲染、描边、减少动态/VoiceOver、缓存和持续性能待验边界不变。完整证据见本地交接142及artifacts/sync-brand-ios-20261207/。

2026-12-07后续本地0.7.6+23小更新（交接141）：换车先近满屏标志再缩至左上，原车辆阶段后移1600ms，总7900ms；95张L_Manu_Logo原生高分辨率PNG与离线主体/浅色策略随包，白色单色深灰、混色白边保持原RGB，深色原样。Flutter共享实现与减少动态固定图文/全屏/取消保留，无新增原生/签名/Bundle ID/依赖或联网。398项Flutter/分析/36工具和Windows渲染检查通过，但本次未提交/推送或同步ios；远端ios仍2fea934的0.7.5+22，以下已同步仅指该轮。没有Actions/Xcode/IPA/签名/iPhone验收；iPhone真实渲染、描边、减少动态/VoiceOver与持续性能仍待SDK26+实装。

## 2026-12-07：0.7.5+22高清源码已同步ios

按用户要求，私有ios从e7a8b5d非强制快进至App-only **2fea934c4174198f103cfaddb19ed1b6017aefef**，包含高清车图及交接138的全屏换车修复。444路径/19变更已审计，flutter_app与本地0.7.5快照c422e18相同；无iOS原生、Bundle ID、签名或手动工作流变化。此次仅更新远端ios，远端0.7仍e7a8b5d，其他私有/公开引用未改。以下“尚未同步”仅为同步前历史，当前以本条为准。

构建将从config/weekly-content.json读取cars/hd-v1/并注入CAR_THUMBNAIL_BASE_URL；列表、详情、换车展示都先从内存/磁盘读取高清源图，未命中才联网，小图仅本机缩小解码，没有自动低清回退。同步前重新391项Flutter、Dart无问题及29项Python工具通过；没有运行Actions、Xcode、IPA、签名或iPhone实装。iOS15/SDK26+及真实设备缓存/渲染/VoiceOver待验边界保持。

2026-12-07本地0.7.5+22小更新：高清车图共用加载/磁盘缓存校验已支持1340×752、单图384KiB，磁盘总64MiB不变，CAR_THUMBNAIL_BASE_URL切cars/hd-v1/；跨URL缓存隔离，按显示大小解码并逐出尺寸缓存。无iOS原生/签名/最低版本/存档变更，政策仍2026-12-05.2。当前仅本地共享源码，未再次推ios或运行Xcode/IPA/Actions；iPhone列表/详情、动画与离线重启复用仍待实装，不能用Windows测试或公网核验代替。

2026-12-07后续本地全屏换车修复：DashboardScreen移除!_fullscreen启用限制，全屏同样播放换车动画，切换模式不中断/重播，IgnorePointer继续让长按两秒及返回可用。软件383项Flutter/分析及Android独立QA通过，尚未再次推到ios（当前远端e7a8b5d仍为修复前源码），未运行Xcode/IPA/Actions或iPhone验收。未来同步后需实际检查iPhone全屏触发、减少动态、VoiceOver和两秒返回；原iOS15/SDK26+与数据边界不变。

## 2026-12-07：0.7.4+21 共享源码同步范围

本轮按用户要求将当前0.7候选同步到私有ios。同步基线ios为6cdae236a289cb9e6aee1962df3ddfe49ead4bd5，已确认它是远端0.7的祖先，因此采用App-only提交的非强制快进；两分支使用相同源码，不覆盖独立iOS改动。版本为0.7.4+21，包含五栏/数据页、驾驶统计详情、64MiB车图缓存、品牌中文名及6.3秒换车动画（主体80%/74%、左上离线品牌标志、浅色Ferrari深灰轮廓）。未纳入0.6.2–0.6.5后续维护功能，正式发行前仍须检查维护分支。

与原ios基线相比，原生文件仅既有LiquidGlass五栏图标及对应RunnerTests断言变化；Bundle ID、签名配置和手动Actions工作流不变。prepare_ios.py新增CAR_THUMBNAIL_BASE_URL，现有两款周内容/公告与车图四项COS配置须一起保留。最低iOS15、构建SDK26+；候选政策2026-12-05.2，线上政策和iOS已发行版本清单不随源码同步变更。

这里只同步源码，不启动Actions、Xcode、IPA或签名/装机。iPhone需实际验五栏UIKit/VoiceOver、降低透明度、减少动态、系统深浅色、正常/全屏仪表换车取消、车图跨重启缓存与原version2数据保留；Windows及Android证据不能代替原生构建/实机结果。已有Android独立完整测试包不影响原iPhone身份或存档。

更新：2026-11-18。范围为个人 iPhone 开发测试。液体玻璃已接入源码，Windows Flutter 回归已通过。本轮 iOS 编译、签名和上机待验。

实际构建的 `ios` 提交须包含交接第 83 节的原生开关和选项。个人测试设备为 iPhone 16 Pro Max；手动工作流从私有仓库检出 `ios`。[手动构建入口](https://github.com/h3049928398-stack/horizon-link/blob/main/.github/workflows/ios-self-test.yml)

## 你需要准备什么

| 项目 | 要求 |
| --- | --- |
| Mac | 完整 Xcode，带 iPhoneOS SDK 26 或更新版本，同时支持目标手机的 iOS 版本。安装 iOS 平台支持并完成首次启动。Windows 无法使用官方工具链编译此 Flutter iOS 工程。 |
| Apple 账户 | 在 Mac 的 Xcode → Settings → Accounts 中本人登录。普通免费账户的 Personal Team 可以给自己的设备签名，无须为本次测试购买付费会员。密码、验证码、证书私钥不要发进聊天或仓库。 |
| iPhone | 当前工程最低 iOS 15.0；实际还取决于所用 Xcode 对该机型/系统的支持。首次用数据线连接、解锁、信任 Mac，并按系统要求开启开发者模式（iOS 16 及以上，开启后重启确认）。 |
| Mac 工具 | 建议与当前工程相同的 Flutter **3.47.8 / Dart 3.13.7**，Python 3.10+。工程已经集成 Swift Package Manager；现锁定的两个原生插件 url_launcher_ios / webview_flutter_wkwebview 带 Package.swift，path_provider_foundation 使用 Dart/FFI。先沿现有 SwiftPM 路径，若 Mac 实际构建要求 CocoaPods 再按官方流程补齐，不自行重建 ios 目录。 |
| 网络 | 首次获取 SDK/锁定依赖、Apple 自动签名需要联网。游戏和手机在可互通的局域网，游戏 Data Out 填 iPhone Wi-Fi IPv4 和 App 监听端口，默认 8000；USB 安装不会转发遥测。 |

Apple 当前免费 Personal Team 的描述文件有效期为 **7 天**，到期需重新构建签名并覆盖安装；还限制最多 10 个 App ID、3 台设备和每台设备 3 个应用。不要为续签卸载 App。保持同一 Team 和 Bundle ID，先从设置导出并独立保留备份，再覆盖安装并核对实际记录数量及采样。更换 Team/Bundle ID 不保证继承原沙盒；Android 数据也不会自动进入 iPhone，需通过 version 2 文件手动备份/恢复，隐私同意不迁移。

官方依据（2026-11-15 查询）：[Apple Personal Team 与期限](https://developer.apple.com/help/account/basics/about-your-developer-account)、[Flutter iOS 环境](https://docs.flutter.dev/platform-integration/ios/setup)、[开发者模式](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)、[Flutter SwiftPM](https://docs.flutter.dev/packages-and-plugins/swift-package-manager/for-app-developers)。兼容性以届时实际 Xcode / iPhone 为准。

## 已准备的工程内容

- 保留现有 Runner/SceneDelegate、iOS 15 最低版本、图标和竖屏/左右横屏声明；Runner 三种配置显式使用自动签名，不写个人 Team、Apple 账户或私钥。
- `Runner/AppDelegate.swift` 注册 `horizon_link/documents`，接通已安装版本、系统 Files 导出/导入；64 MiB 有界读取、UTF-8、security-scoped URL、文件协调、导出读回比对、取消和忙碌保护。导入仍由原 Dart 整体验证及用户确认后写入，存档 version 2 不变；不迁移隐私同意。
- iOS 撤回同意也执行现有 WebView Cookie / localStorage 清理，与已有政策声明一致；未新增网络服务、隐私字段或政策主体内容，不提高 policyVersion。
- 保留 `NSLocalNetworkUsageDescription`，不增加任意 HTTP 放行、后台常驻、位置权限或组播 entitlement。游戏应向手机 IPv4 **单播**。Apple 说明接收入站 UDP 单播本身不要求本地网络权限，所以不弹权限框不等于无法接收；debug VM 服务可能另行触发局域网提示。广播/组播有额外权限条件，本轮不支持或申请它们。[Apple TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy)
- Android 系统 Toast 仍只在 Android 存在；iOS 当前全屏无 Toast，仍可持续长按两秒恢复工具栏。不要添加永久恢复图标。iPhone 安全区、手势和方向仍需实机确认。
- iOS 26+ 通过 UIKit `UIGlassEffect` 为四栏、主页连接入口、地图浮动控制和 App 内弹窗操作区绘制玻璃底板。系统「降低透明度」开启时实时回退现有样式。驾驶普通工具栏沿用赛车样式。玻璃底板由 Flutter 平台视图承载，按钮、语义和业务状态由 Flutter 管理。[Apple 原生材质](https://developer.apple.com/documentation/uikit/uiglasseffect)

## 从 Windows 转到 Mac

用户本轮确认目前只有 **Windows + iPhone**。可以选择后述「GitHub macOS 编译 → Windows 自签」路线，无须先购买 Mac；本轮仅准备流程，没有上传或执行。

在工程根目录执行：

```powershell
python scripts/ios/prepare_ios.py export
```

输出 `artifacts/Horizon-Link-iOS-source-<时间>.zip`，是**当前工作树源码**，包含未提交的 App 改动、锁文件、字体/地图资源、测试、iOS 工程、本说明、准备脚本和公开每周 URL。它不是 IPA，不可直接安装。解压后有每文件 SHA-256 的 `source-manifest.json`。只通过可信方式传给 Mac，不公开发布游戏素材或整个私有工程。

导出采用明确目录/文件清单，不带 `.tools/`、手机存档、`config/` 其他配置、密钥/签名、Windows `.dart_tool/`、Flutter 生成路径、Pods、构建输出、Xcode 用户设置。不要直接 clone 当前 main 代替这个包：当前未提交功能会丢失。手动打包时遵守相同范围。此脚本不上传、提交或清理源工程。

## 在 Mac 首次签名运行

先安装并配置上述工具。运行 `flutter doctor -v`、`xcodebuild -version` 和 `xcrun --sdk iphoneos --show-sdk-version` 检查所选 Xcode 和平台支持。`prepare_ios.py` 会检查 iPhoneOS SDK 至少为 26。实际装机还需核对该 Xcode 对目标手机版本的支持。[Apple Xcode 与设备支持](https://developer.apple.com/xcode/system-requirements/)

下载失败先保留错误并处理，不跳过证书验证或改全局代理。解压到如 `~/Projects/Horizon-Link-iOS-source`，在该根目录执行：

```sh
python3 scripts/ios/prepare_ios.py prepare --mode debug
open flutter_app/ios/Runner.xcworkspace
```

脚本在 Mac 重新执行 `flutter pub get --enforce-lockfile`，然后 `flutter build ios --config-only --no-codesign`，生成本机路径和编译配置。这一步**不编译、不签名、不证明构建成功**。默认保留 `config/weekly-content.json` 中现有 HTTPS URL；无须 COS 密钥。不强制填写中国大陆安卓商店资料。需要现有公开开发者资料时，可传 `--public-metadata /私密本机路径/public.json`（仅允许五个公开字符串字段，格式参考 ReleaseInfo）；不将 Apple 账户/证书口令放入 dart-define。

在 Xcode 中：

1. 选择 Runner 项目 → Runner target → Signing & Capabilities，启用 Automatically manage signing，Team 选择自己的 Personal Team。
2. 使用自己唯一且此后固定的 Bundle Identifier，例如 `com.yourname.horizonlink.local`（示例须替换）；项目原值不保证可由你的账户注册。Runner 的 Debug/Profile/Release 保持一致；运行原生单元测试前也为 RunnerTests 设置同一 Team 和对应的 `<应用ID>.RunnerTests`。
3. 顶部目标选已信任的真实 iPhone，点击 Run。按提示完成开发者模式/开发者证书信任（设置 → 通用 → VPN 与设备管理；有提示时处理）。账户登录和设备确认由本人操作。
4. 首次 debug 用于定位错误；Flutter debug 通常依赖调试器启动。要拔线后从桌面独立打开，使用下面的 **profile 或 release** 本地开发签名包；这两种模式不等于 App Store 发行，也不要求切换 Android 密钥。

```sh
flutter devices
# 替换设备 ID，明确选择 iPhone；脚本重新构建并保留每周内容 URL
python3 scripts/ios/prepare_ios.py run --mode profile --device '<iPhone设备ID>'
# 可选：仅构建签名的设备 .app，不导出 IPA，不上传
python3 scripts/ios/prepare_ios.py build --mode release
```

签名必须先在 Xcode 配置成功。脚本不自动获取/设置 Team 或强制更改 Bundle ID，失败即停止。默认模式为 profile；`prepare` 后在 Xcode 的 Run 操作仍取决于 Scheme 的 Run Build Configuration，默认 Debug。需要 Xcode 直接跑 Profile 时在 Edit Scheme → Run 修改为 Profile。不要把 `--no-codesign` 的 .app 当成可安装包，也不要把文件夹改名/压缩冒充有效签名 IPA。

## 只有 Windows：云端编译后本机自签

现有 `.github/workflows/ios-self-test.yml` 通过 **workflow_dispatch 手动触发**。使用 GitHub 的 macOS runner、锁定 Flutter 3.47.8，在私有源码上执行 `prepare_ios.py unsigned-ipa --mode release`，生成物理设备 Release/AOT 的未签名 IPA 和 SHA-256。仓库权限为只读，产物保留 3 天，签名在下载后由用户侧完成。

经用户明确授权后，将本次完整 App 源码、脚本和公开 weekly 配置同步到私有仓库的 `ios` 分支，核对 Actions 取用的提交及 iPhoneOS SDK 版本。到 Actions 选择该工作流 → Run workflow，成功后下载 artifact，解压得到 `Horizon-Link-unsigned.ipa`。GitHub 私有仓库 macOS 构建会使用账户额度，超出可能收费，执行前查看额度。工作流使用第三方 subosito/flutter-action 配置 Flutter。[GitHub 手动触发](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow) · [runner 与私有仓库计费](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)

也可由可信 Mac 在源码包根目录执行同一条命令生成未签名 IPA，再传回 Windows，不必在那台 Mac 登录 Apple 账户：

```sh
python3 scripts/ios/prepare_ios.py unsigned-ipa --mode release
```

这条命令始终重新编译 `flutter build ios --release --no-codesign`，检查真机平台及可执行文件后用 macOS ditto 保留权限/框架链接，封装 Payload/Runner.app。未签名 IPA 不能直接装机，须下一步侧载工具重新签名。

Windows 可使用 [Sideloadly 官方站点](https://sideloadly.io/) 提供的工具。按其官方要求准备网站版 iTunes / iCloud 与设备驱动（具体安装条件先看官网），用数据线连接解锁的 iPhone 并信任电脑。选择 IPA、本人在该工具内登录 Apple 账户、完成双重认证并签名安装；不要把密码/验证码交给聊天、构建 runner 或代签商家。该工具是第三方，账户认证发生在工具中，使用前自行确认其信任范围。按设备提示开启开发者模式/信任开发者；免费签名通常七天，到期在同一账户和固定 Bundle ID 下续签覆盖，先保留有效备份。[Sideloadly 官方 FAQ](https://sideloadly.io/faq.html)

液体玻璃功能已完成 Windows 回归。云构建第 4 次运行在 Swift 圆角配置处失败，源码已按 UIKit API 修正。修正后的编译、IPA 生成与覆盖安装待验。[构建失败日志](https://github.com/h3049928398-stack/horizon-link/actions/runs/44243501741/job/134596762557#step:5:57)

## 第一次 iPhone 验收

- 首装先拒绝隐私：不启动 UDP/周内容/WebView；同意后才等待真实数据。查看版本、撤回并验证 WebView 数据清理和记录保留。
- 五栏、五款/自定义仪表、进入横屏/退出竖屏、全屏纯仪表、长按满两秒恢复、提前松手/移动/后台取消、安全区及系统手势。
- 轻点和按住横拖系统五栏，核对系统选中项、实际页面和攻略定位。检查数据栏居中、数据总览两入口和统计页左侧返回及右侧布局切换。检查地图背景变化时的折射、深浅主题和系统减弱动态效果。连接页长按「关闭」或「开始监听」再滑出取消，两按钮应能分别按压、聚焦和播报。用大字号英文弹出数字键盘，确认两个操作可达。
- 在 iOS 26+ 模拟器和 iPhone 16 Pro Max 上验收深色、浅色、跟随系统、中英文及 VoiceOver。检查五栏安全区、列表末项可点击、攻略定位后地图标签选中、地图拖动/缩放时玻璃采样和命中、地图搜索键盘让位。打开和关闭连接、筛选、自定义仪表、驾驶控制及确认弹窗，检查转场层级和操作区。切换「降低透明度」并返回 App，核对实时回退和恢复。可用旧版 iOS 运行时再核对兼容外观。
- Files 导出到本机及实际使用的文件提供者，读回校验；取消、非法/超大/非 UTF-8 文件拒收；确认恢复有效 version 2 备份。比较设置、实际记录和采样，不假定固定 8 段。新 Swift 测试见 RunnerTests，在 Xcode 执行 Product → Test。
- HTTPS 周内容/guideUrl、失败与离线缓存；攻略 WKWebView、外链确认、My Forza 系统浏览器；不可覆盖云内容来验收。
- 同一 LAN 向 iPhone IPv4 单播，区分监听成功、收到数据报、协议字段正确三层。真实 FH6 比赛/暂停/回溯/地图/换挡标定仍待游戏校准。iOS 后台不承诺持续接收 UDP，回前台和断流不得伪造完赛。
- 续签/同身份覆盖安装及 Profile/Release 脱离调试器冷启动。到期无法启动时先续签覆盖，不卸载清数据。

## 本轮证据边界

交接第 83 节记录设置和各页面原生选项的 277 项 Windows Flutter 回归及 Dart 分析。模拟器及真机请重点检查中英文菜单当前项、较大字号下单位选择、连续滚动开关列表、VoiceOver 切换，以及地图/回放多选的取消和应用。原生 XCTest、视觉与触摸须在 Apple 环境单独验收。

## 版本检查的 iPhone 验收

同身份覆盖安装并确认新版隐私告知后，打开设置，核对底部安装版本，轻点 Horizon Link，确认 VoiceOver 可读行内结果、页面停留在原位。用户上传清单后用其中 ios 值核对提示；离线失败后恢复联网再轻点。2026-11-18 本轮只完成 Windows 回归。

## 横屏仪表适配的 iPhone 验收

- 用包含交接第 85 节改动的包同身份覆盖安装。在 iPhone 16 Pro Max 左右两个横屏方向查看五款内置仪表的普通和全屏模式。确认背景延伸至屏幕边缘，内容填满可用安全区，灵动岛、圆角与底部系统手势区不会遮挡读数或操作。
- 检查基础圆表盘、耐力赛弧表及基础扩展导航的比例。在全屏边缘持续按住两秒，确认工具栏恢复，再退出驾驶确认恢复竖屏。自定义仪表组件应保持原比例，背景延伸至边缘。Windows 通过模拟屏幕大小及安全区验证布局，实际 Xcode 构建和 iPhone 显示待验。

## 驾驶仪表亮屏验收

使用包含交接第 86 节改动的包同身份覆盖安装。在普通驾驶和全屏驾驶各停留超过 iPhone 当前的自动锁定时长，期间无需触屏或收到 UDP，确认仪表持续显示。打开遥测记录、退出仪表或切后台后检查自动锁定是否恢复，再回到驾驶确认保持亮屏。iPhone 测试需要启用有限的系统自动锁定时长。应用使用 UIKit 的 `isIdleTimerDisabled`。[Apple 自动锁定 API](https://developer.apple.com/documentation/uikit/uiapplication/isidletimerdisabled)

## 问题反馈验收（2026-11-24）

Android 和 iOS 共用反馈页面与 HTTPS 契约。代码已同步到私有仓库 `ios` 的 `ac5d042`，该分支 Windows Flutter 全量 291 项通过，包含 iOS 配置打开「设置 → 关于与帮助 → 问题反馈」。本轮没有 Xcode 构建、IPA 或 iPhone 安装。使用下一份同身份安装包确认新版隐私告知、中英文表单、键盘下的发送按钮、VoiceOver 对错误和成功回执的播报、断网重试和实际后台收件。见 [反馈协议](PROBLEM_FEEDBACK.md)。

## FH6/FH5 选择与地图（2026-11-30）

Windows Flutter 模拟了 iOS 原生分段控件回调，验证仪表盘和攻略共享选中游戏。用包含第 96 节改动的 iPhone 包检查三个顶栏居中、原生点击与 VoiceOver、降低透明度后的回退、FH5 四季地图及实际 LAN UDP。Windows 枚举到 iPhone，本机无 Xcode，尚未生成 IPA 或装机。[FH5 专项](FH5_SUPPORT.md)

私有 `ios` 分支已同步至 `189fedb`，版本仍为 `0.2.0+2`。隔离副本的 298 项 Flutter 回归、Dart 分析与字体审计通过。iOS 源码导出校验包含全部 FH5 地图资源。原生构建和设备验收见上段。

## FH5 墨西哥地点分类（2026-11-30）

2026-12-03 的共享 Flutter 源码加入 FH5 周赛卡片。后续 iPhone 构建需传入两个公开周内容 URL；从 FH6 切到 FH5 后检查地图定位、周赛图层、独立缓存、限时和新版隐私告知。此次安卓发布未同步私有 iOS 分支或运行 Xcode。[每周内容](WEEKLY_CONTENT.md)

私有 `ios` 分支已同步至 `b9a0193`，包含全部 577 个墨西哥地点。隔离副本的 299 项 Flutter 回归、Dart 分析与字体审计通过。iPhone 上检查默认总览、多选分类计数、VoiceOver、中英文搜索、单点高亮及导航入口。分别验收 UIKit 原生控件与开启「降低透明度」时的 Flutter 回退。[地点来源](FH5_SUPPORT.md#地点与分类)

墨西哥地标定位针已同步至 `b6754f7`。隔离副本通过 300 项 Flutter 回归和 Dart 分析。iPhone 地图验收包含常规及选中标记、分类筛选、地点列表和选点卡片的阶梯金字塔图案。


## 2026-12-04 公告接入（源码待同步/上机）

共享公告读取、缓存、图文弹窗、设置入口已在 Flutter 源码接入，按钮沿用 iOS 26 原生选项桥和降低透明度回退。`prepare_ios.py` 将 `announcementUrl` 输出为 `ANNOUNCEMENT_URL`；policyVersion 已为 `2026-12-04.1`，旧同意需重新选择。协议见 [公告维护说明](ANNOUNCEMENTS.md)。本轮没有推送私有 ios 或启动 GitHub/macOS 构建。iPhone 需检查冷启动/后台恢复、未读/免提示/新修订、离线/图片失败、长文/大字/VoiceOver、驾驶覆盖页延后、撤回停止请求及原数据保留。Windows/Android QA 结果不能代替这些验收。


## 2026-12-04 iOS源码同步0.6.1

私有ios分支已快进至6cdae236a289cb9e6aee1962df3ddfe49ead4bd5，共享App源码与正式Android0.6.1+12一致，包含FH5攻略/独立COS周赛、导航修复及图文公告。原生iOS文件和手动工作流沿用原实现。隔离副本325项Flutter、Dart分析、15工具测试及1150字形/许可审计通过；192文件源码导出包逐项核对。详见交接114，证据artifacts/ios-v0.6.1-sync-20261204/。

iPhone验收需用SDK26+重新编译，确认版本0.6.1+12、原Bundle ID与签名身份，先保留当时的真实备份再覆盖。重点检查FH5顶部中英文说明、两款COS周内容和地图定位、离路导航重算、真实COS图文公告、已读重启/新修订重弹、驾驶页延后、政策2026-12-04.1及UIKit/VoiceOver。iOS15最低版本继续适用。本轮没有运行Mac编译、Actions或iPhone装机，COS中ios=0.2.0+2继续按已有实际安装包维护。

## 2026-12-05 车图磁盘缓存（共享源码，iPhone 待验）

本地候选 `0.7.1+14` 在 Android/iOS 系统应用缓存目录增加 `car_thumbnails_v1/`，64 MiB LRU，完整 URL 隔离两款游戏和图片来源，先读本地后按需联网；图片不进入驾驶备份。政策 `2026-12-05.1` 增加本地保存说明，版本变化需重新同意。iPhone 后续需用 SDK26+ 构建，实际检查首次在线加载、强退重开与离线读图、系统回收后重拉、撤回同意后不再请求、VoiceOver 及原用户数据保留。本轮没有同步私有 `ios` 分支、构建 IPA 或安装 iPhone；Windows 回归与 Android QA 不能代替这些结果。实现与本轮证据见 [驾驶统计专项](DRIVING_DATA_RESEARCH.md) 和交接第 118 节。

## 2026-12-05 车辆详情（0.7.2+15，共享源码待上机）

双列与紧凑卡片可进入车辆详情：大图、车名/品牌、到秒累计/最长连续时间，以及最近有效驾驶的性能等级/PI/驱动/气缸。返回沿用iOS26原生选项桥，降低透明度回退保留；version 2新增可选drivingDetails，旧数据未知不推测，政策升至2026-12-05.2。后续需在实际iPhone上检查大字/VoiceOver/亮暗主题、原生返回保留列表状态、配置更新、后台/暂停/断流切段、重启持久化和原用户备份保留。最低iOS15、SDK26+要求不变。本轮未同步私有ios、运行Xcode/IPA/云构建或安装iPhone；详见交接119。

后续0.7.3+16中文化针对品牌，不改车型/系列：列表/详情/品牌筛选用游戏官方中文品牌，缺失/空白保留原文，English仍用原文，筛选键保持原brand。iPhone需实装核对长品牌、VoiceOver及字体回退；本轮未同步ios分支或构建/装机，见交接120。

## 2026-12-06 维护版0.6.2

0.6维护分支独立于0.7，新增白底图标、设置主题色（预设/RGB/HEX、应用/取消/默认）。version2可选settings.themeColor，旧备份兼容；无新增联网或权限，政策仍2026-12-04.1。329项Flutter、Dart分析、15项工具、字体1152字形审计通过。iOS26新增UIKit UISlider源码，iPhone编译/实装待验。实际签名、覆盖及发布进度见主交接本轮章节与artifacts/theme-0.6/；0.7发布前纳入本次维护变更。

本轮最终：原备案签名0.6.2+17已覆盖安装并正式GitHub发行，公开main/v0.6.2及私有0.6为b0a3f94959c9d631a231c4e1727352b988478f3b。8段驾驶记录及设置在升级和主题测试恢复后备份逐字节一致。COS版本清单、网站、iOS分支和商店未同步；iPhone仍待验。详见交接124节。


## 2026-12-06 首次驾驶说明（0.6.4+19维护候选）

0.6维护系列新增候选 `0.6.4+19`：首次进入任意内置或自定义驾驶仪表前弹出红线学习说明，用户确认全局仅一次；点击“知道了”后跨仪表、FH6/FH5及重启不再提示。中文采用用户指定原文，英文提供等义说明；取消不标记且不进入驾驶页。已读状态为version2可选布尔 `settings.dashboardLearningNoticeSeen`，缺省false且不写出，旧备份继续兼容，非法类型整份拒绝，导入缺少该键的旧备份会恢复为未读。入口先等待存档初始化，初始化复用同一Future，并阻止等待期间双击叠加路由。红线学习算法未改。

确认按钮沿用已有forChoice原生UIKit桥，降低透明度/旧系统沿用Flutter控件，说明内容可滚动。iPhone后续检查首次原文及英文、VoiceOver、3.2倍大字、知道了与取消、跨内置/自定义/游戏及冷启动不重复；同时核对原设置和记录。Windows最终352项Flutter、分析、字体审计和Android独立QA通过，不能代替原生编译/上机。本轮没有同步ios、构建IPA、Actions或iPhone安装。政策仍0.6的2026-12-04.1。见交接129。

## 2026-12-06：0.6.5 公告复制待验

0.6维护工作区新增公告正文/图注URL长按复制，Flutter系统剪贴板、固定标题双语结果和liveRegion提示；无新依赖/权限/联网/存档字段，政策仍2026-12-04.1。Windows360项Flutter、Dart分析和Android独立QA已验，尚未同步ios分支、Mac编译或安装iPhone；不能把软件语义检查当作真实VoiceOver验收。后续iPhone需检查长链接换行、文字缩放、实际长按/VoiceOver操作、成功/失败提示和关闭期间异步回调。主工作区0.7源码尚未合入，发布前按对应系列整理。

## 2026-12-06 后续：以公告点击外链方案为准

0.6.5+20已撤掉长按复制，使用已有url_launcher externalApplication在用户点击后打开系统浏览器，具有链接语义和失败双语提示。Windows364项Flutter、Dart分析及Android点击交接通过，不等于iPhone/VoiceOver验收。后续检查系统浏览器、正确完整URL、返回App公告、失败重试和大字/语义操作；无需再验已弃用的剪贴板交互。本轮未同步ios或构建IPA，0.6政策仍2026-12-04.1。详见交接133。

## 2026-12-06：Android0.6.5发行边界

Android0.6.5+20点击公告外链已原签名公开发行和正式覆盖验收；本轮未同步ios、未构建或安装iPhone。COS清单保留iOS0.2.0+2；不能将Android或Windows回归当作iOS编译/VoiceOver证据。后续0.7/iOS发布按各分支实际源码纳入最终点击方案，仍需系统浏览器、返回公告、语义和大字验收。
