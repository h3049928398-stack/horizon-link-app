// Glass surface adapted from liquid_glass_navigation by Umar Ghaffar.
// https://github.com/Umar888/liquid_glass_navigation/tree/e3a4a2eda8f86e5fd9cb035812579d5bf7520f42
// MIT license: assets/licenses/liquid-glass-navigation-MIT.txt.

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import 'app_theme.dart';

class FloatingTabBar extends StatelessWidget {
  const FloatingTabBar({super.key, required this.navigation});

  final NavigationBar navigation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final highContrast = media.highContrast;
    final reduceMotion = media.disableAnimations || media.accessibleNavigation;
    final dark = context.isDark;
    final glass = theme.colorScheme.surface.withValues(
      alpha: highContrast
          ? 1
          : dark
          ? .84
          : .82,
    );
    final rim = dark ? const Color(0xff767f83) : const Color(0xffc0c8c5);

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            shadows: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? .34 : .14),
                offset: const Offset(0, 6),
                blurRadius: 18,
              ),
            ],
          ),
          child: ClipPath(
            clipper: const ShapeBorderClipper(shape: StadiumBorder()),
            child: BackdropFilter(
              enabled: !highContrast,
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: CustomPaint(
                painter: _CapsulePainter(fill: glass, rim: rim),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: LayoutBuilder(
                    builder: (context, limits) {
                      final count = navigation.destinations.length;
                      final labelScale = (limits.maxWidth / 300).clamp(
                        .86,
                        1.3,
                      );
                      return Stack(
                        children: [
                          Positioned.fill(
                            child: AnimatedAlign(
                              duration: reduceMotion
                                  ? Duration.zero
                                  : const Duration(milliseconds: 260),
                              curve: Curves.easeOutCubic,
                              alignment: AlignmentDirectional(
                                2 * navigation.selectedIndex / (count - 1) - 1,
                                0,
                              ),
                              child: FractionallySizedBox(
                                widthFactor: 1 / count,
                                heightFactor: 1,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                    vertical: 5,
                                  ),
                                  child: DecoratedBox(
                                    decoration: ShapeDecoration(
                                      color: theme.colorScheme.primaryContainer,
                                      shape: const StadiumBorder(),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          MediaQuery.withClampedTextScaling(
                            maxScaleFactor: labelScale.toDouble(),
                            child: Theme(
                              data: theme.copyWith(
                                splashFactory: NoSplash.splashFactory,
                              ),
                              child: navigation,
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The top sheen and the graduated rim use the upstream capsule rendering.
class _CapsulePainter extends CustomPainter {
  const _CapsulePainter({required this.fill, required this.rim});

  final Color fill;
  final Color rim;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final radius = Radius.circular(rect.shortestSide / 2);
    final capsule = RRect.fromRectAndRadius(rect, radius);
    canvas.drawRRect(capsule, Paint()..color = fill);
    canvas.drawRRect(
      capsule,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: .12), Colors.transparent],
          stops: const [0, .5],
        ).createShader(rect),
    );
    canvas.drawRRect(
      capsule.deflate(.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [rim, rim.withValues(alpha: .28), rim.withValues(alpha: .64)],
          stops: const [0, .5, 1],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_CapsulePainter oldDelegate) =>
      fill != oldDelegate.fill || rim != oldDelegate.rim;
}
