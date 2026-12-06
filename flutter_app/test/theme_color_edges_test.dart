import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/l10n.dart';
import 'package:horizon_link/widgets/theme_color_picker.dart';

void main() {
  for (final scale in [1.0, 2.0, 3.2]) {
    for (final language in ['zh', 'en']) {
      testWidgets(
        'color picker remains usable at 320 width with keyboard and text scale $scale in $language',
        (tester) async {
          tester.view.physicalSize = const Size(320, 568);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetViewInsets);
          final app = AppController(persist: false, tick: false);
          addTearDown(app.dispose);
          await tester.pumpWidget(
            MaterialApp(
              locale: Locale(language),
              supportedLocales: const [Locale('en'), Locale('zh')],
              localizationsDelegates: const [
                AppCopy.delegate,
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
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
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final field = find.byKey(const ValueKey('theme-color-hex'));
          await tester.ensureVisible(field);
          await tester.tap(field);
          tester.view.viewInsets = const FakeViewPadding(bottom: 280);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.enterText(field, '#123ABC');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(
            find.byKey(const ValueKey('theme-color-apply')),
          );
          await tester.tap(find.text(language == 'en' ? 'Apply' : '应用'));
          await tester.pumpAndSettle();
          expect(app.settings.themeColor, 0x123abc);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'dismissing focused picker keeps previous color and disposes input safely',
    (tester) async {
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      app.updateSettings((s) => s.themeColor = 0x123abc);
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
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('theme-color-hex')),
        '#AABBCC',
      );
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(app.settings.themeColor, 0x123abc);
      expect(tester.takeException(), isNull);
    },
  );
}
