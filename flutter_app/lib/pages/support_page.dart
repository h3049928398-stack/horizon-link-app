import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/app_theme.dart';
import 'problem_feedback_page.dart';

// Can be disabled independently for a distribution at build time.
const supportEnabled = bool.fromEnvironment(
  'SUPPORT_ENABLED',
  defaultValue: true,
);

enum _Code {
  wechat(
    '微信支持',
    'WeChat Pay',
    Color(0xff087b46),
    Color(0xff58db97),
    828,
    202,
    256,
    424,
  ),
  alipay(
    '支付宝支持',
    'Alipay',
    Color(0xff125ec2),
    Color(0xff79baff),
    1708,
    266,
    890,
    1176,
  );

  const _Code(
    this.zh,
    this.en,
    this.light,
    this.dark,
    this.width,
    this.x,
    this.y,
    this.side,
  );
  final String zh, en;
  final Color light, dark;
  // Square viewport in the original poster, including the white quiet zone.
  final double width, x, y, side;
  String get asset => 'assets/support_$name.jpeg';

  Widget image() => AspectRatio(
    aspectRatio: 1,
    child: FittedBox(
      child: ColoredBox(
        color: Colors.white,
        child: Padding(
          padding: EdgeInsets.all(side * .03),
          child: SizedBox.square(
            dimension: side,
            child: Stack(
              children: [
                Positioned(
                  left: -x,
                  top: -y,
                  width: width,
                  child: Image.asset(
                    asset,
                    excludeFromSemantics: true,
                    filterQuality: FilterQuality.medium,
                    errorBuilder: (_, _, _) => SizedBox.square(
                      dimension: width,
                      child: const Icon(Icons.broken_image_outlined),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class SupportPage extends StatelessWidget {
  const SupportPage({super.key, required this.english, required this.platform});
  final bool english;
  final String platform;
  String _t(String zh, String en) => english ? en : zh;

  Widget _card(BuildContext context, _Code code) {
    final accent = context.isDark ? code.dark : code.light;
    final label = english ? code.en : code.zh;
    return Expanded(
      child: Material(
        color: Color.alphaBlend(
          accent.withValues(alpha: .06),
          context.appSurface,
        ),
        shape: context.panelShape(
          13,
          side: BorderSide(color: accent.withValues(alpha: .24)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => _Preview(code: code, english: english),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 10),
                code.image(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(
      color: context.appMuted,
      height: 1.45,
      fontSize: 14,
    );
    return Scaffold(
      appBar: AppBar(title: Text(_t('支持我们', 'Support us'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 34,
                    backgroundColor: context.isDark
                        ? const Color(0xff492d39)
                        : const Color(0xffffe6ec),
                    child: const Icon(
                      Icons.favorite_rounded,
                      size: 36,
                      color: Color(0xffef7797),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _t('让热爱持续前行', 'Keep the passion going'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _t(
                      'Horizon Link 是一款由个人独立开发的应用。如果它为你的游戏体验带来了帮助，欢迎自愿支持我们的开发工作。',
                      'Horizon Link is built by one independent developer. If it has made your game more enjoyable, you’re welcome to support its development.',
                    ),
                    style: muted,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 22),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _card(context, _Code.wechat),
                        const SizedBox(width: 12),
                        _card(context, _Code.alipay),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _t('点击二维码放大查看或保存', 'Tap a code to enlarge or save it'),
                    style: muted,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 24),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _t('支持用途', 'How your support helps'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  AppGroup(
                    children: [
                      for (final (icon, label) in [
                        (
                          Icons.dns_outlined,
                          _t('服务器及域名维护', 'Servers and domain names'),
                        ),
                        (
                          Icons.cloud_outlined,
                          _t('云存储及网络服务', 'Cloud storage and networking'),
                        ),
                        (
                          Icons.code_rounded,
                          _t(
                            '新功能开发与持续维护',
                            'New features and ongoing maintenance',
                          ),
                        ),
                      ])
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Icon(icon, color: context.appMuted, size: 21),
                              const SizedBox(width: 12),
                              Expanded(child: Text(label)),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text(
                    _t(
                      '支持完全自愿，不影响任何功能的正常使用，也不会获得额外权益。',
                      'Support is entirely optional. All features remain available to everyone, with no extra benefits for supporters.',
                    ),
                    style: muted,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    _t(
                      '感谢每一位陪伴 Horizon Link 成长的玩家。',
                      'Thank you to every player who has helped Horizon Link grow.',
                    ),
                    textAlign: TextAlign.center,
                  ),
                  TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => ProblemFeedbackPage(
                          english: english,
                          platform: platform,
                        ),
                      ),
                    ),
                    child: Text(
                      _t('问题反馈', 'Report a problem'),
                      style: TextStyle(color: context.appAccentText),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Preview extends StatefulWidget {
  const _Preview({required this.code, required this.english});
  final _Code code;
  final bool english;
  @override
  State<_Preview> createState() => _PreviewState();
}

class _PreviewState extends State<_Preview> {
  static const _photos = MethodChannel('horizon_link/support_photo');
  bool saving = false;
  String? message;
  String _t(String zh, String en) => widget.english ? en : zh;
  Future<void> _save() async {
    if (saving) return;
    setState(() {
      saving = true;
      message = null;
    });
    String? status;
    try {
      final data = await rootBundle.load(widget.code.asset);
      if (!mounted) return;
      status = await _photos.invokeMethod<String>(
        'save',
        Uint8List.sublistView(data),
      );
    } on Exception {
      status = 'failed';
    } on FlutterError {
      status = 'failed';
    }
    if (!mounted) return;
    setState(() {
      saving = false;
      message = switch (status) {
        'saved' => _t('已保存至相册', 'Saved to Photos'),
        'file' => _t('已保存到所选位置', 'Saved to the selected location'),
        'cancelled' => _t('已取消保存', 'Save cancelled'),
        'denied' => _t(
          '未获添加照片权限，请在系统设置中允许后重试。',
          'Allow adding photos in Settings and try again.',
        ),
        _ => _t(
          '保存失败，请检查存储空间后重试。',
          'Could not save. Check available storage and try again.',
        ),
      };
    });
  }

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: context.appSurface,
    insetPadding: const EdgeInsets.all(16),
    constraints: const BoxConstraints(maxWidth: 460),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.english ? widget.code.en : widget.code.zh,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const CloseButton(),
            ],
          ),
          widget.code.image(),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: saving ? null : _save,
            child: Text(
              saving ? _t('正在保存…', 'Saving…') : _t('保存至相册', 'Save to Photos'),
              textAlign: TextAlign.center,
            ),
          ),
          if (message != null)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(message!, textAlign: TextAlign.center),
              ),
            ),
        ],
      ),
    ),
  );
}
