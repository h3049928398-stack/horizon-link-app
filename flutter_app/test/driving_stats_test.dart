import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/backup.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/core/racing.dart';
import 'package:horizon_link/core/road_graph.dart';
import 'package:horizon_link/core/telemetry.dart';

final _epoch = DateTime.utc(2026, 12, 4);

TelemetryFrame _frame(
  int ms, {
  int? timestamp,
  int car = 1006,
  bool driving = true,
  double speed = 10,
  double raceTime = 0,
  int position = 0,
}) => TelemetryFrame(
  receivedAt: _epoch.add(Duration(milliseconds: ms)),
  timestamp: timestamp ?? ms,
  carId: car,
  driving: driving,
  speed: speed,
  raceTime: raceTime,
  position: position,
);

class _Controller extends AppController {
  _Controller({super.persist = false, super.readData, super.writeData})
    : super(
        tick: false,
        loadRoadGraph: _emptyGraph,
        loadFh5RoadGraph: _emptyGraph,
      );

  static Future<RoadGraph> _emptyGraph() async => RoadGraph([], [], []);

  @override
  Future<void> connect() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'moving freestyle telemetry counts by game and car without recording',
    () {
      final app = _Controller()..settings.autoRecord = false;
      addTearDown(app.dispose);
      for (final (time, car) in [
        (0, 1006),
        (100, 1006),
        (200, 247),
        (450, 247),
      ]) {
        app.ingest(_frame(time, car: car));
      }
      expect(app.recording, isNull);
      expect(app.drivingTimes, {
        1006: const Duration(milliseconds: 100),
        247: const Duration(milliseconds: 250),
      });
      app.selectGame(HorizonGame.fh5);
      expect(app.drivingTimes, isEmpty);
      app.ingest(_frame(500));
      app.ingest(_frame(700));
      expect(app.drivingTimes, {1006: const Duration(milliseconds: 200)});
      app.selectGame(HorizonGame.fh6);
      expect(app.drivingTimes[1006], const Duration(milliseconds: 100));
    },
  );

  test('breaks on inactivity, suspension, gaps and rewind', () {
    final app = _Controller()..settings.autoRecord = false;
    addTearDown(app.dispose);
    app.ingest(_frame(0, speed: 0));
    app.ingest(_frame(100));
    app.ingest(_frame(200, driving: false));
    app.ingest(_frame(300));
    app.setLimiterForeground(false);
    app.ingest(_frame(400));
    app.setLimiterForeground(true);
    app.ingest(_frame(500));
    app.ingest(_frame(1700));
    app.ingest(_frame(1800, timestamp: 4000));
    app.ingest(_frame(1900, timestamp: 4000));
    app.ingest(_frame(2000, timestamp: 4100, car: 1215));
    expect(app.drivingTimes, isEmpty);
    app.ingest(_frame(2100, timestamp: 4200, raceTime: 10, position: 4));
    app.ingest(_frame(2200, timestamp: 4300, raceTime: 6, position: 4));
    app.ingest(_frame(2300, timestamp: 4400, raceTime: 6.1, position: 4));
    app.ingest(_frame(2400, timestamp: 4500, raceTime: 6.2, position: 4));
    expect(app.drivingTimes, {1006: const Duration(milliseconds: 100)});
  });

  test(
    'supports the unsigned game timestamp wrap with a fresh receive time',
    () {
      final app = _Controller();
      addTearDown(app.dispose);
      app.ingest(_frame(500, timestamp: 0xffffffec));
      app.ingest(_frame(535, timestamp: 15));
      expect(app.drivingTimes, {1006: const Duration(milliseconds: 35)});
    },
  );

  test('display revision advances for new vehicles and visible seconds', () {
    final app = _Controller();
    addTearDown(app.dispose);
    var revision = app.drivingStatsRevision;
    app.ingest(_frame(0));
    expect(app.drivingStatsRevision, revision);
    app.ingest(_frame(400));
    expect(app.drivingStatsRevision, ++revision);
    app.ingest(_frame(800));
    expect(app.drivingStatsRevision, revision);
    app.ingest(_frame(900, car: 247));
    app.ingest(_frame(1000, car: 247));
    expect(app.drivingStatsRevision, ++revision);
    app.ingest(_frame(1200, car: 247));
    expect(app.drivingStatsRevision, ++revision);
  });

  test(
    'legacy backup estimates only adjacent retained UDP frames once',
    () async {
      var disk = jsonEncode({
        'version': 2,
        'settings': {},
        'sessions': [
          DrivingSession('udp', id: 'local')
            ..samples.addAll([
              Sample(_frame(0), 0),
              Sample(_frame(100), 0),
              Sample(_frame(200), 0, superseded: true),
              Sample(_frame(300), 0),
              Sample(_frame(400), 1),
              Sample(_frame(500), 1),
              Sample(_frame(600, speed: 0), 1),
            ]),
          DrivingSession('demo', id: 'demo')
            ..add(_frame(700))
            ..add(_frame(900)),
        ].map((s) => s.toJson()).toList(),
      });
      _Controller open() => _Controller(
        persist: true,
        readData: () async => disk,
        writeData: (text) async => disk = text,
      );
      final first = open();
      addTearDown(first.dispose);
      await first.initialize();
      expect(first.drivingTimes[1006], const Duration(milliseconds: 200));
      expect(first.settings.drivingGrid, isTrue);
      first.updateSettings((settings) => settings.drivingGrid = false);
      await first.flushSaved();
      final reopened = open();
      addTearDown(reopened.dispose);
      await reopened.initialize();
      await reopened.restoreBackup(disk);
      expect(reopened.drivingTimes[1006], const Duration(milliseconds: 200));
      expect(reopened.settings.drivingGrid, isFalse);
      await reopened.deleteSession('local');
      expect(parseUserBackup(disk)['drivingStats'], {
        'fh6': {'1006': 200},
      });
    },
  );

  test(
    'rejects malformed stats without replacing live settings or data',
    () async {
      final app = _Controller()..ready = true;
      addTearDown(app.dispose);
      app.ingest(_frame(100));
      app.ingest(_frame(200));
      final saved = app.exportBackup();
      for (final invalid in [
        null,
        [],
        {'fh7': {}},
        {
          'fh6': {'0': 200},
        },
        {
          'fh6': {'1006': -1},
        },
        {
          'fh6': {'1006': 0.5},
        },
      ]) {
        final changed = jsonDecode(saved) as Map<String, dynamic>;
        changed['drivingStats'] = invalid;
        await expectLater(
          app.restoreBackup(jsonEncode(changed)),
          throwsFormatException,
        );
        expect(app.exportBackup(), saved);
      }
    },
  );

  testWidgets('driving time checkpoints without recording when packets stop', (
    tester,
  ) async {
    final writes = <String>[];
    final app = _Controller(
      persist: true,
      writeData: (text) async => writes.add(text),
    )..ready = true;
    addTearDown(app.dispose);
    for (var ms = 0; ms <= 4000; ms += 100) {
      app.ingest(_frame(ms));
    }
    await tester.pump(const Duration(seconds: 5));
    expect(writes, isEmpty);
    await tester.pump(const Duration(milliseconds: 300));
    expect(writes, hasLength(1));
    expect(parseUserBackup(writes.single)['drivingStats'], {
      'fh6': {'1006': 4000},
    });
  });
}
