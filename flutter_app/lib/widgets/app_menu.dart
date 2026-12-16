import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'ios_options.dart';
import 'ios_glass_controls.dart';
import 'liquid_glass.dart';

/// A null option (e.g. no race dashboard) is distinct from dismissal.
/// Routes return an index so duplicate display names also stay unambiguous.
class AppMenu<T> extends StatelessWidget {
  const AppMenu({
    super.key,
    required this.name,
    required this.options,
    this.value,
    required this.onChanged,
    this.expanded = false,
    this.icon,
    this.iconStyle,
    this.symbol = '',
    this.destructive = -1,
    this.itemKey,
    this.textStyle,
  });

  final String name;
  final List<(T, String)> options;
  final T? value;
  final ValueChanged<T>? onChanged;
  final bool expanded;
  final Icon? icon;
  final ButtonStyle? iconStyle;
  final String symbol;
  final int destructive;
  final Key? Function(T)? itemKey;
  final TextStyle? textStyle;

  @override
  Widget build(BuildContext context) {
    final selected = options.indexWhere((item) => item.$1 == value);
    final labels = [for (final item in options) item.$2];
    final label = selected < 0 ? '' : labels[selected];
    final enabled = onChanged != null && options.isNotEmpty;
    void select(int index) => onChanged?.call(options[index].$1);
    if (LiquidGlass.enabledOf(context)) {
      return IosOptionControl(
        kind: 'menu',
        name: name,
        labels: labels,
        selected: selected,
        symbol: symbol,
        destructive: destructive,
        width: icon != null
            ? 44
            : expanded
            ? double.infinity
            : (iosOptionWidth(context, label) + 42).clamp(50, 160),
        onSelect: enabled ? select : null,
      );
    }
    Future<void> open() async {
      final navigator = Navigator.of(context);
      final box = context.findRenderObject()! as RenderBox;
      final origin = box.localToGlobal(
        Offset.zero,
        ancestor: navigator.overlay!.context.findRenderObject(),
      );
      final index = await navigator.push<int>(
        _OptionsRoute(
          anchor: origin & box.size,
          labels: labels,
          selected: selected,
          destructive: destructive,
          keys: itemKey == null
              ? null
              : [for (final item in options) itemKey!(item.$1)],
          barrierLabel: MaterialLocalizations.of(context)
              .modalBarrierDismissLabel,
          instant: MediaQuery.disableAnimationsOf(context),
        ),
      );
      if (context.mounted && index != null) select(index);
    }

    if (icon != null) {
      return IconButton(
        icon: icon!,
        style: iconStyle,
        tooltip: name,
        onPressed: enabled ? open : null,
      );
    }
    return Semantics(
      button: true,
      enabled: enabled,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: enabled ? open : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: 48,
            minWidth: 48,
            maxWidth: expanded
                ? double.infinity
                : MediaQuery.sizeOf(context).width * .45,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
            children: [
              Flexible(
                fit: expanded ? FlexFit.tight : FlexFit.loose,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (textStyle ?? Theme.of(context).textTheme.titleMedium)
                      ?.copyWith(
                        color: enabled ? null : Theme.of(context).disabledColor,
                      ),
                ),
              ),
              Icon(Icons.arrow_drop_down, color: context.appMuted),
            ],
          ),
        ),
      ),
    );
  }
}

class _OptionsRoute extends PopupRoute<int> {
  _OptionsRoute({
    required this.anchor,
    required this.labels,
    required this.selected,
    required this.destructive,
    required this.keys,
    required this.barrierLabel,
    required this.instant,
  });

  final Rect anchor;
  final List<String> labels;
  final int selected, destructive;
  final List<Key?>? keys;
  final bool instant;
  ScrollController? _scroll;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  @override
  final String barrierLabel;
  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  Duration get transitionDuration => Duration(milliseconds: instant ? 0 : 390);
  @override
  Duration get reverseTransitionDuration =>
      Duration(milliseconds: instant ? 0 : 140);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    final bounds = MediaQuery.paddingOf(context)
        .deflateRect(Offset.zero & MediaQuery.sizeOf(context))
        .deflate(12);
    final baseWidth = labels.any((label) => label.length > 10) ? 232.0 : 168.0;
    final width = math.min(
      bounds.width,
      MediaQuery.textScalerOf(context).scale(baseWidth).clamp(baseWidth, 300.0),
    );
    final left = anchor.right.clamp(bounds.left + width, bounds.right) - width;
    final below = bounds.bottom - anchor.bottom;
    final above = anchor.top - bounds.top;
    final rowHeight = math.max(
      56.0,
      MediaQuery.textScalerOf(context).scale(16) * 2.8 + 10,
    );
    final up = below < labels.length * rowHeight + 12 && above > below;
    final height = math.max(0.0, up ? above : below);
    final maxScroll = math.max(0.0, labels.length * rowHeight + 12 - height);
    _scroll ??= ScrollController(
      initialScrollOffset: ((selected + .5) * rowHeight + 6 - height / 2).clamp(
        0.0,
        maxScroll,
      ),
    );
    final pivot = Alignment(
      ((anchor.right - 20 - left) / width * 2 - 1).clamp(-1.0, 1.0),
      up ? 1 : -1,
    );
    final accent = context.appAccentText;
    return Stack(
      children: [
        Positioned(
          left: left,
          width: width,
          top: up ? null : anchor.bottom,
          bottom: up ? MediaQuery.sizeOf(context).height - anchor.top : null,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height),
            child: DualTransitionBuilder(
              animation: animation,
              forwardBuilder: (context, progress, child) => AnimatedBuilder(
                animation: progress,
                child: child,
                builder: (context, child) {
                  // The vertical spring leads the width, then both settle at 1.
                  final t = progress.value;
                  final decay = math.exp(-6 * t) * (1 - t);
                  return Transform.scale(
                    alignment: pivot,
                    scaleX: 1 - .72 * decay * math.cos(10 * t),
                    scaleY: 1 - .61 * decay * math.cos(14 * t),
                    child: Opacity(opacity: (t * 6).clamp(0, 1), child: child),
                  );
                },
              ),
              reverseBuilder: (context, progress, child) => FadeTransition(
                opacity: ReverseAnimation(progress),
                child: ScaleTransition(
                  alignment: pivot,
                  scale: Tween(begin: 1.0, end: .74).animate(progress),
                  child: child,
                ),
              ),
              child: Material(
                color: context.appSurface,
                surfaceTintColor: Colors.transparent,
                elevation: 8,
                shadowColor: const Color(0x44000000),
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: ListView.builder(
                  controller: _scroll,
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  itemCount: labels.length,
                  itemExtent: rowHeight,
                  itemBuilder: (context, i) {
                    final checked = i == selected;
                    return ListTile(
                      key: keys?[i],
                      title: Text(
                        labels[i],
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      selected: checked,
                      textColor: i == destructive
                          ? Theme.of(context).colorScheme.error
                          : null,
                      selectedColor: accent,
                      autofocus: checked,
                      trailing: checked
                          ? Icon(Icons.check_rounded, color: accent)
                          : null,
                      onTap: () => Navigator.pop(context, i),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
