import 'package:horizon_link/widgets/app_menu.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/car_catalog.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/core/telemetry.dart';
import 'package:horizon_link/l10n.dart';
import 'package:horizon_link/pages/data_page.dart';
import 'package:horizon_link/pages/vehicle_detail_page.dart';

class _TestController extends AppController {
  _TestController() : super(persist: false, tick: false);
  @override
  Future<void> connect() async {}
}

Future<AppController> fixture({
  bool details = true,
  String language = 'zh',
}) async {
  final app = _TestController()..ready = true;
  await app.restoreBackup(
    jsonEncode({
      'version': 2,
      'settings': {'language': language},
      'sessions': [],
      'drivingStats': {
        'fh6': {'1034': 8737123, '363': 1000},
        'fh5': {'1034': 5000},
      },
      if (details)
        'drivingDetails': {
          'fh6': {
            '1034': {
              'longestMs': 3661000,
              'configuration': {
                'carClass': 3,
                'pi': 700,
                'drivetrainType': 2,
                'numCylinders': 4,
                'observedAt': '2026-12-05T00:00:00.000Z',
              },
            },
          },
        },
    }),
  );
  return app;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await Future.wait(HorizonGame.values.map(CarCatalog.load));
  });

  testWidgets(
    'official brand names match in lists filters and details in both languages',
    (tester) async {
      for (final (game, ordinal, chinese, english) in [
        (HorizonGame.fh6, 1283, '福特', 'Ford'),
        (HorizonGame.fh5, 260, '保时捷', 'Porsche'),
      ]) {
        for (final language in ['zh', 'en']) {
          final app = _TestController()..ready = true;
          addTearDown(app.dispose);
          await app.restoreBackup(
            jsonEncode({
              'version': 2,
              'settings': {'game': game.name, 'language': language},
              'sessions': [],
              'drivingStats': {
                game.name: {'$ordinal': 123456},
              },
            }),
          );
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey((game, language)),
              home: Scaffold(body: DataPage(app: app, active: true)),
            ),
          );
          await tester.tap(find.byKey(const ValueKey('open-driving-stats')));
          await tester.pumpAndSettle();
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
          await tester.pumpAndSettle();
          final name = language == 'zh' ? chinese : english;
          expect(find.text(name), findsOneWidget);
          await tester.tap(find.byKey(const ValueKey('driving-brand')));
          await tester.pumpAndSettle();
          await tester.tap(find.text(name).last);
          await tester.pumpAndSettle();
          final filter = tester.widget<AppMenu<String>>(
            find.byKey(const ValueKey('driving-brand')),
          );
          expect(
            filter.value,
            english,
          ); // Display changes; the filter key does not.
          await tester.tap(find.byKey(ValueKey((game, ordinal))));
          await tester.pumpAndSettle();
          await tester.runAsync(() => Future<void>.delayed(Duration.zero));
          await tester.pumpAndSettle();
          expect(find.byType(VehicleDetailPage), findsOneWidget);
          expect(find.text(name), findsOneWidget);
        }
      }
    },
  );

  testWidgets(
    'both card layouts open details and back preserves filter and layout',
    (tester) async {
      final app = await fixture();
      addTearDown(app.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DataPage(app: app, active: true)),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open-driving-stats')));
      await tester.pumpAndSettle();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('driving-brand')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('丰田').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('driving-sort')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('时长从短到长').last);
      await tester.pumpAndSettle();
      for (final grid in [true, false]) {
        if (!grid) {
          await tester.tap(find.byKey(const ValueKey('driving-stats-layout')));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.byKey(const ValueKey((HorizonGame.fh6, 1034))));
        await tester.pumpAndSettle();
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pumpAndSettle();
        expect(find.byType(VehicleDetailPage), findsOneWidget);
        expect(
          find.text('Celica GT-Four ST205'),
          findsOneWidget,
          reason: tester
              .widgetList<Text>(find.byType(Text))
              .map((text) => text.data)
              .join(' | '),
        );
        expect(find.text('2 时 25 分 37 秒'), findsOneWidget);
        expect(find.text('1 时 1 分 1 秒'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('性能指数'), 250);
        expect(find.text('700'), findsOneWidget);
        expect(find.text('A'), findsOneWidget);
        expect(find.text('四轮驱动（AWD）'), findsOneWidget);
        await tester.tap(find.byTooltip('返回驾驶统计'));
        await tester.pumpAndSettle();
        expect(find.byType(VehicleDetailPage), findsNothing);
        expect(find.text('时长从短到长'), findsOneWidget);
        expect(
          find.byKey(const ValueKey((HorizonGame.fh6, 363))),
          findsNothing,
        );
        expect(
          find.byKey(
            ValueKey(grid ? 'driving-stats-grid' : 'driving-stats-list'),
          ),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets(
    'legacy details stay unknown and English large text remains usable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final app = await fixture(details: false, language: 'en');
      addTearDown(app.dispose);
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [AppCopy.delegate],
          locale: const Locale('en'),
          builder: (context, child) => MediaQuery.withClampedTextScaling(
            minScaleFactor: 2,
            child: child!,
          ),
          home: VehicleDetailPage(
            app: app,
            game: HorizonGame.fh5,
            ordinal: 1034,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Longest continuous drive'),
        250,
      );
      expect(find.text('0 h 0 min 5 s'), findsOneWidget);
      expect(find.text('No data yet'), findsWidgets);
      await tester.scrollUntilVisible(find.text('Cylinder count'), 250);
      expect(tester.takeException(), isNull);
      expect(find.text('700'), findsNothing);
    },
  );

  testWidgets(
    'first newly collected detail refreshes the visible page immediately',
    (tester) async {
      final app = await fixture(details: false);
      addTearDown(app.dispose);
      app.ingest(
        TelemetryFrame(
          timestamp: 1000,
          receivedAt: DateTime.utc(2026, 12, 5).add(const Duration(seconds: 1)),
          carId: 1034,
          driving: true,
          speed: 10,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: VehicleDetailPage(
            app: app,
            game: HorizonGame.fh6,
            ordinal: 1034,
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final ms in [1100]) {
        app.ingest(
          TelemetryFrame(
            timestamp: ms,
            receivedAt: DateTime.utc(
              2026,
              12,
              5,
            ).add(Duration(milliseconds: ms)),
            carId: 1034,
            driving: true,
            speed: 10,
            pi: 700,
            carClass: 3,
            drivetrainType: 2,
            numCylinders: 4,
          ),
        );
      }
      await tester.pump();
      expect(find.text('0 时 0 分 0 秒'), findsOneWidget);
    },
  );
}
