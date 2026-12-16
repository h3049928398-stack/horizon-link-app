import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_theme.dart';

bool get usesAndroidMaterial => !kIsWeb && Platform.isAndroid;

const _channel = MethodChannel('horizon_link/material_controls');

Map<String, Object> _theme(BuildContext context) => {
  'dark': context.isDark,
  'accent': context.appAccent.toARGB32(),
  'accentText': context.appAccentText.toARGB32(),
};

Future<(int?,)?> showAndroidMaterialColorPicker(
  BuildContext context, {
  required int? initial,
  required List<int> presets,
}) async {
  final choice = await _channel.invokeMapMethod<String, int?>('pickColor', {
    ..._theme(context),
    'title': context.tr('主题色'),
    'initial': initial,
    'presets': presets,
    'hexLabel': context.tr('颜色代码'),
    'invalidHex': context.tr('请输入六位颜色代码'),
    'channels': [
      for (final label in ['红', '绿', '蓝']) context.tr(label),
    ],
    'cancel': context.tr('取消'),
    'apply': context.tr('应用'),
    'reset': context.tr('恢复默认颜色'),
  });
  return choice == null ? null : (choice['color'],);
}

class AndroidMaterialProgress extends StatelessWidget {
  const AndroidMaterialProgress({super.key, this.size = 24});

  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: AndroidView(
      viewType: 'horizon_link/material_progress',
      creationParams: {..._theme(context), 'size': size.round()},
      creationParamsCodec: const StandardMessageCodec(),
    ),
  );
}
