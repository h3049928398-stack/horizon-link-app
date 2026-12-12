import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/backup.dart';
import 'package:horizon_link/widgets/app_theme.dart';
import 'package:horizon_link/widgets/theme_color_picker.dart';
import 'package:horizon_link/main.dart';

void main() {
  test('old backup keeps default; custom RGB survives settings and backup', () {
    expect(AppSettings.fromJson({}).themeColor, isNull);
    final s = AppSettings()..themeColor = 0x123abc;
    final data = parseUserBackup(
      jsonEncode({'version': 2, 'settings': s.toJson(), 'sessions': []}),
    );
    expect(AppSettings.fromJson(data['settings']).themeColor, 0x123abc);
    for (final invalid in [-1, 0x1000000, '123abc', 1.5, true]) {
      expect(
        () => parseUserBackup(
          jsonEncode({
            'version': 2,
            'settings': {'themeColor': invalid},
            'sessions': [],
          }),
        ),
        throwsFormatException,
      );
    }
  });
  test('arbitrary seeds remain readable in light and dark themes', () {
    for (final brightness in Brightness.values) {
      for (final seed in [
        0x000000,
        0xffffff,
        0xff0000,
        0x00ff00,
        0x0000ff,
        0x123abc,
      ]) {
        final theme = buildTheme(brightness: brightness, themeColor: seed);
        final scheme = theme.colorScheme;
        final a = scheme.primary.computeLuminance(),
            b = scheme.onPrimary.computeLuminance();
        expect(
          (a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05)),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          theme.filledButtonTheme.style!.foregroundColor!.resolve({}),
          scheme.onPrimary,
        );
      }
    }
  });

  testWidgets(
    'picker validates, cancels, applies and resets without losing settings',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      app.updateSettings((s) => s.port = 8123);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showThemeColorPicker(context, app),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      Future<void> open() async {
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
      }

      await open();
      await tester.enterText(
        find.byKey(const ValueKey('theme-color-hex')),
        '#12ZZZZ',
      );
      await tester.pump();
      expect(
        tester
            .widget<TextButton>(find.byKey(const ValueKey('theme-color-apply')))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(app.settings.themeColor, isNull);
      await open();
      await tester.enterText(
        find.byKey(const ValueKey('theme-color-hex')),
        '#123ABC',
      );
      await tester.pump();
      await tester.tap(find.text('应用'));
      await tester.pumpAndSettle();
      expect(app.settings.themeColor, 0x123abc);
      expect(app.themeColor.value, 0x123abc);
      await open();
      await tester.ensureVisible(find.text('恢复默认颜色'));
      await tester.tap(find.text('恢复默认颜色'));
      await tester.pumpAndSettle();
      expect(app.settings.themeColor, isNull);
      expect(app.settings.port, 8123);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('global theme updates immediately for a custom seed', (
    tester,
  ) async {
    final app = AppController(persist: false, tick: false);
    addTearDown(app.dispose);
    await tester.pumpWidget(HorizonApp(controller: app));
    await tester.pumpAndSettle();
    app.updateSettings((s) => s.themeColor = 0x123abc);
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(find.byType(Scaffold).first)).colorScheme.primary,
      buildTheme(themeColor: 0x123abc).colorScheme.primary,
    );
  });
}
