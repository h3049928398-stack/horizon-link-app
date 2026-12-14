# vivo基础推送与导航验收（0.6.6+21）

## 2026-12-09 0.6.8首次通知授权更新

当前0.6.8+23：通知入口为设置独立“通知→消息通知”。首次隐私同意后先申请Android13+系统通知权限，再按授权和偏好启用SDK；拒绝/未授权关应用偏好，重启不再自动弹出。未曾启用且首次拒绝不碰SDK，曾启用的跨进程注册在撤回时仍清理（backendTouched持久标记）。Android12及以下无此标准运行时弹窗；系统已允许不重弹。X90看到已允许/手动关/撤回，未验真实首启拒绝、送达或点击；见交接145。


本轮范围及实际证据见开发交接第143节。只在0.6维护分支实施，没有向0.7或ios合并。每周活动仍使用原有COS/缓存/六小时间隔，不因接入推送自动新增消息源。

## SDK与隐私

- 官方固定依赖 `vivo:vpush:4.1.7.0`，版本517；Maven仓 `https://repos.vivo.com.cn/maven/repository/external-lib/`，仅允许vivo组。
- 官方AAR与Maven缓存SHA256均为 `7a759ab6a23bf38210eed73377098a5ce6419e3417ed4d9003b4b1d6ca08fb3a`。保留原证书校验，未新增Flutter插件或下载工具链。
- [客户端集成](https://dev.vivo.com.cn/documentCenter/doc/365)、[接口](https://dev.vivo.com.cn/documentCenter/doc/364)、[合规指南](https://dev.vivo.com.cn/documentCenter/doc/879)、[SDK隐私政策](https://dev.vivo.com.cn/documentCenter/doc/878)。提供方维沃移动通信有限公司；处理应用基本信息、RegID、设备类型、系统类型/版本，用于通知及接口成功率统计。
- PrivacyBootstrap同意后才调用桥接；iOS/其他平台不调用，非vivo/iQOO设备原生在接触SDK前返回unsupported。不传驾驶数据/设置，不向开发者服务上传RegID，不记录token或通知内容。不使用别名、标签、画像。
- 设置→关于与帮助→vivo消息通知支持关闭/重试；开关仅保存在Android私有SharedPreferences，不进version2备份。系统通知权限独立，注册成功不等于已收到通知。
- 撤回串行请求turnOffPush/deleteRegid，再initialize(privacy=false)；12秒超时/异常仍尝试关闭本地隐私开关，错误不显示成功。远端网络注销是请求，不保证离线时立即在服务端完成。代次保护阻止迟到回调覆盖新同意。
- 通知通过vivo系统通道接收，不新增驻留轮询；点击使用launcher Intent，已有进程收到vivo_push_messageId时退回根页/仪表盘。仅软件事件回归已验，实际通知送达与点击仍待。

## 本地构建

本机被忽略配置 `.tools/release/vivo-push.json` 使用 `appId`、`appKey`；或设置 `VIVO_PUSH_APP_ID`、`VIVO_PUSH_APP_KEY`（环境优先）。android-env.ps1加载scripts/android/vivo_push_env.ps1，原部署/英文镜像流程自动继承。不得把AppSecret加入此文件、Dart define、Manifest、Git或APK。正式Gradle入口要求有效客户端配置且沿用原生产密钥/元数据预检；缺一项失败。iOS不含SDK。

测试包使用原开发证书，仅用于云真机或明确独立测试环境，不可-r覆盖生产签名包。用户手机覆盖前须重新检查签名、实际version2与同意文件基线；不卸载清数据。

## 检查与发行缺口

374项Flutter、Dart分析及1162中文字形/许可通过；X90 Android14确认FH6/FH5断连弹窗、推送注册/关闭/重开与撤回返回告知页。通知实际送达/点击、跨重启开关、生产原签名覆盖、持续UDP和iPhone未验。云真机会话已结束，历史APK仍可供用户继续测试。

推送服务申请当前审核中/受限，未发送测试或正式用户消息。审核记录实际驳回还包含商店截图横竖朝向不统一；本轮没有替换商店截图或重新提交审核。正式发布前同步线上政策2026-12-09.1（并核实际生效日期/网页说明）、检查推送权限/通知分类、仅向指定测试设备发测试消息（官方要求pushMode=1）、验真实收信和点击、按原签名构建。不要把注册成功当推送全部链路通过。


## 2026-12-09 0.6.7通知分组补充

旧“设置→关于与帮助→vivo消息通知”现改为独立“通知→消息通知”。统一行提供系统通知设置和应用开关，系统阻断不再隐藏应用偏好。vivo仍是唯一实际打包SDK，Android13权限改为点击开启时申请；其他厂商源码按配置条件准备，未编译联调。详见 [多厂商专项](MULTI_VENDOR_PUSH.md) 与交接144，前节0.6.6界面是历史。
