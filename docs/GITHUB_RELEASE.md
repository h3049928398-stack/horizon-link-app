# GitHub 版本发布

## v1.0.3 Android（2026-12-30）

[正式版](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v1.0.3) · [更新说明](releases/v1.0.3-android.md)。Android 1.0.3+55，原备案签名，三 ABI，包名 `com.horizonlink.horizon_link`。本地发行提交 `1cdd333`，公开 App-only `e685503` 基于 `v1.0.2` 的 `1f83cf0`。新增创意工坊本机收藏与设置页「我的收藏」，保留工坊双列/单列和刷新，以及底栏主题色修正。Android full 596 项 Flutter 测试、分析与配套工具检查通过，分析保留 6 条既有风格提示，见 `artifacts/verification/20261230-131216-483815-32172/summary.json`。

独立版 90,369,781 字节，SHA-256 `4e49e038fe9bc4a197c8047142ae03a681e845672f5bf9b31d44512e80963f5c`。GitHub、[Gitee](https://gitee.com/Nina6/horizon-link-app/releases/tag/v1.0.3) 和 [AtomGit](https://gitcode.com/nian6666/horizon-link-app/releases/v1.0.3) 均公开两个附件；AtomGit 仅作二进制镜像，标签基于其 `main`，源码标签以 GitHub 为准。Nina 网站、COS 清单与中英文公告 revision 16 已更新，匿名下载、校验及页面回读通过。vivo 包同签名、无应用内安装更新权限，仅本机交付。用户已实测独立 Debug 收藏测试包；正式签名包升级、通知、短信/一键取号和真实游戏未在本轮验收。

## v0.8 Android（2026-12-16）

[正式版](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.8) · [更新说明](releases/v0.8-android.md)。Android 0.8.0+39，原备案签名，三 ABI，最低 API 24、目标 API 36。公开 App-only 标签对应 `2a4aeaf`。APK 共 81,992,996 字节，SHA-256 为 `c2cc9053dc37c94da58f83189565e162fc0d4784d698029f2cb11e87e001ef8d`。

## v0.7 Android

[发行页](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.7) · [更新说明](releases/v0.7-android.md)。包内0.7.0+24，原备案证书、三ABI/API24/36，政策2026-12-12.1。合并0.6维护、数据页/车辆详情/高清缓存/换车展示及文字扫光。452项Flutter/分析、36工具、10原生替身和1227字形审计通过；APK 80,909,216字节，SHA-256 4b474b72a2cacba841bcc8720e5b5d92b2d781a3e6401f831fe163bb38a960c0。当前手机开发签名身份升级保留实际数据，生产签名身份覆盖与iPhone/真实UDP/真实通知送达另验。GitHub不等于应用商店发行。

公开项目与 Android 下载入口见 [GitHub Releases](https://github.com/h3049928398-stack/horizon-link-app/releases)。`horizon-link` 提供 v0.2.0 调试预发布。


## v0.6.5 Android（2026-12-06）

- [正式发行](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.6.5) 为0.6.5+20，公告正文和图注中的链接支持点击，在系统浏览器打开，失败可重试。[更新说明](releases/v0.6.5-android.md)
- 原备案签名、三ABI、API24/36及权限保持，政策2026-12-04.1，version2格式不变。APK 75,421,579字节，SHA-256 `0fac12d330a118b0fae5e65a37f9aba3b9fecf11f8c809f36bfb6bbfd95b8d93`；APK与SHA256SUMS两个附件均匿名完整下载校验通过。
- 公开main/v0.6.5及私有0.6为`11692d30d26dae768755740068892debacee8fbe`，仅App源码历史；私有main/ios/0.7未改。正式手机同签名覆盖、实际8段记录/设置备份逐字节相同，公告链接与版本行已验。个人网站下载及COS版本清单已同步；iPhone和商店另验。

## v0.6.0 Android（2026-12-04）

- [v0.6.0 发行版](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.6.0) 对应 `0.6.0+11`，附件为 `Horizon-Link-v0.6.0-android.apk` 和 `SHA256SUMS.txt`。原备案证书、三种 ABI、最低 API 24 与目标 API 36保持；无新增权限。[更新说明](releases/v0.6.0-android.md)
- 新增 FH6/FH5 共用的 COS 图文公告、按修订已读免提示、设置重看和驾驶覆盖页延后。首份 r1 为 FH5 适配公告，墨西哥配图与 JSON 均已匿名 HTTP 200 和逐字节核验；后续内容变更至少 r2。见 [公告协议与维护](ANNOUNCEMENTS.md)。
- 包内和本次源码的双语隐私政策为 `2026-12-04.1`，说明公告及配图网络行为，升级后需重新选择。驾驶存档仍为 version 2，公告缓存和已读状态独立，不上传设置或遥测。
- 发行 APK 为 75,126,223 字节，SHA-256 `feda445f30e1c08ab30512f851a49d1e7d7258bf29246dc81730f7f21848ff9a`。本轮完整 325 项 Flutter、Dart 静态分析、15 项工具测试和1150中文字形/许可审计通过。原签名覆盖后，包含8段记录和设置的5,244,036字节备份前后逐字节相同，手机实际APK与发行包摘要一致；正式包真实COS图文、未读/已读冷启动、设置重看及版本检查已验。公开 main 与 v0.6.0 标签为 `e6b6d8254ef36766ae42bdf9ddc1deaadfbb6c06`。
- 不包含 iOS 构建或商店发行；真实两款游戏遥测及实车地图校准继续待验。

## v0.5.2 Android（2026-12-04）

- [v0.5.2 发行版](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.5.2) 对应 `0.5.2+10`，附件为 `Horizon-Link-v0.5.2-android.apk` 和 `SHA256SUMS.txt`。沿用原备案证书、三种 ABI、最低 API 24 与目标 API 36。[更新说明](releases/v0.5.2-android.md)
- 修复离路超过常规匹配范围时无法重算的问题；两款游戏有有效定位时每 2 秒重新规划，主地图及拓展地图仅高亮剩余路线。数据格式、权限、周内容地址及隐私政策 `2026-12-03.2` 保留。
- 公开 `main` 与标签指向 `7e730615fe85c5a7b109759de692bc3a0cf83d2c`，仅含审核后的 App 源码。APK 为 74,945,063 字节，SHA-256 为 `93715ec82768c72f0691e01c8e13a29d8d77cdaf86eee183b1cf7f6d0eb081ed`。手机已完成原签名覆盖，安装前后含 8 段记录的备份逐字节一致。

## v0.5.1 Android（2026-12-03）

- [v0.5.1 发行版](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.5.1) 提供 `Horizon-Link-v0.5.1-android.apk` 和 `SHA256SUMS.txt`。包版本 `0.5.1+9`，沿用备案证书，支持三种 ABI，最低 API 24、目标 API 36。[更新说明](releases/v0.5.1-android.md)
- FH5 攻略沿用 FH6 的小黑盒入口，周赛改用独立 COS 对象。包内和公开双语政策同为 `2026-12-03.2`。真机已验收两款游戏手动刷新、FH5 地图定位及原签名覆盖安装。
- 公开 `main` 与标签指向 `0d3ee5f9fcab815c6707bfe8e16b2d65d9fed6c0`。匿名下载 APK 为 74,945,063 字节，SHA-256 为 `08ec881e64ff14440b225ee08e42b9843b39b357157b77baa5c9483a401eb949`，校验文件与本地逐字节一致。

## v0.5.0 Android（2026-12-03）

- [v0.5.0](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.5.0) 提供 `Horizon-Link-v0.5.0-android.apk` 和 `SHA256SUMS.txt`。包版本 `0.5.0+8`，沿用原备案证书，支持三种 ABI，最低 API 24、目标 API 36。[更新说明](releases/v0.5.0-android.md)
- FH5 攻略页和 FH6 共用周赛卡片、有效期、刷新和地图定位。FH5 独立从 GitHub 获取数据，首份为第 66 系列春季，包含 7 项活动与 4 个参考点。包内和线上隐私政策均为 `2026-12-03.1`。
- 公开 `main` 与标签指向 `f6a97831b14d0cf44933c461fda7cd7872d16895`。公开 FH5 数据与包内初始快照逐字节一致。匿名下载的 APK 为 74,944,983 字节，SHA-256 为 `be4438e16b13cb91463e00216e485750b93973e53fcd2067eee311f3f0e21fcb`，校验文件与本地一致。

## v0.4.0 Android（2026-12-03）

- [v0.4.0](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.4.0) 提供 `Horizon-Link-v0.4.0-android.apk` 和 `SHA256SUMS.txt`。包版本 `0.4.0+7`，沿用备案证书，支持 `arm64-v8a`、`armeabi-v7a` 和 `x86_64`，最低 API 24、目标 API 36。[更新说明](releases/v0.4.0-android.md)
- 包含 FH6/FH5 三页同步切换、FH5 遥测、墨西哥四季地图、577 个社区地点及地标定位针。发布前开发者确认新增 FH5 地图、道路/赛道及社区地点素材已获公开分发授权。
- 标签与公开 `main` 指向审核后的 App 源码提交 `f6f787b9c62da13fa4bfddce8bd859f58926f5af`。通过公开 API 和匿名下载两次核对 APK 长度为 74,942,249 字节，SHA-256 为 `33c77da1d5f0a7dfef62ed7f0e0c010cc044fda66fe399bf197a9133224b6835`，校验文件也与本地一致。包内及公开政策版本均为 `2026-11-24.1`。

## v0.3.2 Android（2026-11-24）

- [v0.3.2](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.3.2) 提供 `Horizon-Link-v0.3.2-android.apk` 和 `SHA256SUMS.txt`。包版本 `0.3.2+5`，使用原备案证书签名。见 [Android 更新说明](releases/v0.3.2-android.md)。
- 新增「设置 → 关于与帮助 → 问题反馈」，包内与 [在线双语隐私告知](PRIVACY.md) 同为 `2026-11-24.1`。公开标签指向 `292fe5c0e049a4e7367309aa0daa70b73847b7b1`，公开附件的 SHA-256 已比对。COS 版本清单单独维护。

## v0.3.1 Android（2026-11-24）

- 「设置 → 关于与隐私」中的「开发者」默认折叠，点击展开或收起姓名。版本号为 `0.3.1+4`。见 [Android 更新说明](releases/v0.3.1-android.md)。
- [v0.3.1](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.3.1) 已作为 GitHub 正式最新版发布。APK 使用备案证书签名，随包提供 `SHA256SUMS.txt`。

## v0.3.0 Android（2026-11-23）

- [v0.3.0](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.3.0) 提供 `Horizon-Link-v0.3.0-android.apk` 和 `SHA256SUMS.txt`。见 [Android 更新说明](releases/v0.3.0-android.md)。
- APK 使用备案对应证书签名。已核对 `com.horizonlink.horizon_link`、`0.3.0+3`、最低 API 24、目标 API 36、三种 ABI 及合并后的权限。APK 为 68,471,082 字节，SHA-256 为 `6111ea1110f4831efe2abd7ed30b12ec0776aea2645972bfd6d947479718d058`。
- 腾讯云已核对备案号 `赣ICP备2026030532号-2A`、包名和证书指纹。正式构建使用 [双语隐私政策](PRIVACY.md)。真机安装和从调试签名迁移单独验收。

## 发布流程

1. 检查工作区、远端分支及已有标签，保留本地开发成果。审查待提交清单，排除 `.tools/`、`artifacts/`、构建输出、本地资料、存档和签名密钥。
2. 更新 README 和版本说明，运行 App 测试、Dart 静态分析及涉及工具的检查；具体结果记录在开发交接中。
3. 使用 `scripts/android/build_android_release.ps1` 构建正式 APK。脚本读取公开周内容 URL，经英文路径构建并暂存 APK。另核对正式证书、包信息和 SHA-256。
4. 有手机时，覆盖安装前读取当前存档基线；安装后比对设置、驾驶记录和同意状态。签名不一致时停止安装，不通过卸载清数据解决。
5. 核对本机源码后，用 `.tools/release/export_app_source.py` 导出 App 源码提交，逐项审核拟上传历史和路径，并比对签名包对应的 `flutter_app/` 源码。仅推送审核后的导出提交和标签。创建 GitHub 草稿 Release，上传 APK 与校验文件，核对标签、提交、附件大小与摘要后发布。不得覆盖已有标签或重复发布同名版本。

正式签名包使用 [Android 发行流程](ANDROID_RELEASE.md)，不能绕过该流程的资料和签名检查。上传 GitHub Release 不会更新 COS 每周内容，也不代表提交应用商店。

## v0.6.1 Android（2026-12-04）

[正式版下载](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.6.1) 对应0.6.1+12，FH5攻略顶部与FH6共用中英文说明。原备案签名三ABI；手机覆盖前后备份逐字节一致。公开main/tag为6da344e2ec0a8b0c1ba46983f6865875e80ed9f5。APK为75,126,223字节，SHA-256 bdf4112c6f1abcb28e091ff9adf764bf475e0d937c115daa5025efa264fd535a。[更新说明](releases/v0.6.1-android.md)

## v0.6.2 Android（2026-12-06）

[正式版](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.6.2)，0.6.2+17，白底图标及自由主题色。原证书三ABI，329项Flutter/分析/15工具及字体审计通过，手机覆盖与8段记录备份一致；附件匿名完整下载核对通过。公开main/tag与私有0.6为b0a3f94959c9d631a231c4e1727352b988478f3b。APK SHA-256 `a251dc7a4902351e4805b67659aac55100f5088813b3b9f83858d2e379f6efe0`。COS版本清单及网站/iOS另行同步。

## v0.6.3 Android（2026-12-06）

[正式下载](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.6.3)，0.6.3+18，18预设/圆角分组、小屏键盘及精确RGB修复、主题复用。公开main/tag和私有0.6为aa6db4011a52c4d2e894c81f5b8ed7156242e1ab。341项Flutter、分析、15工具及字体审计通过，原证书覆盖并保留实际8段记录/设置，附件匿名下载核对通过。APK SHA-256 `003342f9cc1925b3fb7f4dfd584f42454f405503e52552ab015fc3c027765045`。COS版本清单、网站、iOS及商店另行同步。[更新说明](releases/v0.6.3-android.md)


## v0.6.4 Android（2026-12-06）

[正式下载](https://github.com/h3049928398-stack/horizon-link-app/releases/tag/v0.6.4)，0.6.4+19，首次驾驶红线学习说明、独立标题及粗体学习方法；确认后全局一次，启动读档竞态已回归。公开main/tag及私有0.6为59a9c1ebb80851a531651a4adf4ebbcdbe360b73，352项Flutter、分析、15工具及字体审计通过。原证书三ABI覆盖升级，实际8段记录与设置备份逐字节一致。APK 75,405,115字节，SHA-256 `ef65c9050fb68d13f2a0b83422681b5d16386e9fe6913e024f8d222d9531945e`，APK/校验文件已匿名完整下载比对。[更新说明](releases/v0.6.4-android.md)。COS清单、网站、iOS及商店另行同步。
