// Glass surface adapted from liquid_glass_navigation by Umar Ghaffar.
// https://github.com/Umar888/liquid_glass_navigation/tree/e3a4a2eda8f86e5fd9cb035812579d5bf7520f42
// MIT license: assets/licenses/liquid-glass-navigation-MIT.txt.

import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show OverflowBoxFit;

import 'app_theme.dart';

class FloatingTabBar extends StatelessWidget {
  const FloatingTabBar({
    super.key,
    required this.selectedIndex,
    required this.destinations,
    required this.onDestinationSelected,
  });

  final int selectedIndex;
  final List<NavigationDestination> destinations;
  final ValueChanged<int> onDestinationSelected;

  // Keep the capsule neutral. Resolve the nearest readable lightness once
  // outside the animation builder, preserving the chosen hue and saturation.
  static Color _tabAccent(Color accent, Color background) {
    final base = background.computeLuminance() + .05;
    bool readable(Color color) {
      final value = color.computeLuminance() + .05;
      return value >= 4.5 * base || base >= 4.5 * value;
    }

    if (readable(accent)) return accent;
    final hsl = HSLColor.fromColor(accent);
    var low = hsl.lightness;
    var high = base > .229 ? 0.0 : 1.0;
    for (var i = 0; i < 10; i++) {
      final mid = (low + high) / 2;
      if (readable(hsl.withLightness(mid).toColor())) {
        high = mid;
      } else {
        low = mid;
      }
    }
    return hsl.withLightness(high).toColor();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final highContrast = media.highContrast;
    final reduceMotion = media.disableAnimations || media.accessibleNavigation;
    final dark = context.isDark;
    final scheme = theme.colorScheme;
    final indicator = Color.alphaBlend(
      scheme.onSurface.withValues(
        alpha: highContrast ? .20 : (dark ? .15 : .10),
      ),
      scheme.surface,
    );
    final selectedColor = _tabAccent(scheme.primary, indicator);
    final glass = theme.colorScheme.surface.withValues(
      alpha: highContrast
          ? 1
          : dark
          ? .94
          : .95,
    );
    final rim = dark ? const Color(0xff767f83) : const Color(0xffd6dad9);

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
                offset: const Offset(0, 9),
                blurRadius: 20,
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
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 6,
                  ),
                  child: SizedBox(
                    height: 50,
                    child: RepaintBoundary(
                      child: LayoutBuilder(
                        builder: (context, limits) {
                          final width = limits.maxWidth;
                          final count = destinations.length;
                          // Keep icon targets at least 48 dp on compact phones.
                          final extra =
                              (width - count * kMinInteractiveDimension).clamp(
                                0.0,
                                width * .20,
                              );
                          final base = (width - extra) / count;
                          return Row(
                            children: [
                              for (var i = 0; i < count; i++)
                                TweenAnimationBuilder<double>(
                                  tween: Tween(
                                    end: i == selectedIndex ? 1.0 : 0.0,
                                  ),
                                  duration: reduceMotion
                                      ? Duration.zero
                                      : const Duration(milliseconds: 260),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, progress, _) {
                                    // Normalize flex even when a third tap interrupts a switch.
                                    return Expanded(
                                      flex: ((base + progress * extra) * 100)
                                          .round()
                                          .clamp(1, 100000),
                                      child: FloatingTabButton(
                                        destination: destinations[i],
                                        indicator: indicator,
                                        selectedColor: selectedColor,
                                        selected: i == selectedIndex,
                                        expansion: progress,
                                        expandedWidth: base + extra,
                                        onTap: () => onDestinationSelected(i),
                                      ),
                                    );
                                  },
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
        ),
      ),
    );
  }
}

class FloatingTabButton extends StatelessWidget {
  const FloatingTabButton({
    super.key,
    required this.destination,
    required this.indicator,
    required this.selectedColor,
    required this.selected,
    required this.expansion,
    required this.expandedWidth,
    required this.onTap,
  });

  final NavigationDestination destination;
  final Color indicator;
  final Color selectedColor;
  final bool selected;
  final double expansion;
  final double expandedWidth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final compact = MediaQuery.sizeOf(context).width <= 340;
    final contrast = MediaQuery.highContrastOf(context);
    final padding = compact ? 4.0 : 6.0;
    final gap = compact ? 5.0 : 9.0;
    const iconSize = 22.0;
    final ink = scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: destination.label,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: destination.label,
        child: Material(
          type: MaterialType.transparency,
          child: Ink(
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              color: indicator.withValues(alpha: expansion),
            ),
            child: InkWell(
              onTap: onTap,
              customBorder: const StadiumBorder(),
              splashFactory: NoSplash.splashFactory,
              overlayColor: WidgetStateProperty.resolveWith(
                (states) => states.contains(WidgetState.focused)
                    ? context.appAccentText.withValues(alpha: .18)
                    : Colors.transparent,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: padding),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconTheme(
                      data: IconThemeData(
                        size: iconSize,
                        color: Color.lerp(
                          contrast ? ink : scheme.onSurfaceVariant,
                          selectedColor,
                          expansion,
                        ),
                      ),
                      child: destination.icon,
                    ),
                    SizedBox(width: gap * expansion),
                    if (expansion > 0)
                      Flexible(
                        child: ClipRect(
                          child: Align(
                            alignment: AlignmentDirectional.centerStart,
                            widthFactor: expansion,
                            child: Opacity(
                              opacity: expansion,
                              // Lay out the final label once. Reveal it by clipping instead
                              // of changing the ellipsis at each intermediate width.
                              child: OverflowBox(
                                fit: OverflowBoxFit.deferToChild,
                                alignment: AlignmentDirectional.centerStart,
                                maxWidth:
                                    (expandedWidth -
                                            padding * 2 -
                                            iconSize -
                                            gap)
                                        .clamp(0.0, expandedWidth),
                                child: Text(
                                  destination.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textScaler: MediaQuery.textScalerOf(context)
                                      .clamp(maxScaleFactor: 1.4),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontSize: compact ? 12 : 13,
                                    letterSpacing: 0,
                                    fontWeight: FontWeight.w600,
                                    color: selectedColor,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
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
