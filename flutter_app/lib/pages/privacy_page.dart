import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/release_info.dart';

String privacyText(bool en) {
  String info(String value) =>
      value.isEmpty ? (en ? 'Unavailable' : '暂无') : value;
  if (en) {
    return '''Horizon Link Privacy Notice
Policy version: ${ReleaseInfo.policyVersion}
Effective date: ${info(ReleaseInfo.effectiveDate)}
Developer: ${info(ReleaseInfo.developer)}
Privacy / support contact: ${info(ReleaseInfo.email)}

1. Local game data
After you agree, the app reads local IPv4 addresses to help configure the game and listens for UDP on your selected port. Game telemetry includes vehicle status, game world coordinates, race timers and positions. These are not your phone's geographic location. Telemetry, up to eight recordings (12,000 samples each), driving time by game and car, preferences and content cache stay in the app's local storage. An unfinished recording may be recovered after restart. The app does not upload driving times or recordings to the developer.

Vehicle details also store each game's and car's longest continuous valid drive and the performance class, performance index, drivetrain and cylinder count last received while driving. These details are included in driving backups and are not uploaded to the developer or COS. Missing historical data is not inferred.

2. Weekly content and announcements
After you agree, the app requests public weekly JSON from Tencent Cloud COS over HTTPS for the selected game. Tencent Cloud receives your network IP address and ordinary request information and may process access logs under its own rules. These requests include no telemetry or settings. Startup, selected pages, and returning to the app can trigger checks. Each game has a six-hour interval after a successful check, and manual refresh can bypass it. Weekly content has no cloud push or continuous polling. You can check the version in Settings. Android channels with in-app updates also check on startup after consent. These checks use the same public version list in Tencent Cloud COS and compare versions on your device. Check times and update prompt choices stay on your device. When you choose to update the standalone edition, AtomGit, Gitee or their attachment delivery hosts receive your IP address and standard request information. The APK is held in app cache and Android asks you to confirm installation. The vivo edition uses vivo App Store for downloads and installation.

After agreement, each cold start and return from the background checks public announcement JSON from Tencent Cloud COS over HTTPS. Displaying an announcement loads its images from the same COS origin. Tencent Cloud receives your network IP address and ordinary request information; no settings or telemetry are attached. The last valid announcement and the read dismissal for its revision stay on this device, separately from driving-record backups. Updates appear again. If the object is absent, offline or unavailable, the last valid announcement is kept; without valid content no dialog appears. Withdrawal stops announcement requests.

If a Tencent Cloud COS car thumbnail source is configured, Driving stats and vehicle-change presentations request images for the cars they display over HTTPS. The request path contains the game and car model ID. Tencent Cloud may log that path, your network IP address and standard request information. Images are cached in memory and, on Android and iOS, in the app's local cache directory for reuse after restart. The disk cache is limited to 64 MiB and removes the least recently used images when full. The system may reclaim it. Car images are excluded from driving-record backups.

3. Websites and browser
WebView is created only when you choose to open a guide. Xiaoheihe, Forza and linked community guide websites receive network requests and may use cookies, web storage and account information you enter under their own policies. The app does not read your passwords. Other HTTPS sites require confirmation before opening in your system browser. My Forza also opens in the system browser. Browser data is managed by that browser. Withdrawing consent clears this app's WebView cookies and local web storage.

4. Problem reports
When you tap Send feedback, the app sends your description, platform, app version if available, and a random reference number over HTTPS to the developer's website, ninaaa.cloud. The website receives your network IP address when handling the request. The developer uses reports to investigate problems, restricts access to authorized site administrators, and retains reports for up to 90 days. The app attaches no settings, driving records, location, device identifiers or logs. Please leave out passwords and personal information. Use the contact above and include your reference number to request deletion.

5. Android vivo push
On supported vivo/iQOO Android devices, after agreement the app initializes vivo Push SDK 4.1.7.0 by Vivo Mobile Communication Co., Ltd. to register for notifications and measure SDK API call success. The SDK processes app information (AppID, AppKey, package name, app version and SDK version), the app-specific device identifier (RegID), device type and system type/version. See https://dev.vivo.com.cn/documentCenter/doc/878 for the provider's policy. After registration, the app subscribes the device to the fixed all_users topic through the vivo SDK to deliver notifications to registered devices. The developer does not upload telemetry, settings or RegID to a developer server. Notification taps open the app homepage. System notification permission is requested after agreement; you can deny it, disable vivo notifications in Settings, or withdraw consent to turn off push and request registration deletion. iOS and unsupported devices do not initialize this SDK. Push registration/settings are excluded from driving backups.

6. Permissions, export and retention
Support is voluntary and grants no benefits. Codes are bundled locally. Only when you save a code does iOS request add-only Photos access or Android write to Pictures or your chosen location. This feature does not read your library or collect transaction data. WeChat Pay or Alipay handles scanning and payment under its own rules.

Android may request notification permission for message notifications. Android internet/network access supports UDP, feedback and content/web access. The app does not request phone location, contacts, microphone, camera or broad storage permissions. No advertising SDK is included; vivo SDK processing is described above. Copying JSON writes the selected record to the system clipboard. File backup/restore uses the system document picker; the destination provider you choose may be a cloud drive. Backup files contain settings, driving times, vehicle details and recordings in plain text. Keep them private. Content caches, announcement read choices, web cookies and privacy consent are excluded. Imported backups never grant consent.

7. Your choices
Before agreement, no UDP listener, address scan, weekly or announcement request, feedback submission or WebView is started. You can decline, read this notice, or return later. Review this notice and withdraw in Settings; withdrawal stops these services and returns to the notice without deleting settings or recordings. Data management lets you back up, restore or delete recordings. Android app-data clearing/uninstall removes local data; export and verify a backup first. A changed policy version requires agreement again. Contact the address above for privacy requests.

8. Workshop (when available)
You can browse, search and copy public works without signing in. When you open Workshop, the app requests content over HTTPS from the developer's site, ninaaa.cloud. The site processes your network IP address and request information, including search criteria, to serve results and limit abuse. A report sends the work ID, report category and request ID for authorized administrators to review.

Signing in, submitting and managing your works requires verification of a mainland China mobile number. When you request a code, the app sends your number to the developer's server. The server uses Alibaba Cloud's SMS verification API and sends your number and the verification request ID to Alibaba Cloud Computing (Beijing) Co., Ltd. to send the SMS. It also sends the code you enter for verification. SMS sign-in does not invoke a carrier SDK. When SIM sign-in is available, the Alibaba Cloud SDK starts when you open Workshop sign-in after accepting this privacy policy. Alibaba Cloud and your carrier process IP, network and device information over mobile data to display a masked number. After you accept the carrier terms, user agreement and privacy policy and tap sign in, the app sends a short-lived token to the developer’s server, which obtains your number from Alibaba Cloud for the same Workshop account. You may cancel and use SMS instead. See https://help.aliyun.com/zh/pnvs/use-cases/sms-verify-for-individual-developers . The developer's Workshop account database does not store plaintext mobile numbers or verification codes. It uses a keyed digest of your number to identify your account. Your number is never displayed publicly. The Workshop refresh credential is kept in device secure storage to restore sign-in and is excluded from driving backups. Signing out or withdrawing privacy consent clears it.

Submissions include the game, car, work category, title, share code or game ID (public after approval), description, performance information, confirmation of publication rights, and any optional player name or images you provide. The app reads only the files you select with the system picker, re-encodes the images and strips original metadata. Processed images may be uploaded to private server storage before final submission so they can be attached to the work. Workshop submissions do not include driving recordings, game telemetry or app settings. Please submit only material you have the right to publish and avoid including private information about yourself or others.

Pending works are visible to you and authorized reviewers. Once approved, the work, images, Workshop author name (including an approved nickname), optional player name and publication time are public. Editing an approved work returns it to review. Withdrawal or removal stops public access. Copies others have already saved may remain on their devices.

The keyed phone digest, submitted works and attached images are retained while the account and works exist to maintain the account and review status. Unattached uploads are regularly cleared after their 24-hour expiry, and SMS verification challenges expire after five minutes. Reports are processed and regularly cleared after resolution. You can manage works in My Works and delete them after withdrawal. In Settings, use Account Management to delete your Workshop account. This requires recent SMS verification and a second confirmation. Account deletion removes the server-side Workshop account, associated works and images and revokes sessions. Any information that must be kept by law or to resolve disputes is retained only as necessary. Contact the email above to access, correct, copy or delete personal information or ask about moderation and privacy. Signing out, withdrawing app privacy consent or uninstalling does not delete your Workshop account.

Usage notice
This app supports in-game driving and navigation. Experimental UDP fields and game map alignment still require real-game validation. Pause, rewind and interruptions may affect race detection. Third-party guide copyright remains with its authors. This app is free and has no advertising.''';
  }
  return '''Horizon Link 隐私政策与使用说明
政策版本：${ReleaseInfo.policyVersion}
生效日期：${info(ReleaseInfo.effectiveDate)}
开发者：${info(ReleaseInfo.developer)}
隐私与支持联系邮箱：${info(ReleaseInfo.email)}

一、本地游戏数据
同意后，本应用读取本机局域网 IPv4 地址以帮助配置游戏，并在指定端口监听 UDP。游戏遥测包含车辆状态、游戏世界坐标、赛事计时与名次；游戏坐标不是手机地理位置。设置、按游戏和车型累计的驾驶时长、最近八段记录（每段最多 12,000 点）与内容缓存保存在本应用本地目录，未结束的记录可在重启后恢复查看。本应用不向开发者上传时长或驾驶记录。

车辆详情还在本地保存各游戏和车型的最长连续有效行驶时间，以及最近一次有效行驶时收到的性能等级、性能指数、驱动方式和气缸数。这些详情随驾驶备份导出，不上传到开发者或 COS；历史数据缺失时不推测。

二、每周内容与公告
同意后，应用通过 HTTPS 从腾讯云 COS 请求所选游戏的公开每周活动 JSON。腾讯云会接收网络 IP 地址和常规请求信息，并可能按其规则处理访问日志。请求不附带遥测或设置。启动、进入相关页面或返回前台可以触发检查。每款游戏在成功检查后的六小时内通常跳过，手动刷新可强制检查。每周内容没有云推送或持续轮询。应用在设置里手动检查版本。支持应用内更新的 Android 渠道也会在同意后于启动时检查，从腾讯云 COS 读取同一公开版本清单，在本机比较版本。检查时间和更新提示选择仅保存在本机。独立版在您点击更新后从 AtomGit、Gitee 或其附件下载节点请求 APK，下载方会收到 IP 地址和常规请求信息。安装包暂存在应用缓存中，安装由 Android 系统确认。vivo 版由 vivo 应用商店提供下载和安装。

同意后，应用在每次冷启动和从后台返回时通过 HTTPS 检查腾讯云 COS 公告 JSON，显示公告时从同一 COS 域名读取图片。腾讯云会接收网络 IP 地址和常规请求信息，不附带设置或遥测。上次有效公告与当前修订的已读免提示选择仅保存在本机，独立于驾驶记录备份；公告更新会再次提示。未建立对象、离线或检查失败时保留上次有效公告，没有有效内容则不弹窗。撤回同意停止公告请求。

配置腾讯云 COS 车图来源后，驾驶统计和换车展示会通过 HTTPS 请求当前所显示的车型图片。请求路径包含游戏和车型编号，腾讯云可能记录该路径、网络 IP 地址和常规请求信息。图片缓存在内存中；Android 和 iOS 还保存到应用本地缓存目录，供重启后复用。磁盘缓存上限为 64 MiB，超限时移除最久未使用的图片，系统也可能回收缓存。车图不包含在驾驶记录备份中。

三、第三方网页
只有主动打开攻略时才创建 WebView。小黑盒、Forza 及提供攻略链接的社区网站会收到网络请求，并可能按其自身政策使用 Cookie、网页存储及您主动输入的账号信息；本应用不读取密码。跨站 HTTPS 链接经确认后交由系统浏览器打开，My Forza 同样在系统浏览器打开。浏览器数据由浏览器管理。撤回同意会清除本应用 WebView 的 Cookie 和网页本地存储。

四、问题反馈
点击「发送反馈」后，应用通过 HTTPS 向开发者网站 ninaaa.cloud 提交您填写的问题描述、平台、可取得的应用版本和随机反馈编号。网站处理请求时会收到网络 IP 地址。开发者使用反馈排查问题，仅授权网站管理员可查看，反馈最长保留 90 天。应用不会附带设置、驾驶记录、位置、设备标识或日志。请勿填写密码或个人信息。如需删除已提交的反馈，请通过上述邮箱联系并提供反馈编号。

五、Android vivo 推送
在支持的 vivo/iQOO 安卓设备上，同意后应用初始化维沃移动通信有限公司提供的 vivo推送SDK 4.1.7.0，用于消息通知和统计 SDK 接口调用成功率。SDK 处理应用基本信息（AppID、AppKey、包名、应用版本号、SDK 版本）、应用内设备标识符（RegID）、设备类型、系统类型及版本。提供方隐私政策：https://dev.vivo.com.cn/documentCenter/doc/878 。设备注册成功后，应用通过 vivo SDK 统一订阅 all_users 主题，用于面向已注册设备发送通知。开发者不向自有服务器上传遥测、设置或 RegID。点击通知打开应用首页。同意后可申请系统通知权限；可拒绝权限、在设置关闭 vivo 消息通知，或撤回同意以关闭推送并请求注销注册。iOS 与不支持设备不初始化此 SDK。推送注册与开关不进入驾驶备份。

六、权限、导出与保存
“支持我们”仅展示本地收款码，完全自愿，无额外权益。点击保存时，iOS 仅申请添加照片权限，Android 写入相册或由您选择位置。本功能不读取相册、不收集交易信息。扫码及支付由微信或支付宝按其规则处理。

Android 可能为消息通知申请系统通知权限。安卓网络权限用于 UDP、问题反馈、内容及网页访问。不申请手机定位、通讯录、麦克风、相机或广泛存储权限；不集成广告 SDK；vivo SDK 的处理范围见上节。主动复制 JSON 会把该记录写入系统剪贴板。文件备份与恢复使用系统文件选择器，您选择的目标也可能是云盘。备份以明文包含设置、驾驶时长、车辆详情及驾驶记录，请妥善保管。备份不含内容缓存、公告已读选择、网页 Cookie 或隐私同意，导入不会代替同意。

七、您的选择
同意前不启动 UDP、地址扫描、周内容及公告请求、反馈提交或 WebView。您可拒绝、阅读政策或稍后再决定。在设置可再次查看并撤回；撤回停止上述服务并返回告知页，不删除设置和记录。数据管理可备份、恢复或删除记录。系统清除应用数据或卸载会删除本地数据，请先导出并验证备份。政策版本变化时再次征求同意。隐私请求请联系上述邮箱。

八、创意工坊（功能开放后适用）
您可以不登录就浏览、搜索和复制公开作品。打开工坊时，应用会通过 HTTPS 向开发者网站 ninaaa.cloud 请求工坊内容。网站会处理网络 IP 地址与请求信息（包括搜索条件）以返回结果和限制滥用。举报会提交作品编号、举报类别及请求编号，由授权管理员处理。

登录、投稿和管理个人作品需要验证中国大陆手机号。点击获取验证码时，手机号会发送给开发者服务端。服务端调用阿里云号码认证服务的短信认证 API，向阿里巴巴云计算（北京）有限公司提供手机号和本次认证请求编号以发送短信，验证时另提交您输入的验证码。短信登录不调用号码认证客户端 SDK。若提供本机号码一键登录，您同意本隐私政策并进入工坊登录页时，应用会启动阿里云号码认证 SDK。阿里云与对应运营商通过移动网络处理 IP 地址、网络和设备信息以展示掩码号码。您在授权页同意运营商条款、用户协议和隐私政策并点击登录后，应用将短期认证令牌发送给开发者服务端，服务端向阿里云换取当前手机号，用于登录同一工坊账号。您可以取消并选择短信登录。服务说明见 https://help.aliyun.com/zh/pnvs/use-cases/sms-verify-for-individual-developers 。开发者服务端不在工坊账号库保存明文手机号或验证码，使用带服务端密钥的手机号摘要关联账号，手机号不会公开。工坊刷新凭证保存在设备安全存储中，用于下次打开时恢复登录，不纳入驾驶备份。退出或撤回隐私同意后清除本机凭证。

投稿会提交游戏、车型、作品类别、标题、分享代码或游戏 ID（审核通过后公开）、作品说明、性能数据、授权确认及您选填的游戏玩家名和选传图片。图片由系统相册读取您选定的图片，应用在本地生成三档 WebP 图片并去除原始图片元数据。处理后的图片可能在最终提交前上传到服务端私有暂存区，用于绑定作品。工坊不会随投稿附带驾驶记录、游戏遥测或设置。请仅提交您有权发布的内容，避免在文字或图片中包含您或他人的私人信息。

您与授权审核人员可查看待审作品。审核通过后，作品内容、图片、工坊作者名（含审核通过的昵称）、您选填的游戏玩家名与发布时间会公开显示。修改已公开作品会使其重新待审，撤回或下架会停止公开访问。已经被他人保存的副本可能仍在其设备上。

手机号摘要、已提交作品和绑定图片用于维持账户与审核状态，按账户和作品存续期间保存。未绑定作品的上传图片在有效期 24 小时届满后定期清理，短信验证码挑战有效期为 5 分钟。举报信息用于核查与处理，办结后定期清理。您可在「我的作品」管理作品，撤回后可删除。您可在「设置 → 账号管理」注销工坊账户，注销需要近期短信验证和二次确认。注销会删除服务端工坊账户及关联作品、图片并撤销登录会话。依法或处理争议确需保留的信息，仅在所需范围和期间保留。您可通过本政策所列邮箱申请查询、更正、复制或删除个人信息，或咨询工坊审核与隐私问题。退出登录、撤回应用隐私同意或卸载不等同于注销工坊账户。

使用说明
本应用提供游戏内驾驶辅助。实验 UDP 字段及游戏地图对应关系仍待实测，暂停、回溯或断流可能影响赛事判断。攻略版权归原作者所有。本应用免费且无广告。''';
}

class PrivacyPage extends StatelessWidget {
  const PrivacyPage({super.key, this.english = false});
  final bool english;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(english ? 'Privacy & usage' : '隐私政策与使用说明')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        SelectableText(
          privacyText(english),
          style: const TextStyle(height: 1.8),
        ),
        if (ReleaseInfo.policyUrl.isNotEmpty)
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse(ReleaseInfo.policyUrl),
              mode: LaunchMode.externalApplication,
            ),
            child: Text(
              english ? 'Online policy (opens browser)' : '在线政策（打开浏览器）',
            ),
          ),
      ],
    ),
  );
}
