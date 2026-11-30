# FH5 遥测与墨西哥地图

在仪表盘、地图或攻略页顶部选择 **FH5**。三个页面共用同一选择，下次打开会恢复。FH5 复用五款内置仪表、自定义仪表、录制和道路导航。地图覆盖游戏本体的墨西哥区域。攻略提供 Forza 官方入门指南和地图参考。FH6 继续使用日本地图、小黑盒攻略及其每周活动。

## Data Out

手机与游戏设备连在同一局域网。FH5 内打开「设置 → 抬头显示与游戏 → 数据输出」，启用后填写手机地址和应用的 UDP 端口（默认 `8000`）。切换游戏时，先停止上一款游戏的数据输出，再从当前游戏发送。两款游戏的常见数据包都是 324 字节，应用以手动选择为准。

Forza Support 的 FH5 修复记录确认 Steam 等平台具有 Data Out 遥测。官方公布的完整字段表适用于 FH6 或 Forza Motorsport。未找到 Forza Support 公布的 FH5 专属字段表。FH5 的菜单位置另与设备厂商的设置说明核对，FH5 的偏移与公开实包解析交叉核对。[FH5 官方修复记录](https://support.forza.net/hc/en-us/articles/4418548807699-FH5-Fixed-Issues) · [FH6 官方 Data Out](https://support.forza.net/hc/en-us/articles/51744149102611-Forza-Horizon-6-Data-Out-Documentation) · [Forza Motorsport 官方 Data Out](https://support.forza.net/hc/en-us/articles/21742934024211-Forza-Motorsport-Data-Out-Documentation) · [MOZA 的 FH5 配置说明](https://support.mozaracing.com/en/support/solutions/articles/70000625637-forza-horizon-4-5-telemetry-configuration) · [FH5 实包解析与偏移](https://github.com/bebulli/fh5-telemetry)

FH5 当前接受 324 字节小端 Dash。偏移 `232–243` 跳过，`PositionX/Y/Z` 从 `244` 开始，车速为 `256`，油门、刹车和挡位为 `315`、`316`、`319`。末字节不参与仪表解析。沿用字段有效性、收包超时、比赛及回溯判定规则。连接指示表示收到数据报。FH5 本机游戏比赛开始、完赛、回溯和车头方向待实测。

切换游戏会保存正在录制的片段，清除上一游戏的当前遥测、路线、车辆位置和自动赛事切换状态。接收端口沿用现有设置。新 FH5 记录按 FH5 底图回放，限转标定按游戏和车辆分别读取。设置及记录仍使用 version 2，缺少 `game` 按 FH6 读取，FH5 的标定键使用 `fh5:` 前缀。升级前导出备份，含 FH5 数据的备份使用支持 FH5 的版本恢复。

## 本机地图来源

本轮只读取 `E:\SteamLibrary\steamapps\common\ForzaHorizon5\media`。从 `Tracks/Hendrix/Ribbon_00/Hendrix_00.nav` 的 `WVAN 0x101` 读取 24,498 个三维节点、47,725 条有向路段和 50,430 条允许的路段连接。道路通过游戏文件中共享的节点连接，解析单行和左右转限制，保守排除立即掉头。动态道路状态及其他游戏通行规则待进一步校准。

四张 2048 × 2048 底图来自 `UI/Textures/Data_Bound/Map_Hendrix_{季节}.zip`。将拼接图与游戏概览层对比，各季平均通道误差为 2.508–2.827 / 255。1024 单位地图投影为 `u = 598.127 + 0.044417 × X`、`v = 563.950 − 0.044417 × Z`，以铺装道路影像拟合。实时位置、选点、路线、道路层及回放共用该投影，寻路使用游戏三维坐标。真实游戏车辆位置、Yaw 和底图的偏差待核对。

从 `OpenWorld/hendrix/AITracks/Route*.nav` 读出 261 个赛道几何起点，可按 Route ID 搜索或在「赛道」分类显示。普通全图优先显示道路，底部「浏览 261 个地点」可打开赛道列表。赛道几何起点的实际赛事触发位置待核对。范围为墨西哥主地图，Hot Wheels、Rally Adventure 及 FH5 收藏品和每周清单尚未接入。

重建命令使用本机已有 Python 与 Pillow，输出游戏资产来源指纹和拼接检查至 `artifacts/fh5-map-extraction.json`。底图及地图数据的权利归原权利人，解析器的 MIT 声明适用于解析器源码。资产随本地开发包使用，公开分发前按发行清单核对素材范围。

```powershell
python scripts/extract_fh5_map.py --media 'E:\SteamLibrary\steamapps\common\ForzaHorizon5\media'
```

## 本轮验证

Flutter 全量 300 项、Dart 静态分析和 984 字形审计通过。回归涵盖 FH5 固定字节偏移、本机 UDP 回环、地图包加载和道路寻路、三页同步、iOS 控件回调模拟、旧备份及回放。ARM64 调试 APK 已构建，包内 15 个地图文件与源码逐字节一致。ADB 未发现安卓设备。本机未运行 iPhone 构建或从 FH5 游戏采集 UDP。赛时切换、实际驾驶定位和设备横竖屏待真机验收。
