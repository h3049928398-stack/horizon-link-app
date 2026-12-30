# 创意工坊客户端与服务端契约 v1

数据 → 创意工坊。默认使用当前游戏，在工坊内切换不改遥测、设置或存档。设置页顶部提供账号登录、改名审核、我的作品和账号管理。车辆筛选弹窗支持搜索和三列品牌选择，可按品牌查看作品或继续选定车型。游客查看、搜索、复制和举报，认证用户管理自己的作品。文字与图片只能依附车辆调校或涂装。无评论、点赞、关注、转发、私信、动态、推荐、榜单或交易。入口开放前须完成服务、隐私披露、平台审核和端到端验收。vivo 初步答复不覆盖新增图片及自由文本的最终审批。

## 传输与身份

沿用反馈接口的 HTTPS、UTF-8 JSON、camelCase、随机 requestId。以下均相对同一受信 API 的 `/api/horizon-link/workshop`，禁止跳转。GET 参数在 query，其余有参请求用 JSON 对象，图片 PUT 除外。未标 ? 的字段必填非空值，`T?` 可省略或 null，数组可为空。ID、令牌、时间、cursor、URL 和枚举为字符串，时间用 UTC RFC 3339，整数为 JSON 安全整数。成功默认 200，空响应标 204。拒绝未知请求字段，客户端忽略新增响应字段，未知审核状态禁止公开。

“本人”要求 `Authorization: Bearer <accessToken>` 并逐项验证归属和账号状态。游客接口无需票据。手机号只用于认证和账号管理。账号内部 ID 与随机公开 author 分离，不展示手机号或可逆派生值。工坊接口不要求姓名、证件、人脸、遥测或设备标识。云端 AccessKey 只在服务端。客户端 SDK 配置仅限绑定应用和签名的 SecretInfo。认证与内容发送前完成适用的告知与同意。

| 方法与路径 | 权限和参数 | 成功响应 |
| --- | --- | --- |
| GET /status | 游客 | {available:bool,oneClick:bool?}，available 为 false 关闭整个工坊，oneClick 缺省为 false |
| POST /auth/sms | 游客，phone:string，requestId | 202 {challengeId,expiresAt,retryAfter:int}，最后一项单位秒 |
| POST /auth/login | 游客，phone、challengeId、otp:string 六位数字、requestId | Session |
| POST /auth/one-click | 游客，仅 oneClick 开启，accessToken:string（SDK 单次取号令牌）、requestId | Session |
| POST /auth/refresh | refreshToken、requestId | Session，轮换并作废旧票据 |
| POST /auth/logout | 本人，refreshToken | 204，撤销会话 |
| GET /me/profile | 本人 | Profile |
| POST /me/profile/name-requests | 本人，displayName:string、requestId | 201 Profile，nameRequest.state 为 pending |
| DELETE /me | 本人，近期验证码认证，二次确认 | 204，注销、撤销全部票据、隐藏全部作品并安排清理 |
| GET /works | 游客，game、kind、brand:string?、ordinal:int?、performance:string?、tuneType:string?、search:string?、分页参数 | Page，仅 approved |
| GET /works/{id} | 游客 | Work，非公开统一 404 |
| POST /uploads | 本人，requestId、sizes:{thumb:int,preview:int,hd:int} 字节、mime 固定 image/webp | 201 {imageId,putUrls:{thumb:string,preview:string,hd:string},expiresAt} |
| PUT putUrls 中的每个地址 | 仅短期单对象写凭证，Content-Type image/webp，正文为对应规格的 WebP 字节 | 204 |
| POST /works | 本人，requestId 和 Draft 全字段 | 201 Work，pending |
| GET /me/works | 本人，分页参数 | Page，所有未删除状态，含完整内容 |
| GET /me/works/{id} | 本人 | 最新 Work，用于状态查询 |
| PUT /me/works/{id} | 本人，requestId、revision:int 和 Draft 全字段 | Work，pending |
| POST /me/works/{id}/withdraw | 本人，requestId、revision:int | Work，withdrawn |
| DELETE /me/works/{id} | 本人，If-Match 为带双引号的 revision | 204，仅 withdrawn，重复删除同资源仍 204 |
| POST /works/{id}/reports | 游客，requestId、reason 枚举 invalid / rights / inappropriate | 202 {id}，id 等于 requestId，不公开举报信息 |

可选扩展 oneClick 仅在服务端已配置并能受控验票时宣告。用户已同意应用隐私政策并进入工坊登录时，直接初始化号码认证 SDK，以原生授权页展示掩码号码、运营商条款及应用协议。默认不勾选，用户勾选并点击登录后才换票。取消不发请求，可切换短信。Nina 仅通过阿里云 GetMobile 换号，验证返回状态和大陆号码，按短信相同的手机号摘要、测试白名单、账号限制和限流规则发会话。禁止接受客户端自报号码或将 SDK 令牌当 Bearer。按 requestId 去重后才调用一次换号，重放返回原有效回执，再次授权使用新令牌和新 requestId。令牌无效、过期或已用返回 401，未启用返回 403，频控返回 429，一键登录失败允许手动短信登录。不得记录令牌或手机号。一键登录与刷新均不满足注销所需的五分钟内短信登录条件，用户需退出后选择短信重新登录。

phone 为中国大陆 11 位数字字符串，匹配 `^1[3-9][0-9]{9}$`，不含 +86。验证码限时、一次性、绑定手机号与 challenge，限制错误次数、发送频率及总量，不披露账号是否存在。Session 为 {accessToken,expiresAt,refreshToken,refreshExpiresAt,author}。适配层在内存管理 challenge 和访问票据。刷新凭证与恢复请求编号存入 Android Keystore 保护的本机文件或 iOS Keychain，不进入备份。重新启动时凭刷新凭证恢复会话，不续延近期短信验证资格。失效时串行刷新一次，失败清理私有数据并重新认证。退出清除会话及私有预览。

## 数据与读取

- Draft 为 {game,kind,ordinal:int,name:string,codeType:string?,code:string,description:string,authorized:bool,gamertag:string?,performance:string?,tuneType:string?,pi:int?,imageIds:string[]}。game 为 fh5 / fh6，kind 为 tune / livery。ordinal 必须属于对应游戏的 `flutter_app/assets/cars/{game}.json`，按游戏和编号联合查车。gamertag 是投稿者选填的地平线游戏玩家名，去首尾空白后 1–30 字，单行纯文本，空值传 null，和工坊公开用户名 author 分开展示并同审。新增或修改 tune 必选一个 tuneType，枚举为 drift 漂移、rain 雨天、general 通用、rally 拉力、wangan 湾岸、drag 直线、offroad 越野、circuit 赛道。涂装省略该字段。公开调校列表可按 tuneType 精确筛选，与其他条件取交集并绑定游标。旧调校允许返回 null 或缺省，未选类型时仍展示。performance 与 pi 仅 tune 可用。新增和修改调校时必选 performance，旧记录仍允许读取 null。FH5 等级为 D、C、B、A、S1、S2、X，FH6 另含 R。custom 表示自定义，此时必须填写 1–999 的整数 pi，客户端选择具体等级时自动填入该游戏等级上限，custom 的展示等级根据 PI 计算，传输仍保留 custom。旧记录允许其他等级的 PI 为空。列表按 performance 精确匹配，省略时包含未标等级的旧作品。authorized 必须为 true，每次提交重新确认。
- 1.0.2 起 API 请求携带 X-Workshop-Code-Types: shareCode,gamertag。GET /status 增加 gamertagLookup:bool?，仅 true 开放 ID 投稿。未声明能力时，公开和个人列表在分页前过滤 ID 作品，详情与修改等按不可见处理（404），拒绝 ID 投稿。缓存加 Vary: X-Workshop-Code-Types，游标绑定能力。新客户端遇到旧服务仍可投分享码。
- codeType 为 shareCode（省略时默认，分享码写入省略此键）或 gamertag（必须显式传入并回显）。每次完整 PUT 按本次类型覆盖。gamertag 模式的 code 是公开 Xbox 游戏玩家代号，去首尾空白后 1–30 个扩展字素簇，单行纯文本，禁止控制字符、HTML、链接；保留大小写、内部空格及 # 后缀，搜索不区分大小写按子串匹配，复制原文。独立可选字段 gamertag 仍为作者说明。举报 invalid 按当前类型解释。切换方式或修改 ID 均重新审核。
- shareCode 模式的 code 传输和复制均为 9 个 ASCII 数字组成的字符串，保留前导零，输入去空白及 ASCII 短横线。name 去首尾空白后 1–30 字，单行。description 去首尾空白后 0–300 字，未填传空串。按 Unicode 扩展字素簇计数，纯文本，不接受 HTML、链接、富文本或控制字符，说明允许换行。服务端独立校验并审核，不依赖客户端正则；展示按文本转义。
- Work 包含 Draft 的 game、kind、ordinal、name、codeType、code、description、gamertag、tuneType、performance、pi，另有 {id,author,recommended:bool,images:Image[],state,revision:int,publishedAt:时间?,reason:string?}。不回传授权声明或 imageIds。recommended 为后台按作品设置的「作品推荐」标志，缺省 false，不接受投稿端写入。仅 approved 时在双列封面标记，在单列和详情的作者名前显示，修改复审或退出公开状态时清除。Image 为 {id,url,thumbUrl?,hdUrl?}，url 为详情图，thumbUrl 列表图，hdUrl 点击查看。旧图缺少分档链接时复用 url，顺序同提交。reason 为仅本人可见的审核或下架原因。revision 从 1 开始，每次状态或内容变更递增。仅 approved 有 publishedAt，其余为 null。
- Page 为 {items:Work[],next:string?}。cursor:string? 首次省略，后续传 next，null 表示结束。limit:int? 默认 20，范围 1–50。公开按 publishedAt、id 降序，本人按最近更新、id 降序。游标绑定筛选、排序与身份，切条件从头加载。条件取交集，brand 使用对应游戏车型目录的原始 brand 值，展示时按语言本地化。search 最多 60 字，去首尾空白，名称或游戏 ID 不区分大小写包含，分享码按数字包含，完整代码可带分隔符。无结果返回空数组。客户端忽略过期请求结果，公开列表及详情二次检查状态和发布时间。

### 作品浏览

- 在公开调校或涂装详情点星标收藏，再点取消。「设置 → 我的收藏」按收藏时间从新到旧混排两款游戏的作品，沿用双列卡片。游客也可操作，同一设备上的账号共用，不随账号同步。仅将作品 ID 写入本机设置，随版本 2 备份导出和恢复，旧备份缺少该字段时收藏为空。
- 进入非空收藏页或刷新时先检查工坊开放状态，开放后按需查询公开详情，网络失败保留收藏并可重试，已不可用的作品可手动移除。收藏不保留作品正文、图片或分享代码的副本。

- 每次进入公开工坊自动换批，首页有下一页时先合并下一页，仍只有一位作者时继续找其他作者，首屏合计最多读取四页。只有一页时直接混排。后续预取超时保留已取到的作品和续页游标。手动下拉保留筛选，从下一页换批，到末页后从首页循环。进入和每次下拉分别以本机随机种子选择每页 20–40 件并打乱候选，沿用服务端 limit 与 cursor，不上传种子。同一服务会话内记住上次首帖的 ID 和作者，重进时尽量避开。主动搜索或指定车辆、品牌、调校类型、等级时首批按发布时间展示。若新一页仍只有上一批首帖的作者，继续查找其他作者，单次最多读取四页。合并时按作品去重，优先让其他作者排在首位，按作者交错展示。仅有一位作者且作品不止一件时也会更换首帖。加载更多按游标追加，「我的作品」仍按更新时间排序。
- 每次进入公开工坊，调校和涂装默认每行两件。点标题栏「我的作品」旁的布局按钮可切换单列与双列。切换只改变当前页面的排版，保留搜索、筛选、作品顺序和分页游标。「我的作品」沿用单列管理。
- 双列卡片等宽等高，按从左到右、从上到下排列。末行仅一件时保持半宽，加载更多先补齐右侧。首张缩略图居中裁切为 16∶9，无图、加载中和加载失败时保留相同空间。标题预留两行，车型和工坊作者各一行，超长省略。
- 点卡片查看完整内容和未裁切图片。右下角的复制按钮单独复制该作品的分享代码或游戏 ID，不打开详情。

### 工坊显示名与账号标签

- 保留 Session 与 Work 的 `author:string` 原义和稳定性，用于兼容旧客户端和核对本人作品。公开显示名独立于 `author` 和作品的 `gamertag`。
- Work 可增加 `authorProfile:{displayName:string,badges:string[]}`。列表及详情、个人作品及写入响应使用作者账号当前通过审核的资料。未曾改名时 `displayName` 回退为原公开 `author`。旧服务可省略整个字段，客户端显示原名称、无账号标签。未知的标签枚举值可忽略。
- Profile 为 `{displayName:string,badges:string[],nameRequest:{displayName:string,state:string}?}`。nameRequest 是本人最近一次申请，状态为 `pending`、`approved` 或 `rejected`。未申请返回 null。候选名与申请状态仅本人及审核人员可见，公共 Work 始终只含生效资料。
- 显示名去首尾空白后须为 1–30 个用户可见字符（按扩展字素簇计数），单行纯文本，禁止控制字符、HTML 和外链。拒绝与当前生效名相同的申请（400）。账号同时只能有一条待审申请。不同请求撞待审返回 409，同一 requestId 和内容重复提交返回原受理响应，同号不同内容返回 409。按账号与操作限定幂等范围并沿用 API 的 429 频控。
- 后台按申请 ID 原子审核，只有待审记录可以批准或拒绝。批准后替换账号显示名，已发布作品随下一次读取展示新名称，作品审核状态、内容修订号和发布时间保持原值。拒绝保留原显示名，允许再次申请。注销时清理申请和标签。
- `badges` 为去重数组，允许 `tuner`（推荐调校师）、`liveryArtist`（推荐涂装师）、`officialCreator`（官方创作者），可同时存在，默认空数组。只有授权后台人员可授予或撤销。标签存于账号，跨作品类型随作者显示。作品级 `recommended` 继续单独使用，禁止用它自动推导账号标签。
- 网站后台需支持待审改名列表、原名和候选名对照、审核通过与拒绝、按账号授予和撤销标签。复用现有管理权限、操作日志和 CSRF 防护。改名通过和标签变更后使公开列表与详情的旧缓存失效。旧客户端和旧账号可继续使用。App 兼容未实现资料接口的 404。

## 图片、状态与重试

1. 每作 0–3 张静态图。仅本地读取平台支持的 JPEG、PNG、HEIC、WebP，每张 ≤5 MiB、≤4000 万像素。按方向解码，等比缩小、不放大，串行重编码纯像素 WebP。thumb、preview、hd 的长边上限依次为 480、1080、1920 px，目标及上传上限依次为 50、200、500 KiB。原文件留在本机。
2. 每张图一次 POST /uploads，三档共用一个 imageId。依次向各自短期受信同源 HTTPS putUrls PUT 原始 WebP 字节，Content-Type 为 image/webp，不附带 App 凭据、Cookie，不跟随重定向。204 成功，重试同内容幂等，禁止覆盖已完成的不同内容。失效重新申请，定期清理孤立对象。三档全部完成后才能绑定 imageIds，编辑保留未变更 ID。
   服务端逐档限流、核对归属、声明与实收字节、真实 WebP 容器、单帧、尺寸和解码资源上限，拒绝 EXIF、GPS、XMP、尾随数据及异常结构。比对方向、比例和画面一致性，三档均须审核并绑定同一不可变版本，任一缺失、内容不符或违规整组拒绝。无需例行转码。上线顺序为先兼容旧 PNG 上传和读取，再启用新版客户端。新版遇旧协议明确失败，不回传原图。
3. 待审对象私有，仅本人和授权审核员可访问。审核通过后仅分发审核版本的衍生图。私有访问用短期授权 URL 且禁止共享缓存。撤回、修改、下架、注销立即撤销公开访问并清理缓存，旧链接也须失效。
4. 新建 → pending → approved / rejected。pending、approved、rejected、withdrawn 可修改，原子撤销原公开版本并进入 pending。pending / approved 可撤回为 withdrawn，撤回后可删除。后台可将违规作品置 removed，禁止客户端重发，复核恢复必须先回 pending。并发审核绑定 revision，旧结果不得覆盖新版本。本人列表刷新可查询状态。
5. requestId 为随机 32 位小写十六进制，按身份、方法、路径和编号幂等，至少保留 24 小时。相同内容重放返回原回执，异内容 409，幂等检查先于版本检查。客户端同一次操作超时重试沿用编号和已上传图片，修改内容生成新号。重复点击禁用，失败保留当前表单，不自动重发短信。服务端仅对分享码按作者、游戏、分类和代码防重复有效作品；同一游戏 ID 可关联多件作品，冲突返回 409。

错误统一为 {error:{code:string,retryAfter:int?}}，不回显敏感输入。400 INVALID_INPUT 提示修正，401 UNAUTHORIZED 刷新或登录，403 FORBIDDEN 停止操作，404 NOT_FOUND 隐藏不可见项，409 CONFLICT 或 412 STALE 刷新后确认，413 TOO_LARGE / 415 UNSUPPORTED_MEDIA 重新选图，429 RATE_LIMITED 按秒等待，503 CLOSED 禁用功能。其他 5xx、超时、响应异常提示重试，禁止视为成功。超时建议 JSON 12 秒、上传 45 秒。日志不记录票据、手机、验证码、正文、图片、签名 URL 或完整 IP。服务端独立做鉴权、限流、校验、审核、删除和备份到期清理。

## 实现边界

`WorkshopApi` 为页面调用边界。正式适配层负责上述 HTTP 映射、刷新、凭证上传和幂等；个人列表已含状态，打开个人详情时再查询最新单项。Android 正式包与原生 Debug 的 WORKSHOP_HTTPS 固定使用 https://ninaaa.cloud，与 WORKSHOP_LOCAL 和 WORKSHOP_MOCK 互斥。未启用工坊的构建无适配器，显示暂未开放且不发请求。仅 Debug 加 `--dart-define=WORKSHOP_MOCK=true` 或测试注入可使用内存模拟，设置和工坊共享模拟会话，结束 App 进程后丢弃；模拟账号见认证页，无真实短信、网络、后台审核或持久化。

未来管理台需按权限查看待审文字与图片、核对版本、通过或驳回并记录原因，处理举报和复核、下架和撤销资源访问、限制或注销账号，记录操作人、时间和审计结果。管理凭证与用户接口隔离，敏感信息默认脱敏。
