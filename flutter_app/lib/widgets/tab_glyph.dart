import 'dart:math' as math;

import 'package:flutter/material.dart';

enum TabGlyph { dashboard, map, data, guides, settings }

class TabGlyphIcon extends StatefulWidget {
  const TabGlyphIcon(this.glyph, {super.key, required this.selected});
  final TabGlyph glyph;
  final bool selected;

  @override
  State<TabGlyphIcon> createState() => _TabGlyphIconState();
}

class _TabGlyphIconState extends State<TabGlyphIcon>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 440),
    value: 1,
  );
  bool _reduced = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduced =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (_reduced && _motion.isAnimating) _motion.value = 1;
  }

  @override
  void didUpdateWidget(TabGlyphIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected == widget.selected) return;
    if (widget.selected && !_reduced) {
      _motion.forward(from: 0);
    } else {
      _motion.value = 1;
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(theme.size ?? 22),
        painter: _GlyphPainter(
          widget.glyph,
          widget.selected,
          theme.color!,
          _motion,
        ),
      ),
    );
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.selected, this.color, this.motion)
    : super(repaint: motion);
  final TabGlyph glyph;
  final bool selected;
  final Color color;
  final Animation<double> motion;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24);
    final t = motion.value;
    final beat = math.sin(math.pi * t);
    final fill = selected
        ? Curves.easeOut.transform((t * 2).clamp(0.0, 1.0))
        : 0.0;
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final solid = Paint()..color = color;
    void shape(Path path) {
      if (fill > 0) {
        canvas.drawPath(
          path,
          Paint()..color = color.withValues(alpha: color.a * fill),
        );
      }
      canvas.drawPath(path, line);
    }

    switch (glyph) {
      case TabGlyph.dashboard:
        const center = Offset(12, 14);
        const dial = Rect.fromLTWH(2, 4, 20, 20);
        canvas.drawArc(dial, -math.pi * 7 / 6, math.pi * 4 / 3, false, line);
        if (fill > 0) {
          canvas.drawArc(
            dial.deflate(1.65),
            -math.pi * 7 / 6,
            math.pi * 4 / 3 * fill,
            false,
            line..strokeWidth = 2.2,
          );
        }
        final angle = -0.8 - 1.65 * math.sin(2 * math.pi * t) * beat;
        canvas.drawLine(
          center,
          center + Offset.fromDirection(angle, 6),
          line..strokeWidth = 2,
        );
        canvas.drawCircle(center, 2.1, solid);
        canvas.drawLine(const Offset(6, 20), const Offset(18, 20), line);
      case TabGlyph.map:
        final width = 6.3 - 2.6 * beat;
        final rise = 3 + 2 * beat;
        for (var i = 0; i < 3; i++) {
          final x = 12 + (i - 1.5) * width;
          final y = i.isEven ? 4 + rise : 4.0;
          final end = i.isEven ? 4.0 : 4 + rise;
          final panel = Path()
            ..moveTo(x, y)
            ..lineTo(x + width, end)
            ..lineTo(x + width, end + 13)
            ..lineTo(x, y + 13)
            ..close();
          if (i == 1) {
            canvas.drawPath(panel, line);
          } else {
            shape(panel);
          }
        }
      case TabGlyph.data:
        for (var i = 0; i < 3; i++) {
          final phase = ((t - i * .13) / .69).clamp(0.0, 1.0);
          final height =
              const [10.0, 17.0, 13.0][i] *
              (1 -
                  (phase < .5 ? .72 : .13) *
                      math.sin(phase * math.pi * 2) *
                      math.sin(phase * math.pi));
          shape(
            Path()..addRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(3.0 + i * 7, 20 - height, 4, height),
                const Radius.circular(1.2),
              ),
            ),
          );
        }
      case TabGlyph.guides:
        for (final sign in [-1.0, 1.0]) {
          canvas.save();
          canvas.translate(12, 0);
          canvas.scale(sign, 1);
          final page = Path()
            ..moveTo(0, 6)
            ..quadraticBezierTo(4, 3, 9.5, 4.5)
            ..lineTo(9.5, 18.5)
            ..quadraticBezierTo(4, 17, 0, 20)
            ..close();
          if (sign < 0) {
            shape(page);
          } else {
            canvas.drawPath(page, line);
          }
          canvas.restore();
        }
        if (beat > .001) {
          final edge = 12 + 8 * math.cos(math.pi * t);
          canvas.drawPath(
            Path()
              ..moveTo(12, 6)
              ..lineTo(edge, 5 - 4 * beat)
              ..lineTo(edge, 18 - 4 * beat)
              ..lineTo(12, 20)
              ..close(),
            solid,
          );
        }
      case TabGlyph.settings:
        canvas.translate(12, 12);
        canvas.rotate(math.pi / 2 * Curves.easeOutBack.transform(t));
        final gear = Path()..fillType = PathFillType.evenOdd;
        for (var j = 0; j < 32; j++) {
          final p = Offset.fromDirection(
            (j - .5) * math.pi / 16,
            j % 4 < 2 ? 10 : 7.8,
          );
          if (j == 0) {
            gear.moveTo(p.dx, p.dy);
          } else {
            gear.lineTo(p.dx, p.dy);
          }
        }
        gear
          ..close()
          ..addOval(Rect.fromCircle(center: Offset.zero, radius: 3.5));
        shape(gear);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph ||
      old.selected != selected ||
      old.color != color ||
      old.motion != motion;
}
