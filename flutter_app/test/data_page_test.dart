import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/car_catalog.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/pages/data_page.dart';
import 'package:horizon_link/pages/telemetry_page.dart';

const _overview = ValueKey('data-overview');
const _stats = ValueKey('open-driving-stats');
const _telemetry = ValueKey('open-data-telemetry');
const _back = ValueKey('back-to-data-overview');
const _toggle = ValueKey('driving-stats-layout');
const _compact = ValueKey('driving-stats-list');
const _grid = ValueKey('driving-stats-grid');
const _brand = ValueKey('driving-brand');
const _sort = ValueKey('driving-sort');

class _TestApp extends AppController {
  _TestApp() : super(persist: false, tick: false);

  @override
  Map<int, Duration> get drivingTimes => game == HorizonGame.fh6
      ? const {
          1034: Duration(hours: 2, minutes: 25),
          363: Duration(hours: 1, minutes: 20),
        }
      : const {1006: Duration(minutes: 48)};
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await Future.wait(HorizonGame.values.map(CarCatalog.load));
    final catalog = await CarCatalog.load(HorizonGame.fh6);
    expect(catalog[1034]?.brand, 'Toyota');
  });

  testWidgets('data overview opens stats and the back arrow returns', (
    tester,
  ) async {
    final app = _TestApp();
    addTearDown(app.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DataPage(app: app, active: true)),
      ),
    );

    expect(find.byKey(_overview), findsOneWidget);
    expect(find.text('3 时 45 分'), findsOneWidget);
    expect(find.text('2 辆'), findsOneWidget);
    expect(find.byKey(_toggle), findsNothing);

    await tester.tap(find.byKey(_stats));
    await tester.pump();
    expect(find.byKey(_overview), findsNothing);
    expect(find.byKey(_telemetry), findsNothing);
    expect(find.byKey(_back), findsOneWidget);
    expect(find.byKey(_toggle), findsOneWidget);
    expect(find.byKey(_grid), findsOneWidget);
    expect(
      tester.getCenter(find.byKey(_back)).dx,
      lessThan(tester.getCenter(find.byKey(_toggle)).dx),
    );

    await tester.tap(find.byKey(_toggle));
    await tester.pump();
    expect(app.settings.drivingGrid, isFalse);
    expect(find.byKey(_compact), findsOneWidget);
    expect(find.byKey(_grid), findsNothing);
    await tester.tap(find.byKey(_toggle));
    await tester.pump();
    expect(app.settings.drivingGrid, isTrue);
    expect(find.byKey(_grid), findsOneWidget);

    await tester.tap(find.byKey(_back));
    await tester.pump();
    expect(find.byKey(_overview), findsOneWidget);
    expect(find.byKey(_toggle), findsNothing);
  });

  testWidgets('overview keeps telemetry and Android back clears stats', (
    tester,
  ) async {
    final app = _TestApp();
    addTearDown(app.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: DataPage(app: app, active: true)),
      ),
    );

    await tester.tap(find.byKey(_telemetry));
    await tester.pumpAndSettle();
    expect(find.byType(TelemetryPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(_overview), findsOneWidget);

    await tester.tap(find.byKey(_stats));
    await tester.pump();
    expect(find.byKey(_toggle), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byKey(_overview), findsOneWidget);
  });

  testWidgets('both layouts keep sorting and the current game brand filter', (
    tester,
  ) async {
    final app = _TestApp();
    addTearDown(app.dispose);
    Widget shell() => MaterialApp(
      home: Scaffold(body: DataPage(app: app, active: true)),
    );
    const toyota = ValueKey((HorizonGame.fh6, 1034));
    const subaru = ValueKey((HorizonGame.fh6, 363));
    const ferrari = ValueKey((HorizonGame.fh5, 1006));

    await tester.pumpWidget(shell());
    await tester.tap(find.byKey(_stats));
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.byKey(toyota), findsOneWidget);
    expect(find.byKey(subaru), findsOneWidget);
    expect(find.text('Toyota'), findsOneWidget);

    await tester.tap(find.byKey(_sort));
    await tester.pumpAndSettle();
    await tester.tap(find.text('时长从短到长').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_toggle));
    await tester.pumpAndSettle();
    expect(find.byKey(_compact), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(subaru)).dy,
      lessThan(tester.getTopLeft(find.byKey(toyota)).dy),
    );

    await tester.tap(find.byKey(_brand));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Toyota').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(_toggle));
    await tester.pumpAndSettle();
    expect(find.byKey(_grid), findsOneWidget);
    expect(find.byKey(toyota), findsOneWidget);
    expect(find.byKey(subaru), findsNothing);
    expect(find.text('时长从短到长'), findsOneWidget);

    app.updateSettings((settings) => settings.game = HorizonGame.fh5);
    await tester.pumpWidget(shell());
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.byKey(ferrari), findsOneWidget);
    expect(find.byKey(toyota), findsNothing);
    expect(find.text('全部品牌'), findsOneWidget);

    app.updateSettings((settings) => settings.game = HorizonGame.fh6);
    await tester.pumpWidget(shell());
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(find.byKey(toyota), findsOneWidget);
    expect(find.byKey(subaru), findsNothing);
  });

  testWidgets('narrow screens keep both layouts usable at large text size', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final app = _TestApp();
    addTearDown(app.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) =>
            MediaQuery.withClampedTextScaling(minScaleFactor: 2, child: child!),
        home: Scaffold(body: DataPage(app: app, active: true)),
      ),
    );
    await tester.tap(find.byKey(_stats));
    await tester.pumpAndSettle();
    expect(find.byKey(_grid), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(_toggle));
    await tester.pumpAndSettle();
    expect(find.byKey(_compact), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
