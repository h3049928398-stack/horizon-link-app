# 驾驶统计车辆数据预研

## 2026-12-07 车标高清资源与浅色策略（0.7.6+23）

本轮不改车辆目录、COS图片或缓存。新增scripts/assets/prepare_brand_emblems.py与7项回归，只处理已有95个品牌码，从FH6 media/Stripped/RC*HiRes.zip的L_Manu_Logo_<CODE>.swatchbin校验burG/BC7及块长度后解码原生RGBA。95张PNG共4,617,177字节（旧1,095,352），最大宽650、高611；GR/EUN也有可靠L源且版式与原图核对一致，全部升级，不新增品牌关联。独立95项RGBA逐字节/alpha逐像素、边界/摘要验证0问题。

assets/brands/presentation.json约20KiB，记录原尺寸、alpha≥32主体边界和lightTint/lightOutline。按alpha≥128像素统计，RGB通道差>20判有彩、minRGB≥220判白；tint要求有彩≤0.5%、白≥70%、亮度P10≥190，共25；其余白≥3%用原图后细alpha外边，共53；另17不处理。金属灰/黑色标志不强制染色，彩色原图RGB不变。浅色tint为#19212B，深色保留PNG；描边跟随显示倍率补偿约1逻辑像素。处理均在Flutter呈现层，PNG保留原色。

审计artifacts/brand-intro-20261207/{asset-audit,independent-asset-verification}.json含原档案/成员/源及PNG摘要、尺寸/alpha、灰阶直方图与规则。重建先完成原prepare_vehicle_presentation.py，再运行新prepare_brand_emblems.py，以免旧脚本把高清PNG覆回普通尺寸；不修改原游戏。完整动画/验证和未验真机见交接141与动画专项；旧95张220×184/1MiB的记录仅为历史。

## 2026-12-07 高清车图小更新（0.7.5+22）

读取条件：此版本所有列表/详情/换车图均使用同一个hd-v1高清URL，先内存、再磁盘、最后联网；列表小图只在本机缩小解码，不另外下载旧低清文件。旧512地址仅供仍配置旧前缀的旧版本读取。高清失败、离线且缓存未命中或资源缺失时显示占位，不自动回退旧低清地址；未配置前缀也不请求图片。

- 用户明确选择小更新。`scripts/assets/prepare_hd_car_images.py` 只读两款原始 `Stripped/RC*HiRes.zip`，按现有 `thumbnail:true` 白名单生成 FH5 931 / FH6 704，共1635张原生1340×752静态透明WebP。本轮全部quality90、原alpha逐像素相等，没有放大、裁切或生成替代图。总147,962,858字节，中位数89,436，P95 115,418；FH5花车3634/9005分别311,120/331,456字节，为保留清晰度允许单图最大384KiB。
- COS新前缀为 `https://horizon-link-content-1523285230.cos.ap-guangzhou.myqcloud.com/cars/hd-v1/`，仍按游戏/编号取图。Edge控制台两批上传任务均成功，设置为标准存储、公有读私有写、Content-Type=image/webp。旧 `cars/fh5/` 与 `cars/fh6/` 不覆盖，供仍只接受512尺寸的旧App使用。公网逐项检查与最终包检查见交接139及 `artifacts/car-high-resolution-20261207/`。
- App维持按需请求，不批量下载1635张。单图校验提高至1340×752/384KiB，磁盘JSON封装上限550KiB，总磁盘LRU仍64MiB；完整URL隔离新旧缓存，因此升级后首次需要下载高清版本，之后可跨重启复用，系统清理缓存或LRU逐出后需重新下载。编码内存缓存仍20项/2MiB、请求并发3/排队24。
- 列表、详情及换车动画共用高清加载器，并按实际显示宽度/像素比解码；主体布局计入透明边界放大倍率，最大原生宽1340。两款1635条thumbnailBounds重新从高清alpha≥32生成，动画原图比例改1340/752。剔除thumbnailBounds后，两份目录全部字段与修改前相等，名称/品牌/编号/brandIcon未变。
- 本地审计 `audit.json`、`independent-verification.json` 记录逐文件原档案/成员、源和WebP摘要、尺寸/alpha/边界及编码参数。重建命令：`python scripts/assets/prepare_hd_car_images.py --fh5-media E:/SteamLibrary/steamapps/common/ForzaHorizon5/media --fh6-media D:/SteamLibrary/steamapps/common/ForzaHorizon6/media --output artifacts/car-high-resolution-20261207`。若重建品牌/边界，原prepare_vehicle_presentation.py的 `--thumbnails` 应指向高清导出的 `staged`，不要再用旧低清暂存。
- 下列只读核对和512车图描述为本次接入前的历史。当前版本和验收以本节及交接139为准；存档version2、隐私政策2026-12-05.2、网络服务域名及按需触发规则不变。

## 2026-12-07 高清车图只读核对

- FH5实际原资源路径为 `E:/SteamLibrary/steamapps/common/ForzaHorizon5/media`。此前“FH5当前没有原资源”的判断误查了D盘同名残留目录，本次纠正；没有重新安装/下载游戏，也没有修改品牌或车型目录。
- 读取47个 `Stripped/RC*HiRes.zip`，找到932个 `Thumbnail_<编号>_Big.swatchbin`，全部为1340×752。所有burG/BC7头及预期块长度检查通过；1006 FXX、1007 CCGT、260 911 Carrera RS三张实际解码通过。现有可展示的931个FH5车图编号全部有高清对应，额外一项为排除展示的NULL占位；9006 Flatbed Truck仍无图。
- FH6同样只读核到705个1340×752高清资源，包含原有特殊/占位条目；当前暂存供COS使用的两款车图均512×287。这里只确认高清来源，不代表已导出/上传/接入高清加载，也不改变现有图片校验、内存/磁盘限额或主体边界元数据。
- FH5本轮数据与解码样例记录 `artifacts/fh5-high-resolution-20261207/audit.json`。没有改App、用户存档、COS、安装包或发行版本，没有提交或推送。

## 2026-12-06 换车动画主体边界与离线品牌标志

- 未发行0.7.4+21候选：目录增加可选thumbnailBounds/brandIcon供动画展示。保留原车型、中文品牌、brand标识和目录编号；不是备份或遥测字段。列表/详情继续显示原图，只有换车展示按主体布局，保留原柔和阴影。
- scripts/assets/prepare_vehicle_presentation.py读取既有暂存COS WebP的alpha≥32可见范围，归一化后写回两款目录（FH6 704，FH5 931），不处理NULL/缺图；当前1635张均512×287。前缀URL或图源变化时重新生成匹配的资源元数据。
- 本机FH6 media/Stripped/RC*.zip的Manu_Logo_*.swatchbin有95张独立原标志（非HiRes版本），校验burG/BC7块长度后解码原生RGBA为assets/brands/*.png，原图及alpha保留，共1,095,352字节。Explicit canonical品牌映射在脚本中；不从车型前缀推测品牌。当前FH6全部689辆已知品牌车辆可关联，FH5 797辆；44种FH5品牌无当前原标志，留空不借用其他标志。未知品牌/编号不显示标志。
- 资源声明在assets/brands/NOTICE.txt，品牌商标仍归原权利人；这是游戏原资源来源说明，不声称开放许可或官方App。所有游戏档案只读；无上传、COS改动、新依赖或联网来源，原2MiB/20项车图内存上限及64MiB磁盘缓存不变。
- 先按原extract_car_assets.py生成基础目录，再运行：`python scripts/assets/prepare_vehicle_presentation.py --media <FH6的media目录> --thumbnails artifacts/data-page-layouts/staged-cos --audit artifacts/vehicle-change-large/presentation-assets.json`。需要本机已有Pillow，不联网安装。源归档/成员/SHA-256、覆盖率及未覆盖品牌写入本地审计，禁止把其当原游戏实车校准。
- 主体80%/停靠74%（高车优先完整显示）、停靠后左上标志及最新验证见 [换车动画](VEHICLE_CHANGE_ANIMATION.md) 与交接135最新补充。

2026-12-04，从本机 Steam 安装只读核对车辆编号、车型和缩略图。检查范围为此时安装的游戏资源。

| 游戏 | `Data_Car.str` 与 `.carbin` 共同编号 | 有原车缩略图的编号 | `List_CarMake.str` 厂牌条目 |
| --- | ---: | ---: | ---: |
| FH6 | 705 | 705 | 96 |
| FH5 | 933 | 932 | 136 |

- `media/Stripped/StringTables/{EN,CHS,CHT}.zip` 的 `Data_Car.str` 含 `IDS_DisplayName_<编号>` 和 `IDS_ModelShort_<编号>`。FH5 为 STR v4，FH6 为 STR v8。`media/Cars/<车型资源>.zip` 内 `.carbin` 的编号与字符串表完全匹配，两款游戏使用各自的编号空间。资源表含交通车、占位条目和特定任务车辆，可玩车型总数需另行确定。
- `media/Stripped/RC*.zip` 内 `Thumbnail_<编号>_Big.swatchbin` 可解码为带透明通道的 BC7 车辆图，常规尺寸 670×376，高分辨率 1340×752。FH6 另有 `media/UI/Textures/OfflineThumbnails.zip`，156 张 WebP 对应 130 个编号并含变体。FH5 唯一缺图编号 `9006` 为 Flatbed Truck，`1215` 为存在图片的 NULL CAR。样例包括 FH6 `1034` Toyota Celica GT-Four ST205、FH5 `1006` Ferrari FXX 和 `1007` Koenigsegg CCGT。
- FH5 相机配置以 `ordinal` 标记其中 822 个有图编号。FH6 安装包的 UI 使用 `CarOrdinalConverter` 查询车型数据，官方协议把 `CarOrdinal` 定义为品牌和车型的唯一编号。两款游戏尚待用真实 UDP 对照已知车辆实测。[FH6 官方 Data Out](https://support.forza.net/hc/en-us/articles/51744149102611-Forza-Horizon-6-Data-Out-Documentation)
- 本机厂牌字符串表按独立厂牌编号索引。车型文件前缀存在复用，不能作为正式品牌字段。FH5 官方公开车辆表可按编号、名称核对品牌，FH6 官方表有分列品牌和车型名称，需结合本机编号和变体逐条匹配。完整品牌关联仍待核对。[FH5 官方车辆表](https://forza.net/fh5cars) · [FH6 官方车辆表](https://forza.net/fh6cars)

备选页面为紧凑列表、双列车库、总览与入口。三种方案均在底栏中间增加「数据」，共用游戏选择，品牌筛选和三种排序都在驾驶统计内。现有轨迹回放、曲线和导出属于驾驶遥测。布局预览使用本机少量缩略图与示例时长，已检查两种浏览器宽度下的切换、筛选、排序和图片解码。原型与本地审计保存在忽略目录 `artifacts/`。

## 实装与数据边界

- 「数据」为底部中间标签。总览显示当前游戏的累计时长、开过的车辆数，以及驾驶统计与驾驶遥测入口。统计页左上返回总览，右上在双列车库和紧凑列表之间切换。默认双列，布局偏好随备份保存。品牌及排序在切换布局时保留，品牌只从当前游戏有统计记录的已知品牌中列出。驾驶工具内的遥测快捷入口保留曲线、导出、回放以及原来的横竖屏切换。
- 每款游戏按 UDP `CarOrdinal` 独立累计，不要求开启录制。相邻已接受的帧必须同车、能判定在驾驶且车速至少 0.5 m/s，数据时间和接收时间的连续间隔均不超过一秒。暂停、断流、换车、切游戏、切后台、回溯等中断将清除计时基线。占位编号 1215 排除，未识别的正数编号可显示编号和时长。
- version 2 新增顶层 `drivingStats`，按游戏与车型保存正整数毫秒。缺键时从仍保留的实况 UDP 记录中估算连续有效区间，只回填当前样本能证明的部分。后续存档写入统计键，防止重算。删除录像不扣除独立统计，导入备份会替换统计；旧系统导出过的设置和记录继续兼容。
- 随包目录收录 FH5 933 个编号、902 个已核实品牌，FH6 705 个编号、689 个已核实品牌。未核实品牌留空。这些条目包含特殊/交通车辆及占位。目录在 App 内按游戏读取，品牌和排序不依赖联网。
- 配置 `config/weekly-content.json` 的可选 `carThumbnailBaseUrl`，或 debug 参数 `-CarThumbnailBaseUrl`，可以将 `CAR_THUMBNAIL_BASE_URL` 传给候选。键格式为 `<前缀>/fh5/<编号>.webp` 和 `<前缀>/fh6/<编号>.webp`。列表按需加载有图的已驾驶车型，未配置或没有可用图片时显示占位。最多同时请求三张，内存缓存上限 20 张或 2 MiB 编码数据。离开统计页或 App 切后台时取消未使用请求。
- `0.7.1+14` 小更新增加 Android/iOS 磁盘缓存：先读本地，再按需下载，通过 WebP 格式和尺寸检查后保存。目录为系统应用缓存目录的 `car_thumbnails_v1/`，以完整 URL 区分游戏、车型及来源；文件内再次核对 URL，URL 摘要冲突按未命中处理。磁盘占用上限 64 MiB（含 JSON/base64 封装），超限按最近使用时间淘汰，保留原内存上限。写入串行，临时文件提交前检查取消；损坏文件重新下载，缓存目录不可写时仍可显示已下载图片。
- 已下载车图跨进程重启复用，离线也可显示，不定期重新请求同一 URL；更换线上图片应使用新的资源前缀/URL。系统可能回收缓存，届时再次按需下载。缓存不进入 version 2 备份，不包含驾驶时长或录像，也不整库预下载；Web 入口仍只有内存缓存。缓存接入时政策为 `2026-12-05.1`，当前车辆详情政策为 `2026-12-05.2`，正式发布前同步线上。缓存检查见交接第 118 节。
- `scripts/assets/extract_car_assets.py` 以本机 `media` 和保存的相应 Forza 官方车辆表为来源。可加 `--stage-thumbnails artifacts/data-page-layouts/staged-cos` 生成供 COS 使用的 512×288 WebP。本地暂存 FH5 931 张、FH6 704 张，包括 1,635 个独立键，全部可解码。用户已授权上传，COS 读取见下段；正式发行前需同步隐私政策 `2026-12-05.2`。
- 工程车图前缀为现有 `horizon-link-content-1523285230` 桶的 `cars/`。Android 调试、正式构建与 iOS 准备流程在构建时读取该前缀。经用户授权，FH5 931 张、FH6 704 张已上传至各自子目录，对象为公有读私有写，MIME 为 `image/webp`。两款游戏各三张样例匿名 GET `200`，下载内容与本地暂存逐字节一致。证据见 `artifacts/data-page-layouts/cos-upload-verification.json`。

## 车辆详情（0.7.2+15）

用户确认小更新，并选定「最近实际驾驶配置」。双列/紧凑卡片均可打开详情，返回保留原列表品牌、排序、布局和滚动状态。页面沿用手机样式：顶部返回，下方放大车图、车名及品牌，再列累计时间、最长连续时间、最近配置。详情固定进入时的游戏与编号；图片复用同一 COS URL 和磁盘缓存，没有新增图片来源或全库下载。

最近驾驶配置采用两行两列：第一行性能等级/性能指数，第二行驱动方式/发动机气缸数。两列等宽，长文本及大字号允许换行。

### 官方中文品牌名称（0.7.3+16）

用户明确更正需求为品牌（如保时捷、福特），不是车型/系列。本轮不修改车型 `name` / `zh` 或 `nameFor` 逻辑。中文统计列表（双列/紧凑）、品牌筛选选项与详情用 `CarCatalogEntry.brandFor` 展示可选 `brandZh`；缺失/空白回退原品牌名，English用原文。原始 `brand` 值及筛选键保持，不把中文显示值用于身份匹配或存档。

从本机FH6只读提取 `Stripped/StringTables/{EN,CHS}.zip` 的 `List_CarMake.str`，按同一品牌编号关联，取得46个含汉字的官方品牌显示名。按规范化原品牌名匹配两款现有目录：FH5覆盖686车型、FH6覆盖604车型，各46品牌；品牌字段未核实或游戏未提供中文的保留原文，不自行翻译。FH5当前安装目录无原始资源，复用相同品牌的FH6官方中文原文，未声称重读FH5品牌表。`scripts/assets/extract_car_assets.py` 的 `official_brand_names` / `localize_catalog_brands` 可复建；常规generate也写入brandZh。审计 `artifacts/car-chinese-names/brand-audit.json` 及交接120。

- 累计与最长时间保存为整数毫秒，详情以时/分/秒显示；不是只显示舍入到分钟的值。连续时间仅累计速度至少0.5m/s且游戏时间/接收时间相邻间隔均不超过1秒的有效帧，停车、暂停、断流、回溯、换车、切游戏、后台和重启切段。暂停包可能冻结游戏时间戳，明确不行驶/停车的包在重复时间戳过滤前也打断统计。最长为已收到数据能证明的值，不能还原未连接App期间的驾驶。
- 324字节Dash中保留 `CarClass`（216）、`CarPerformanceIndex`（220）、`DrivetrainType`（224）、`NumCylinders`（228），两款游戏独立保存。等级/驱动/气缸新增为可空字段，旧录像没有这些字段则未知。驱动0/1/2按FWD/RWD/AWD展示；气缸数0保留游戏值，不据此认定电动车或转子。瞬时功率、扭矩没有作为车型最大功率或原厂参数展示。[官方Data Out字段](https://support.forza.net/hc/en-us/articles/51744149102611-Forza-Horizon-6-Data-Out-Documentation)
- 不从PI反推所有等级；FH5、FH6分别映射自己的等级序列（FH6含R），保留原始等级编号。FH6官方目录可核对D/C/B/A/S1/S2/R名称；真实UDP与高等级编号映射仍需实车校准，不把合成测试当成校准。[FH6官方车辆表](https://forza.net/fh6cars)
- version 2 的 `drivingStats` 原格式保持，新增可选 `drivingDetails`，按游戏/车型保存 `longestMs` 和 `configuration`（可空字段、`observedAt`）。详情必须对应已有正数累计时间，最长不能超过累计，导入整体验证后再替换。没有详情的旧备份继续读取；有保留UDP录像时仅回填可证明的连续段/配置，按观察时间选最新配置，不能把累计时间当最长值。无证据显示「暂无数据」，后续收到有效驾驶数据再开始记录。删除录像不删除独立详情，重启不续接未结束连续段。
- 详情及新增遥测字段仅本地保存并随驾驶备份导出，不上传到COS或开发者。政策提高到 `2026-12-05.2`，正式发行前同步线上政策。Windows和Android检查证据见交接第119节；iPhone构建与真实游戏遥测继续待验。
