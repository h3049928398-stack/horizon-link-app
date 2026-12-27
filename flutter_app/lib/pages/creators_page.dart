import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/creator_directory.dart';
import '../widgets/app_theme.dart';

class CreatorsPage extends StatefulWidget {
  const CreatorsPage({
    super.key,
    required this.english,
    this.directory,
    this.open,
  });
  final bool english;
  final CreatorDirectory? directory;
  final Future<bool> Function(Uri)? open;

  @override
  State<CreatorsPage> createState() => _CreatorsPageState();
}

class _CreatorsPageState extends State<CreatorsPage> {
  late final directory = widget.directory ?? CreatorDirectory();
  List<Creator>? rows;
  bool loading = true;
  bool failed = false;
  bool cacheFailed = false;
  String copy(String zh, String en) => widget.english ? en : zh;

  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    directory.close();
    super.dispose();
  }

  Future<void> load() async {
    if (!loading) {
      setState(() {
        loading = true;
        failed = false;
      });
    }
    if (rows == null) {
      try {
        final raw = await directory.read();
        if (mounted && raw != null) {
          final cached = CreatorDirectory.parse(raw);
          setState(() => rows = cached);
        }
      } catch (_) {
        // A damaged cache must not prevent a fresh request.
      }
    }
    if (!mounted) return;
    try {
      final raw = await directory.fetch();
      final fresh = CreatorDirectory.parse(raw);
      if (!mounted) return;
      rows = fresh;
      cacheFailed = false;
      try {
        await directory.write(raw);
      } catch (_) {
        cacheFailed = true;
      }
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> open(Uri uri) async {
    try {
      if (await (widget.open?.call(uri) ??
          launchUrl(uri, mode: LaunchMode.externalApplication))) {
        return;
      }
    } catch (_) {
      // The platform may have no handler for this URL.
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            copy(
              '无法打开主页，请稍后重试',
              'Could not open this profile. Try again later.',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = rows ?? const <Creator>[];
    return Scaffold(
      appBar: AppBar(title: Text(copy('创作者名单', 'Creators'))),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView.builder(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              itemCount: entries.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ThankYou(english: widget.english),
                      const SizedBox(height: 24),
                      if (loading)
                        LinearProgressIndicator(
                          semanticsLabel: copy('正在更新名单', 'Updating creators'),
                        ),
                      if (!loading && (failed || cacheFailed))
                        _status(
                          failed
                              ? (rows == null
                                    ? copy(
                                        '名单加载失败，请检查网络',
                                        'Check your connection and try again.',
                                      )
                                    : copy(
                                        '更新失败，显示上次保存的名单',
                                        'Update failed. Showing the saved list.',
                                      ))
                              : copy(
                                  '名单已更新，但未能保存到本机',
                                  'Updated, but could not save offline.',
                                ),
                        ),
                      if (!loading && entries.isEmpty && !failed)
                        _status(
                          copy('暂无合作创作者', 'No creators yet'),
                          retry: false,
                        ),
                      if (entries.isNotEmpty) ...[
                        if (loading || failed || cacheFailed)
                          const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                copy('游戏 ID', 'Game ID'),
                                style: Theme.of(context).textTheme.labelLarge
                                    ?.copyWith(color: context.appMuted),
                              ),
                            ),
                            Text(
                              copy(
                                '共 ${entries.length} 位',
                                '${entries.length} ${entries.length == 1 ? 'creator' : 'creators'}',
                              ),
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(color: context.appMuted),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        const Divider(height: 1),
                      ],
                    ],
                  );
                }
                return _CreatorRow(creator: entries[index - 1], onOpen: open);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _status(String message, {bool retry = true}) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          Icon(
            retry ? Icons.sync_problem_rounded : Icons.groups_outlined,
            color: context.appMuted,
            size: 28,
          ),
          const SizedBox(height: 10),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.appMuted),
          ),
          if (retry) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: load,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(copy('重试', 'Retry')),
            ),
          ],
        ],
      ),
    ),
  );
}

class _CreatorRow extends StatelessWidget {
  const _CreatorRow({required this.creator, required this.onOpen});
  final Creator creator;
  final ValueChanged<Uri> onOpen;

  @override
  Widget build(BuildContext context) {
    final accent = context.appAccentText;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(
            vertical: creator.links.isEmpty ? 20 : 10,
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              Text(
                creator.gameId,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (creator.links.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final link in creator.links)
                      Semantics(
                        label: creator.gameId,
                        child: TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: accent,
                            backgroundColor: context.appSurface,
                            minimumSize: const Size(48, 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: () => onOpen(link.url),
                          iconAlignment: IconAlignment.end,
                          icon: const Icon(Icons.north_east_rounded, size: 16),
                          label: Text(link.platform),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        const Divider(height: 1),
      ],
    );
  }
}

class _ThankYou extends StatelessWidget {
  const _ThankYou({required this.english});
  final bool english;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppGroup(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  english ? 'To every creator' : '致每一位创作者',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                english
                    ? 'Someone set a new personal best today because of a tune you shared. Someone else found a livery that made their car feel like their own. Thank you for sharing your work with us.'
                    : '有人用你反复试跑的调校，终于刷新了自己的单圈纪录。也有人因为你画的一款涂装，又开上了车库里那台落灰的车。谢谢你们愿意把这份热爱分享给大家。',
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.65,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '— Horizon Link',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: context.appAccentText,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 76,
          child: CustomPaint(
            painter: _Roadscape(context.appAccentText, context.appSurface),
          ),
        ),
      ],
    );
  }
}

// A winding road drawn in a 360 × 76 viewport, with the horizon fixed at y=42.
class _Roadscape extends CustomPainter {
  const _Roadscape(this.ink, this.paper);
  final Color ink;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 360;
    final paint = Paint()..color = ink;
    canvas.drawCircle(Offset(279 * sx, 27), 21, paint);
    canvas.scale(sx, 1);
    void layer(Path path, double strength) {
      paint.color = Color.lerp(paper, ink, strength)!;
      canvas.drawPath(
        path
          ..lineTo(360, 76)
          ..lineTo(0, 76)
          ..close(),
        paint,
      );
    }

    layer(
      Path()
        ..moveTo(0, 34)
        ..lineTo(40, 23)
        ..lineTo(69, 30)
        ..lineTo(135, 12)
        ..lineTo(148, 15)
        ..lineTo(166, 10)
        ..lineTo(201, 23)
        ..lineTo(211, 21)
        ..lineTo(262, 38)
        ..lineTo(314, 27)
        ..lineTo(360, 32),
      .12,
    );
    layer(
      Path()
        ..moveTo(0, 21)
        ..lineTo(35, 28)
        ..lineTo(47, 26)
        ..lineTo(96, 42)
        ..lineTo(142, 30)
        ..lineTo(165, 34)
        ..lineTo(187, 29)
        ..lineTo(233, 42)
        ..lineTo(274, 32)
        ..lineTo(288, 33)
        ..lineTo(340, 15)
        ..lineTo(360, 19),
      .25,
    );
    layer(
      Path()
        ..moveTo(0, 42)
        ..quadraticBezierTo(86, 26, 202, 46)
        ..quadraticBezierTo(292, 50, 360, 30),
      .47,
    );
    layer(
      Path()
        ..moveTo(0, 50)
        ..quadraticBezierTo(89, 64, 159, 55)
        ..quadraticBezierTo(234, 45, 360, 55),
      .74,
    );
    final road = Path()
      ..moveTo(89, 76)
      ..cubicTo(114, 54, 258, 60, 237, 49)
      ..quadraticBezierTo(232, 45, 202, 44)
      ..quadraticBezierTo(270, 45, 242, 55)
      ..cubicTo(224, 62, 164, 65, 144, 76)
      ..close();
    canvas.drawPath(road, paint..color = paper);
    canvas.drawPath(
      Path()
        ..moveTo(114, 76)
        ..quadraticBezierTo(124, 71, 142, 68)
        ..lineTo(148, 68)
        ..quadraticBezierTo(127, 72, 121, 76)
        ..close(),
      paint..color = ink,
    );
    canvas.drawPath(
      Path()
        ..moveTo(164, 64)
        ..lineTo(185, 61)
        ..lineTo(190, 61)
        ..lineTo(168, 64)
        ..close(),
      paint,
    );
  }

  @override
  bool shouldRepaint(_Roadscape oldDelegate) =>
      ink != oldDelegate.ink || paper != oldDelegate.paper;
}
