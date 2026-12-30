import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/backup.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/core/map_projection.dart';
import 'package:horizon_link/core/racing.dart';
import 'package:horizon_link/core/replay.dart';
import 'package:horizon_link/core/rev_limiter.dart';
import 'package:horizon_link/core/road_graph.dart';
import 'package:horizon_link/core/telemetry.dart';
import 'package:horizon_link/main.dart';
import 'package:horizon_link/pages/replay_page.dart';
import 'package:horizon_link/widgets/floating_tab_bar.dart';

Uint8List mexicoPacket(int timestamp) {
  // Explicit wire offsets keep this fixture independent of the protocol table.
  final data = ByteData(324)
    ..setInt32(0, 1, Endian.little)
    ..setUint32(4, timestamp, Endian.little)
    ..setFloat32(8, 8000, Endian.little)
    ..setFloat32(16, 5100, Endian.little)
    ..setFloat32(56, 1.25, Endian.little)
    ..setInt32(212, 88, Endian.little)
    ..setInt32(220, 700, Endian.little)
    ..setUint32(236, 0x7fc00000, Endian.little)
    ..setFloat32(244, -2034.99, Endian.little)
    ..setFloat32(248, 182.86, Endian.little)
    ..setFloat32(252, 103.68, Endian.little)
    ..setFloat32(256, 42, Endian.little)
    ..setFloat32(260, 150000, Endian.little)
    ..setFloat32(284, 4, Endian.little)
    ..setFloat32(288, .5, Endian.little)
    ..setUint8(315, 192)
    ..setUint8(316, 32)
    ..setUint8(319, 4)
    ..setInt8(320, -42);
  return data.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('FH5 Dash reads the dashboard after its opaque words', () {
    final bytes = mexicoPacket(42);
    final frame = decodePacket(bytes, game: HorizonGame.fh5);
    expect(frame.timestamp, 42);
    expect(frame.driving, isTrue);
    expect(frame.carId, 88);
    expect(frame.pi, 700);
    expect(frame.rpm, 5100);
    expect(frame.yaw, 1.25);
    expect(frame.x, closeTo(-2034.99, .01));
    expect(frame.z, closeTo(103.68, .01));
    expect(frame.speed, 42);
    expect(frame.power, 150);
    expect(frame.fuel, .5);
    expect(frame.gear, 4);
    expect(frame.steer, closeTo(-42 / 127, .0001));
    expect(frame.throttle, closeTo(192 / 255, .0001));
    expect(() => decodePacket(bytes), throwsFormatException);
    expect(
      () => decodePacket(bytes.sublist(0, 323), game: HorizonGame.fh5),
      throwsFormatException,
    );
  });

  test(
    'local Mexico assets load and route using extracted transitions',
    () async {
      final graph = await RoadGraph.loadFh5();
      expect(graph.points.length, 24498);
      expect(graph.segments.length, 47725);
      expect(
        graph.next.fold<int>(0, (length, list) => length + list.length),
        50430,
      );
      expect(graph.places, hasLength(838));
      expect(graph.places.map((p) => p.id).toSet(), hasLength(838));
      expect(
        graph.places.where((p) => p.quality == 'route_geometry'),
        hasLength(261),
      );
      final community = graph.places.where((p) => p.quality == 'community');
      final counts = <String, int>{};
      for (final place in community) {
        counts.update(place.category, (n) => n + 1, ifAbsent: () => 1);
        final pixel = MapProjection.fh5.toMap(place.point.x, place.point.z);
        expect(pixel.dx, inInclusiveRange(0, 1024));
        expect(pixel.dy, inInclusiveRange(0, 1024));
      }
      expect(counts, {
        '赛事': 115,
        '嘉年华': 6,
        '广告牌': 200,
        '特技': 122,
        '快速旅行广告牌': 50,
        '房屋': 7,
        '车房宝物': 14,
        '地标': 56,
        '拍照点': 7,
      });
      final house = community.singleWhere((p) => p.name == 'Casa Bella');
      expect(house.matchesName('美丽别墅'), isTrue);
      expect(house.displayName('en'), 'Casa Bella');
      final start = graph.nearby(graph.points.first).first;
      final goal = graph.places.singleWhere((p) => p.id == 'Route101');
      final route = graph.route(start, goal.point)!;
      expect(route.length, greaterThan(1000));
      for (var i = 1; i < route.segments.length; i++) {
        expect(graph.next[route.segments[i - 1]], contains(route.segments[i]));
      }
      for (final season in ['spring', 'summer', 'autumn', 'winter']) {
        final bytes = await rootBundle.load(HorizonGame.fh5.mapImage(season));
        expect(bytes.getUint16(0), 0xffd8);
      }
      final pixel = MapProjection.fh5.toMap(goal.point.x, goal.point.z);
      final world = MapProjection.fh5.toWorld(pixel);
      expect(world.dx, closeTo(goal.point.x, .001));
      expect(world.dy, closeTo(goal.point.z, .001));
    },
  );

  test('a delayed FH6 load cannot overwrite the selected FH5 map', () async {
    final fh6 = Completer<RoadGraph>(), fh5 = RoadGraph([], [], []);
    final app = AppController(
      persist: false,
      tick: false,
      loadRoadGraph: () => fh6.future,
      loadFh5RoadGraph: () async => fh5,
    );
    addTearDown(app.dispose);
    await app.initialize();
    final initialLoad = app.mapLoaded;
    app.selectGame(HorizonGame.fh5);
    await app.mapLoaded;
    final japan = RoadGraph([], [], []);
    fh6.complete(japan);
    await initialLoad;
    expect(app.roadGraph, same(fh5));
    expect(app.navigation!.graph, same(fh5));
    app.selectGame(HorizonGame.fh6);
    await app.mapLoaded;
    expect(app.roadGraph, same(japan));
  });

  testWidgets('FH5 map shows the shared category and selection workflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final graph = (await tester.runAsync(RoadGraph.loadFh5))!;
    final app = AppController(
      persist: false,
      tick: false,
      loadFh5RoadGraph: () async => graph,
    );
    addTearDown(app.dispose);
    app.selectGame(HorizonGame.fh5);
    await app.mapLoaded;
    await tester.pumpWidget(HorizonApp(controller: app));
    await tester.tap(
      find.descendant(
        of: find.byType(FloatingTabBar),
        matching: find.byTooltip('地图'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('浏览 577 个地点'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('map-place-filters')));
    await tester.pumpAndSettle();
    expect(find.text('广告牌 · 200'), findsOneWidget);
    expect(find.text('快速旅行广告牌 · 50'), findsOneWidget);
    expect(find.text('车房宝物 · 14'), findsOneWidget);
    await tester.tap(find.text('清空'));
    await tester.pumpAndSettle();
    final houses = find.byKey(const ValueKey('place-filter-房屋'));
    await tester.ensureVisible(houses);
    await tester.pumpAndSettle();
    await tester.tap(houses);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(houses).value, isTrue);
    await tester.tap(find.byKey(const ValueKey('apply-place-filters')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Casa Bella');
    await tester.pumpAndSettle();
    await tester.tap(find.text('美丽别墅'));
    await tester.pumpAndSettle();
    expect(find.text('导航到这里'), findsOneWidget);
    expect(find.text('社区坐标 · 待游戏实测'), findsOneWidget);
    await tester.tap(find.byTooltip('取消选点'));
    await tester.pumpAndSettle();
    expect(find.text('筛选地点 (1)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test(
    'switching games resets live UDP and preserves the active recording',
    () async {
      final loopback = InternetAddress.loopbackIPv4;
      final probe = await RawDatagramSocket.bind(loopback, 0);
      final port = probe.port;
      probe.close();
      final sender = await RawDatagramSocket.bind(loopback, 0);
      addTearDown(sender.close);
      final graph = RoadGraph([], [], []);
      final app = AppController(
        persist: false,
        tick: false,
        loadRoadGraph: () async => graph,
        loadFh5RoadGraph: () async => graph,
      );
      addTearDown(app.dispose);
      app.settings.port = port;
      await app.connect();
      app.selectGame(HorizonGame.fh5);
      await app.mapLoaded;
      Future<void> send(int stamp) async {
        final read = Completer<void>();
        void observe() {
          if (!read.isCompleted && app.frame.timestamp == stamp) {
            read.complete();
          }
        }

        app.addListener(observe);
        try {
          sender.send(mexicoPacket(stamp), loopback, port);
          await read.future.timeout(const Duration(seconds: 3));
        } finally {
          app.removeListener(observe);
        }
      }

      await send(42);
      app.startRecording();
      await send(43);
      expect(app.navigation!.location!.x, closeTo(-2034.99, .01));
      expect(app.recording!.game, HorizonGame.fh5);
      expect(app.recording!.samples, hasLength(1));
      app.selectGame(HorizonGame.fh6);
      expect(app.connected, isFalse);
      expect(app.hasTelemetry, isFalse);
      expect(app.packets, 0);
      expect(app.recording, isNull);
      expect(app.sessions.single.game, HorizonGame.fh5);
      expect(app.sessions.single.finalPosition, isNull);
      await app.mapLoaded;
      expect(app.navigation!.location, isNull);
    },
  );

  test(
    'version 2 backup metadata keeps old sessions and calibration usable',
    () {
      final legacy = DrivingSession('udp', id: 'japan');
      final mexico = DrivingSession('udp', game: HorizonGame.fh5, id: 'mexico')
        ..add(decodePacket(mexicoPacket(1), game: HorizonGame.fh5));
      final settings = AppSettings()..game = HorizonGame.fh5;
      final frame = mexico.samples.single.frame;
      final japanKey = limiterVehicleKey(frame)!;
      final mexicoKey = limiterVehicleKey(frame, game: HorizonGame.fh5)!;
      expect(japanKey, isNot(mexicoKey));
      settings.limiterCalibrations[japanKey] = const LimiterCalibration(
        7600,
        8000,
      );
      settings.limiterCalibrations[mexicoKey] = const LimiterCalibration(
        7900,
        8000,
      );
      final backup = parseUserBackup(
        jsonEncode({
          'version': 2,
          'settings': settings.toJson(),
          'sessions': [legacy.toJson(), mexico.toJson()],
        }),
      );
      final restored = AppSettings.fromJson(backup['settings']);
      expect(restored.game, HorizonGame.fh5);
      expect(restored.limiterCalibrations[japanKey]?.rpm, 7600);
      expect(restored.limiterCalibrations[mexicoKey]?.rpm, 7900);
      expect(AppSettings.fromJson({}).game, HorizonGame.fh6);
      expect(DrivingSession.fromJson(legacy.toJson()).game, HorizonGame.fh6);
      final saved = DrivingSession.fromJson(backup['sessions'][1]);
      expect(saved.game, HorizonGame.fh5);
      expect(
        ReplayTrack(ReplayTimeline(saved)).points.single,
        MapProjection.fh5.toMap(frame.x, frame.z),
      );
    },
  );

  testWidgets('the four game tab headers share a centered game selector', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final graph = RoadGraph([], [], []);
    final app = AppController(
      persist: false,
      tick: false,
      loadRoadGraph: () async => graph,
      loadFh5RoadGraph: () async => graph,
    );
    addTearDown(app.dispose);
    await app.initialize();
    await app.mapLoaded;
    await tester.pumpWidget(HorizonApp(controller: app));
    await tester.pumpAndSettle();
    final selector = find.byKey(const ValueKey('horizon-game-selector'));
    Set<HorizonGame> selected() =>
        tester.widget<SegmentedButton<HorizonGame>>(selector).selected;
    Future<void> tab(String name) async {
      await tester.tap(
        find.descendant(
          of: find.byType(FloatingTabBar),
          matching: find.byTooltip(name),
        ),
      );
      await tester.pumpAndSettle();
    }

    expect(tester.getCenter(selector).dx, closeTo(160, .1));
    expect(selected(), {HorizonGame.fh6});
    await tester.tap(find.text('FH5'));
    await tester.pumpAndSettle();
    await tab('地图');
    expect(tester.getCenter(selector).dx, closeTo(160, .1));
    expect(find.byKey(const ValueKey('weekly-map-layer')), findsOneWidget);
    expect(find.text('墨西哥 · UDP 定位'), findsOneWidget);
    await tab('数据');
    expect(selected(), {HorizonGame.fh5});
    expect(tester.getCenter(selector).dx, closeTo(160, .1));
    await tab('攻略');
    expect(selected(), {HorizonGame.fh5});
    expect(find.text('打开攻略网页'), findsOneWidget);
    expect(find.byKey(const ValueKey('weekly-refresh')), findsOneWidget);
    expect(app.guideUrl, AppSettings.guideWebsiteUrl);
    await tester.tap(find.text('FH6'));
    await tester.pumpAndSettle();
    expect(app.guideUrl, AppSettings.guideWebsiteUrl);
    await tab('地图');
    expect(find.byKey(const ValueKey('weekly-map-layer')), findsOneWidget);
    await tab('设置');
    expect(selector, findsNothing);
    expect(tester.takeException(), isNull);
  });
}
