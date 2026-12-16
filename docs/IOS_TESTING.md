# iPhone 构建与验收


## 环境与身份

- 最低 iOS 15，构建须完整 Xcode 与 iPhoneOS SDK 26+，并核对所选 Xcode 支持目标设备系统。Windows 无官方本机编译能力。
- 沿用 Flutter 3.47.8 / Dart 3.13.7、Python 3.10+，现有 Swift Package Manager 配置，不重建 ios 目录；实际要求 CocoaPods 时再按官方流程补齐。
- Apple 登录、验证码、信任、开发者模式及证书由用户在本机工具完成，不传入聊天、runner 或源码。保留固定 Team 与 Bundle ID，续签覆盖前导出有效备份，不卸载。
- Personal Team 的有效期和设备限制按操作当时 [Apple 说明](https://developer.apple.com/help/account/basics/about-your-developer-account) 核对，不把旧文档期限当作保证。

## 本机源码包与 Mac

Windows 根目录执行 `python scripts/ios/prepare_ios.py export`，生成当前工作树源码 ZIP 及逐文件 SHA-256。明确清单包含 App/测试/iOS/公开配置，不含密钥、手机数据、缓存或构建输出；ZIP 不是 IPA。

在 Mac 核对 `flutter doctor -v`、`xcodebuild -version`、`xcrun --sdk iphoneos --show-sdk-version`，解压源码后运行：

```sh
python3 scripts/ios/prepare_ios.py prepare --mode debug
open flutter_app/ios/Runner.xcworkspace
```

prepare 执行锁文件依赖安装及 config-only，不证明编译成功。脚本保留公开周内容/公告/车图 define；公开 metadata 可选，不传 Apple 凭据。

Xcode Runner 及 RunnerTests 选择本人的 Personal Team、固定且可用的 Bundle ID，连接并信任真实 iPhone，再 Run。脱离调试器启动使用 Profile/Release：

```sh
python3 scripts/ios/prepare_ios.py run --mode profile --device '<设备ID>'
python3 scripts/ios/prepare_ios.py build --mode release
```

build 只构建设备 .app，不导出或上传 IPA；签名先在 Xcode 配置成功。`--no-codesign` 产物不能直接安装。

## Windows 与手动云构建

`.github/workflows/ios-self-test.yml` 只通过 workflow_dispatch 触发，执行 `prepare_ios.py unsigned-ipa --mode release`，输出未签名真机 IPA 与摘要，产物保留 3 天。启动前核对用户授权、App-only 来源提交、SDK 和 GitHub 额度，不自动触发。

可信 Mac 也可执行同一命令。它重新编译并用 ditto 保留权限/框架链接封装 Payload，不把任意 .app 改名冒充 IPA。Windows 侧载工具按其官方说明由用户登录及签名，始终保持同一身份；不将账户交给聊天。官方环境资料见 [Flutter iOS](https://docs.flutter.dev/platform-integration/ios/setup)。

## 必须分别验收

- 原生编译/XCTest、签名、Profile/Release 冷启动、同身份覆盖后的实际备份与同意状态；Windows Flutter 不替代原生测试。
- 五栏选择、地图/攻略共享游戏、进入横屏/退出竖屏、左右横屏安全区、全屏长按两秒恢复及提前松手/移动/后台取消。
- iOS 26 原生玻璃底板/操作区、降低透明度实时回退、减少动态、系统深浅主题、中英文、大字及 VoiceOver；连接弹窗两按钮独立命中/取消/播报，键盘下操作可达。
- 隐私拒绝前不启动服务；撤回停止服务并清 WebView 数据，同时保留驾驶记录。安装版本和手动检查更新准确。
- Files 导出至实际文件提供者并读回；取消、非法/超大/非 UTF-8 拒收，旧 version 2 恢复后比较实际记录与设置。桥接使用 security-scoped URL、文件协调及忙碌保护。
- 仪表横屏、亮屏与退出/后台恢复自动锁定；全屏无永久返回图标，iOS 不要求 Android Toast。
- 换车近满屏车标→左上→车图文字及扫光，深浅色可见、减少动态静态回退、取消/全屏切换；车图离线与跨重启缓存、64 MiB 限制。
- HTTPS 周内容/公告/攻略/反馈、离线缓存、链接跳转与回执。公告驾驶期间延后，撤回停止请求，不改线上对象制造测试数据。
- 真实 LAN IPv4 单播 UDP：监听、收到数据报和字段正确分别检查；FH5/FH6、比赛/暂停/回溯、换挡学习与路线实际校准。USB 不转发 UDP，iOS 后台不承诺持续接收。

`NSLocalNetworkUsageDescription` 保留，不扩大任意 HTTP、位置/后台或组播权限。接收入站单播不一定触发本地网络提示，未见弹窗不能据此判失败，参阅 [Apple TN3179](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy)。
