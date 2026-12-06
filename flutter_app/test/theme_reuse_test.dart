import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/main.dart';
import 'package:horizon_link/widgets/app_theme.dart';

void main() {
  testWidgets(
    'reuse both themes across language and appearance; invalidate for seed and platform',
    (tester) async {
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      await tester.pumpWidget(HorizonApp(controller: app));
      await tester.pumpAndSettle();
      MaterialApp material() =>
          tester.widget<MaterialApp>(find.byType(MaterialApp));
      final light = material().theme!, dark = material().darkTheme!;
      for (final mode in AppAppearance.values) {
        app.updateSettings((s) {
          s.appearance = mode;
          s.language = s.language == 'zh' ? 'en' : 'zh';
        });
        await tester.pumpAndSettle();
        expect(
          identical(material().theme, light),
          isTrue,
          reason: 'language/appearance must not regenerate palettes',
        );
        expect(identical(material().darkTheme, dark), isTrue);
      }
      app.updateSettings((s) => s.themeColor = 0x123abc);
      await tester.pumpAndSettle();
      expect(identical(material().theme, light), isFalse);
      expect(
        material().darkTheme!.colorScheme,
        buildTheme(themeColor: 0x123abc).colorScheme,
      );
      final colored = material().theme;
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      app.updateSettings((s) => s.language = s.language == 'en' ? 'zh' : 'en');
      await tester.pumpAndSettle();
      expect(material().theme!.platform, TargetPlatform.iOS);
      expect(identical(material().theme, colored), isFalse);
      app.updateSettings((s) => s.themeColor = null);
      await tester.pumpAndSettle();
      expect(material().theme!.colorScheme, light.colorScheme);
      debugDefaultTargetPlatformOverride = null;
      expect(tester.takeException(), isNull);
    },
  );
}
