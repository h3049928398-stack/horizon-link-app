# 驾驶统计车辆数据预研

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
- 配置 `config/weekly-content.json` 的可选 `carThumbnailBaseUrl`，或 debug 参数 `-CarThumbnailBaseUrl`，可以将 `CAR_THUMBNAIL_BASE_URL` 传给候选。键格式为 `<前缀>/fh5/<编号>.webp` 和 `<前缀>/fh6/<编号>.webp`。列表按需加载有图的已驾驶车型，缺图、失败、离线或未配置时显示占位。最多同时请求三张，内存缓存上限 20 张或 2 MiB 编码数据。离开统计页或 App 切后台时取消未使用请求。
- `scripts/extract_car_assets.py` 以本机 `media` 和保存的相应 Forza 官方车辆表为来源。可加 `--stage-thumbnails artifacts/data-page-layouts/staged-cos` 生成供 COS 使用的 512×288 WebP。本地暂存 FH5 931 张、FH6 704 张，包括 1,635 个独立键，全部可解码。上线需确认素材分发授权、COS 匿名读取和更新后的隐私政策 `2026-12-04.2`。
- 工程车图前缀为现有 `horizon-link-content-1523285230` 桶的 `cars/`。Android 调试、正式构建与 iOS 准备流程在构建时读取该前缀。经用户授权，FH5 931 张、FH6 704 张已上传至各自子目录，对象为公有读私有写，MIME 为 `image/webp`。两款游戏各三张样例匿名 GET `200`，下载内容与本地暂存逐字节一致。证据见 `artifacts/data-page-layouts/cos-upload-verification.json`。
