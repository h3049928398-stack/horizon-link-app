# Android 应用内更新

## 版本清单

继续在 `WEEKLY_CONTENT_URL` 同目录使用 `app-version.json`。保留顶层字符串 `android` 和 `ios`，供旧版客户端及既有手动检查读取。新增 `androidUpdates.standalone` 和 `androidUpdates.vivo`。两个渠道可分别省略或用 `enabled: false` 关闭。独立渠道缺失时沿用旧版手动版本提示。vivo 缺失时视为当前没有可提示的商店更新。

以下是完整的结构示例。仓库路径、版本、字节数、SHA-256 和日志均需替换为实际发行值。仅有一个可用附件时可删除另一行源配置。

```json
{
  "android": "0.9.2+49",
  "ios": "0.2.0+2",
  "androidUpdates": {
    "standalone": {
      "enabled": true,
      "version": "0.9.2+49",
      "notes": "修复连接状态提示。\n改善 Android 上的更新体验。",
      "bytes": 84554505,
      "sha256": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
      "sources": [
        {
          "id": "atomgit",
          "enabled": true,
          "priority": 10,
          "url": "https://api.atomgit.com/api/v5/repos/EXAMPLE/horizon-link/releases/v0.9.2/attach_files/Horizon-Link.apk/download",
          "redirectHosts": []
        },
        {
          "id": "gitee",
          "enabled": true,
          "priority": 20,
          "url": "https://gitee.com/EXAMPLE/horizon-link/releases/download/v0.9.2/Horizon-Link.apk",
          "redirectHosts": []
        }
      ]
    },
    "vivo": {
      "enabled": true,
      "version": "0.9.1+48",
      "notes": "改善 Android 上的更新体验。",
      "bytes": 84554505
    }
  }
}
```

- Android 使用 `major.minor.patch+versionCode`。候选的构建号须高于已安装构建号，且版本名不得低于已安装版本。独立渠道使用字节数、SHA-256、包名和当前签名者集合校验同一个通用 APK。签名轮换需单独安排迁移。
- 数字较小的 `priority` 优先。源的 `enabled: false` 可立即下线该源，两个启用源的 APK 必须逐字节相同。源列表为空时更新提示说明暂无可用来源。仅接受平台 Release 的 HTTPS 附件入口，填入稳定地址，不填账号、访问令牌或带临时签名的直链。
- `redirectHosts` 可省略，填发布前实际验证的额外 HTTPS 主机名。每次跨主机跳转都必须匹配列表，并遵循平台下载条款。客户端下载时处理限流、响应中断和不支持 Range 的情况。只有范围与总大小匹配的 `206` 会追加到缓存，`200` 从头覆盖，`416` 或范围不符会再尝试完整 GET。
- vivo 只读 vivo 清单，`bytes` 可省略，以商店实际大小为准。商店已安装且版本不低于 8.1（构建号 3100）时，用户点击后唤起 vivo 官方详情页自更新入口。较旧版本尝试普通详情页。官方查询接口需要开发者账号和密钥用于签名，本方案使用已公开上架的 COS 渠道版本。 [vivo 接入文档](https://swsdl.vivo.com.cn/appstore/developer/uploadFile/20221108/b86up4/vivo%E6%8E%A5%E5%85%A5%E6%96%87%E6%A1%A3.pdf#page=8)
- 自动检查在用户同意隐私政策后的首页首帧开始，每渠道 12 小时最多一次。同版本自动提示相隔至少七天，跳过后只在手动检查时可再次看到。手动检查保留即时重试。安装需用户在 Android 系统安装器确认，首次可能需要允许此来源安装应用。

## 平台核查与启用条件

| 平台 | 官方信息 | 匿名样例与限制 |
| --- | --- | --- |
| AtomGit | Release 附件的 API 明确允许匿名访问。公开的上传地址文档未给出 Release 附件大小上限，仓库普通文件上传上限适用于另一接口。 | 公开样例元数据请求返回 HTTP 429。未确认目标项目附件大小上限、匿名大文件下载、Range 和下载流量配额。 [下载接口](https://atomgit-api-doc.atomgit.com/14.release/224.download_the_release_attachment_from_the_repository.html) · [上传接口](https://atomgit-api-doc.atomgit.com/14.release/219.get_the_upload_address_of_the_release_attachment.html) · [服务条款](https://docs.atomgit.com/docs/help/home/protocol/terms-of-service/) |
| Gitee | 一般项目单附件上限 100M、仓库附件总额 1G，推荐项目 5G，GVP 单附件 200M、总额 20G。官方提供 Release 附件下载路由。 | 对公开样例匿名请求 `Range: bytes=0-0`，一次重定向后返回文件类型的 HTTP 200，未证明支持续传。下载流量配额及目标附件仍待核验。 [Release 限额](https://help.gitee.com/repository/release/create) · [附件路由](https://blog.gitee.com/2022/08/18/update/) · [服务条款](https://gitee.com/terms) |

正式启用某个源前，在对应项目中确认实际上传限制、正常发布用途、附件流量和限流规则。对最终 APK 用无 Cookie、无凭证的请求检查所有跳转并完整下载，核对下载大小和 SHA-256。单独发送 `Range: bytes=0-0` 并检查 `206` 和完整的 `Content-Range`。可用但忽略 Range 的源仍可完整下载。对返回登录页、403 或持续 429 的源保持关闭，待平台和实际附件核验通过后再启用。

## 后续发行操作

1. 按 [Android 发行](ANDROID_RELEASE.md) 准备生产签名和版本。使用 `scripts/android/build_android_release.ps1 -UpdateChannel standalone` 构建独立版，使用 `-UpdateChannel vivo` 构建商店版，脚本默认 `-UpdateChannel disabled`，用于其他分发。直接运行 Gradle 或 Flutter 构建时可通过进程变量 `HL_ANDROID_UPDATE_CHANNEL` 选渠道，缺省为 `disabled`。只有 standalone 清单声明安装未知来源 APK 的权限。由 vivo 应用商店安装的包优先识别为 vivo。
2. 用原生产证书签发通用 APK，检查包名、版本名、构建号、证书、APK 字节数和 SHA-256。独立版的两份 Release 附件使用这同一个文件。首次需要通过相应渠道取得带更新能力的安装版本。
3. 独立版经目标 Release 的匿名验证和 Android 覆盖安装后，再编辑 COS 独立渠道条目及兼容的顶层 `android`。vivo 审核及灰度期间保留此前已公开且可更新的商店版本。待目标版本对相应用户实际可用后，再填写 vivo 条目。iOS 由其发行流程维护。
4. 上传前先在离线样例中验证旧版客户端、各渠道版本和下载路由。发布后用旧独立版检查两源、续传、权限拒绝后重试和覆盖安装后的存档，用 vivo 版核对审核期提示及商店跳转。撤下某个源时关闭该条目。需要撤回整个渠道的提示时将渠道 `enabled` 设为 `false`。
