import 'dart:convert';
import 'dart:async';

import 'package:horizon_link/core/road_graph.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/l10n.dart';
import 'package:horizon_link/core/backup.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/pages/dashboard_screen.dart';

const notice = '地平线不会发送红线转速数据。赛用转速灯需要先学习红线转速才能亮起，基础仪表不支持转速灯。';

void main() {
  for (final id in [...DashboardStyle.values.map((s) => s.name), 'custom']) {
    testWidgets(
      'first $id entry shows notice; acknowledgment is global across games and restart',
      (tester) async {
        final app = AppController(persist: false, tick: false);
        addTearDown(app.dispose);
        if (id == 'custom') {
          app.settings.customDashboards['custom'] = CustomDashboard.parse(
            CustomDashboard.example,
          );
        }
        final nav = GlobalKey<NavigatorState>();
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: nav,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => openDashboardSelection(
                    context,
                    app,
                    id == 'custom'
                        ? const DashboardRef.custom('custom')
                        : DashboardRef.builtin(id),
                  ),
                  child: const Text('Drive'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Drive'));
        await tester.pumpAndSettle();
        expect(find.text(notice), findsOneWidget);
        expect(find.text('转速灯学习'), findsOneWidget);
        expect(find.textContaining('车辆改装后需重新学习。'), findsOneWidget);
        if (id == 'basic') {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(app.settings.dashboardLearningNoticeSeen, isFalse);
          expect(find.byType(DashboardScreen), findsNothing);
          await tester.tap(find.text('Drive'));
          await tester.pumpAndSettle();
        }
        expect(app.settings.toJson()['dashboardLearningNoticeSeen'], isNull);
        await tester.tap(find.text('知道了'));
        await tester.pumpAndSettle();
        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(app.settings.toJson()['dashboardLearningNoticeSeen'], isTrue);
        final backup = app.exportBackup();
        nav.currentState!.pop();
        await tester.pumpAndSettle();
        app.settings = AppSettings.fromJson(
          parseUserBackup(backup)['settings'],
        );
        app.settings.game = HorizonGame.fh5;
        await tester.tap(find.text('Drive'));
        await tester.pumpAndSettle();
        expect(find.text(notice), findsNothing);
        expect(find.byType(DashboardScreen), findsOneWidget);
        nav.currentState!.pop();
        await tester.pumpAndSettle();
      },
    );
  }

  test('old version 2 remains identical; invalid notice flag rejects entire backup', () {
    final old = {
      'version': 2,
      'settings': AppSettings().toJson(),
      'sessions': [],
    };
    expect(old['settings'], isNot(contains('dashboardLearningNoticeSeen')));
    final restored = AppSettings.fromJson(
      parseUserBackup(jsonEncode(old))['settings'],
    );
    expect(restored.toJson(), old['settings']);
    for (final invalid in [null, 1, 'true', [], {}]) {
      final data = jsonDecode(jsonEncode(old));
      data['settings']['dashboardLearningNoticeSeen'] = invalid;
      expect(() => parseUserBackup(jsonEncode(data)), throwsFormatException);
    }
  });

  testWidgets(
    'English large text notice scrolls and cancellation does not acknowledge',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      app.settings.language = 'en';
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          locale: const Locale('en'),
          localizationsDelegates: const [AppCopy.delegate],
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(3.2)),
            child: child!,
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    openDashboard(context, app, DashboardStyle.basic),
                child: const Text('Drive'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Drive'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Forza does not send redline'),
        findsOneWidget,
      );
      expect(find.textContaining('after modifying the car.'), findsOneWidget);
      expect(find.text('OK').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
      nav.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsNothing);
      expect(app.settings.toJson()['dashboardLearningNoticeSeen'], isNull);
    },
  );

  test(
    'saved startup keeps acknowledgment; invalid import preserves current data',
    () async {
      String? saved;
      final app = AppController(
        tick: false,
        readData: () async => null,
        writeData: (value) async => saved = value,
      );
      addTearDown(app.dispose);
      app.ready = true;
      app.updateSettings((s) {
        s.dashboardLearningNoticeSeen = true;
        s.port = 8123;
      });
      await app.flushSaved();
      final restarted = AppController(tick: false, readData: () async => saved);
      addTearDown(restarted.dispose);
      await restarted.initialize();
      expect(restarted.settings.dashboardLearningNoticeSeen, isTrue);
      expect(restarted.settings.port, 8123);
      final before = restarted.exportBackup();
      final invalid = jsonDecode(before);
      invalid['settings']['dashboardLearningNoticeSeen'] = 'true';
      invalid['settings']['port'] = 8999;
      await expectLater(
        restarted.restoreBackup(jsonEncode(invalid)),
        throwsFormatException,
      );
      expect(restarted.exportBackup(), before);
    },
  );

  for (final alreadySeen in [false, true]) {
    testWidgets(
      'dashboard waits for saved acknowledgment (seen=$alreadySeen)',
      (tester) async {
        final read = Completer<String?>();
        final app = AppController(
          tick: false,
          readData: () => read.future,
          loadRoadGraph: () async => RoadGraph([], [], []),
        );
        addTearDown(app.dispose);
        final nav = GlobalKey<NavigatorState>();
        late Future<void> initialized;
        await tester.runAsync(() async {
          initialized = app.initialize();
        });
        await tester.pumpWidget(
          MaterialApp(
            navigatorKey: nav,
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () =>
                      openDashboard(context, app, DashboardStyle.basic),
                  child: const Text('Drive'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Drive'));
        await tester.tap(find.text('Drive'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(DashboardScreen), findsNothing);
        await tester.runAsync(() async {
          read.complete(
            jsonEncode({
              'version': 2,
              'settings': {'dashboardLearningNoticeSeen': alreadySeen},
              'sessions': [],
            }),
          );
          await initialized;
        });
        await tester.pumpAndSettle();
        if (!alreadySeen) {
          expect(find.text(notice), findsOneWidget);
          nav.currentState!.pop();
        } else {
          expect(find.text(notice), findsNothing);
          expect(find.byType(DashboardScreen), findsOneWidget);
          nav.currentState!.pop();
        }
        await tester.pumpAndSettle();
      },
    );
  }
}
