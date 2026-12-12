# COS 图文公告

**当前正式版（2026-12-06）：0.6.5+20 已发布，撤掉长按复制，改为点击公告正文/图注超链接后用系统浏览器打开。COS仍为r5，下载地址仍为 https://ninaaa.cloud/apps/horizon-link 。下方复制实现及其验收仅作历史记录，不再代表当前候选。**

更新：2026-12-06。公告功能自 `0.6.0+11` 提供，FH6/FH5 共用一份公告。2026-12-04 用户已授权首份 FH5 适配公告和 Android 新版发行；COS r1 及配图已上传，正式发行进度见 GitHub 发行记录。

## 手机行为

- 用户同意当前隐私告知后，冷启动、真正从后台返回各检查一次。短暂 inactive（如系统提示）不单独触发；没有六小时节流、云推送或常驻轮询。并发检查合并，请求最多等待 8 秒，不阻塞首页和 UDP 初始化。
- 有有效公告即弹出；「稍后提醒」、返回或点遮罩只关闭本次，下次打开仍提示。「已阅读不再提示」成功落盘后仅隐藏当前修订。新修订再次提示。两款游戏共用已读选择。
- 驾驶仪表、回放、WebView 或其他路由位于前台时，自动弹窗延后至返回四栏首页；驾驶全屏保持纯仪表。设置 → 关于与帮助 → 公告栏可以重看当前公告、手动检查；手动检查不算新的自动提示机会。
- 首次对象缺失（包括 403/404）、超时或格式错误：没有有效缓存则不弹窗；有缓存则保留上次有效公告及其已读状态。设置页显示检查失败。线上显式撤下用更高修订的 `enabled:false`，不要通过删除对象撤下。
- 文字和图片按 blocks 顺序混排。图片错误仍显示说明文字，文字不会因图片失败而消失。图片不落盘，离线时不保证配图可见。中英文随 App 语言，缺少英文时用原文。长内容可滚动，支持系统文字缩放。

## COS 对象与维护

公开内容注册表继续使用 `config/weekly-content.json`，新增 `announcementUrl`：

```text
https://horizon-link-content-1523285230.cos.ap-guangzhou.myqcloud.com/announcements/current.json
```

此对象已建立，r1 为 FH5 适配公告，配图位于 `announcements/images/fh5-mexico-r1.jpg`。JSON 和配图已匿名 GET 200 并逐字节校验。后续维护继续允许这两个公开对象匿名 HTTPS GET，不改变桶和其他对象权限。JSON 使用 `Content-Type: application/json; charset=utf-8`，建议 `Cache-Control: no-cache`；图片用正确 MIME（如 `image/jpeg`）。图片建议使用带修订的独立文件名，先上传图片再上传 JSON，避免旧缓存配图。

1. 后续公告以 `config/announcement.example.json` 为模板，替换标题、正文、图片 URL 和说明。模板中的 welcome-r1.jpg 仍只是示例；实际首份图片为 fh5-mexico-r1.jpg。纯文字公告直接移除 image block。
2. 发布前读取当前对象及本地历史，确认 `revision` 是严格递增正整数。已发布修订不可原地修改标题、正文、顺序、图片或启用状态；即使只是修正文字也递增修订。
3. 当前线上已发布启用的 r5，下一次任何变更至少 r6，并先重新读取线上。需要关闭时使用 `config/announcement.empty.json` 的结构并改为更高修订，不能原样上传模板的 r1。
4. 维护者手动上传图片及 JSON 后，用匿名 GET 校验正文、修订、MIME 与配图，再在手机检查。更新后的旧公告可留在对象版本历史，本机不会接受较低修订或同修订改内容。
5. 撤下公告：上传更高 `revision`、`enabled:false`、`blocks:[]`。重新启用同样递增。不支持定时生效或多条历史列表，只展示当前一份公告。

不需要 COS 密钥进入 App。不要使用带签名查询参数的临时 URL，也不修改现有两款游戏周内容或应用版本清单。

## JSON 协议（schema 1）

```json
{
  "schema": 1,
  "revision": 1,
  "enabled": true,
  "title": "公告标题",
  "titleEn": "Announcement title",
  "blocks": [
    {"type": "text", "text": "正文，可用换行", "english": "Body text"},
    {
      "type": "image",
      "url": "https://horizon-link-content-1523285230.cos.ap-guangzhou.myqcloud.com/announcements/images/welcome-r1.jpg",
      "text": "图片说明",
      "english": "Image caption"
    }
  ]
}
```

| 字段 | 约束 |
| --- | --- |
| schema / revision / enabled | schema 固定 1；revision 为大于零的整数；enabled 为布尔值 |
| title / titleEn | 启用时标题必填，最多 160 字符；英文可省略，最多 240 字符 |
| blocks | 最多 24 块；启用时至少一块；只支持 text/image，无 HTML、脚本或外链执行 |
| text / english | 每块 text 必填（image 时为说明），最多 12,000 字符；english 可省略，最多 16,000 字符 |
| image.url | 完整 HTTPS、443 端口，与 JSON 同 origin，无账号、查询参数、fragment；不接受重定向 |
| 传输/解码 | JSON 最多 128 KiB；最多 6 张图、单张最多 4 MiB；支持 Flutter 可解码的 PNG/JPEG/WebP 等栅格图片，解码尺寸限制在 1024×1600 内并保持比例；不支持 SVG |

## 存储、隐私与构建

- 原生独立文件 `horizon_link_announcement_v1.json`，缓存绑定源 URL，使用临时文件替换；Web 使用独立 localStorage 键。仅包含公告原文、源地址、已读修订，不进入 version 2 用户备份，不上传已读状态、设置或遥测。导入旧备份不改变公告选择，也不迁移隐私同意。
- `AnnouncementService` 属于同意后创建的 AppController；撤回或销毁关闭该服务自己的 HTTP 客户端（包括配图）。未同意不读取公告或图片。
- 包内双语政策和首次告知已更新为 `2026-12-04.1`；线上政策随本次 App-only 源码发行同步；最终匿名核验见发行记录。没有新增权限或依赖。
- `scripts/run_android_debug.ps1` 自动读取 `announcementUrl`，可用 `-AnnouncementUrl` 覆盖；改 URL 必须重新构建，不能 SkipBuild。`release_preflight.py` 和 `prepare_ios.py` 同步导出 `ANNOUNCEMENT_URL`，Android 正式 Gradle 构建缺少该值会失败。手动 Flutter 构建须带相同 define；未配置时不发请求、不弹窗。
- 更换源 URL 需要重新构建；同一路径更新公告只需更新 COS 文件。旧版 `0.5.2+10` 不会因为上传对象而自动获得本功能，需要安装 `0.6.0+11` 或更新版本。

## 本轮检查

前期独立 QA 和测试见交接第 110 节，真实 COS、原签名覆盖及正式发行见第 111 节。前期合成公告与本轮线上读取分开记录；iPhone 编译与上机仍待验。

## 历史：r5 个人网站下载地址与长按复制（后续已弃用）

- 线上公告已由 r4 递增至 **r5**，仅将底部中英文下载地址替换为 `https://ninaaa.cloud/apps/horizon-link`；“0.6 版本 / 0.7 版本”、精简功能文案、两张已裁去系统栏的配图保持不变。用户只要求功能介绍，后续公告同样不写开发过程。
- r5 匿名 GET 200，2059 字节，SHA-256 `9b41a9eabe46949ff55df7a3c9fcfc0c485978fcf463074dc077df1173efe029`，JSON UTF-8/no-cache，与候选逐字节一致。证据在主工作区 `artifacts/announcement-20261206-r5/`。下次任何变更至少 r6，并先重新读取线上。未改周内容、图片对象或应用版本清单。
- **0.6.5+20 为未发行维护候选**，源码位于 `C:/Users/30499/.codex/worktrees/hl-0.6/horizon-link`。公告正文与图注中的 HTTP/HTTPS 地址带下划线，长按复制完整 URL；单击不打开网站。普通文字长按不复制。中文/英文成功或失败提示固定显示在弹窗标题区域，长公告滚动时仍可见，并通过 liveRegion 提供语义通知。
- 使用 Flutter 系统剪贴板接口；仅用户长按时写入选中的公开 URL，不读取用户已有剪贴板、不自动访问链接、不提交反馈。识别器随文字更新重建、销毁；异步剪贴板返回后检查 mounted。无新增依赖、权限、联网或保存格式变化，政策保持 0.6 的 `2026-12-04.1`；version 2 及公告已读规则不变。已发行 0.6.4 等旧客户端不会因 COS 更新自动获得复制交互。
- 本轮最终 360 项 Flutter、同 SDK Dart 分析无问题、三款字体/1155 中文所需字形与许可审计、差异空白检查通过。新增 8 项覆盖中英文、窄屏长 URL、普通文本、复制失败、长公告提示可见、撇号/外层引号、标点与识别器更新。功能缺失及审查发现的三项边界均先复现再修复；审查复查无未解决重要问题。
- M2104K10AC 独立 `com.horizonlink.horizon_link.announcementcopyqa` 已安装 0.6.5+20，真实 COS r5、长按与顶部提示、App 内未提交文字框粘贴完整网站 URL 通过，未发送反馈。采用离线英文源码副本、重新构建及英文 APK 暂存，109 项源码/资产/pubspec 输入逐字节一致，APK SHA-256 `271340a39b792fa1e840530787f6f9e16451115aaf8e748e4ec7372bce9ff5dd`。初次 USB 安装被系统拒绝，经用户要求重试后成功。正式 0.6.4+19 安装元数据保持一致，未直接读取或修改正式用户存档。
- 当前截图按手机实际系统栏边界裁去顶部 96px 和底部 44px，保留 x0/y96/1080×2260；不是重绘。主工作区证据 `artifacts/announcement-copy-065/verified.json`、`qa-link-copied.xml`、`qa-pasted-link.xml`、`phone-copied.png`。iPhone 构建、VoiceOver 实机、签名覆盖和正式发行未验；0.7 源码尚未合入本次维护改动，发行前须纳入。

## 2026-12-06：按用户决定改为点击超链接（取代长按复制）

- 用户明确“放弃本轮改动，直接改用超链接，点击直接跳转”。沿用已选0.6.5小更新，候选仍0.6.5+20；移除Clipboard和长按复制识别器，正文/图注URL使用下划线、TapGestureRecognizer及链接语义，点击通过已有url_launcher的externalApplication打开系统浏览器。普通文字不触发；不自动打开、不读取或写入剪贴板。保留完整URL、标点/引号边界、换行及识别器生命周期。
- 浏览器打开返回false或抛异常时，弹窗固定标题显示“链接无法打开，请重试”/英文提示；成功重试清除提示。异步返回检查mounted，关闭期间安全。新功能无新依赖、权限或存档字段；访问外站仅发生在用户点击后，符合既有主动打开第三方网页说明，0.6政策保持2026-12-04.1。
- COS公告仍为r5，现有个人网站URL和精简功能文字、版本字样、裁切图片均无需变化；本次未再次上传或原地改公告。未来改内容至少r6并先重查。旧正式0.6.4仍不能因COS文件自动增加可点击能力。
- 本轮最终364项完整Flutter、同SDK Dart分析无问题、三款字体/1155中文所需字形及许可审计、差异空白检查通过；原8项复制测试替换为12项超链接测试，旧实现有10项因点击能力缺失失败，实施后通过。覆盖中英、窄屏、完整地址、外部浏览器模式、无剪贴板、普通文字、打开false/异常与重试、长内容提示、异步销毁及引号/标点。审查无重要未解决问题；替换导入时漏Uint8List的编译错误已补回后通过，不计为成功检查。
- M2104K10AC独立announcementcopyqa已重新构建、英文APK暂存并同签名覆盖，109项源码/资产/pubspec输入逐字节一致。APK SHA-256 `92770db39b3574682307d86e7b688e7234fba42885797346cd52b2f340c1dd20`。点击真实COS r5的个人网站链接后，系统com.android.browser/.BrowserActivity进入前台，VIEW目标完整为https://ninaaa.cloud/apps/horizon-link；切回原App后公告仍在，缓存acknowledged为null，没有点已阅读。系统返回后未立即回到App，验收用启动已有任务切回，不声称自动返回行为已验。
- QA隐私文件前后原字节一致；安装前没有version2文件，切后台后原有自动保存生成version2/0段记录，保留该文件。首次审计错误假设文件应始终缺失，改为记录真实状态后通过，不将其当作App故障。正式0.6.4+19安装元数据一致，未读写正式用户存档。App前台截图按实际顶部96px/底部44px裁切为1080×2260；未截图浏览器。证据在主工作区artifacts/announcement-hyperlink-065/，软件日志在维护工作区artifacts/announcement-hyperlink/。
- 仍未正式发行、提交、推送、合入0.7、同步ios或构建iPhone。iPhone系统浏览器交接、VoiceOver和正式覆盖待验；后续0.7只纳入本次最终点击方案，不能恢复已弃用的复制方案。

## 2026-12-06：0.6.5+20 已正式发行

点击超链接方案已按原备案签名正式发行；手机实际正式APK与附件一致，真实COS r5网站链接/浏览器交接通过。安装前后实际8段记录/设置的5,244,058字节备份一致。个人网站和COS版本清单同步0.6.5+20，iOS值保留0.2.0+2，手机版本行“已是最新版本”。公告仍r5、不重传相同正文，后续修改至少r6；复制方案继续作已弃用历史。公开附件匿名完整下载验证通过，见GITHUB_RELEASE.md与主交接134，证据artifacts/github-v0.6.5-public/。iPhone仍待验。
