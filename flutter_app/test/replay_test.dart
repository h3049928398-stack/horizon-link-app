import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:horizon_link/widgets/replay_chart.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/racing.dart';
import 'package:horizon_link/core/replay.dart';
import 'package:horizon_link/core/road_graph.dart';
import 'package:horizon_link/core/telemetry.dart';
import 'package:horizon_link/pages/replay_page.dart';
import 'package:horizon_link/pages/telemetry_page.dart';
import 'package:horizon_link/widgets/app_theme.dart';

final epoch = DateTime(2026, 10, 30);
TelemetryFrame frame(int ms, {double? raceTime, double value = 0}) =>
    TelemetryFrame(
      receivedAt: epoch.add(Duration(milliseconds: ms)),
      driving: true,
      raceTime: raceTime ?? 10 + ms / 1000,
      speed: 10 + value,
      rpm: 1000 + value,
      gear: value.toInt() + 1,
      throttle: value / 10,
      brake: value / 20,
      steer: -value / 10,
      x: value * 100,
      y: value * 2,
      z: value * 200,
      tires: [value, value + 1, value + 2, value + 3],
    );

DrivingSession recording() => DrivingSession('udp')
  ..add(frame(0))
  ..add(frame(1000, value: 2))
  ..add(frame(2000, value: 4));

Widget host(Widget child, [String language = 'zh']) => MaterialApp(
  theme: buildTheme(),
  locale: Locale(language),
  supportedLocales: const [Locale('zh'), Locale('en')],
  localizationsDelegates: const [
    AppCopy.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  home: child,
);

DrivingSession twoLaps() {
  final session = DrivingSession('udp');
  for (var i = 0; i < 6; i++) {
    session.add(
      TelemetryFrame(
        receivedAt: epoch.add(Duration(seconds: i)),
        driving: true,
        lap: i ~/ 3,
        x: (i % 3) * (i < 3 ? 10.0 : 20.0),
        speed: i % 3 == 2 ? 5 : 10 + i.toDouble(),
      ),
    );
  }
  return session;
}

void main() {
  testWidgets('Mexico surface uses its own strip format', (tester) async {
    final bytes = await tester.runAsync(
      () => rootBundle.load('assets/map_fh5/hendrix_surface.bin'),
    );
    expect(ReplayRoads.mexico(bytes!).hasSurface, isTrue);
    expect(() => ReplayRoads.surface(bytes), throwsFormatException);
    expect(
      () => ReplayRoads.mexico(ByteData.sublistView(bytes, 0, 8)),
      throwsFormatException,
    );
  });

  testWidgets('FH6 replay loads projected road surfaces', (tester) async {
    final bytes = await tester.runAsync(
      () => rootBundle.load('assets/map/brio_surface.bin'),
    );
    expect(ReplayRoads.surface(bytes!).hasSurface, isTrue);
    expect(() => ReplayRoads.surface(ByteData(7)), throwsFormatException);
  });

  testWidgets('map selection updates chart and loads the road layer', (
    tester,
  ) async {
    final graph = RoadGraph(
      [const MapPoint(0, 0, 0), const MapPoint(20, 0, 20)],
      [const RoadSegment(0, 0, 0, 1, 28, 'road')],
      [
        [0],
        [],
      ],
    );
    await tester.pumpWidget(
      host(ReplayPage(session: twoLaps(), roadGraph: graph)),
    );
    await tester.pumpAndSettle();
    for (final key in ['replay-laps', 'lap-1', 'compare-0', 'apply-laps']) {
      final control = find.byKey(ValueKey(key)).first;
      await tester.ensureVisible(control);
      await tester.tap(control);
      await tester.pumpAndSettle();
    }
    final route =
        tester
                .widget<CustomPaint>(find.byKey(const ValueKey('replay-track')))
                .painter
            as ReplayTrackPainter;
    final chart =
        tester
                .widget<CustomPaint>(find.byKey(const ValueKey('replay-chart')))
                .painter
            as ReplayChartPainter;
    expect(route.roads, isNotNull);
    expect(chart.data.timeline.samples.first.frame.lap, 1);
    expect(chart.overlay!.timeline.samples.first.frame.lap, 0);
  });

  test(
    'offset lap samples move together in the follow camera and stop at gaps',
    () {
      ReplayTimeline line(List<int> times) {
        final session = DrivingSession('udp');
        for (final ms in times) {
          session.add(frame(ms, value: ms / 1000));
        }
        return ReplayTimeline(session);
      }

      final a = line([0, 500, 1000]), b = line([0, 330, 660, 1000]);
      final first = ReplayTrack(a), second = ReplayTrack(b);
      for (final time in [.31, .34, .48, .51, .65, .68, .98]) {
        final i = a.indexAt(time), j = b.indexAt(time);
        final painter = ReplayTrackPainter(
          first,
          i,
          null,
          overlay: second,
          otherIndex: j,
          follow: true,
          fraction: a.fraction(i, time),
          otherFraction: b.fraction(j, time),
        );
        expect(
          (painter.vehicle! - painter.otherVehicle!).distance,
          lessThan(.0001),
        );
        expect(a.distanceAt(time), closeTo(b.distanceAt(time), .0001));
      }
      final gap = line([0, 3000]);
      expect(gap.fraction(0, .05), 0);
      expect(
        ReplayTrackPainter(first, 0, null, zoom: 8).lineWidth,
        lessThan(ReplayTrackPainter(first, 0, null).lineWidth),
      );
    },
  );

  testWidgets(
    'split, overlay, follow, pinch and move independent replay panels',
    (tester) async {
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(host(ReplayPage(session: twoLaps())));
      await tester.pumpAndSettle();
      Future<void> tap(String key) async {
        await tester.tap(find.byKey(ValueKey(key)).first);
        await tester.pumpAndSettle();
      }

      final chart = find.byKey(const ValueKey('replay-chart'));
      final center = tester.getCenter(chart);
      final left = await tester.startGesture(center - const Offset(16, 0));
      final right = await tester.startGesture(center + const Offset(16, 0));
      for (var i = 0; i < 4; i++) {
        await left.moveBy(const Offset(-12, 0));
        await right.moveBy(const Offset(12, 0));
        await tester.pump();
      }
      await left.up();
      await right.up();
      await tester.pump();
      expect(
        (tester.widget<CustomPaint>(chart).painter as ReplayChartPainter).zoom,
        greaterThan(1),
      );
      await tester.tap(find.byKey(const ValueKey('replay-play')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 4));
      final scrolled =
          tester.widget<CustomPaint>(chart).painter as ReplayChartPainter;
      expect(scrolled.start, greaterThan(0));
      expect(scrolled.start + 1 / scrolled.zoom, greaterThanOrEqualTo(.8));
      await tester.tap(find.byKey(const ValueKey('replay-play')));
      await tester.pumpAndSettle();
      await tap('replay-edit');
      final resize = find.byKey(const ValueKey('resize-panel')).first;
      final initialWidth = tester
          .getSize(find.byKey(const ValueKey('replay-map-panel')))
          .width;
      await tester.drag(resize, const Offset(-60, -30));
      await tester.pump();
      expect(
        tester.getSize(find.byKey(const ValueKey('replay-map-panel'))).width,
        lessThan(initialWidth),
      );
      await tap('replay-split');
      await tap('replay-edit');
      expect(find.byKey(const ValueKey('replay-track')), findsNWidgets(2));
      await tap('replay-follow');
      await tap('replay-laps');
      await tap('compare-1');
      await tap('apply-laps');
      ReplayTrackPainter first() =>
          tester
                  .widget<CustomPaint>(
                    find.byKey(const ValueKey('replay-track')).first,
                  )
                  .painter
              as ReplayTrackPainter;
      expect(first().overlay, isNotNull);
      expect(first().follow, isTrue);
      await tap('replay-edit');
      final handle = find.byKey(const ValueKey('move-panel')).first;
      final before = tester.getTopLeft(handle);
      await tester.drag(handle, const Offset(50, 0));
      await tester.pump();
      expect(tester.getTopLeft(handle).dx, greaterThan(before.dx));
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'lap comparison uses common seconds or travelled metres without stretching',
    () {
      final source = ReplayTimeline(twoLaps());
      expect(source.laps.length, 2);
      final a = source.slice(0), b = source.slice(1);
      expect(a.times, [0, 1, 2]);
      expect(b.distances, [0, 20, 40]);
      expect(b.indexAt(1), 1);
      expect(b.indexAt(a.distances[1], distance: true), 0);
      expect(b.indexAt(40, distance: true), 2);
      expect(ReplayTimeline(recording()).laps, isEmpty);
    },
  );

  testWidgets(
    'chart compares independent laps with a common scale and distance cursor',
    (tester) async {
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(host(ReplayPage(session: twoLaps())));
      await tester.pumpAndSettle();
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.byKey(const ValueKey('replay-laps')).last);
      for (final key in ['lap-0', 'compare-1', 'apply-laps']) {
        await tap(find.byKey(ValueKey(key)));
      }
      ReplayChartPainter graph() =>
          tester
                  .widget<CustomPaint>(
                    find.byKey(const ValueKey('replay-chart')),
                  )
                  .painter
              as ReplayChartPainter;
      final route =
          tester
                  .widget<CustomPaint>(
                    find.byKey(const ValueKey('replay-track')),
                  )
                  .painter
              as ReplayTrackPainter;
      expect(route.overlay, isNotNull);
      expect(graph().overlay!.dashed, isTrue);
      expect(graph().data.distance, isFalse);
      expect(
        graph().data.range(ReplayChannel.speed),
        graph().overlay!.range(ReplayChannel.speed),
      );
      await tap(find.text('圈内时间'));
      await tap(find.text('估算距离').last);
      expect(graph().data.distance, isTrue);
      expect(graph().data.length, 40);
      await tap(find.byTooltip('下一采样'));
      expect(graph().index, 2);
      expect(graph().otherIndex, 1);
      expect(tester.takeException(), isNull);
    },
  );
  test('telemetry chart background cannot cover the replay entry above it', () async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const outside = Color(0xff123456);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 400, 400),
      Paint()..color = outside,
    );
    canvas.save();
    canvas.translate(40, 180);
    TelemetryPainter(recording(), 0).paint(canvas, const Size(320, 180));
    canvas.restore();
    final picture = recorder.endRecording();
    final image = await picture.toImage(400, 400);
    try {
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      List<int> pixel(int x, int y) =>
          List.generate(4, (i) => bytes.getUint8((y * 400 + x) * 4 + i));
      for (final point in [
        const Offset(200, 40),
        const Offset(10, 250),
        const Offset(390, 250),
        const Offset(200, 390),
      ]) {
        expect(
          pixel(point.dx.toInt(), point.dy.toInt()),
          [0x12, 0x34, 0x56, 0xff],
          reason: 'The chart must not paint over the replay button, metrics or adjacent content.',
        );
      }
      expect(pixel(42, 182), isNot([0x12, 0x34, 0x56, 0xff]));
      var curvePixels = 0;
      for (var y = 180; y < 360; y++) {
        for (var x = 40; x < 360; x++) {
          final rgba = pixel(x, y);
          if (rgba[1] > 180 && rgba[0] > 100 && rgba[2] < 150) curvePixels++;
        }
      }
      expect(
        curvePixels,
        greaterThan(100),
        reason:
            'The driving curve must still be painted inside the clipped card.',
      );
    } finally {
      image.dispose();
      picture.dispose();
    }
  });

  for (final language in ['zh', 'en']) {
    testWidgets(
      'landscape panels keep map left and chart above inputs ($language)',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        for (final size in [
          const Size(640, 360),
          const Size(844, 390),
          const Size(1024, 461),
        ]) {
          tester.view.physicalSize = size;
          await tester.pumpWidget(
            host(
              ReplayPage(key: ValueKey(size), session: recording()),
              language,
            ),
          );
          await tester.pumpAndSettle();
          final map = tester.getRect(
            find.byKey(const ValueKey('replay-map-panel')),
          );
          final chart = tester.getRect(
            find.byKey(const ValueKey('replay-chart-panel')),
          );
          final inputs = tester.getRect(
            find.byKey(const ValueKey('replay-input-panel')),
          );
          final wheel = tester.getRect(
            find.byKey(const ValueKey('replay-wheel')),
          );
          expect(wheel.width, equals(wheel.height));
          expect(wheel.width, greaterThanOrEqualTo(48));
          expect(inputs.contains(wheel.center), isTrue);
          expect(map.right, lessThan(chart.left));
          expect(map.width, greaterThan(chart.width * 1.4));
          expect(chart.bottom, lessThan(inputs.top));
          expect(chart.left, inputs.left);
          expect(map.top, chart.top);
          expect(map.bottom, inputs.bottom);
          expect(tester.takeException(), isNull);
        }
      },
    );
  }

  testWidgets(
    'replay requests immersive landscape and restores portrait on exit',
    (tester) async {
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          calls.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(host(ReplayPage(session: recording())));
      await tester.pumpAndSettle();
      expect(
        calls
            .where((c) => c.method == 'SystemChrome.setPreferredOrientations')
            .last
            .arguments,
        ['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight'],
      );
      expect(
        calls
            .where((c) => c.method == 'SystemChrome.setEnabledSystemUIMode')
            .last
            .arguments,
        'SystemUiMode.immersiveSticky',
      );
      await tester.pumpWidget(const SizedBox());
      expect(
        calls
            .where((c) => c.method == 'SystemChrome.setPreferredOrientations')
            .last
            .arguments,
        ['DeviceOrientation.portraitUp'],
      );
      expect(
        calls
            .where((c) => c.method == 'SystemChrome.setEnabledSystemUIMode')
            .last
            .arguments,
        'SystemUiMode.edgeToEdge',
      );
    },
  );

  testWidgets(
    'channel selection applies multiple series, cancels edits and allows empty selection',
    (tester) async {
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = recording();
      final before = jsonEncode(s.toJson());
      await tester.pumpWidget(host(ReplayPage(session: s)));
      await tester.pumpAndSettle();
      ReplayChartPainter painter() =>
          tester
                  .widget<CustomPaint>(
                    find.byKey(const ValueKey('replay-chart')),
                  )
                  .painter!
              as ReplayChartPainter;
      Future<void> edit(ReplayChannel channel) async {
        final finder = find.byKey(ValueKey('replay-channel-${channel.name}'));
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pump();
      }

      await tester.tap(find.byKey(const ValueKey('replay-select-channels')));
      await tester.pumpAndSettle();
      await edit(ReplayChannel.speed);
      await edit(ReplayChannel.brake);
      await tester.tap(find.text('应用'));
      await tester.pumpAndSettle();
      expect(painter().channels, {ReplayChannel.throttle, ReplayChannel.brake});
      await tester.tap(find.byKey(const ValueKey('replay-select-channels')));
      await tester.pumpAndSettle();
      await edit(ReplayChannel.speed);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(painter().channels, {ReplayChannel.throttle, ReplayChannel.brake});
      await tester.tap(find.byKey(const ValueKey('replay-select-channels')));
      await tester.pumpAndSettle();
      await edit(ReplayChannel.throttle);
      await edit(ReplayChannel.brake);
      await tester.tap(find.text('应用'));
      await tester.pumpAndSettle();
      expect(find.text('请选择曲线数据'), findsOneWidget);
      expect(jsonEncode(s.toJson()), before);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'chart touch seeks the same sample as map and pedals, including backwards',
    (tester) async {
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(host(ReplayPage(session: recording())));
      await tester.pumpAndSettle();
      final finder = find.byKey(const ValueKey('replay-chart'));
      final origin = tester.getTopLeft(finder);
      final rect = ReplayChartPainter.plotRect(tester.getSize(finder));
      await tester.tapAt(
        origin + Offset(rect.left + rect.width * .75, rect.center.dy),
      );
      await tester.pump();
      expect(
        (tester.widget<CustomPaint>(finder).painter! as ReplayChartPainter)
            .index,
        1,
      );
      expect(
        (tester
                    .widget<CustomPaint>(
                      find.byKey(const ValueKey('replay-track')),
                    )
                    .painter!
                as ReplayTrackPainter)
            .index,
        1,
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('replay-throttle'))).data,
        '20%',
      );
      await tester.tapAt(
        origin + Offset(rect.left + rect.width * .1, rect.center.dy),
      );
      await tester.pump();
      expect(
        (tester.widget<CustomPaint>(finder).painter! as ReplayChartPainter)
            .index,
        0,
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('replay-throttle'))).data,
        '0%',
      );
      expect(tester.takeException(), isNull);
    },
  );

  test('timeline uses race timing and holds all fields at the same sample', () {
    final s = DrivingSession('udp')
      ..add(frame(0))
      ..add(frame(1500, raceTime: 11, value: 2))
      ..add(frame(1900, raceTime: 11.5, value: 4));
    final replay = ReplayTimeline(s);
    expect(replay.times, [0, 1, 1.5]);
    expect(replay.indexAt(-1), 0);
    expect(replay.indexAt(.999), 0);
    final f = replay.frameAt(1)!;
    expect(
      [f.speed, f.rpm, f.steer, f.throttle, f.brake, f.x],
      [12, 1002, -.2, .2, .1, 200],
    );
    expect(replay.indexAt(100), 2);
  });

  test('free driving uses receive times, including normal lap changes', () {
    final s = DrivingSession('udp')
      ..add(frame(0, raceTime: 0))
      ..add(frame(150, raceTime: 0))
      ..add(frame(450, raceTime: 0));
    final replay = ReplayTimeline(s);
    expect(replay.times, orderedEquals([0, .15, closeTo(.45, .000001)]));
    expect(replay.breaks, isEmpty);
  });

  test('gaps and segment changes compress waits and break the track', () {
    final s = recording()
      ..samples.add(Sample(frame(12000, raceTime: 12.1, value: 6), 0))
      ..samples.add(Sample(frame(12100, raceTime: 5, value: 8), 1));
    final replay = ReplayTimeline(s);
    expect(replay.breaks, {3, 4});
    expect(replay.duration, closeTo(2.2, .0001));
    final track = ReplayTrack(replay);
    expect(track.breaks, {3, 4});
    expect(replay.distances[4], replay.distances[2]);
    expect(track.path.computeMetrics().length, 1);
  });

  test('empty, single and duplicate timestamp recordings remain usable', () {
    final s = DrivingSession('udp');
    expect(ReplayTimeline(s).frameAt(0), isNull);
    s.add(frame(0));
    expect(ReplayTimeline(s).duration, 0);
    s.add(frame(0, value: 1));
    final replay = ReplayTimeline(s);
    expect(replay.duration, .1);
    expect(replay.breaks, {1});
  });

  test(
    'old non-driving zero coordinates never create a false track to origin',
    () {
      final s = recording();
      s.samples.insert(1, Sample(TelemetryFrame(receivedAt: epoch), 0));
      final replay = ReplayTimeline(s);
      final track = ReplayTrack(replay);
      expect(track.points[1], isNull);
      expect(track.path.computeMetrics().length, 1);
      expect(track.bounds.left, greaterThan(500));
      expect(replay.samples.length, 4);
      expect(replay.samples[1].frame.driving, isFalse);
    },
  );

  test('snapshot excludes superseded data and cannot change saved samples', () {
    final s = recording()..samples[1].superseded = true;
    final saved = jsonEncode(s.toJson());
    final replay = ReplayTimeline(s);
    expect(replay.samples.length, 2);
    replay.samples.first.frame.tires[0] = 99;
    expect(jsonEncode(s.toJson()), saved);
    s.add(frame(3000, value: 6));
    s.rewindTo(frame(1000));
    expect(replay.samples.length, 2);
    expect(replay.frameAt(replay.duration)!.x, 400);
  });

  test('confirmed rewind and old JSON replay only the retained branch', () {
    final s = recording()..add(frame(3000, value: 9));
    s.add(frame(4000, raceTime: 11, value: 3), confirmedRewind: true);
    final restored = DrivingSession.fromJson(
      jsonDecode(jsonEncode(s.toJson())),
    );
    final replay = ReplayTimeline(restored);
    expect(replay.samples.map((s) => s.frame.x), [0, 300]);
    expect(replay.breaks, {1});
  });

  for (final language in ['zh', 'en']) {
    testWidgets('landscape replay seeks all channels together ($language)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(640, 360);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final s = recording();
      final saved = jsonEncode(s.toJson());
      await tester.pumpWidget(host(ReplayPage(session: s), language));
      await tester.pumpAndSettle();
      final slider = tester.widget<Slider>(
        find.byKey(const ValueKey('replay-progress')),
      );
      slider.onChanged!(1);
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('replay-throttle'))).data,
        '20%',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('replay-brake'))).data,
        '10%',
      );
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('replay-steer'))).data,
        '-20%',
      );
      final wheel = tester.widget<Transform>(
        find.byKey(const ValueKey('replay-wheel')),
      );
      final angle = math.atan2(
        wheel.transform.entry(1, 0),
        wheel.transform.entry(0, 0),
      );
      expect(angle, closeTo(-27 * math.pi / 180, 1e-6));
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('replay-speed'))).data,
        '43 km/h',
      );
      final painter =
          tester
                  .widget<CustomPaint>(
                    find.byKey(const ValueKey('replay-track')),
                  )
                  .painter!
              as ReplayTrackPainter;
      final curve =
          tester
                  .widget<CustomPaint>(
                    find.byKey(const ValueKey('replay-chart')),
                  )
                  .painter!
              as ReplayChartPainter;
      expect(painter.index, 1);
      expect(curve.index, 1);
      expect(curve.channels, {ReplayChannel.speed, ReplayChannel.throttle});
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('replay-chart-value-throttle')),
            )
            .data,
        '20 %',
      );
      expect(painter.track.points[1]!.dx, closeTo(592.1968, .0001));
      await tester.tap(
        find.byTooltip(language == 'zh' ? '采样详情' : 'Sample details'),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const ValueKey('replay-detail-gear')),
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('replay-detail-gear')))
            .data,
        '3',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('replay-detail-tires-front')),
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('replay-detail-tires-front')),
            )
            .data,
        '2.0 / 3.0',
      );
      expect(jsonEncode(s.toJson()), saved);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('play, pause, speed, completion, restart and dispose', (
    tester,
  ) async {
    await tester.pumpWidget(host(ReplayPage(session: recording())));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('replay-rate')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2×').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('replay-play')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 550));
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('replay-sample'))).data,
      '2 / 3',
    );
    await tester.tap(find.byKey(const ValueKey('replay-play')));
    await tester.pump();
    final paused = tester.widget<Slider>(find.byType(Slider)).value;
    await tester.pump(const Duration(seconds: 2));
    expect(tester.widget<Slider>(find.byType(Slider)).value, paused);
    await tester.tap(find.byKey(const ValueKey('replay-play')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<Slider>(find.byType(Slider)).value, 2);
    expect(find.byIcon(Icons.pause_rounded), findsNothing);
    await tester.tap(find.byKey(const ValueKey('replay-play')));
    await tester.pump();
    expect(tester.widget<Slider>(find.byType(Slider)).value, 0);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('backgrounding pauses playback and step controls seek exactly', (
    tester,
  ) async {
    await tester.pumpWidget(host(ReplayPage(session: recording())));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('下一采样'));
    await tester.pump();
    expect(tester.widget<Slider>(find.byType(Slider)).value, 1);
    await tester.tap(find.byTooltip('上一采样'));
    await tester.pump();
    expect(tester.widget<Slider>(find.byType(Slider)).value, 0);
    await tester.tap(find.byKey(const ValueKey('replay-play')));
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(seconds: 4));
    expect(find.byIcon(Icons.pause_rounded), findsNothing);
    expect(tester.widget<Slider>(find.byType(Slider)).value, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets(
    'saved session can be selected during live recording without ingesting replay',
    (tester) async {
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      app.recording = recording();
      final saved = recording()..samples.clear();
      saved.add(frame(0, value: 9));
      app.sessions.add(saved);
      await tester.pumpWidget(host(TelemetryPage(app: app)));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.byType(ListTile), 300);
      await tester.tap(find.byType(ListTile).last);
      await tester.pump();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('open-replay')),
        -300,
      );
      await tester.tap(find.byKey(const ValueKey('open-replay')));
      await tester.pumpAndSettle();
      expect(find.byType(ReplayPage), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('replay-speed'))).data,
        '68 km/h',
      );
      expect(app.recording!.samples.length, 3);
      expect(app.frame.speed, isNot(19));
      expect(app.sessions.single, same(saved));
    },
  );

  testWidgets('empty and single-sample replay handle disabled playback', (
    tester,
  ) async {
    final s = DrivingSession('demo');
    await tester.pumpWidget(host(ReplayPage(session: s)));
    await tester.pumpAndSettle();
    expect(find.text('暂无可回放采样'), findsOneWidget);
    s.add(frame(0));
    await tester.pumpWidget(
      host(ReplayPage(key: const ValueKey('single'), session: s)),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('replay-play')))
          .onPressed,
      isNull,
    );
    expect(find.text('轨迹位置未变化'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
