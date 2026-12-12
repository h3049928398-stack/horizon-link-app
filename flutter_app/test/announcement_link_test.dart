import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/core/announcement.dart';
import 'package:horizon_link/services/announcement_service.dart';
import 'package:horizon_link/widgets/announcement_dialog.dart';

const url = 'https://ninaaa.cloud/apps/horizon-link?from=notice#download';
const body = '最新版下载\n$url\n公告正文';

Future<void> openNotice(
  WidgetTester tester, {
  bool english = false,
  String text = body,
}) async {
  final service = AnnouncementService(
    url: 'https://content.invalid/current.json',
    persist: false,
  );
  addTearDown(service.dispose);
  final content = Announcement.parse(
    jsonEncode({
      'schema': 1,
      'revision': 1,
      'enabled': true,
      'title': '公告',
      'blocks': [
        {'type': 'text', 'text': text, 'english': text},
      ],
    }),
    Uri.parse('https://content.invalid/current.json'),
  );
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: AnnouncementDialog(
          service: service,
          content: content,
          english: english,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Offset positionOf(WidgetTester tester, String text, {String fullText = body}) {
  final finder = find.byWidgetPredicate(
    (w) => w is RichText && w.text.toPlainText() == fullText,
  );
  final paragraph = tester.renderObject<RenderParagraph>(finder);
  final start = fullText.indexOf(text);
  final box = paragraph
      .getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: start + 1),
      )
      .first;
  return paragraph.localToGlobal(box.toRect().center);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final launches = <MethodCall>[];
  final clipboardCalls = <MethodCall>[];
  var success = true;
  var throwsError = false;
  Completer<bool>? pending;
  setUp(() {
    launches.clear();
    clipboardCalls.clear();
    success = true;
    throwsError = false;
    pending = null;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      launches.add(call);
      if (throwsError) throw PlatformException(code: 'unavailable');
      return pending == null ? success : pending!.future;
    });
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method.startsWith('Clipboard.')) clipboardCalls.add(call);
      return null;
    });
  });
  tearDown(() {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });

  for (final english in [false, true]) {
    testWidgets(
      'tap wrapped link opens full URL externally without clipboard ($english)',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await openNotice(tester, english: english);
        expect(launches, isEmpty);
        await tester.tapAt(positionOf(tester, 'https'));
        await tester.pumpAndSettle();
        expect(launches.single.method, 'launch');
        expect(launches.single.arguments['url'], url);
        expect(launches.single.arguments['useWebView'], false);
        expect(launches.single.arguments['useSafariVC'], false);
        expect(clipboardCalls, isEmpty);
        expect(find.text('链接已复制'), findsNothing);
        expect(find.byType(AnnouncementDialog), findsOneWidget);
      },
    );

    for (final exception in [false, true]) {
      testWidgets(
        'browser failure stays visible and can retry ($english/$exception)',
        (tester) async {
          success = false;
          throwsError = exception;
          await openNotice(tester, english: english);
          await tester.tapAt(positionOf(tester, 'https'));
          await tester.pumpAndSettle();
          expect(
            find
                .text(
                  english ? 'Could not open link. Please retry.' : '链接无法打开，请重试',
                )
                .hitTestable(),
            findsOneWidget,
          );
          expect(find.byType(AnnouncementDialog), findsOneWidget);
          success = true;
          throwsError = false;
          await tester.tapAt(positionOf(tester, 'https'));
          await tester.pumpAndSettle();
          expect(launches.length, 2);
          expect(
            find.text(
              english ? 'Could not open link. Please retry.' : '链接无法打开，请重试',
            ),
            findsNothing,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets('ordinary text does not navigate or copy', (tester) async {
    await openNotice(tester);
    await tester.tapAt(positionOf(tester, '公告正文'));
    await tester.longPressAt(positionOf(tester, '公告正文'));
    await tester.pumpAndSettle();
    expect(launches, isEmpty);
    expect(clipboardCalls, isEmpty);
  });

  for (final entry in [
    (
      "https://example.com/O'Reilly?ref=notice",
      "https://example.com/O'Reilly?ref=notice",
    ),
    (
      "'https://example.com/O'Reilly?ref=notice'",
      "https://example.com/O'Reilly?ref=notice",
    ),
    ('下载：(https://example.com/a(b)).', 'https://example.com/a(b)'),
  ]) {
    testWidgets(
      'tap preserves URL and excludes prose punctuation: ${entry.$1}',
      (tester) async {
        await openNotice(tester, text: entry.$1);
        await tester.tapAt(positionOf(tester, 'https', fullText: entry.$1));
        await tester.pumpAndSettle();
        expect(launches.single.arguments['url'], entry.$2);
        expect(clipboardCalls, isEmpty);
      },
    );
  }

  testWidgets('failure remains visible for a long notice', (tester) async {
    success = false;
    final text = '$url\n${List.filled(80, '公告正文').join('\n')}';
    await openNotice(tester, text: text);
    await tester.tapAt(positionOf(tester, 'https', fullText: text));
    await tester.pumpAndSettle();
    expect(find.text('链接无法打开，请重试').hitTestable(), findsOneWidget);
  });

  testWidgets('closing while browser launch is pending is safe', (
    tester,
  ) async {
    pending = Completer<bool>();
    await openNotice(tester);
    await tester.tapAt(positionOf(tester, 'https'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    pending!.complete(false);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
