import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/announcement.dart';
import 'package:horizon_link/core/racing.dart';
import 'package:horizon_link/core/telemetry.dart';
import 'package:horizon_link/main.dart';
import 'package:horizon_link/services/announcement_service.dart';
import 'package:horizon_link/widgets/announcement_dialog.dart';
import 'package:horizon_link/pages/announcements_page.dart';

const feed = 'https://content.invalid/announcements/current.json';
String notice(
  int revision, {
  bool enabled = true,
  String text = '公告正文',
  bool image = false,
}) => jsonEncode({
  'schema': 1,
  'revision': revision,
  'enabled': enabled,
  'title': '公告标题',
  'titleEn': 'Announcement title',
  'blocks': [
    {'type': 'text', 'text': text, 'english': 'Announcement body'},
    if (image)
      {
        'type': 'image',
        'url': 'https://content.invalid/banner.png',
        'text': '图片说明',
        'english': 'Image caption',
      },
  ],
});
Uint8List bytes(String raw) => Uint8List.fromList(utf8.encode(raw));

void main() {
  test(
    'announcement checks and read choices preserve version 2 user backup',
    () async {
      final service = AnnouncementService(
        url: feed,
        persist: false,
        fetch: (_, _) async => bytes(notice(1)),
      );
      final app = AppController(
        persist: false,
        tick: false,
        announcements: service,
      );
      addTearDown(app.dispose);
      app.sessions.add(
        DrivingSession('udp', id: 'existing', started: DateTime(2026))
          ..add(TelemetryFrame(receivedAt: DateTime(2026), speed: 30)),
      );
      final baseline = app.exportBackup();
      await service.open();
      await service.acknowledge(service.content!);
      await service.open();
      expect(app.exportBackup(), baseline);
      expect(jsonDecode(baseline)['version'], 2);
    },
  );

  testWidgets(
    'settings reopens read announcement; manual refresh does not auto-popup on return',
    (tester) async {
      var revision = 1;
      final s = AnnouncementService(
        url: feed,
        persist: false,
        fetch: (_, _) async => bytes(notice(revision)),
      );
      final app = AppController(persist: false, tick: false, announcements: s)
        ..ready = true;
      await tester.pumpWidget(HorizonApp(controller: app));
      await tester.pumpAndSettle();
      await tester.tap(find.text('已阅读不再提示'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('设置').last);
      await tester.pumpAndSettle();
      final row = find.byKey(const ValueKey('announcements'));
      await tester.scrollUntilVisible(row, 220);
      await Scrollable.ensureVisible(tester.element(row), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.byType(AnnouncementsPage), findsOneWidget);
      await tester.tap(find.text('公告标题'));
      await tester.pumpAndSettle();
      expect(find.byType(AnnouncementDialog), findsOneWidget);
      await tester.tap(find.text('稍后提醒'));
      await tester.pumpAndSettle();
      revision = 2;
      await tester.tap(find.text('检查公告'));
      await tester.pumpAndSettle();
      expect(s.unread!.revision, 2);
      expect(s.opening, 1);
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      expect(find.byType(AnnouncementDialog), findsNothing);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(AnnouncementDialog), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      app.dispose();
    },
  );

  test('valid bilingual mixed content; reject unsafe or invalid feeds', () {
    final parsed = Announcement.parse(notice(1, image: true), Uri.parse(feed));
    expect(parsed.heading(true), 'Announcement title');
    expect(parsed.blocks.last.image!.host, 'content.invalid');
    for (final raw in [
      notice(0),
      notice(1).replaceFirst('"schema":1', '"schema":2'),
      notice(1, image: true).replaceFirst(
        'https://content.invalid/banner',
        'http://content.invalid/banner',
      ),
      notice(1, image: true).replaceFirst(
        'https://content.invalid/banner',
        'https://tracking.invalid/banner',
      ),
      notice(
        1,
        image: true,
      ).replaceFirst('banner.png', 'banner.png?token=private'),
      notice(1).replaceFirst('"text":"公告正文"', '"text":12'),
      notice(1).replaceFirst('"type":"text"', '"type":"html"'),
      ' ' * (announcementMaxBytes + 1),
    ]) {
      expect(
        () => Announcement.parse(raw, Uri.parse(feed)),
        throwsFormatException,
      );
    }
  });

  test('each open checks; acknowledgement survives restart; new revision reappears', () async {
    String? saved;
    var raw = notice(1);
    var requests = 0;
    AnnouncementService service() => AnnouncementService(
      url: feed,
      read: () async => saved,
      write: (v) async => saved = v,
      fetch: (_, _) async {
        requests++;
        return bytes(raw);
      },
    );
    var s = service();
    await s.open();
    expect(s.unread!.revision, 1);
    await s.open();
    expect(requests, 2);
    await s.acknowledge(s.content!);
    expect(s.unread, null);
    s.dispose();
    s = service();
    addTearDown(s.dispose);
    await s.open();
    expect(s.unread, null);
    raw = notice(2);
    await s.open();
    expect(s.unread!.revision, 2);
    expect(requests, 4);
  });

  test('missing object, offline cache, rollback, same revision edit and withdrawal', () async {
    String? saved;
    var raw = notice(3);
    var offline = false;
    final s = AnnouncementService(
      url: feed,
      read: () async => saved,
      write: (v) async => saved = v,
      fetch: (_, _) async {
        if (offline) throw StateError('HTTP 403');
        return bytes(raw);
      },
    );
    addTearDown(s.dispose);
    offline = true;
    await s.open();
    expect(s.unread, null);
    expect(s.failed, true);
    offline = false;
    await s.open();
    final baseline = saved;
    raw = notice(2);
    await s.open();
    expect(s.failed, true);
    expect(saved, baseline);
    raw = notice(3, text: '未递增修订');
    await s.open();
    expect(s.failed, true);
    expect(saved, baseline);
    offline = true;
    final reload = AnnouncementService(
      url: feed,
      read: () async => saved,
      fetch: (_, _) async => throw StateError('Offline'),
    );
    addTearDown(reload.dispose);
    await reload.open();
    expect(reload.unread!.revision, 3);
    offline = false;
    raw = notice(4, enabled: false);
    await s.open();
    expect(s.unread, null);
  });

  test('source change and corrupt cache are isolated; failed read dismissal is retriable', () async {
    var fail = true;
    final s = AnnouncementService(
      url: feed,
      read: () async => '{invalid',
      write: (_) async {
        if (fail) throw StateError('Full');
      },
      fetch: (_, _) async => bytes(notice(1)),
    );
    addTearDown(s.dispose);
    await s.open();
    expect(s.content, null); // A failed cache write keeps the last valid state.
    fail = false;
    await s.open();
    fail = true;
    await expectLater(s.acknowledge(s.content!), throwsStateError);
    expect(s.unread, isNotNull);
    fail = false;
    await s.acknowledge(s.content!);
    expect(s.unread, null);
    final other = AnnouncementService(
      url: feed,
      read: () async => jsonEncode({
        'url': 'https://other.invalid/current.json',
        'content': notice(9),
        'acknowledged': 9,
      }),
      fetch: (_, _) async => throw StateError('Offline'),
    );
    addTearDown(other.dispose);
    await other.open();
    expect(other.content, null);
  });

  test('coalesces opens; disposed fetch cannot write or notify', () async {
    final response = Completer<Uint8List>();
    var requests = 0, writes = 0, notifications = 0;
    final s = AnnouncementService(
      url: feed,
      read: () async => null,
      write: (_) async {
        writes++;
      },
      fetch: (_, _) {
        requests++;
        return response.future;
      },
    );
    s.addListener(() {
      notifications++;
    });
    final first = s.open(), second = s.open();
    await Future<void>.delayed(Duration.zero);
    expect(requests, 1);
    s.dispose();
    final before = notifications;
    response.complete(bytes(notice(1)));
    await Future.wait([first, second]);
    expect(writes, 0);
    expect(notifications, before);
  });

  test('refresh during acknowledgement waits; old dialog cannot acknowledge new revision', () async {
    String? saved;
    var raw = notice(1);
    final writeStarted = Completer<void>(), release = Completer<void>();
    var hold = false;
    final s = AnnouncementService(
      url: feed,
      read: () async => saved,
      write: (v) async {
        if (hold) {
          writeStarted.complete();
          await release.future;
          hold = false;
        }
        saved = v;
      },
      fetch: (_, _) async => bytes(raw),
    );
    addTearDown(s.dispose);
    await s.open();
    final old = s.content!;
    hold = true;
    final ack = s.acknowledge(old);
    await writeStarted.future;
    raw = notice(2);
    final refresh = s.open();
    release.complete();
    await Future.wait([ack, refresh]);
    expect(s.unread!.revision, 2);
    await s.acknowledge(old);
    expect(s.unread!.revision, 2);
    expect(jsonDecode(saved!)['acknowledged'], 1);
  });

  for (final english in [false, true]) {
    testWidgets('320px large text mixed dialog and failed image ($english)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = AnnouncementService(
        url: feed,
        persist: false,
        fetch: (uri, _) async {
          if (uri.path.endsWith('.png')) throw StateError('image missing');
          return bytes(notice(1, image: true, text: '长公告\n' * 80));
        },
      );
      addTearDown(s.dispose);
      await s.open();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    showAnnouncement(context, s, s.content!, english: english),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(
        find.text(english ? 'Image unavailable' : '图片加载失败'),
        findsOneWidget,
      );
      expect(tester.takeException(), null);
      await tester.tap(
        find.text(english ? 'Read, don’t show again' : '已阅读不再提示'),
      );
      await tester.pumpAndSettle();
      expect(s.unread, null);
    });
  }

  testWidgets(
    'startup, later, inactive, background and driving route deferral',
    (tester) async {
      var requests = 0;
      final s = AnnouncementService(
        url: feed,
        persist: false,
        fetch: (_, _) async {
          requests++;
          return bytes(notice(1));
        },
      );
      final app = AppController(persist: false, tick: false, announcements: s)
        ..ready = true;
      await tester.pumpWidget(HorizonApp(controller: app));
      await tester.pumpAndSettle();
      expect(find.byType(AnnouncementDialog), findsOneWidget);
      await tester.tap(find.text('稍后提醒'));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(requests, 1);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Text('Driving')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(requests, 2);
      expect(find.byType(AnnouncementDialog), findsNothing);
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.byType(AnnouncementDialog), findsOneWidget);
      await tester.tap(find.text('已阅读不再提示'));
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(requests, 3);
      expect(find.byType(AnnouncementDialog), findsNothing);
      await tester.pumpWidget(const SizedBox());
      app.dispose();
    },
  );
}
