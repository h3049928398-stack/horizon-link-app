import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/privacy_bootstrap.dart';
import 'package:horizon_link/services/privacy_consent.dart';
import 'package:horizon_link/services/vivo_push.dart';
import 'package:horizon_link/widgets/floating_tab_bar.dart';

import 'dart:async';

import 'release_preparation_test.dart' show QuietController;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('horizon_link/vivo_push');
  test(
    'system denial prevents enabling and refresh reads real system state',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final calls = <String>[];
      var allowed = false;
      var appEnabled = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call.method);
            if (call.method == 'setEnabled') {
              appEnabled = call.arguments as bool;
            }
            return {
              'status': 'enabled',
              'enabled': appEnabled,
              'systemEnabled': allowed,
            };
          });
      final push = VivoPush();
      await push.setConsent(true);
      calls.clear();
      await push.setEnabled(true);
      expect(calls, ['requestPermission', 'setEnabled']);
      expect(push.systemEnabled, false);
      expect(push.enabled, false);
      allowed = true;
      await push.refresh();
      expect(push.systemEnabled, true);
      calls.clear();
      await push.setEnabled(true);
      expect(calls, ['requestPermission', 'setEnabled']);
      await push.openSystemSettings();
      expect(calls.last, 'openSettings');
      push.dispose();
    },
  );
  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });
  test('iOS never calls the Android SDK bridge', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    var calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async {
          calls++;
          return null;
        });
    final push = VivoPush();
    await push.setConsent(true);
    await push.setEnabled(true);
    await push.setConsent(false);
    expect(calls, 0);
    push.dispose();
  });
  test(
    'withdrawal waits for registration and duplicate consent is ignored',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final entered = Completer<void>();
      final registration = Completer<void>();
      final values = <bool>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'initializePermission') {
              return {'status': 'idle', 'enabled': true, 'systemEnabled': true};
            }
            values.add(call.arguments as bool);
            if (call.arguments == true) {
              entered.complete();
              await registration.future;
            }
            return {'status': 'disabled', 'enabled': false};
          });
      final push = VivoPush();
      final start = push.setConsent(true);
      await entered.future;
      final stop = push.setConsent(false);
      final duplicate = push.setConsent(false);
      expect(values, [true]);
      registration.complete();
      await Future.wait([start, stop, duplicate]);
      expect(values, [true, false]);
      expect(push.status, 'disabled');
      expect(push.enabled, false);
      push.dispose();
    },
  );
  test('missing Android bridge is reported without breaking startup', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final push = VivoPush();
    await push.setConsent(true);
    expect(push.status, 'unavailable');
    push.dispose();
  });
  test(
    'withdrawal during first permission never starts registration',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final entered = Completer<void>();
      final permission = Completer<void>();
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add('${call.method}:${call.arguments}');
            if (call.method == 'initializePermission') {
              entered.complete();
              await permission.future;
            }
            return {
              'status': 'disabled',
              'enabled': false,
              'systemEnabled': false,
            };
          });
      final push = VivoPush();
      final start = push.setConsent(true);
      await entered.future;
      final stop = push.setConsent(false);
      permission.complete();
      await Future.wait([start, stop]);
      expect(calls, ['initializePermission:null', 'setConsent:false']);
      expect(push.enabled, false);
      push.dispose();
    },
  );
  testWidgets(
    'Android SDK starts only after agreement and stops on withdrawal',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final calls = <bool>[];
      final methods = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            methods.add(call.method);
            if (call.method == 'setConsent') calls.add(call.arguments as bool);
            return {
              'status': 'enabled',
              'enabled': true,
              'systemEnabled': true,
            };
          });
      final consent = PrivacyConsent(
        read: () async => null,
        write: (_) async {},
      );
      await tester.pumpWidget(
        PrivacyBootstrap(
          consent: consent,
          createController: QuietController.new,
        ),
      );
      await tester.pumpAndSettle();
      expect(calls, isEmpty);
      await consent.accept();
      await tester.pumpAndSettle();
      expect(calls, [true]);
      expect(methods.take(2), ['initializePermission', 'setConsent']);
      tester
          .widget<FloatingTabBar>(find.byType(FloatingTabBar))
          .onDestinationSelected(1);
      await tester.pumpAndSettle();
      unawaited(
        Navigator.of(tester.element(find.byType(FloatingTabBar))).push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('covered route')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('covered route'), findsOneWidget);
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            channel.name,
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall('notificationOpened'),
            ),
            null,
          );
      await tester.pumpAndSettle();
      expect(find.text('covered route'), findsNothing);
      expect(
        tester.widget<FloatingTabBar>(find.byType(FloatingTabBar)).selectedIndex,
        0,
      );
      await consent.revoke();
      await tester.pumpAndSettle();
      expect(calls, [true, false]);
      await tester.pumpWidget(const SizedBox());
      consent.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
