import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/main.dart';
import 'package:horizon_link/pages/settings_page.dart';
import 'package:horizon_link/widgets/app_theme.dart';
import 'package:horizon_link/widgets/app_menu.dart';
import 'package:horizon_link/widgets/floating_tab_bar.dart';

void main() {
  test(
    'default to light and preserve saved appearance across JSON round trips',
    () {
      expect(AppSettings.fromJson({}).appearance, AppAppearance.light);
      expect(
        AppSettings.fromJson({'darkMode': true}).appearance,
        AppAppearance.dark,
      );
      expect(
        AppSettings.fromJson({'darkMode': false}).appearance,
        AppAppearance.light,
      );
      expect(
        AppSettings.fromJson({'appearance': 'unknown', 'darkMode': false})
            .appearance,
        AppAppearance.light,
      );
      final settings = AppSettings()
        ..appearance = AppAppearance.light
        ..port = 8123
        ..language = 'en';
      final restored = AppSettings.fromJson(
        jsonDecode(jsonEncode(settings.toJson())),
      );
      expect(restored.appearance, AppAppearance.light);
      for (final mode in AppAppearance.values) {
        restored.appearance = mode;
        expect(
          AppSettings.fromJson(jsonDecode(jsonEncode(restored.toJson())))
              .appearance,
          mode,
        );
      }
      expect(restored.port, 8123);
      expect(restored.language, 'en');
    },
  );

  testWidgets(
    'default is light; system follows live brightness changes and explicit modes override it',
    (tester) async {
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpWidget(HorizonApp(controller: app));
      await tester.pumpAndSettle();
      Brightness brightness() =>
          Theme.of(tester.element(find.byType(Scaffold).first)).brightness;
      expect(brightness(), Brightness.light);
      app.updateSettings((s) => s.appearance = AppAppearance.system);
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.light);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.dark);
      app.updateSettings((s) => s.appearance = AppAppearance.light);
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.light);
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      app.updateSettings((s) => s.appearance = AppAppearance.dark);
      await tester.pumpAndSettle();
      expect(brightness(), Brightness.dark);
    },
  );

  testWidgets(
    'settings menu springs from its anchor and respects reduced motion',
    (tester) async {
      var changes = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: AppMenu<String>(
                name: 'Language',
                options: const [('zh', '中文'), ('en', 'English')],
                value: 'zh',
                onChanged: (_) => changes++,
              ),
            ),
          ),
        ),
      );
      final option = find.text('English');
      double height() =>
          tester.getBottomLeft(option).dy - tester.getTopLeft(option).dy;
      await tester.tap(find.text('中文'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 32));
      final initial = height();
      await tester.pump(const Duration(milliseconds: 48));
      final stretched = height();
      await tester.pumpAndSettle();
      final settled = height();
      expect(initial, lessThan(settled));
      expect(stretched, greaterThan(settled));
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      expect(option, findsNothing);
      expect(changes, 0);

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pump();
      await tester.tap(find.text('中文'));
      await tester.pump();
      expect(height(), closeTo(settled, .01));
      await tester.tap(option);
      await tester.pumpAndSettle();
      expect(changes, 1);
    },
  );

  testWidgets('long menus open above the trigger with the selection visible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    int? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomLeft,
            child: AppMenu<int>(
              name: 'Brand',
              options: [for (var i = 0; i < 80; i++) (i, 'Brand $i')],
              value: 67,
              onChanged: (i) => result = i,
            ),
          ),
        ),
      ),
    );
    final trigger = find.byType(AppMenu<int>);
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    final check = find.byIcon(Icons.check_rounded);
    expect(
      tester.getCenter(check).dy,
      inExclusiveRange(0, tester.getTopLeft(trigger).dy),
    );
    await tester.tap(find.text('Brand 68'));
    await tester.pumpAndSettle();
    expect(result, 68);
  });

  for (final language in ['zh', 'en']) {
    testWidgets(
      '$language toggles theme across cached tabs and connection sheet',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final app = AppController(persist: false, tick: false);
        addTearDown(app.dispose);
        app.updateSettings((s) {
          s.language = language;
          s.appearance = AppAppearance.dark;
        });
        await tester.pumpWidget(HorizonApp(controller: app));
        await tester.pumpAndSettle();
        Future<void> tab(int index) async {
          await tester.tap(find.byType(FloatingTabButton).at(index));
          await tester.pumpAndSettle();
        }

        await tab(4);
        final selector = find.byKey(const ValueKey('appearance-selector'));
        Future<void> select(String label) async {
          await tester.ensureVisible(selector);
          await tester.tap(selector);
          await tester.pumpAndSettle();
          await tester.tap(find.text(label).last);
          await tester.pumpAndSettle();
        }

        await select(language == 'en' ? 'Light' : '浅色');
        expect(app.settings.appearance, AppAppearance.light);
        expect(find.text(language == 'en' ? 'Theme' : '主题'), findsOneWidget);
        final languageSelector = find.byKey(
          const ValueKey('language-selector'),
        );
        final selectedLanguage = find.descendant(
          of: languageSelector,
          matching: find.text(language == 'en' ? 'English' : '中文'),
        );
        final selectedAppearance = find.descendant(
          of: selector,
          matching: find.text(language == 'en' ? 'Light' : '浅色'),
        );
        expect(
          tester.getTopRight(selectedAppearance).dx,
          closeTo(tester.getTopRight(selectedLanguage).dx, 0.01),
        );
        for (var i = 0; i < 5; i++) {
          await tab(i);
          final context = tester.element(find.byType(Scaffold).first);
          expect(Theme.of(context).brightness, Brightness.light);
          expect(context.appSurface.computeLuminance(), greaterThan(.9));
          final mutedContrast =
              (context.appSurface.computeLuminance() + .05) /
              (context.appMuted.computeLuminance() + .05);
          expect(mutedContrast, greaterThan(4.5));
          expect(tester.takeException(), isNull);
        }
        final context = tester.element(find.byType(Scaffold).first);
        showConnection(context, app);
        await tester.pumpAndSettle();
        expect(
          Theme.of(tester.element(find.byType(TextField))).brightness,
          Brightness.light,
        );
        Navigator.of(tester.element(find.byType(TextField))).pop();
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await select(language == 'en' ? 'Dark' : '深色');
        expect(app.settings.appearance, AppAppearance.dark);
        await select(language == 'en' ? 'System' : '跟随系统');
        expect(app.settings.appearance, AppAppearance.system);
        await select(language == 'en' ? 'Dark' : '深色');
        expect(
          Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
          Brightness.dark,
        );
      },
    );
  }
}
