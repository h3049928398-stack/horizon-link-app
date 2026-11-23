# Horizon Link

给 FH6 玩家做的手机仪表盘、地图导航与遥测伴侣。用手机查看挡位、转速和驾驶数据，也可以查地点、规划路线，回看刚才的驾驶记录。

使用 Flutter 开发，目前主要支持 Android。界面提供中文和 English，底部是仪表盘、地图、攻略、设置四个入口。

## 下载与连接

在 [Releases](https://github.com/h3049928398-stack/horizon-link/releases) 下载 Android 测试包。当前版本为 **0.2.0+2**，要求 Android 7.0 及以上。当前 Release 测试包未包含 main 新增的自定义仪表功能。

测试包使用调试签名，文件名带有 `debug`，适合体验和联调。它还不是商店发行包；真实 FH6 数据包的字段偏移、比赛状态和地图坐标仍待实车核对。收到数据时亮起的「已连接」只表示手机收到了 UDP 数据报。

安装后，在设置里查看三步连接教程。手机和运行游戏的电脑需要处于可互通的局域网，在游戏 Data Out 中填写手机 IP 和端口；默认端口为 `8000`。USB 线用于安装和调试，不会自动转发游戏遥测。

已有记录时，建议先到「设置 → 数据备份与恢复」导出备份。签名不一致时不要直接卸载旧版，先保留数据并核对安装包来源。

## 能做什么

- **五款驾驶仪表**：基础、专业、GT 竞速、耐力赛、拉力赛。进入驾驶页横屏显示，退出恢复竖屏；纯仪表全屏隐藏操作控件，长按两秒或按返回键恢复工具栏；换挡灯跟随 UDP 的 `EngineMaxRpm`。
- **自定义仪表**：复制 App 提供的 AI 提示词，生成并粘贴 JSON 布局，经过本地检查和预览后保存多套外观。不执行脚本，也不接入 AI 服务；详见 [自定义仪表说明](docs/CUSTOM_DASHBOARDS.md)。
- **赛事仪表切换**：在驾驶偏好选择进入赛事时使用的仪表，默认专业仪表；可不切换，也可选择自定义方案。赛事结束恢复赛前仪表，手动切换会接管。
- **地图和路线**：四季底图、三维路网、地点分类与中英文搜索，支持 A* 寻路、转弯提示和偏航重算。选点会放大并隐藏其他标记，取消后恢复筛选。
- **驾驶记录**：手动录制和独立的自动录制开关，本地保存最近 8 段记录，每段最多 12,000 个采样。可以看统计、曲线，以及横屏轨迹与驾驶输入同步回放。
- **攻略和每周活动**：小黑盒原站阅读器、My Forza 浏览器入口、远端 JSON 活动更新与离线缓存。攻略地址可以随每周快照更新，活动可定位到地图。
- **本地数据管理**：设置、自定义方案与记录支持 JSON 备份、恢复和单条删除。首次启动先显示隐私告知，撤回同意保留原记录。支持深色、浅色和跟随系统主题。

App 不生成虚拟遥测或模拟比赛。没有有效数据时显示等待状态；暂停、回溯和断流不会直接当成完赛，也不会补造最终名次。

## 地图与数据说明

地图包含 38,473 个道路节点、71,222 条有向路段、795 个社区地点，以及 170 个赛道几何起点。社区地点和底图投影仍需游戏实测，赛道几何首点也不等于已确认的赛事报名点。来源与精度见 [地图数据说明](docs/MAP_DATA.md)。

每周内容通过公开 HTTPS JSON 读取并独立缓存。启动、进入相关页面和恢复前台时，按上次成功检查后的 6 小时间隔检查；手动刷新可立即请求。它没有后台推送，也不会在页面驻留时定时轮询。维护方式见 [每周内容](docs/WEEKLY_CONTENT.md)。

## 从源码运行

手机工程位于 `flutter_app/`。本机工具链为 Flutter 3.47.8 / Dart 3.13.7；其他电脑需自行准备兼容的 Flutter、Android SDK 和 JDK，再安装锁文件中的依赖。

```powershell
cd flutter_app
flutter pub get
flutter test --no-pub
dart analyze
flutter run --dart-define=WEEKLY_CONTENT_URL=<公开的HTTPS内容地址>
```

公开内容地址保存在 [`config/weekly-content.json`](config/weekly-content.json)。直接运行或构建时需要通过 `WEEKLY_CONTENT_URL` 传入；没有配置时，每周内容显示未配置，其他功能仍可使用。

已有 Windows 本机环境使用根目录 `flutter.ps1` 和 `android-env.ps1`。安卓部署入口会读取每周内容配置，并经英文路径暂存 APK：

```powershell
./scripts/run_android_debug.ps1
```

详细步骤见 [Android 调试](docs/ANDROID_DEBUG.md)。iOS 工程已保留，但尚未编译、签名或上机验证。Flutter Web 可用于界面预览，不能接收原生 UDP，也不能代表手机端验证。

## 开发文档与许可

[文档目录](docs/README.md) · [仪表布局](docs/DASHBOARD_LAYOUTS.md) · [Android 发行准备](docs/ANDROID_RELEASE.md)

仪表和图标主要由 Flutter 绘制。字体使用 Noto Sans SC、Barlow Condensed 的衍生子集，随包保留 SIL OFL；地图解析器的 MIT 声明及依赖许可也随包提供，可在设置中查看。详见 [字体许可](docs/FONT_LICENSES.md)、[开源声明](docs/OPEN_SOURCE_NOTICES.md) 和 [地图素材来源](flutter_app/assets/map/NOTICE.txt)。各素材按其原有许可使用。
