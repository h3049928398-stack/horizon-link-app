import 'package:flutter/material.dart';

import '../l10n.dart';
import 'ios_glass_controls.dart';
import 'liquid_glass.dart';

String _text(BuildContext context, Widget? label) => switch (label) {
  LText(:final data) => context.tr(data),
  Text(:final data) => data ?? '',
  _ => '',
};

double iosOptionWidth(BuildContext context, String text) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: const TextStyle(fontSize: 17)),
    textScaler: MediaQuery.textScalerOf(context),
    textDirection: Directionality.of(context),
  )..layout();
  final result = painter.width;
  painter.dispose();
  return result;
}

Widget _toggleTile(
  BuildContext context, {
  Key? key,
  required Widget? title,
  Widget? subtitle,
  Widget? leading,
  required bool value,
  required ValueChanged<bool>? onChanged,
  EdgeInsetsGeometry? padding,
  bool? dense,
  Color? color,
}) {
  return GestureDetector(
    key: key,
    excludeFromSemantics: true,
    onTap: onChanged == null ? null : () => onChanged(!value),
    child: ListTile(
      enabled: onChanged != null,
      title: ExcludeSemantics(child: title),
      subtitle: subtitle == null ? null : ExcludeSemantics(child: subtitle),
      leading: leading == null ? null : ExcludeSemantics(child: leading),
      dense: dense,
      contentPadding: padding,
      trailing: IosOptionControl(
        kind: 'switch',
        labels: const [],
        name: _text(context, title),
        hint: _text(context, subtitle),
        selected: value ? 1 : 0,
        width: 56,
        color: color,
        onSelect: onChanged == null ? null : (i) => onChanged(i == 1),
      ),
    ),
  );
}

extension SystemSwitchTile on SwitchListTile {
  Widget forPhone(BuildContext context) => LiquidGlass.enabledOf(context)
      ? _toggleTile(
          context,
          key: key,
          title: title,
          subtitle: subtitle,
          leading: secondary,
          value: value,
          onChanged: onChanged,
          padding: contentPadding,
          dense: dense,
        )
      : this;
}

extension SystemCheckTile on CheckboxListTile {
  Widget forPhone(BuildContext context) => LiquidGlass.enabledOf(context)
      ? _toggleTile(
          context,
          key: key,
          title: title,
          subtitle: subtitle,
          leading: secondary,
          value: value == true,
          onChanged: onChanged,
          padding: contentPadding,
          dense: dense,
          color: activeColor,
        )
      : this;
}

extension SystemSegments<T> on SegmentedButton<T> {
  Widget forPhone(BuildContext context, String name, {bool trailing = false}) {
    if (!LiquidGlass.enabledOf(context)) return this;
    final labels = segments.map((s) => _text(context, s.label)).toList();
    final current = segments.indexWhere((s) => selected.contains(s.value));
    final width =
        labels
            .map((s) => iosOptionWidth(context, s) + 22)
            .reduce((a, b) => a > b ? a : b) *
        labels.length;
    return LayoutBuilder(
      builder: (context, constraints) {
        final limit = constraints.maxWidth.clamp(
          0.0,
          MediaQuery.sizeOf(context).width * (trailing ? .45 : .9),
        );
        final menu = width > limit;
        return IosOptionControl(
          key: key,
          kind: menu ? 'menu' : 'segments',
          labels: labels,
          name: name,
          selected: current,
          width: menu && current >= 0
              ? (iosOptionWidth(context, labels[current]) + 42).clamp(0, limit)
              : width.clamp(0, limit),
          onSelect: onSelectionChanged == null
              ? null
              : (i) => onSelectionChanged!({segments[i].value}),
        );
      },
    );
  }
}

Widget phoneChoice(
  BuildContext context, {
  required Widget fallback,
  required String title,
  required bool selected,
  required VoidCallback? onPressed,
  String symbol = '',
  Key? key,
}) {
  if (!LiquidGlass.enabledOf(context)) return fallback;
  return IosOptionControl(
    key: key,
    kind: 'choice',
    labels: [title],
    name: title,
    symbol: symbol,
    selected: selected ? 0 : -1,
    width: symbol.isEmpty
        ? (iosOptionWidth(context, title) + 22).clamp(44, 200)
        : 44,
    onSelect: onPressed == null ? null : (_) => onPressed(),
  );
}

extension SystemChoiceChip on ChoiceChip {
  Widget forPhone(BuildContext context) => phoneChoice(
    context,
    fallback: this,
    key: key,
    title: _text(context, label),
    selected: selected,
    onPressed: onSelected == null ? null : () => onSelected!(!selected),
  );
}

extension SystemFilterChip on FilterChip {
  Widget forPhone(BuildContext context) => phoneChoice(
    context,
    fallback: this,
    key: key,
    title: _text(context, label),
    selected: selected,
    onPressed: onSelected == null ? null : () => onSelected!(!selected),
  );
}

extension SystemIconChoice on IconButton {
  Widget forChoice(BuildContext context, bool selected, String symbol) =>
      phoneChoice(
        context,
        fallback: this,
        key: key,
        title: tooltip ?? '',
        symbol: symbol,
        selected: selected,
        onPressed: onPressed,
      );
}

extension SystemTextChoice on ButtonStyleButton {
  Widget forChoice(BuildContext context, bool selected, String title) =>
      phoneChoice(
        context,
        fallback: this,
        key: key,
        title: title,
        selected: selected,
        onPressed: onPressed,
      );
}
