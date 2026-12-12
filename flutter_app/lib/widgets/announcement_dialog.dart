import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/announcement.dart';
import '../services/announcement_service.dart';
import 'ios_options.dart';
import 'announcement_text.dart';

Future<void> showAnnouncement(
  BuildContext context,
  AnnouncementService service,
  Announcement content, {
  required bool english,
}) => showDialog<void>(
  context: context,
  builder: (_) =>
      AnnouncementDialog(service: service, content: content, english: english),
);

class AnnouncementDialog extends StatefulWidget {
  const AnnouncementDialog({
    super.key,
    required this.service,
    required this.content,
    this.english = false,
  });
  final AnnouncementService service;
  final Announcement content;
  final bool english;
  @override
  State<AnnouncementDialog> createState() => _AnnouncementDialogState();
}

class _AnnouncementDialogState extends State<AnnouncementDialog> {
  bool _saving = false;
  String? _error;
  String? _linkStatus;
  final _images = <Uri, Future<Uint8List>>{};
  String copy(String zh, String en) => widget.english ? en : zh;
  @override
  void initState() {
    super.initState();
    for (final block in widget.content.blocks) {
      if (block.image case final uri?) {
        _images.putIfAbsent(uri, () => widget.service.image(uri));
      }
    }
  }

  Future<void> _openLink(String url) async {
    var opened = false;
    try {
      opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
        webOnlyWindowName: '_blank',
      );
    } catch (_) {
      // Keep the announcement usable when no browser is available.
    }
    if (mounted) {
      setState(
        () => _linkStatus = opened
            ? null
            : copy('链接无法打开，请重试', 'Could not open link. Please retry.'),
      );
    }
  }

  Future<void> _acknowledge() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.service.acknowledge(widget.content);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = copy('无法保存，请重试', 'Could not save. Please retry.'),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.content.heading(widget.english)),
          if (_linkStatus != null)
            Semantics(
              liveRegion: true,
              child: Text(
                _linkStatus!,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final block in widget.content.blocks)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: block.image == null
                      ? AnnouncementText(
                          block.label(widget.english),
                          onOpen: _openLink,
                          english: widget.english,
                          style: const TextStyle(height: 1.6),
                        )
                      : FutureBuilder<Uint8List>(
                          future: _images[block.image],
                          builder: (context, snapshot) => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (snapshot.hasData)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: Image(
                                    image: ResizeImage(
                                      MemoryImage(snapshot.data!),
                                      width: 1024,
                                      height: 1600,
                                      policy: ResizeImagePolicy.fit,
                                    ),
                                    fit: BoxFit.contain,
                                    semanticLabel: block.label(widget.english),
                                    errorBuilder: (_, _, _) => Text(
                                      copy('图片加载失败', 'Image unavailable'),
                                    ),
                                  ),
                                )
                              else if (snapshot.hasError)
                                Text(copy('图片加载失败', 'Image unavailable'))
                              else
                                const SizedBox(
                                  height: 80,
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                ),
                              const SizedBox(height: 6),
                              AnnouncementText(
                                block.label(widget.english),
                                onOpen: _openLink,
                                english: widget.english,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: Text(copy('稍后提醒', 'Remind me later')),
        ).forChoice(context, false, copy('稍后提醒', 'Remind me later')),
        FilledButton(
          onPressed: _saving ? null : _acknowledge,
          child: Text(copy('已阅读不再提示', 'Read, don’t show again')),
        ).forChoice(context, true, copy('已阅读不再提示', 'Read, don’t show again')),
      ],
    ),
  );
}
