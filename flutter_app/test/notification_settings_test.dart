import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/pages/settings_page.dart';
import 'package:horizon_link/widgets/app_theme.dart';
import 'package:horizon_link/services/vivo_push.dart';

void main() {
  testWidgets(
    'Android notifications have their own group and one generic setting',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(),
          home: Scaffold(body: SettingsPage(app: app)),
        ),
      );
      await tester.scrollUntilVisible(find.text('关于与帮助'), 400);
      await tester.pumpAndSettle();
      expect(find.text('通知'), findsOneWidget);
      expect(find.text('消息通知'), findsOneWidget);
      expect(find.text('vivo 消息通知'), findsNothing);
      final notificationSwitch = tester.widget<Switch>(
        find.descendant(
          of: find.byKey(const ValueKey('message-notifications')),
          matching: find.byType(Switch),
        ),
      );
      expect(VivoPush.instance.systemEnabled, false);
      expect(
        notificationSwitch.value,
        false,
        reason: 'notification permission starts unresolved, so the initial setting must be off',
      );
      expect(
        tester.getTopLeft(find.text('通知')).dy,
        lessThan(tester.getTopLeft(find.text('消息通知')).dy),
      );
      expect(
        tester.getTopLeft(find.text('消息通知')).dy,
        lessThan(tester.getTopLeft(find.text('关于与帮助')).dy),
      );
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
