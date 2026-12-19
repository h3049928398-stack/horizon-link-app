# vivo 基础推送

当前 vivo4.1.7.0 是唯一编入的厂商 SDK；已纳入 0.7。通知权限、应用偏好与其他厂商边界统一见 MULTI_VENDOR_PUSH.md，本页只维护 vivo 特有配置和约束。

## SDK与隐私

- 官方固定依赖 `vivo:vpush:4.1.7.0`，版本517；Maven仓 `https://repos.vivo.com.cn/maven/repository/external-lib/`，仅允许vivo组。
- 官方AAR与Maven缓存SHA256均为 `7a759ab6a23bf38210eed73377098a5ce6419e3417ed4d9003b4b1d6ca08fb3a`。保留原证书校验，未新增Flutter插件或下载工具链。
- [客户端集成](https://dev.vivo.com.cn/documentCenter/doc/365)、[接口](https://dev.vivo.com.cn/documentCenter/doc/364)、[合规指南](https://dev.vivo.com.cn/documentCenter/doc/879)、[SDK隐私政策](https://dev.vivo.com.cn/documentCenter/doc/878)。提供方维沃移动通信有限公司；处理应用基本信息、RegID、设备类型、系统类型/版本，用于通知及接口成功率统计。
- PrivacyBootstrap同意后才调用桥接；iOS/其他平台不调用，vivo适配器在非vivo/iQOO设备接触SDK前返回unsupported，统一通道选择见 MULTI_VENDOR_PUSH.md。不传驾驶数据/设置，不向开发者服务上传RegID，不记录token或通知内容。注册成功且取得有效 RegID 后，通过 SDK 订阅固定主题 `all_users`，已订阅时跳过。主题绑定失败不影响推送注册状态，下次成功注册时重试。关闭通知停用推送，撤回请求注销该设备注册。不使用别名或用户画像。
- 设置→通知→消息通知提供系统设置入口与应用开关；开关仅保存在Android私有SharedPreferences，不进version2备份。系统通知权限独立，注册成功不等于已收到通知。
- 撤回串行请求turnOffPush/deleteRegid，再initialize(privacy=false)；12秒超时/异常仍尝试关闭本地隐私开关，错误不显示成功。远端网络注销是请求，不保证离线时立即在服务端完成。代次保护阻止迟到回调覆盖新同意。
- 通知通过vivo系统通道接收，不新增驻留轮询；点击使用launcher Intent，已有进程收到vivo_push_messageId时退回根页/仪表盘。仅软件事件回归已验，实际通知送达与点击仍待。

## 本地构建

本机被忽略配置 `.tools/release/vivo-push.json` 使用 `appId`、`appKey`；或设置 `VIVO_PUSH_APP_ID`、`VIVO_PUSH_APP_KEY`（环境优先）。android-env.ps1加载scripts/android/vivo_push_env.ps1，原部署/英文镜像流程自动继承。不得把AppSecret加入此文件、Dart define、Manifest、Git或APK。正式Gradle入口要求有效客户端配置且沿用原生产密钥/元数据预检；缺一项失败。iOS不含SDK。

测试包使用原开发证书，仅用于云真机或明确独立测试环境，不可-r覆盖生产签名包。用户手机覆盖前须重新检查签名、实际version2与同意文件基线；不卸载清数据。

## 真实设备验收


每周活动继续现有 COS/缓存/六小时间隔，不因推送自动新增消息源。政策和 SDK 披露以 PRIVACY.md 为准，不在此复制过期版本号或发行流水。
