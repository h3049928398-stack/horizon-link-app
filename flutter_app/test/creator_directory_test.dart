import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/pages/creators_page.dart';
import 'package:horizon_link/services/creator_directory.dart';

const url = 'https://space.bilibili.com/123';
String listing({String target = url, String id = 'Driver'}) => jsonEncode({
  'version': 1,
  'creators': [
    {
      'gameId': id,
      'links': [
        {'platform': 'B站', 'url': target},
        {'platform': '小黑盒', 'url': 'https://www.xiaoheihe.cn/user/123'},
      ],
    },
    {'gameId': 'Second', 'links': []},
  ],
});

class FakeDirectory extends CreatorDirectory {
  String? cache;
  String? response;
  @override
  Future<String?> read() async => cache;
  @override
  Future<String> fetch() async => response ?? (throw Exception());
  @override
  Future<void> write(String raw) async {
    cache = raw;
  }
}

void main() {
  test(
    'invalid payloads and unsafe links cannot replace a cached directory',
    () {
      for (final raw in [
        '{}',
        '{"version":1,"creators":[{}]}',
        listing(id: ' '),
        listing(target: 'javascript:alert(1)'),
        listing(target: 'http://example.org'),
        listing(target: 'https://user@host.test'),
      ]) {
        expect(() => CreatorDirectory.parse(raw), throwsFormatException);
      }
    },
  );

  testWidgets(
    'offline retry, corrupted response and authoritative empty list',
    (tester) async {
      final dir = FakeDirectory();
      await tester.pumpWidget(
        MaterialApp(home: CreatorsPage(english: false, directory: dir)),
      );
      await tester.pumpAndSettle();
      expect(find.text('致每一位创作者'), findsOneWidget);
      expect(find.textContaining('单圈纪录'), findsOneWidget);
      expect(find.text('名单加载失败，请检查网络'), findsOneWidget);
      for (final value in [
        listing(),
        '{}',
        null,
        '{"version":2,"creators":[]}',
      ]) {
        dir.response = value;
        if (value == '{}') {
          await tester.pumpWidget(const SizedBox());
          await tester.pumpWidget(
            MaterialApp(home: CreatorsPage(english: false, directory: dir)),
          );
        } else {
          await tester.tap(find.text('重试'));
        }
        await tester.pumpAndSettle();
        if (value == null || value == '{}' || value == listing()) {
          expect(find.text('共 2 位'), findsOneWidget);
          expect(dir.cache, listing());
          expect(find.text('Driver'), findsOneWidget);
        }
      }
      expect(find.text('Driver'), findsNothing);
      expect(find.text('暂无合作创作者'), findsOneWidget);
      expect(dir.cache, dir.response);
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('narrow screen, large text and profile actions on $platform', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final dir = FakeDirectory()..response = listing(id: 'LongName' * 8);
      Uri? opened;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            platform: platform,
            brightness: platform == TargetPlatform.iOS
                ? Brightness.dark
                : Brightness.light,
          ),
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: CreatorsPage(
              english: true,
              directory: dir,
              open: (uri) async {
                opened = uri;
                return false;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('To every creator'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Second'), 180);
      expect(find.text('Second'), findsOneWidget);
      await tester.ensureVisible(find.text('B站'));
      await tester.tap(find.text('B站'));
      await tester.pumpAndSettle();
      expect(opened.toString(), url);
      expect(find.textContaining('Could not open'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
