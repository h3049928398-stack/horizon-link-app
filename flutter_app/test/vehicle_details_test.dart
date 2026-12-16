import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/backup.dart';
import 'package:horizon_link/core/driving_stats.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/core/racing.dart';
import 'package:horizon_link/core/telemetry.dart';

final epoch = DateTime.utc(2026, 12, 5);
TelemetryFrame frame(
  int ms, {
  int car = 1034,
  int pi = 700,
  double speed = 10,
  int carClass = 3,
  int drivetrainType = 2,
  int numCylinders = 4,
}) => TelemetryFrame(
  timestamp: ms,
  receivedAt: epoch.add(Duration(milliseconds: ms)),
  driving: true,
  carId: car,
  pi: pi,
  speed: speed,
  carClass: carClass,
  drivetrainType: drivetrainType,
  numCylinders: numCylinders,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'both game datagrams expose configuration and old JSON stays unknown',
    () {
      for (final game in HorizonGame.values) {
        final bytes = ByteData(324)
          ..setInt32(0, 1, Endian.little)
          ..setInt32(212, 1034, Endian.little)
          ..setInt32(216, 3, Endian.little)
          ..setInt32(220, 700, Endian.little)
          ..setInt32(224, 2, Endian.little)
          ..setInt32(228, 4, Endian.little);
        final actual = decodePacket(bytes.buffer.asUint8List(), game: game);
        expect(actual.carClass, 3);
        expect(actual.drivetrainType, 2);
        expect(actual.numCylinders, 4);
        final restored = TelemetryFrame.fromJson(actual.toJson());
        expect(restored.numCylinders, 4);
        final legacy = TelemetryFrame.fromJson({'pi': 700});
        expect(legacy.carClass, isNull);
        expect(legacy.drivetrainType, isNull);
        expect(legacy.numCylinders, isNull);
      }
    },
  );

  test(
    'longest is a single uninterrupted run, separate from total and game',
    () {
      final stats = DrivingStatistics();
      void add(int ms, {double speed = 10, int car = 1034}) =>
          stats.record(HorizonGame.fh6, frame(ms, speed: speed, car: car));
      add(0);
      add(400);
      add(800);
      add(900, speed: 0);
      add(1000);
      add(1600);
      expect(
        stats.timesFor(HorizonGame.fh6)[1034],
        const Duration(milliseconds: 1400),
      );
      expect(
        stats.detailsFor(HorizonGame.fh6, 1034)?.longest,
        const Duration(milliseconds: 800),
      );
      add(3000);
      add(3400); // >1s gap starts a new run
      expect(
        stats.detailsFor(HorizonGame.fh6, 1034)?.longest,
        const Duration(milliseconds: 800),
      );
      stats.record(HorizonGame.fh5, frame(3500));
      stats.record(HorizonGame.fh5, frame(4000));
      expect(
        stats.detailsFor(HorizonGame.fh5, 1034)?.longest,
        const Duration(milliseconds: 500),
      );
      add(4100);
      add(4500);
      expect(
        stats.detailsFor(HorizonGame.fh6, 1034)?.longest,
        const Duration(milliseconds: 800),
      );
    },
  );

  test('newest configuration replaces prior tune and persists without continuing run', () {
    final stats = DrivingStatistics();
    stats.record(HorizonGame.fh6, frame(0));
    stats.record(HorizonGame.fh6, frame(700));
    stats.record(
      HorizonGame.fh6,
      frame(900, pi: 800, carClass: 4, drivetrainType: 1, numCylinders: 6),
    );
    final details = stats.detailsFor(HorizonGame.fh6, 1034)!;
    expect(details.configuration?.pi, 800);
    expect(details.configuration?.drivetrainType, 1);
    final restored = DrivingStatistics.fromJson(
      stats.toJson(),
      details: stats.detailsToJson(),
    );
    expect(
      restored.detailsFor(HorizonGame.fh6, 1034)?.longest,
      const Duration(milliseconds: 900),
    );
    restored.record(HorizonGame.fh6, frame(950));
    restored.record(HorizonGame.fh6, frame(1000));
    expect(
      restored.detailsFor(HorizonGame.fh6, 1034)?.longest,
      const Duration(milliseconds: 900),
    );
  });

  test('legacy totals cannot be assumed to be a longest run', () {
    final stats = DrivingStatistics.fromJson({
      'fh6': {'1034': 8700000},
    });
    expect(stats.detailsFor(HorizonGame.fh6, 1034), isNull);
  });

  test(
    'changing cars and foreground interruptions never join continuous runs',
    () {
      final stats = DrivingStatistics();
      void add(int ms, int car) =>
          stats.record(HorizonGame.fh6, frame(ms, car: car));
      add(0, 1034);
      add(500, 1034);
      add(600, 363);
      add(900, 363);
      add(1000, 1034);
      add(1400, 1034);
      stats.interrupt();
      add(1500, 1034);
      add(1800, 1034);
      expect(
        stats.detailsFor(HorizonGame.fh6, 1034)?.longest,
        const Duration(milliseconds: 500),
      );
      expect(
        stats.timesFor(HorizonGame.fh6)[1034],
        const Duration(milliseconds: 1200),
      );
      expect(
        stats.detailsFor(HorizonGame.fh6, 363)?.longest,
        const Duration(milliseconds: 300),
      );
    },
  );

  test('rewind ends the run and unsigned timestamp wrap stays continuous', () {
    final stats = DrivingStatistics();
    TelemetryFrame sample(int ms, int stamp, double raceTime) => TelemetryFrame(
      receivedAt: epoch.add(Duration(milliseconds: ms)),
      timestamp: stamp,
      speed: 10,
      driving: true,
      carId: 1034,
      raceTime: raceTime,
    );
    stats.record(HorizonGame.fh6, sample(0, 0xffffffec, 10));
    stats.record(HorizonGame.fh6, sample(35, 15, 10.035));
    expect(
      stats.detailsFor(HorizonGame.fh6, 1034)?.longest,
      const Duration(milliseconds: 35),
    );
    stats.record(HorizonGame.fh6, sample(135, 115, 5));
    stats.record(HorizonGame.fh6, sample(235, 215, 5.1));
    stats.record(HorizonGame.fh6, sample(255, 235, 5.12));
    expect(
      stats.detailsFor(HorizonGame.fh6, 1034)?.longest,
      const Duration(milliseconds: 35),
    );
  });

  test('historical backfill uses retained segments without changing existing totals', () {
    final stats = DrivingStatistics.fromJson({
      'fh6': {'1034': 999999},
    });
    final recording = DrivingSession('udp')
      ..samples.addAll([
        Sample(frame(0), 0),
        Sample(frame(500), 0),
        Sample(frame(700), 0, superseded: true),
        Sample(frame(800), 0),
        Sample(frame(900), 1),
        Sample(frame(1200), 1),
      ]);
    stats.backfillDetails([recording]);
    expect(
      stats.timesFor(HorizonGame.fh6)[1034],
      const Duration(milliseconds: 999999),
    );
    expect(
      stats.detailsFor(HorizonGame.fh6, 1034)?.longest,
      const Duration(milliseconds: 500),
    );
    expect(
      stats.detailsFor(HorizonGame.fh6, 1034)?.configuration?.numCylinders,
      4,
    );
  });

  test('newest-first legacy recordings keep the newest observed tune', () {
    DrivingSession recording(String id, int start, int pi) =>
        DrivingSession('udp', id: id)
          ..samples.addAll([
            Sample(frame(start, pi: pi), 0),
            Sample(frame(start + 500, pi: pi), 0),
          ]);
    final sessions = [
      recording('newer', 2000, 800),
      recording('older', 0, 700),
    ];
    final stats = DrivingStatistics.fromRecordings(sessions);
    expect(stats.detailsFor(HorizonGame.fh6, 1034)?.configuration?.pi, 800);
    final existing = DrivingStatistics.fromJson({
      'fh6': {'1034': 900000},
    });
    existing.backfillDetails(sessions);
    expect(existing.detailsFor(HorizonGame.fh6, 1034)?.configuration?.pi, 800);
  });

  test(
    'invalid live configuration is unknown and zero cylinders is retained',
    () {
      final stats = DrivingStatistics();
      stats.record(HorizonGame.fh6, frame(0));
      stats.record(
        HorizonGame.fh6,
        frame(500, carClass: -1, pi: -1, drivetrainType: 99, numCylinders: 99),
      );
      expect(stats.detailsFor(HorizonGame.fh6, 1034)?.configuration, isNull);
      stats.record(HorizonGame.fh6, frame(600, numCylinders: 0));
      expect(
        stats.detailsFor(HorizonGame.fh6, 1034)?.configuration?.numCylinders,
        0,
      );
      final json = stats.detailsToJson();
      expect(
        DrivingStatistics.fromJson(
          stats.toJson(),
          details: json,
        ).detailsFor(HorizonGame.fh6, 1034)?.configuration?.numCylinders,
        0,
      );
    },
  );

  test('paused or stopped packets with a frozen timestamp break the run', () {
    for (final paused in [true, false]) {
      final app = AppController(persist: false, tick: false);
      app.ingest(frame(0));
      app.ingest(frame(400));
      app.ingest(
        TelemetryFrame(
          timestamp: 400,
          receivedAt: epoch.add(const Duration(milliseconds: 500)),
          carId: 1034,
          driving: !paused,
          speed: paused ? 10 : 0,
        ),
      );
      app.ingest(frame(600));
      expect(
        app.drivingDetailsFor(HorizonGame.fh6, 1034)?.longest,
        const Duration(milliseconds: 400),
      );
      app.dispose();
    }
  });

  test(
    'backup roundtrip retains details and rejects invalid detail atomically',
    () async {
      final app = AppController(persist: false, tick: false)..ready = true;
      addTearDown(app.dispose);
      app.ingest(frame(0));
      app.ingest(frame(500));
      final saved = app.exportBackup();
      final document = jsonDecode(saved) as Map<String, dynamic>;
      expect(document['drivingDetails'], isNotEmpty);
      await app.restoreBackup(saved);
      expect(
        app.drivingDetailsFor(HorizonGame.fh6, 1034)?.longest,
        const Duration(milliseconds: 500),
      );
      for (final bad in [
        null,
        [],
        {
          'fh6': {
            '1034': {'longestMs': 900},
          },
        },
        {
          'fh6': {
            '1034': {
              'configuration': {
                'pi': -1,
                'observedAt': epoch.toIso8601String(),
              },
            },
          },
        },
      ]) {
        document['drivingDetails'] = bad;
        expect(
          () => parseUserBackup(jsonEncode(document)),
          throwsFormatException,
        );
        await expectLater(
          app.restoreBackup(jsonEncode(document)),
          throwsFormatException,
        );
        expect(app.exportBackup(), saved);
      }
    },
  );
}
