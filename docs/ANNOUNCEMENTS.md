# COS 图文公告

更新：2026-12-04。`0.6.0+11`，FH6/FH5 共用一份公告。2026-12-04 用户已授权首份 FH5 适配公告和 Android 新版发行；COS r1 及配图已上传，正式发行进度见 GitHub 发行记录。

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
3. 当前线上已发布启用的 r1，下一次任何变更至少 r2，并先重新读取线上。需要关闭时使用 `config/announcement.empty.json` 的结构并改为更高修订，不能原样上传模板的 r1。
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
