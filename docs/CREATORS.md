# 创作者名单

设置 → 关于与帮助 → 创作者名单。两款游戏共用同一份公开名单。只有进入页面或点击重试时拉取，无需登录。按服务端顺序显示游戏 ID 和平台文字按钮，点击后通过系统打开 HTTPS 主页。

`GET https://ninaaa.cloud/api/horizon-link/creators` 返回 UTF-8 JSON。空名单示例为 `{"version":1,"creators":[]}`。version 为非负整数。creators 最多 300 项，每项有 gameId（1–64 字符）和 links（0–8 项）。每个链接包含 platform（1–24 字符）与 url（最多 2048 字符，仅带域名且不含登录信息的 HTTPS 地址）。

进入页面先读取独立缓存 `horizon_link_creators_v1.json`，同时刷新界面状态。网络超时、非 200、解析失败或任一条目无效时保留上次有效名单，提示重试。成功返回空数组应覆盖旧缓存。若本地写入失败，显示新名单并提示保存失败。该缓存与公告、存档及工坊账号分离。
