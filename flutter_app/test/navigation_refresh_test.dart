import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/core/navigation.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/pages/map_page.dart';
import 'package:horizon_link/core/road_graph.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/widgets/expanded_navigation.dart';

RoadGraph straight() => RoadGraph(
  const [MapPoint(0, 0, 0), MapPoint(2000, 0, 0)],
  const [RoadSegment(0, 0, 0, 1, 2000, '')],
  [[]],
);
const goal = MapPlace('goal', '终点', '自定义', MapPoint(1800, 0, 0));
final epoch = DateTime(2026, 12, 4);
NavigationState started() {
  final n = NavigationState(straight());
  n.update(const MapPoint(100, 0, 0), now: epoch);
  expect(n.start(goal), true);
  return n;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'reroutes on the exact two second boundary even on route and at rest',
    () {
      final n = started();
      n.update(
        const MapPoint(200, 0, 0),
        now: epoch.add(const Duration(milliseconds: 1999)),
        moving: false,
      );
      expect(n.reroutes, 0);
      n.update(
        const MapPoint(200, 0, 0),
        now: epoch.add(const Duration(seconds: 2)),
        moving: false,
      );
      expect(n.reroutes, 1);
      expect(n.route!.points.first.x, 200);
      n.update(
        const MapPoint(250, 0, 0),
        now: epoch.add(const Duration(milliseconds: 3999)),
      );
      expect(n.reroutes, 1);
      n.update(
        const MapPoint(300, 0, 0),
        now: epoch.add(const Duration(seconds: 4)),
      );
      expect(n.reroutes, 2);
    },
  );
  test('far off road still replans from the nearest road without a straight shortcut', () {
    final n = started();
    for (var second = 1; second <= 6; second++) {
      n.update(
        const MapPoint(500, 0, 900),
        now: epoch.add(Duration(seconds: second)),
        moving: false,
      );
    }
    expect(n.snap, isNull); // normal matching intentionally stays local
    expect(n.reroutes, 3);
    expect(n.route!.points.first.x, 500);
    expect(n.route!.points.first.z, 0);
    expect(n.offRoute, true);
  });
  test(
    'no usable route retries every two seconds and cancellation stops attempts',
    () {
      final n = NavigationState(RoadGraph([], [], []))..destination = goal;
      n.update(const MapPoint(0, 0, 0), now: epoch);
      expect(n.reroutes, 1);
      expect(n.route, isNull);
      n.update(
        const MapPoint(0, 0, 0),
        now: epoch.add(const Duration(seconds: 1)),
      );
      expect(n.reroutes, 1);
      n.update(
        const MapPoint(0, 0, 0),
        now: epoch.add(const Duration(seconds: 2)),
      );
      expect(n.reroutes, 2);
      n.stop();
      n.update(
        const MapPoint(0, 0, 0),
        now: epoch.add(const Duration(seconds: 10)),
      );
      expect(n.reroutes, 2);
      expect(n.remainingPoints, isEmpty);
    },
  );
  test(
    'offroad start, reconnect, destination change and arrival have clean state',
    () {
      final n = NavigationState(straight());
      n.update(const MapPoint(300, 0, 900), now: epoch);
      expect(n.start(goal), true);
      expect(n.route!.points.first.z, 0);
      n.resetLocation();
      n.update(
        const MapPoint(500, 0, 0),
        now: epoch.add(const Duration(seconds: 1)),
      );
      expect(n.reroutes, 1);
      expect(n.route!.points.first.x, 500);
      expect(n.start(goal), true);
      expect(n.reroutes, 0);
      n.update(
        const MapPoint(1800, 0, 0),
        now: epoch.add(const Duration(seconds: 5)),
      );
      expect(n.arrived, true);
      expect(n.remainingPoints, isEmpty);
      expect(n.reroutes, 0);
    },
  );
  test(
    'untravelled geometry clips inside a segment and supports a real reversal',
    () {
      final n = started();
      n.update(
        const MapPoint(400, 0, 0),
        now: epoch.add(const Duration(milliseconds: 500)),
      );
      expect(n.remainingPoints.first.x, 400);
      expect(n.remainingPoints.last.x, 1800);
      n.update(
        const MapPoint(250, 0, 0),
        now: epoch.add(const Duration(seconds: 1)),
      );
      expect(n.remainingPoints.first.x, 250);
    },
  );
  testWidgets(
    'main map rebuilds the clipped path without replacing the route',
    (tester) async {
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      final n = started();
      app.roadGraph = n.graph;
      app.navigation = n;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AnimatedBuilder(
              animation: app,
              builder: (_, _) => MapPage(app: app),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Path overlayPath() {
        final dynamic painter = tester
            .widgetList<CustomPaint>(find.byType(CustomPaint))
            .map((w) => w.painter)
            .firstWhere(
              (p) => p.runtimeType.toString() == '_MapOverlayPainter',
            );
        return painter.routePath as Path;
      }

      final before = overlayPath();
      final original = n.route;
      n.update(
        const MapPoint(400, 0, 0),
        now: epoch.add(const Duration(seconds: 1)),
      );
      app.notifyListeners();
      await tester.pumpAndSettle();
      expect(identical(n.route, original), true);
      expect(
        overlayPath().getBounds().left,
        greaterThan(before.getBounds().left),
      );
      expect(overlayPath().getBounds().right, before.getBounds().right);
      n.update(
        const MapPoint(1800, 0, 0),
        now: epoch.add(const Duration(milliseconds: 1500)),
      );
      app.notifyListeners();
      await tester.pumpAndSettle();
      expect(overlayPath().computeMetrics(), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  for (final game in HorizonGame.values) {
    test('bundled ${game.name} graph supports periodic offroad fallback', () async {
      final g = await (game == HorizonGame.fh6
          ? RoadGraph.load()
          : RoadGraph.loadFh5());
      final segment = g.segments.first;
      final a = g.points[segment.from], b = g.points[segment.to];
      final start = a.mix(b, .1), end = a.mix(b, .9);
      final n = NavigationState(g)..update(start, now: epoch);
      n.snap = g.project(start, segment.id);
      expect(n.start(MapPlace('real', 'Target', '自定义', end)), true);
      final watch = Stopwatch()..start();
      for (final second in [2, 4, 6]) {
        n.update(
          MapPoint(start.x, start.y + 10000, start.z),
          now: epoch.add(Duration(seconds: second)),
          moving: false,
        );
      }
      watch.stop();
      expect(n.reroutes, 3);
      expect(n.snap, isNull);
      expect(watch.elapsed.inSeconds, lessThan(5));
      debugPrint(
        '${game.name}: 3 offroad replans ${watch.elapsedMilliseconds} ms (Windows test, not mobile performance)',
      );
    });
  }
  test(
    'traversed route disappears in expanded navigation before next replan',
    () async {
      final n = started();
      n.update(
        const MapPoint(400, 0, 0),
        now: epoch.add(const Duration(seconds: 1)),
        yaw: 0,
      );
      final recorder = ui.PictureRecorder();
      ExpandedNavigationPainter(n)
          .paint(Canvas(recorder), const Size.square(800));
      final picture = recorder.endRecording();
      final image = await picture.toImage(800, 800);
      final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!
          .buffer
          .asUint8List();
      List<int> rgb(int x, int y) =>
          data.sublist((y * 800 + x) * 4, (y * 800 + x) * 4 + 3);
      expect(
        rgb(200, 400),
        isNot([89, 229, 243]),
      ); // completed road remains grey
      expect(rgb(600, 400), [89, 229, 243]); // upcoming route stays cyan
      image.dispose();
      picture.dispose();
    },
  );
}
