import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:horizon_link/services/android_app_update.dart';
import 'package:horizon_link/widgets/app_update_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/services/app_version_check.dart';
import 'package:horizon_link/widgets/version_check_tile.dart';

void main() {
  const base = 'https://example.org/weekly/weekly.json';
  test(
    'uses platform version and compares numeric release and build parts',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      Future<String> fetch(Uri uri) async {
        expect(uri.toString(), 'https://example.org/weekly/app-version.json');
        return jsonEncode({'android': '1.0.0+1', 'ios': '0.10.0+10'});
      }

      Future<String?> check(String version) =>
          checkAppVersion(version, weeklyUrl: base, fetch: fetch);
      expect(await check('0.9.9+99'), '0.10.0+10');
      expect(await check('0.10.0+9'), '0.10.0+10');
      expect(await check('0.10.0+10'), isNull);
      expect(await check('0.11.0+1'), isNull);
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(await check('0.10.0+10'), '1.0.0+1');
    },
  );

  test('missing or malformed version data cannot report up to date', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    for (final body in ['{}', '{"android":"latest"}', '<html>']) {
      await expectLater(
        checkAppVersion('0.2.0+2', weeklyUrl: base, fetch: (_) async => body),
        throwsFormatException,
      );
    }
  });

  const hash =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
  const atomgit = {
    'id': 'atomgit',
    'enabled': true,
    'priority': 10,
    'url': 'https://api.atomgit.com/api/v5/repos/example/app/releases/v0.9.2/attach_files/app.apk/download',
  };
  const gitee = {
    'id': 'gitee',
    'enabled': true,
    'priority': 20,
    'url': 'https://gitee.com/example/app/releases/download/v0.9.2/app.apk',
  };

  test(
    'Android channel uses its own public version and orders enabled sources',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      Future<AppUpdate?> check(
        AndroidUpdateChannel channel, [
        List<Map> sources = const [gitee, atomgit],
      ]) => checkAppUpdate(
        '0.9.1+48',
        weeklyUrl: base,
        channel: channel,
        fetch: (_) async => jsonEncode({
          'android': '0.9.2+49',
          'ios': '0.2.0+2',
          'androidUpdates': {
            'standalone': {
              'version': '0.9.2+49',
              'enabled': true,
              'notes': 'Update',
              'bytes': 1024,
              'sha256': hash,
              'sources': sources,
            },
            'vivo': {'version': '0.9.1+48', 'enabled': true, 'notes': 'Store'},
          },
        }),
      );
      final update = await check(AndroidUpdateChannel.standalone);
      expect(update?.sources.map((source) => source.name), [
        'atomgit',
        'gitee',
      ]);
      expect(update?.sha256, hash);
      expect(await check(AndroidUpdateChannel.vivo), isNull);
      expect(
        (await check(AndroidUpdateChannel.standalone, [
          {...atomgit, 'enabled': false},
          gitee,
        ]))?.sources.single.name,
        'gitee',
      );
      expect(
        (await check(AndroidUpdateChannel.standalone, []))?.sources,
        isEmpty,
      );
      await expectLater(
        check(AndroidUpdateChannel.standalone, [
          {...atomgit, 'url': '${atomgit['url']}?access_token=invalid'},
        ]),
        throwsFormatException,
      );
    },
  );

  test('legacy COS data keeps the manual check and never prompts vivo for standalone versions', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    Future<AppUpdate?> check(AndroidUpdateChannel channel) => checkAppUpdate(
      '0.9.1+48',
      weeklyUrl: base,
      channel: channel,
      fetch: (_) async => '{"android":"0.9.2+49","ios":"0.2.0+2"}',
    );
    expect((await check(AndroidUpdateChannel.standalone))?.managed, false);
    expect(await check(AndroidUpdateChannel.vivo), isNull);
  });

  testWidgets('automatic checks respect channel, cooldown, later and skip', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 21);
    final prefs = <String, Object>{};
    var channel = 'standalone';
    var checks = 0;
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      AndroidAppUpdate.platform,
      (call) async => switch (call.method) {
        'channel' => channel,
        'preferences' => prefs,
        'remember' => null,
        _ => throw MissingPluginException(),
      },
    );
    addTearDown(
      () => messenger.setMockMethodCallHandler(AndroidAppUpdate.platform, null),
    );
    Future<AppUpdate?> check() => AndroidAppUpdate.instance.checkAutomatically(
      clock: () => now,
      installedVersion: () async => '0.9.1+48',
      check: (installed, distribution) async {
        expect(distribution.name, channel);
        checks++;
        return AppUpdate(
          '0.9.2+49',
          managed: true,
          store: distribution == AndroidUpdateChannel.vivo,
        );
      },
    );
    expect((await check())?.version, '0.9.2+49');
    prefs['lastCheck'] = now.millisecondsSinceEpoch;
    expect(await check(), isNull);
    prefs.clear();
    prefs['prompted'] = '0.9.2+49';
    prefs['lastPrompt'] = now.millisecondsSinceEpoch;
    expect(await check(), isNull);
    prefs['lastPrompt'] = now
        .subtract(const Duration(days: 8))
        .millisecondsSinceEpoch;
    expect(await check(), isNotNull);
    prefs['skipped'] = '0.9.2+49';
    expect(await check(), isNull);
    prefs.clear();
    channel = 'vivo';
    expect((await check())?.store, true);
    channel = 'disabled';
    expect(await check(), isNull);
    expect(checks, 5);
  });

  testWidgets(
    'download falls back and installation can be retried after permission',
    (tester) async {
      final attempted = <String>[];
      final methods = <String>[];
      var installs = 0;
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(AndroidAppUpdate.platform, (
        call,
      ) async {
        methods.add(call.method);
        switch (call.method) {
          case 'download':
            final host = Uri.parse(call.arguments['url'] as String).host;
            attempted.add(host);
            expect(call.arguments['sha256'], hash);
            if (host == 'api.atomgit.com')
              throw PlatformException(code: 'rateLimit');
          case 'install':
            expect(call.arguments['version'], '0.9.2+49');
            return ++installs == 1 ? 'permission' : 'installer';
        }
        return null;
      });
      addTearDown(
        () =>
            messenger.setMockMethodCallHandler(AndroidAppUpdate.platform, null),
      );
      final update = AppUpdate(
        '0.9.2+49',
        notes: 'Notes',
        bytes: 1024,
        sha256: hash,
        managed: true,
        sources: [UpdateSource.parse(atomgit)!, UpdateSource.parse(gitee)!],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showAppUpdate(context, '0.9.1+48', update),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Update now'));
      await tester.pumpAndSettle();
      expect(attempted, ['api.atomgit.com', 'gitee.com']);
      await tester.tap(find.text('Install'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Allow installs'), findsOneWidget);
      await tester.tap(find.text('Install'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Confirm the update'), findsOneWidget);
      expect(methods.where((method) => method == 'install'), hasLength(2));
    },
  );

  testWidgets('tap checks inline, coalesces taps and supports retry', (
    tester,
  ) async {
    var request = Completer<String?>();
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: VersionCheckTile(
            installedVersion: () async => '0.2.0+2',
            check: (_) {
              calls++;
              return request.future;
            },
          ),
        ),
      ),
    );
    await tester.pump();
    expect(calls, 0);
    await tester.tap(find.text('Horizon Link'));
    await tester.tap(find.text('Horizon Link'));
    await tester.pump();
    expect(calls, 1);
    expect(find.textContaining('正在检查更新'), findsOneWidget);
    request.completeError(const FormatException());
    await tester.pumpAndSettle();
    expect(find.textContaining('版本配置异常'), findsOneWidget);
    request = Completer<String?>();
    await tester.tap(find.text('Horizon Link'));
    request.complete('0.3.0+3');
    await tester.pumpAndSettle();
    expect(find.textContaining('发现新版本 0.3.0+3'), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    request = Completer<String?>();
    await tester.tap(find.text('Horizon Link'));
    request.complete(null);
    await tester.pumpAndSettle();
    expect(find.textContaining('已是最新版本'), findsOneWidget);
  });
}
