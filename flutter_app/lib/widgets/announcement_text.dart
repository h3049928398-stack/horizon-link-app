import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Plain announcement text with tappable web URLs.
class AnnouncementText extends StatefulWidget {
  const AnnouncementText(
    this.text, {
    super.key,
    required this.onOpen,
    required this.english,
    this.style,
  });

  final String text;
  final ValueChanged<String> onOpen;
  final bool english;
  final TextStyle? style;

  @override
  State<AnnouncementText> createState() => _AnnouncementTextState();
}

class _AnnouncementTextState extends State<AnnouncementText> {
  final _recognizers = <TapGestureRecognizer>[];
  late List<InlineSpan> _spans;
  static final _links = RegExp(
    r'''https?://[^\s<>"，。；！？、【】「」（）]+''',
    caseSensitive: false,
  );

  @override
  void initState() {
    super.initState();
    _updateSpans();
  }

  @override
  void didUpdateWidget(AnnouncementText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _updateSpans();
  }

  void _clearRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  void _updateSpans() {
    _clearRecognizers();
    _spans = [];
    var cursor = 0;
    for (final match in _links.allMatches(widget.text)) {
      var url = match.group(0)!;
      url = url.replaceFirst(RegExp(r'[.,;:!?]+$'), '');
      for (final pair in [('(', ')'), ('[', ']'), ('{', '}')]) {
        while (url.endsWith(pair.$2) &&
            pair.$2.allMatches(url).length > pair.$1.allMatches(url).length) {
          url = url.substring(0, url.length - 1);
        }
      }
      // A matching prose quote is not part of the URL; internal quotes are.
      if (match.start > 0 &&
          widget.text[match.start - 1] == "'" &&
          url.endsWith("'")) {
        url = url.substring(0, url.length - 1);
      }
      final uri = Uri.tryParse(url);
      if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) continue;
      _spans.add(TextSpan(text: widget.text.substring(cursor, match.start)));
      final recognizer = TapGestureRecognizer()
        ..onTap = () => widget.onOpen(url);
      _recognizers.add(recognizer);
      _spans.add(
        TextSpan(
          text: url,
          mouseCursor: SystemMouseCursors.click,
          recognizer: recognizer,
          style: const TextStyle(decoration: TextDecoration.underline),
        ),
      );
      cursor = match.start + url.length;
    }
    _spans.add(TextSpan(text: widget.text.substring(cursor)));
  }

  @override
  void dispose() {
    _clearRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    hint: _recognizers.isEmpty
        ? null
        : widget.english
        ? 'Tap to open link'
        : '点击打开链接',
    child: Text.rich(TextSpan(children: _spans), style: widget.style),
  );
}
