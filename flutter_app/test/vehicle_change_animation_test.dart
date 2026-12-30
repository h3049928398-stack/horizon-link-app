import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/telemetry.dart';
import 'package:horizon_link/core/car_catalog.dart';
import 'package:horizon_link/core/brand_emblem.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/main.dart';
import 'package:horizon_link/pages/dashboard_screen.dart';
import 'package:horizon_link/widgets/vehicle_change_overlay.dart';
import 'package:horizon_link/services/car_thumbnail.dart';

const overlay = ValueKey('vehicle-change-overlay');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await CarCatalog.load(HorizonGame.fh6);
    await CarCatalog.load(HorizonGame.fh5);
    await BrandEmblemCatalog.load();
  });
  late AppController app;
  var timestamp = 0;
  void frame(int car, {bool driving = true}) {
    app.ingest(
      TelemetryFrame(timestamp: timestamp += 100, carId: car, driving: driving),
    );
  }

  setUp(() {
    app = AppController(persist: false, tick: false);
    timestamp = 0;
  });
  tearDown(() => app.dispose());

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: DashboardScreen(app: app)));
  }

  Future<void> captureIntro(
    WidgetTester tester,
    Finder emblem,
    String name,
  ) async {
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.ancestor(of: emblem, matching: find.byType(RepaintBoundary)).first,
    );
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1));
    final png = await tester.runAsync(
      () => image!.toByteData(format: ui.ImageByteFormat.png),
    );
    final out = Directory('../artifacts/brand-intro-20261207/rendered')
      ..createSync(recursive: true);
    File('${out.path}/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    image!.dispose();
  }

  testWidgets('basic dashboard follows the current offline brand', (
    tester,
  ) async {
    await open(tester);
    expect(find.byKey(const ValueKey('dashboard-brand-TOY')), findsNothing);
    frame(1034);
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    await tester.pumpAndSettle();
    final toyota = find.byKey(const ValueKey('dashboard-brand-TOY'));
    expect(toyota, findsOneWidget);
    final normal = tester.getRect(toyota);
    app.settings.expandedNav = true;
    app.chooseStyle(DashboardStyle.basic);
    await tester.pump();
    expect(tester.getRect(toyota).center.dx, lessThan(normal.center.dx));
    frame(249);
    await tester.pumpAndSettle();
    expect(toyota, findsNothing);
    expect(find.byKey(const ValueKey('dashboard-brand-FER')), findsOneWidget);
    frame(999999);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('dashboard-brand-FER')), findsNothing);
  });

  testWidgets('first frame is baseline; new vehicle plays then restores dash', (
    tester,
  ) async {
    await open(tester);
    frame(100);
    await tester.pump();
    expect(find.byKey(overlay), findsNothing);
    frame(100);
    await tester.pump();
    expect(find.byKey(overlay), findsNothing);
    frame(200);
    await tester.pump();
    expect(find.byKey(overlay), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(find.byKey(overlay), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(find.byKey(overlay), findsNothing);
    expect(find.byKey(const ValueKey('dashboard-toolbar')), findsOneWidget);
  });

  testWidgets('title uses app typography outside the Scaffold material', (
    tester,
  ) async {
    await open(tester);
    frame(100);
    frame(200);
    await tester.pump();
    final rich = tester.widget<RichText>(
      find.descendant(
        of: find.byKey(const ValueKey('vehicle-change-title')),
        matching: find.byType(RichText),
      ),
    );
    expect(rich.text.style!.decoration, TextDecoration.none);
    expect(rich.text.style!.fontFamily, isNot('monospace'));
  });

  testWidgets(
    'stages dock the image, reveal complete names and keep semantics stable',
    (tester) async {
      await open(tester);
      frame(1034);
      frame(1283);
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3200));
      final car = find.descendant(
        of: find.byKey(overlay),
        matching: find.byType(CarThumbnail),
      );
      final center = tester.getRect(car);
      expect(center.width, closeTo(844 * .8, 1));
      final label = tester
          .widget<Semantics>(find.byKey(overlay))
          .properties
          .label;
      expect(label, '福特 Thunderbird');
      await tester.pump(const Duration(milliseconds: 2000));
      final docked = tester.getRect(car);
      expect(docked.width, lessThan(center.width));
      expect(docked.width / center.width, greaterThanOrEqualTo(.85));
      expect(docked.center.dx, lessThan(center.center.dx));
      expect(docked.center.dy, greaterThan(center.center.dy));
      expect(
        tester.widget<Semantics>(find.byKey(overlay)).properties.label,
        label,
      );
      final title = find.byKey(const ValueKey('vehicle-change-title'));
      await tester.pump(const Duration(milliseconds: 1200));
      expect(
        tester.widget<Text>(title).textSpan!.toPlainText(),
        '福特\nThunderbird',
      );
      expect(tester.getRect(title).right, greaterThan(docked.right));
      final spans =
          (tester.widget<Text>(title).textSpan! as TextSpan).children!;
      expect(
        (spans.first as TextSpan).style!.fontSize!,
        greaterThan((spans.last as TextSpan).style!.fontSize!),
      );
      expect(tester.takeException(), isNull);
    },
  );

  for (final appearance in [AppAppearance.light, AppAppearance.dark]) {
    testWidgets('title sweep moves and repeats on glyphs in $appearance', (
      tester,
    ) async {
      app.settings.appearance = appearance;
      await open(tester);
      frame(1034);
      frame(1283);
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      final sweep = find.byKey(const ValueKey('vehicle-change-title-sweep'));
      await tester.pump(const Duration(milliseconds: 6000));
      expect(sweep, findsNothing);
      await tester.pump(const Duration(milliseconds: 200));
      expect(sweep, findsOneWidget);
      final title = find.byKey(const ValueKey('vehicle-change-title'));
      final bounds = tester.getRect(title);
      final label = tester
          .widget<Semantics>(find.byKey(overlay))
          .properties
          .label;
      Future<List<int>> pixels(String stage) async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('vehicle-change-title-surface')),
        );
        final image = await tester.runAsync(
          () => boundary.toImage(pixelRatio: 1),
        );
        final bytes = await tester.runAsync(
          () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
        );
        final png = await tester.runAsync(
          () => image!.toByteData(format: ui.ImageByteFormat.png),
        );
        final out = Directory('../artifacts/title-sweep-20261212/rendered')
          ..createSync(recursive: true);
        File('${out.path}/${appearance.name}-$stage.png')
            .writeAsBytesSync(png!.buffer.asUint8List());
        image!.dispose();
        return bytes!.buffer.asUint8List();
      }

      final first = await pixels('6200');
      await tester.pump(const Duration(milliseconds: 400));
      final middle = await pixels('6600');
      expect(middle, isNot(orderedEquals(first)));
      // Only glyph colour changes; their alpha mask and layout remain stable.
      expect([
        for (var i = 3; i < middle.length; i += 4) middle[i],
      ], orderedEquals([for (var i = 3; i < first.length; i += 4) first[i]]));
      await tester.pump(const Duration(milliseconds: 600));
      expect(await pixels('7200'), orderedEquals(first));
      expect(tester.getRect(title), bounds);
      expect(
        tester.widget<Semantics>(find.byKey(overlay)).properties.label,
        label,
      );
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump();
      expect(find.byKey(overlay), findsNothing);
    });
  }

  testWidgets('matching offline brand emblem stays visible after docking', (
    tester,
  ) async {
    await open(tester);
    frame(1034);
    frame(1283);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    final emblem = find.byKey(const ValueKey('vehicle-change-brand'));
    expect(emblem, findsOneWidget);
    expect(tester.widget<Opacity>(emblem).opacity, 0);
    await tester.pump(const Duration(milliseconds: 3700));
    expect(tester.widget<Opacity>(emblem).opacity, 1);
    final logo = tester.widget<Image>(
      find.descendant(of: emblem, matching: find.byType(Image)).last,
    );
    expect((logo.image as AssetImage).assetName, 'assets/brands/FOR.png');
    final rect = tester.getRect(emblem);
    expect(rect.left, lessThan(844 * .1));
    expect(rect.top, lessThan(390 * .1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('brand starts centered at 72% then docks before the car enters', (
    tester,
  ) async {
    await open(tester);
    frame(1034);
    frame(1283);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    final emblem = find.byKey(const ValueKey('vehicle-change-brand'));
    expect(tester.widget<Opacity>(emblem).opacity, 1);
    final hero = tester.getRect(emblem);
    expect(hero.width, closeTo(844 * .72, 1));
    expect(hero.center.dx, closeTo(422, 1));
    expect(hero.center.dy, closeTo(195, 1));
    await captureIntro(tester, emblem, 'intro-0900');
    await tester.pump(const Duration(milliseconds: 700));
    final moving = tester.getRect(emblem);
    expect(moving.width, lessThan(hero.width));
    expect(moving.width, greaterThan(150));
    expect(moving.center.dx, lessThan(hero.center.dx));
    await captureIntro(tester, emblem, 'intro-1600');
    await tester.pump(const Duration(milliseconds: 600));
    final dock = tester.getRect(emblem);
    expect(dock.width, lessThanOrEqualTo(150));
    expect(dock.height, lessThanOrEqualTo(90));
    expect(dock.left, closeTo(844 * .05, 1));
    expect(dock.top, closeTo(390 * .06, 1));
    await captureIntro(tester, emblem, 'intro-2200');
    await tester.pump(const Duration(milliseconds: 3100));
    expect(tester.getRect(emblem), dock);
    expect(tester.widget<Opacity>(emblem).opacity, 1);
  });

  testWidgets('small viewport and large text stay bounded during every phase', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(568, 280);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(568, 280),
            textScaler: TextScaler.linear(3.2),
          ),
          child: VehicleChangeOverlay(app: app, child: const SizedBox.expand()),
        ),
      ),
    );
    frame(1034);
    frame(363);
    await tester.pump();
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    }
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(overlay), findsNothing);
  });

  testWidgets('zero and menu frames do not manufacture vehicle changes', (
    tester,
  ) async {
    await open(tester);
    frame(100);
    frame(0);
    frame(999, driving: false);
    frame(100);
    await tester.pump();
    expect(find.byKey(overlay), findsNothing);
    frame(200);
    await tester.pump();
    expect(find.byKey(overlay), findsOneWidget);
  });

  testWidgets('fullscreen plays vehicle changes and keeps controls hidden', (
    tester,
  ) async {
    await open(tester);
    frame(100);
    await tester.tap(find.byKey(const ValueKey('dashboard-fullscreen-toggle')));
    await tester.pump();
    frame(200);
    await tester.pump();
    expect(find.byKey(overlay), findsOneWidget);
    expect(find.byKey(const ValueKey('dashboard-toolbar')), findsNothing);
    expect(
      find.byKey(const ValueKey('dashboard-fullscreen-surface')),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 9));
    await tester.pump();
    expect(find.byKey(overlay), findsNothing);
    expect(find.byKey(const ValueKey('dashboard-toolbar')), findsNothing);
    frame(300);
    await tester.pump();
    expect(find.byKey(overlay), findsOneWidget);
    // Back remains available through the non-interactive presentation.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byKey(const ValueKey('dashboard-toolbar')), findsOneWidget);
    expect(find.byKey(overlay), findsOneWidget);
    await tester.pump(const Duration(seconds: 9));
    await tester.pump();
    expect(find.byKey(overlay), findsNothing);
    frame(300);
    await tester.pump();
    expect(find.byKey(overlay), findsNothing);
  });

  testWidgets('fullscreen transitions preserve animation and two-second hold', (
    tester,
  ) async {
    await open(tester);
    frame(100);
    frame(200);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('dashboard-fullscreen-toggle')));
    await tester.pump();
    expect(find.byKey(overlay), findsOneWidget);
    final surface = find.byKey(const ValueKey('dashboard-fullscreen-surface'));
    final hold = await tester.startGesture(tester.getCenter(surface));
    await tester.pump(const Duration(milliseconds: 1900));
    expect(surface, findsOneWidget);
    expect(find.byKey(overlay), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 101));
    await hold.up();
    await tester.pump();
    expect(surface, findsNothing);
    expect(find.byKey(const ValueKey('dashboard-toolbar')), findsOneWidget);
    expect(find.byKey(overlay), findsOneWidget);
    // It completes on the original clock; mode changes must not restart it.
    await tester.pump(const Duration(milliseconds: 5000));
    await tester.pump();
    expect(find.byKey(overlay), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('latest vehicle replaces an unfinished animation', (
    tester,
  ) async {
    await open(tester);
    frame(900001);
    frame(900002);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1800));
    frame(900003);
    await tester.pump();
    expect(find.byKey(overlay), findsOneWidget);
    expect(
      tester.widget<Semantics>(find.byKey(overlay)).properties.label,
      contains('#900003'),
    );
    await tester.pump(const Duration(milliseconds: 1600));
    expect(find.byKey(overlay), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    expect(find.byKey(overlay), findsNothing);
  });

  testWidgets('background cancels and resume never replays a hidden change', (
    tester,
  ) async {
    await open(tester);
    frame(100);
    frame(200);
    await tester.pump();
    expect(find.byKey(overlay), findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    frame(300);
    await tester.pump();
    expect(find.byKey(overlay), findsNothing);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    frame(300);
    await tester.pump();
    expect(find.byKey(overlay), findsNothing);
    frame(400);
    await tester.pump();
    expect(find.byKey(overlay), findsOneWidget);
  });

  testWidgets('covered route cancels and changes there are not queued', (
    tester,
  ) async {
    await open(tester);
    frame(100);
    frame(200);
    await tester.pump();
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Text('History')),
      ),
    );
    await tester.pumpAndSettle();
    frame(300);
    await tester.pump();
    navigator.pop();
    await tester.pumpAndSettle();
    expect(find.byKey(overlay), findsNothing);
    frame(400);
    await tester.pump();
    expect(find.byKey(overlay), findsOneWidget);
  });

  testWidgets('changing game creates a new baseline even with equal car IDs', (
    tester,
  ) async {
    await open(tester);
    frame(100);
    app.selectGame(HorizonGame.fh5);
    frame(200);
    await tester.pump();
    expect(find.byKey(overlay), findsNothing);
    frame(300);
    await tester.pump();
    expect(find.byKey(overlay), findsOneWidget);
    expect(
      tester.widget<Semantics>(find.byKey(overlay)).properties.label,
      startsWith('FH5'),
    );
    await tester.pumpAndSettle();
  });

  testWidgets('effects setting cancels and does not replay disabled changes', (
    tester,
  ) async {
    await open(tester);
    frame(100);
    frame(200);
    await tester.pump();
    app.updateSettings((settings) => settings.effects = false);
    await tester.pump();
    expect(find.byKey(overlay), findsNothing);
    frame(300);
    app.updateSettings((settings) => settings.effects = true);
    await tester.pump();
    expect(find.byKey(overlay), findsNothing);
    frame(400);
    await tester.pump();
    expect(find.byKey(overlay), findsOneWidget);
  });

  for (final appearance in [
    AppAppearance.light,
    AppAppearance.dark,
    AppAppearance.system,
  ]) {
    testWidgets(
      'backdrop follows $appearance rather than fixed driving theme',
      (tester) async {
        app.settings.appearance = appearance;
        tester.platformDispatcher.platformBrightnessTestValue =
            Brightness.light;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await open(tester);
        frame(100);
        frame(200);
        await tester.pump();
        final backdrop = tester.widget<ColoredBox>(
          find.byKey(const ValueKey('vehicle-change-backdrop')),
        );
        expect(
          backdrop.color,
          appearance == AppAppearance.dark
              ? const Color(0xff34363b)
              : Colors.white,
        );
      },
    );
  }

  testWidgets('reduced motion keeps complete text and a stationary car', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(400, 800),
            disableAnimations: true,
          ),
          child: VehicleChangeOverlay(
            app: app,
            child: const ColoredBox(color: Colors.black),
          ),
        ),
      ),
    );
    frame(1034);
    frame(1283);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    final car = find.byKey(const ValueKey('vehicle-change-car'));
    final before = tester.widget<Transform>(car).transform;
    final title = tester.widget<Text>(
      find.byKey(const ValueKey('vehicle-change-title')),
    );
    expect(title.textSpan!.toPlainText(), contains('Thunderbird'));
    final spans = (title.textSpan! as TextSpan).children!;
    final model = spans.last as TextSpan;
    expect((model.children!.first as TextSpan).text, 'Thunderbird');
    final emblem = find.byKey(const ValueKey('vehicle-change-brand'));
    final emblemBefore = tester.getRect(emblem);
    expect(emblemBefore.width, lessThanOrEqualTo(150.01));
    await tester.pump(const Duration(milliseconds: 1100));
    expect(tester.widget<Transform>(car).transform, before);
    expect(tester.getRect(emblem), emblemBefore);
    expect(find.byKey(overlay), findsOneWidget);
    expect(
      find.byKey(const ValueKey('vehicle-change-title-sweep')),
      findsNothing,
    );
    await tester.pump(const Duration(milliseconds: 4500));
    expect(
      find.byKey(const ValueKey('vehicle-change-title-sweep')),
      findsNothing,
    );
    await tester.pump(const Duration(seconds: 7));
    expect(find.byKey(overlay), findsNothing);
  });

  testWidgets('home dashboard plays; other tabs do not queue animations', (
    tester,
  ) async {
    await tester.pumpWidget(HorizonApp(controller: app));
    frame(100);
    frame(200);
    await tester.pump();
    expect(find.byKey(overlay), findsOneWidget);
    await tester.tap(find.byTooltip('数据').last);
    await tester.pumpAndSettle();
    frame(300);
    await tester.pump();
    expect(find.byKey(overlay), findsNothing);
    await tester.tap(find.byTooltip('仪表盘').last);
    await tester.pumpAndSettle();
    expect(find.byKey(overlay), findsNothing);
    frame(400);
    await tester.pump();
    expect(find.byKey(overlay), findsOneWidget);
  });
}
