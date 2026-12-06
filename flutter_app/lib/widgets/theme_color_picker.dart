import 'package:flutter/material.dart';

import '../app_controller.dart';
import 'app_theme.dart';
import 'ios_glass_controls.dart';
import 'ios_options.dart';
import 'liquid_glass.dart';

Future<void> showThemeColorPicker(
  BuildContext context,
  AppController app,
) async {
  final result = await showDialog<(int?,)>(
    context: context,
    builder: (_) => _ColorDialog(initial: app.settings.themeColor),
  );
  if (result != null && context.mounted) {
    app.updateSettings((s) => s.themeColor = result.$1);
  }
}

class _ColorDialog extends StatefulWidget {
  const _ColorDialog({this.initial});
  final int? initial;
  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late int rgb = widget.initial ?? 0xc0f35b;
  late final code = TextEditingController(text: hex);
  bool valid = true;
  String get hex => rgb.toRadixString(16).padLeft(6, '0').toUpperCase();
  void select(int value) => setState(() {
    rgb = value;
    valid = true;
    code.text = hex;
  });
  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final availableHeight =
        MediaQuery.sizeOf(context).height -
        MediaQuery.viewInsetsOf(context).vertical;
    final inlineActions =
        availableHeight < 360 &&
        MediaQuery.textScalerOf(context).scale(14) > 28;
    final buttons = <Widget>[
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const LText('取消'),
      ).forChoice(context, false, context.tr('取消')),
      TextButton(
        key: const ValueKey('theme-color-apply'),
        onPressed: valid ? () => Navigator.pop(context, (rgb,)) : null,
        child: const LText('应用'),
      ).forChoice(context, false, context.tr('应用')),
    ];
    return AlertDialog(
      scrollable: true,
      title: const LText('主题色'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: 52,
              decoration: BoxDecoration(
                color: Color(0xff000000 | rgb),
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final color in [
                  0xc0f35b,
                  0x2196f3,
                  0x9c27b0,
                  0xff4081,
                  0xff9800,
                  0x009688,
                  0xf44336,
                  0xe91e63,
                  0x673ab7,
                  0x3f51b5,
                  0x03a9f4,
                  0x00bcd4,
                  0x4caf50,
                  0x8bc34a,
                  0xffeb3b,
                  0xffc107,
                  0x795548,
                  0x607d8b,
                ])
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: IconButton(
                      tooltip:
                          '#${color.toRadixString(16).padLeft(6, '0').toUpperCase()}',
                      onPressed: () => select(color),
                      icon: Icon(
                        Icons.circle,
                        color: Color(0xff000000 | color),
                      ),
                    ).forChoice(context, rgb == color, 'circle.fill'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('theme-color-hex'),
              controller: code,
              maxLength: 7,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: context.tr('颜色代码'),
                hintText: '#RRGGBB',
                errorText: valid ? null : context.tr('请输入六位颜色代码'),
              ),
              onChanged: (text) => setState(() {
                final value = text.trim().replaceFirst(RegExp(r'^#'), '');
                valid = RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(value);
                if (valid) rgb = int.parse(value, radix: 16);
              }),
            ),
            for (final (label, shift) in [('红', 16), ('绿', 8), ('蓝', 0)]) ...[
              Text('${context.tr(label)}: ${(rgb >> shift) & 255}'),
              if (LiquidGlass.enabledOf(context))
                LayoutBuilder(
                  builder: (context, box) => IosOptionControl(
                    kind: 'slider',
                    labels: const [],
                    selected: (rgb >> shift) & 255,
                    name: context.tr(label),
                    width: box.maxWidth,
                    onSelect: (value) =>
                        select((rgb & ~(255 << shift)) | (value << shift)),
                  ),
                )
              else
                Slider(
                  semanticFormatterCallback: (v) =>
                      '${context.tr(label)} ${v.round()}',
                  value: ((rgb >> shift) & 255).toDouble(),
                  min: 0,
                  max: 255,
                  divisions: 255,
                  onChanged: (value) => select(
                    (rgb & ~(255 << shift)) | (value.round() << shift),
                  ),
                ),
            ],
            TextButton(
              onPressed: () => Navigator.pop(context, (null,)),
              child: const LText('恢复默认颜色'),
            ).forChoice(context, false, context.tr('恢复默认颜色')),
            if (inlineActions)
              OverflowBar(alignment: MainAxisAlignment.end, children: buttons),
          ],
        ),
      ),
      actions: inlineActions ? null : buttons,
    );
  }
}
