import 'dart:collection';

import 'horizon_game.dart';
import 'racing.dart';
import 'telemetry.dart';
import 'vehicle_details.dart';

enum DrivingUpdate { ignored, counted, visible }

/// Local driving time by game and CarOrdinal, independent of race recording.
class DrivingStatistics {
  static const _maxCars = 8192;
  // Keep Duration's microsecond representation safe on Dart Web as well.
  static const _maxMilliseconds = 9007199254740;
  static const _maxInterval = Duration(seconds: 1);
  static const _minimumSpeed = .5;

  final _times = <HorizonGame, Map<int, Duration>>{
    for (final game in HorizonGame.values) game: {},
  };
  final _combinedMilliseconds = <HorizonGame, int>{};
  final _details = <HorizonGame, Map<int, DrivingCarDetails>>{
    for (final game in HorizonGame.values) game: {},
  };
  int _streakMilliseconds = 0;
  late final _views = _times.map(
    (game, times) => MapEntry(game, UnmodifiableMapView(times)),
  );
  TelemetryFrame? _previous;
  HorizonGame? _previousGame;

  Map<int, Duration> timesFor(HorizonGame game) => _views[game]!;
  DrivingCarDetails? detailsFor(HorizonGame game, int car) =>
      _details[game]![car];

  static bool _validCar(int car) => car > 0 && car <= 0x7fffffff && car != 1215;

  void interrupt() {
    _previous = null;
    _previousGame = null;
    _streakMilliseconds = 0;
  }

  DrivingUpdate record(
    HorizonGame game,
    TelemetryFrame next, {
    bool historical = false,
  }) {
    if (!next.driving ||
        !_validCar(next.carId) ||
        !next.speed.isFinite ||
        next.speed < _minimumSpeed) {
      interrupt();
      return DrivingUpdate.ignored;
    }
    final previous = _previousGame == game ? _previous : null;
    if (previous != null &&
        previous.carId == next.carId &&
        _wentBack(previous, next)) {
      interrupt();
      return DrivingUpdate.ignored;
    }
    _previous = next;
    _previousGame = game;
    if (previous == null || previous.carId != next.carId) {
      _streakMilliseconds = 0;
      return DrivingUpdate.ignored;
    }
    final received = next.receivedAt.difference(previous.receivedAt);
    final milliseconds = (next.timestamp - previous.timestamp) & 0xffffffff;
    if (received <= Duration.zero ||
        received > _maxInterval ||
        milliseconds == 0 ||
        milliseconds > _maxInterval.inMilliseconds) {
      _streakMilliseconds = 0;
      return DrivingUpdate.ignored;
    }
    final times = _times[game]!;
    final old = times[next.carId] ?? Duration.zero;
    if (old == Duration.zero && times.length >= _maxCars) {
      return DrivingUpdate.ignored;
    }
    final oldTotal = _combinedMilliseconds[game] ?? 0;
    final added = milliseconds.clamp(0, _maxMilliseconds - oldTotal);
    if (added == 0) return DrivingUpdate.ignored;
    final updated = old + Duration(milliseconds: added);
    times[next.carId] = updated;
    _streakMilliseconds += added;
    final oldDetails = _details[game]![next.carId];
    var configuration =
        VehicleConfiguration.fromFrame(next) ?? oldDetails?.configuration;
    // Saved sessions are newest-first; their array order is not observation order.
    if (historical &&
        configuration != null &&
        oldDetails?.configuration != null &&
        configuration.observedAt.isBefore(
          oldDetails!.configuration!.observedAt,
        )) {
      configuration = oldDetails.configuration;
    }
    final configurationChanged =
        configuration != null &&
        !configuration.sameValues(oldDetails?.configuration);
    final longest = Duration(milliseconds: _streakMilliseconds);
    _details[game]![next.carId] = DrivingCarDetails(
      longest: oldDetails?.longest == null || longest > oldDetails!.longest!
          ? longest
          : oldDetails.longest,
      configuration: configuration,
    );
    final newTotal = oldTotal + added;
    _combinedMilliseconds[game] = newTotal;
    if (configurationChanged ||
        old == Duration.zero ||
        updated.inSeconds != old.inSeconds ||
        oldTotal ~/ 1000 != newTotal ~/ 1000) {
      return DrivingUpdate.visible;
    }
    return DrivingUpdate.counted;
  }

  static bool _wentBack(TelemetryFrame previous, TelemetryFrame next) {
    if (previous.raceTime > 0 && next.raceTime > 0) {
      return next.raceTime < previous.raceTime - .01;
    }
    return previous.position > 0 &&
        next.position > 0 &&
        previous.currentLap > 0 &&
        next.currentLap > 0 &&
        (next.lap < previous.lap ||
            (next.lap == previous.lap &&
                next.currentLap < previous.currentLap - .01));
  }

  Map<String, Map<String, int>> toJson() => {
    for (final entry in _times.entries)
      if (entry.value.isNotEmpty)
        entry.key.name: entry.value.map(
          (car, duration) => MapEntry('$car', duration.inMilliseconds),
        ),
  };

  Map<String, Map<String, Object>> detailsToJson() => {
    for (final game in HorizonGame.values)
      if (_details[game]!.isNotEmpty)
        game.name: {
          for (final entry in _details[game]!.entries)
            '${entry.key}': entry.value.toJson(),
        },
  };

  factory DrivingStatistics.fromJson(Object? value, {Object? details}) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('Invalid driving statistics');
    }
    final result = DrivingStatistics();
    for (final entry in value.entries) {
      if (!const ['fh5', 'fh6'].contains(entry.key) ||
          entry.value is! Map<String, dynamic>) {
        throw const FormatException('Invalid driving statistics game');
      }
      final cars = entry.value as Map<String, dynamic>;
      if (cars.length > _maxCars) {
        throw const FormatException('Too many cars in driving statistics');
      }
      final game = HorizonGame.values.byName(entry.key);
      final times = result._times[game]!;
      var total = 0;
      for (final record in cars.entries) {
        final car = int.tryParse(record.key);
        final ms = record.value;
        if (car == null ||
            !_validCar(car) ||
            '$car' != record.key ||
            ms is! int ||
            ms <= 0 ||
            ms > _maxMilliseconds - total) {
          throw const FormatException('Invalid driving statistics entry');
        }
        times[car] = Duration(milliseconds: ms);
        total += ms;
      }
      result._combinedMilliseconds[game] = total;
    }
    if (details != null) result._readDetails(details);
    return result;
  }

  void _readDetails(Object details) {
    if (details is! Map<String, dynamic>) {
      throw const FormatException('Invalid driving details');
    }
    for (final entry in details.entries) {
      if (!const ['fh5', 'fh6'].contains(entry.key) ||
          entry.value is! Map<String, dynamic>) {
        throw const FormatException('Invalid driving details game');
      }
      final game = HorizonGame.values.byName(entry.key);
      final cars = entry.value as Map<String, dynamic>;
      if (cars.length > _maxCars) {
        throw const FormatException('Too many vehicle details');
      }
      for (final car in cars.entries) {
        final ordinal = int.tryParse(car.key);
        final total = _times[game]![ordinal];
        if (ordinal == null || '$ordinal' != car.key || total == null) {
          throw const FormatException('Vehicle detail without driving time');
        }
        _details[game]![ordinal] = DrivingCarDetails.fromJson(car.value, total);
      }
    }
  }

  /// Only retained evidence can backfill details, never the accumulated total.
  void backfillDetails(Iterable<DrivingSession> sessions) {
    final evidence = DrivingStatistics.fromRecordings(sessions);
    for (final game in HorizonGame.values) {
      for (final entry in evidence._details[game]!.entries) {
        final total = _times[game]![entry.key];
        if (total == null) continue;
        final detail = entry.value;
        final longest = detail.longest;
        if (longest != null && longest > total) continue;
        _details[game]![entry.key] = detail;
      }
    }
  }

  factory DrivingStatistics.fromRecordings(Iterable<DrivingSession> sessions) {
    final result = DrivingStatistics();
    for (final session in sessions) {
      if (session.source != 'udp') continue;
      int? previousSegment;
      for (final sample in session.samples) {
        if (sample.superseded || sample.segment != previousSegment) {
          result.interrupt();
        }
        if (!sample.superseded) {
          result.record(session.game, sample.frame, historical: true);
        }
        previousSegment = sample.segment;
      }
    }
    result.interrupt();
    return result;
  }

  DrivingStatistics();
}
