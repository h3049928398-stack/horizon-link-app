# Android 多厂商通知

## 当前权限行为与接入边界

首次隐私同意后，在 SDK 启用前自动尝试一次 Android13+ 通知权限；拒绝/未授权同步关闭应用消息通知偏好并持久化，重启不重复自动申请。既有明确关闭不自动申请；手动开启可再申请，系统阻断/永久拒绝可进入系统设置。恢复前台发现系统关闭时同步关应用开关，不因系统恢复允许自动替用户开启。Android12及以下读取真实系统状态，不伪造弹窗。

设置独立“通知→消息通知”：行打开本 App 系统通知设置，右侧开关控制应用偏好；系统阻断仍可关闭应用偏好。iOS 不显示该 Android 分组，未增加 APNs。backendTouched 持久标记区分首次拒绝未接触 SDK 与跨进程待清理注册；撤回须兼容仅有 vivo_push.enabled 的旧偏好。


## 条件源码与SDK

| 通道 | 条件源码 | 本轮核对的官方接入要求 | 尚待 |
| --- | --- | --- | --- |
| vivo/iQOO | main/VivoPushBridge | 4.1.7.0，原本地配置保留 | 真实通知送达/点击 |
| 小米/Redmi/POCO | src/pushXiaomi | 原版大陆AAR，MiPushClient.registerPush/unregisterPush，Receiver异步结果 | SDK下载、版本/SHA及地区ROM确认、平台注册/准入和编译 |
| 华为Android HMS | src/pushHuawei | HMS6.13.0.301；AGC1.9.6.300；agconnect-services.json、APPID、实际签名SHA256；token自动初始化false，后台getToken/deleteToken | 平台配置、插件/AGP兼容与实际SDK/合并Manifest审查 |
| 荣耀Android | src/pushHonor | com.hihonor.mcs:push:10.0.31.302；asplugin2.0.1.300；mcs-services.json及签名；延迟init(false) | 平台权益/配置、编译和实机 |
| OPPO/realme/一加 | src/pushOppo | 官方4.0.0本地AAR；AppKey+客户端AppSecret；四参数onRegister；单在途注册/注销 | 官方原包、平台准入/凭据、编译和实机 |

SDK按Build.MANUFACTURER匹配一个通道，不从网上动态下载SDK。没有编入/配置的通道返回unconfigured，系统通知权限管理仍可使用。老荣耀使用华为厂商标识时进入HMS路线，真正可用性仍需相应设备确认。其他Android品牌仅提供系统通知管理，未加入FCM或自建长连接。

官方原始资料：[小米AAR与API](https://dev.mi.com/xiaomihyperos/documentation/detail?pId=1544)、[小米下载](https://admin.xmpush.xiaomi.com/zh_CN/mipush/downpage)、[小米合规](https://dev.mi.com/xiaomihyperos/documentation/detail?pId=1535)、[小米隐私](https://dev.mi.com/xiaomihyperos/documentation/detail?pId=1534)；[华为Token](https://developer.huawei.com/consumer/en/doc/hmscore-guides/android-client-dev-0000001050042041/)、[华为版本](https://developer.huawei.com/consumer/en/doc/development/HMSCore-Guides/android-app-version-0000001074227861)、[AGC插件](https://developer.huawei.com/consumer/en/doc/appgallery-connect-guides/agc-get-started-android-0000001058210705/)；[荣耀接入](https://developer.honor.com/cn/docs/11002/guides/intergrate)、[荣耀API包](https://developer.honor.com/cn/docs/11002/reference/android-package-summary)、[荣耀合规](https://developer.honor.com/cn/docs/11002/guides/sdk-compliance-instructions)、[荣耀隐私](https://developer.honor.com/cn/docs/11002/guides/sdk-data-security)；[OPPO4.0.0版本](https://open.oppomobile.com/documentation/page/info?id=11219)、[OPPO接入](https://open.oppomobile.com/documentation/page/info?id=11221)、[OPPO API](https://open.oppomobile.com/documentation/page/info?id=13776)、[OPPO合规](https://open.oppomobile.com/documentation/page/info?id=11229)。

## 本地配置与激活检查

复制push-channels.template.json到被忽略的 `.tools/release/push-channels.json` 后填写真实配置；enabled默认false。不把凭据/厂商配置文件、AAR或SDK下载产物提交。`scripts/android/push_channels_env.ps1`由android-env.ps1加载，环境变量优先；相对SDK/配置路径以该私有JSON所在目录解析。

- HL_PUSH_XIAOMI/HUAWEI/HONOR/OPPO=1才加入对应源码与依赖。
- 小米：HL_XIAOMI_PUSH_APP_ID / PUSH_APP_KEY（均带HL_XIAOMI_前缀）、SDK_PATH、SDK_VERSION、SDK_SHA256。无可核最新版时不填假版本或第三方Maven。
- OPPO：HL_OPPO_PUSH_APP_KEY / PUSH_APP_SECRET、SDK_PATH、SDK_VERSION、SDK_SHA256。源码对应4.0.0；必须拿原版AAR编译核接口。**此AppSecret是官方客户端凭据；MasterSecret只用于服务端。**小米AppSecret、vivo AppSecret也不进入客户端。
- 华为：HL_HUAWEI_PUSH_APP_ID、HL_HUAWEI_CONFIG_FILE。荣耀：HL_HONOR_CONFIG_FILE。prepare_android_build_workspace.ps1只向新的英文构建副本复制对应官方JSON；源目录和Git不放配置文件。通过原Profile/发行英文镜像流程构建。
- Gradle检查启用通道所需输入、本地AAR存在和SHA256，不使用占位配置。首次激活后必须实际编译、检查merged Manifest/自动初始化Provider、客户端配置/签名/权限、同意前零初始化及撤回/重连，当前默认包通过不代表条件源码通过。
- 在真实平台核对包名/签名、服务准入与分类；小米公开流程、OPPO正式通知权限存在主体/上架条件，不能承诺当前个人主体均能开通。荣耀个人账号权益亦需实际核准。华为Android HMS不支持以APK代替纯鸿蒙NEXT应用。
- 首次启用其他SDK前补齐包内和线上隐私清单、SDK主体/数据/用途/隐私链接，并提高policyVersion。当前政策2026-12-09.1仅披露实际打包的vivo，**不得直接以该政策发布新增SDK版本**。
- 基础接入不含开发者Token上传服务或运营发送后台；SDK token不写日志、不经Dart或开发者服务器上传。后续只能对明确的测试设备定向验收，不向真实用户发测试消息。

## 验证边界

