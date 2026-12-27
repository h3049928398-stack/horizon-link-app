import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/pages/settings_page.dart';
import 'package:horizon_link/pages/support_page.dart';
import 'package:horizon_link/widgets/app_theme.dart';

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('support route and return on ${platform.name}', (tester) async {
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: SettingsPage(app: app)),
        ),
      );
      final row = find.byKey(const ValueKey('support-us'));
      await tester.scrollUntilVisible(row, 230);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(SupportPage), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(row, findsOneWidget);
    }, variant: TargetPlatformVariant({platform}));
  }
  for (final (size, dark, en) in [
    (const Size(320, 568), true, false),
    (const Size(412, 880), false, true),
    (const Size(740, 360), true, true),
  ]) {
    testWidgets('support layout and original photo saves $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      const channel = MethodChannel('horizon_link/support_photo');
      final messenger = tester.binding.defaultBinaryMessenger;
      final outcomes = ['denied', 'failed', 'saved', 'saved'];
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        final result = outcomes.removeAt(0);
        if (result == 'failed') throw PlatformException(code: 'IO');
        return result;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: TextScaler.linear(dark ? 1.6 : 1),
            ),
            child: SupportPage(english: en, platform: 'android'),
          ),
        ),
      );
      for (final (name, label) in [
        ('wechat', en ? 'WeChat Pay' : '微信支持'),
        ('alipay', en ? 'Alipay' : '支付宝支持'),
      ]) {
        final card = find.text(label);
        await tester.ensureVisible(card);
        await tester.pumpAndSettle();
        await tester.tap(card);
        await tester.pumpAndSettle();
        final button = find.byType(FilledButton);
        await tester.ensureVisible(button);
        await tester.pumpAndSettle();
        for (final text in [
          if (name == 'wechat') ...[
            en ? 'Allow adding' : '未获添加',
            en ? 'Could not save' : '保存失败',
          ],
          en ? 'Saved to Photos' : '已保存至相册',
        ]) {
          await tester.tap(button);
          await tester.pumpAndSettle();
          expect(find.textContaining(text), findsOneWidget);
          expect(calls.last.method, 'save');
          expect(
            calls.last.arguments,
            File('assets/support_$name.jpeg').readAsBytesSync(),
          );
        }
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing);
      }
      expect(outcomes, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
