# COS 图文公告

当前实现已纳入 0.7：正文和图注中的 HTTP/HTTPS 链接点击后用系统浏览器打开，不再使用长按复制。FH6/FH5 共用一份公告；发行状态只维护在当前交接。

## 手机行为

- 用户同意当前隐私告知后，冷启动、真正从后台返回各检查一次。短暂 inactive（如系统提示）不单独触发；没有六小时节流、云推送或常驻轮询。并发检查合并，请求最多等待 8 秒，不阻塞首页和 UDP 初始化。
- 有有效公告即弹出；「稍后提醒」、返回或点遮罩只关闭本次，下次打开仍提示。「已阅读不再提示」成功落盘后仅隐藏当前修订。新修订再次提示。两款游戏共用已读选择。
- 驾驶仪表、回放、WebView 或其他路由位于前台时，自动弹窗延后至返回主界面；驾驶全屏保持纯仪表。设置 → 关于与帮助 → 公告栏可以重看当前公告、手动检查；手动检查不算新的自动提示机会。
- 首次对象缺失（包括 403/404）、超时或格式错误：没有有效缓存则不弹窗；有缓存则保留上次有效公告及其已读状态。设置页显示检查失败。线上显式撤下用更高修订的 `enabled:false`，不要通过删除对象撤下。
- 文字和图片按 blocks 顺序混排。图片错误仍显示说明文字，文字不会因图片失败而消失。图片不落盘，离线时不保证配图可见。中英文随 App 语言，缺少英文时用原文。长内容可滚动，支持系统文字缩放。

## COS 对象与维护

公开内容注册表继续使用 `config/weekly-content.json`，新增 `announcementUrl`：

```text
https://horizon-link-content-1523285230.cos.ap-guangzhou.myqcloud.com/announcements/current.json
```

此对象已建立；历史内容修订和上传记录见归档，维护前必须重新读取线上。保持公开 HTTPS GET 及原桶权限。JSON 使用 `Content-Type: application/json; charset=utf-8`，建议 `Cache-Control: no-cache`；图片用正确 MIME（如 `image/jpeg`）。图片建议使用带修订的独立文件名，先上传图片再上传 JSON，避免旧缓存配图。

1. 后续公告以 `config/announcement.example.json` 为模板，替换标题、正文、图片 URL 和说明。模板中的 welcome-r1.jpg 仍只是示例；实际首份图片为 fh5-mexico-r1.jpg。纯文字公告直接移除 image block。
2. 发布前读取当前对象及本地历史，确认 `revision` 是严格递增正整数。已发布修订不可原地修改标题、正文、顺序、图片或启用状态；即使只是修正文字也递增修订。
3. 末次记录为 r5；下一修订必须先读取线上，再取比实际修订更大的值。需要关闭时使用 `config/announcement.empty.json` 的结构并改为更高修订，不能原样上传模板的 r1。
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
| blocks | 最多 24 块；启用时至少一块；只支持 text/image，不解析 HTML/脚本；HTTP/HTTPS 链接交给系统浏览器 |
| text / english | 每块 text 必填（image 时为说明），最多 12,000 字符；english 可省略，最多 16,000 字符 |
| image.url | 完整 HTTPS、443 端口，与 JSON 同 origin，无账号、查询参数、fragment；不接受重定向 |
| 传输/解码 | JSON 最多 128 KiB；最多 6 张图、单张最多 4 MiB；支持 Flutter 可解码的 PNG/JPEG/WebP/GIF 等栅格图片（GIF 保留动画），解码尺寸限制在 1024×1600 内并保持比例；不支持 SVG |

## 本地待上传内容

2026-12-12 已生成 0.7 功能公告候选，位于 `artifacts/announcement-v07-r6/current.json`，配套两张 GIF 和上传说明在同目录。生成时匿名读取线上为 r5，因此候选用 r6；仅生成本地文件，没有上传。先上传同目录 `images/` 中的两个文件，再替换 JSON；上传前若线上修订已变化，须重新递增。电脑端原 GIF 超过 4 MiB，使用配套压缩副本，原文件保留；手机端 GIF 字节未改。下载地址沿用个人网站。

## 存储、隐私与构建

- 原生独立文件 `horizon_link_announcement_v1.json`，缓存绑定源 URL，使用临时文件替换；Web 使用独立 localStorage 键。仅包含公告原文、源地址、已读修订，不进入 version 2 用户备份，不上传已读状态、设置或遥测。导入旧备份不改变公告选择，也不迁移隐私同意。
- `AnnouncementService` 属于同意后创建的 AppController；撤回或销毁关闭该服务自己的 HTTP 客户端（包括配图）。未同意不读取公告或图片。
- 政策与第三方披露以 PRIVACY.md 和当前交接为准，不在此复制发行时版本。
- `scripts/android/run_android_debug.ps1` 自动读取 `announcementUrl`，可用 `-AnnouncementUrl` 覆盖；改 URL 必须重新构建，不能 SkipBuild。`release_preflight.py` 和 `prepare_ios.py` 同步导出 `ANNOUNCEMENT_URL`，Android 正式 Gradle 构建缺少该值会失败。手动 Flutter 构建须带相同 define；未配置时不发请求、不弹窗。
- 更换源 URL 需要重新构建；同一路径更新公告只需更新 COS 文件。旧版 `0.5.2+10` 不会因为上传对象而自动获得本功能，需要安装 `0.6.0+11` 或更新版本。
