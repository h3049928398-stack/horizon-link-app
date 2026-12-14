# FH5 遥测与墨西哥地图

在仪表盘、地图或攻略页顶部选择 **FH5**。三个页面共用同一选择，下次打开会恢复。FH5 复用五款内置仪表、自定义仪表、录制和道路导航。地图覆盖游戏本体的墨西哥区域。本次开发将 FH5 的攻略网页改为沿用 FH6 的小黑盒入口，下方继续显示墨西哥每周活动，并保留 Forza 新闻和地图参考。FH6 继续显示自己的日本地图与周活动。

## 节日播放列表

FH5 与 FH6 共用本周活动卡片、分类、手动刷新、缓存和地图定位操作。两款游戏的来源、缓存、修订与地图投影各自独立。FH5 当前活动的对应地点显示于墨西哥「本周活动」图层，过期内容可在攻略中作为上期参考阅读。

正式 Android `0.5.1+9` 中 FH5 读取独立 COS 对象 `weekly/fh5.json`，内置带小黑盒地址的 r2 作为离线参考。已核对新对象与网站只读地址都公开返回 r2，且与包内快照一致。旧版 `0.5.0+8` 继续按其包内配置读取原 GitHub 地址。安卓覆盖与公开发行见交接第 106–107 节，实车校准仍待核对。[活动内容维护](WEEKLY_CONTENT.md)

随包首批资料为 FH5 第 66 系列「赛道日」春季，从 `2026-11-26 14:30 UTC` 到 `2026-12-03 14:30 UTC`。包含 7 项活动，4 个参考点，其中两项劲敌的点位对应常设赛道，实际从游戏内节日播放列表进入。资料依据官方当期公告与社区周表，地点仍待实测。官方已预告随后轮换至节日主题，第 67 系列的 2026 年当周细目另行核对后写入公开数据。[Forza 第 66 系列公告](https://forza.net/news/forza-horizon-5-horizon-track-day-2026) · [第 66 系列春季周表](https://forzahorizonwiki.com/wiki/forza-horizon-5/series-66/spring-season/) · [更新内容说明](WEEKLY_CONTENT.md)

## Data Out

手机与游戏设备连在同一局域网。FH5 内打开「设置 → 抬头显示与游戏 → 数据输出」，启用后填写手机地址和应用的 UDP 端口（默认 `8000`）。切换游戏时，先停止上一款游戏的数据输出，再从当前游戏发送。两款游戏的常见数据包都是 324 字节，应用以手动选择为准。

Forza Support 的 FH5 修复记录确认 Steam 等平台具有 Data Out 遥测。官方公布的完整字段表适用于 FH6 或 Forza Motorsport。未找到 Forza Support 公布的 FH5 专属字段表。FH5 的菜单位置另与设备厂商的设置说明核对，FH5 的偏移与公开实包解析交叉核对。[FH5 官方修复记录](https://support.forza.net/hc/en-us/articles/4418548807699-FH5-Fixed-Issues) · [FH6 官方 Data Out](https://support.forza.net/hc/en-us/articles/51744149102611-Forza-Horizon-6-Data-Out-Documentation) · [Forza Motorsport 官方 Data Out](https://support.forza.net/hc/en-us/articles/21742934024211-Forza-Motorsport-Data-Out-Documentation) · [MOZA 的 FH5 配置说明](https://support.mozaracing.com/en/support/solutions/articles/70000625637-forza-horizon-4-5-telemetry-configuration) · [FH5 实包解析与偏移](https://github.com/bebulli/fh5-telemetry)

FH5 当前接受 324 字节小端 Dash。偏移 `232–243` 跳过，`PositionX/Y/Z` 从 `244` 开始，车速为 `256`，油门、刹车和挡位为 `315`、`316`、`319`。末字节不参与仪表解析。沿用字段有效性、收包超时、比赛及回溯判定规则。连接指示表示收到数据报。FH5 本机游戏比赛开始、完赛、回溯和车头方向待实测。

切换游戏会保存正在录制的片段，清除上一游戏的当前遥测、路线、车辆位置和自动赛事切换状态。接收端口沿用现有设置。新 FH5 记录按 FH5 底图回放，限转标定按游戏和车辆分别读取。设置及记录仍使用 version 2，缺少 `game` 按 FH6 读取，FH5 的标定键使用 `fh5:` 前缀。升级前导出备份，含 FH5 数据的备份使用支持 FH5 的版本恢复。

## 本机地图来源

本轮只读取 `E:\SteamLibrary\steamapps\common\ForzaHorizon5\media`。从 `Tracks/Hendrix/Ribbon_00/Hendrix_00.nav` 的 `WVAN 0x101` 读取 24,498 个三维节点、47,725 条有向路段和 50,430 条允许的路段连接。道路通过游戏文件中共享的节点连接，解析单行和左右转限制，保守排除立即掉头。动态道路状态及其他游戏通行规则待进一步校准。

四张 2048 × 2048 底图来自 `UI/Textures/Data_Bound/Map_Hendrix_{季节}.zip`。将拼接图与游戏概览层对比，各季平均通道误差为 2.508–2.827 / 255。1024 单位地图投影为 `u = 598.127 + 0.044417 × X`、`v = 563.950 − 0.044417 × Z`，以铺装道路影像拟合。实时位置、选点、路线、道路层及回放共用该投影，寻路使用游戏三维坐标。真实游戏车辆位置、Yaw 和底图的偏差待核对。

从 `OpenWorld/hendrix/AITracks/Route*.nav` 读出 261 个赛道几何起点，可按 Route ID 搜索或在「赛道」分类显示。实际赛事触发位置待核对。Hot Wheels 与 Rally Adventure 属于独立地图，本轮范围是墨西哥主地图。

重建命令使用本机已有 Python 与 Pillow，输出游戏资产来源指纹和拼接检查至 `artifacts/fh5-map-extraction.json`。底图及地图数据的权利归原权利人，解析器的 MIT 声明适用于解析器源码。2026-12-03，开发者确认 FH5 墨西哥底图、道路和赛道数据及社区地点的公开分发授权，随 Android `v0.4.0` 发行。[GitHub 发行记录](GITHUB_RELEASE.md)

```powershell
python scripts/maps/extract_fh5_map.py --media 'E:\SteamLibrary\steamapps\common\ForzaHorizon5\media'
```

## 地点与分类

默认「全部」显示 577 个社区地图地点，另有 261 个游戏赛道几何起点可从「赛道」分类或按 Route ID 搜索。和 FH6 共用分类快捷选项、多选筛选、搜索列表、重叠地点选择、单点高亮和导航入口。默认显示量及类别数量都按当前墨西哥数据计算。

墨西哥地标使用以特奥蒂瓦坎为灵感的砂岩色阶梯金字塔和赭色中轴台阶。地图定位针、分类筛选、地点列表及选点卡片都绘制此图案。定位针的尖端对应地点坐标。

| 地点 | 数量 |
| --- | ---: |
| 经验广告牌 | 200 |
| 快速旅行广告牌 | 50 |
| 车房宝物 | 14 |
| 房屋 | 7 |
| 地标 | 56 |
| 嘉年华 | 6 |
| 壁画拍照点 | 7 |
| 赛事、展示赛、故事、探险及竞技场入口 | 115 |
| 测速照相、测速区间、危险标志、漂移区间及开拓者特技 | 122 |

坐标和类别来自 Guides4Gamers 的墨西哥地图（119，版本 3，8192 × 4608）。用本机 `Hendrix_00.nav` 的铺装路和高速公路拟合该图坐标，再转换成游戏 X/Z。高度来自附近路网节点的估计。14 个车房宝物标记与本机 `Hendrix.track` 中最近的车房外观模型相距 2.4–34.3 米。导入保留各地点来源及验证状态，尚无实车测量。部分越野地点远离路网，应用沿用原有道路寻路规则。游戏官方成就页确认墨西哥的 250 块广告牌、14 个车房宝物和 7 栋玩家房屋。[社区地图](https://guides4gamers.com/forza-horizon-5/maps/mexico/) · [Forza 官方成就](https://forza.net/fh5achievements)

匹配本机 `EN.zip`、`CHS.zip` 中的地标、赛事、房屋及特技名称。广告牌按奖励和编号命名，车房宝物保留车型，壁画与少数缺少对应词条的地标补充中文名称。历届季节宝箱、任务内目标、开拓者终点和临时杂项保留在导入审计结果中。

如需重建，保存公开地图的 JSON 后执行下面命令。生成的 `community_places.json` 和赛道几何 `places.json` 独立，重提路网和赛道时保留已导入的社区地点。App 直接读取随包文件。导入审计为 `artifacts/fh5-place-import.json`。

```powershell
Invoke-WebRequest -Uri 'https://guides4gamers.com/json/map.2.0.php?id=119' -OutFile 'artifacts/fh5-g4g-mexico.json'
python scripts/maps/import_fh5_places.py --map-json artifacts/fh5-g4g-mexico.json --media 'E:\SteamLibrary\steamapps\common\ForzaHorizon5\media'
```

## 验证

Flutter 全量 300 项、Dart 静态分析和 984 字形审计通过。回归涵盖 FH5 固定字节偏移、本机 UDP 回环、地图包加载和道路寻路、三页同步、iOS 控件回调模拟、旧备份及回放。ARM64 调试 APK 已构建，包内 15 个地图文件与源码逐字节一致。ADB 未发现安卓设备。本机未运行 iPhone 构建或从 FH5 游戏采集 UDP。赛时切换、实际驾驶定位和设备横竖屏待真机验收。

地点分类加入后复跑 301 项 Flutter 全量回归、Dart 分析和 1139 字形审计。检查了默认总览数量、地点类别、多选后跨中英文搜索及选点卡片。ARM64 调试 APK 已重建并核对 16 个地图文件及中文字库，包内包含全部 577 个社区地点。


## 0.6.1 攻略页说明

FH5 攻略顶部共用 FH6 的中英文说明「季节赛、调校与探索攻略，在熟悉的作者页面里找到答案。」，两款游戏已在正式安卓手机确认显示，见交接第 112 节。
