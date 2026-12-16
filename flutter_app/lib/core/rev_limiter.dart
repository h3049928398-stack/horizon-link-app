import 'horizon_game.dart';
import 'shift_lights.dart';
import 'telemetry.dart';

/// Adapted from 23sigma/forza-wheel-leds (MIT), with interruption and
/// same-gear guards. See assets/licenses/forza-wheel-leds-MIT.txt.
class LimiterCalibration {
  final double rpm, nominalMaxRpm;
  const LimiterCalibration(this.rpm, this.nominalMaxRpm);
  Map<String, dynamic> toJson() => {'rpm': rpm, 'nominalMaxRpm': nominalMaxRpm};
}

Map<String, LimiterCalibration> readLimiterCalibrations(Object? value) {
  if (value == null) return {};
  if (value is! Map || value.length > 2048) {
    throw const FormatException('Invalid limiter calibrations');
  }
  final result = <String, LimiterCalibration>{};
  final vehicleKey = RegExp(
    r'^(?:fh5:)?([1-9][0-9]{0,9}):(0|[1-9][0-9]{0,4})$',
  );
  for (final entry in value.entries) {
    final key = entry.key;
    final v = entry.value;
    final match = key is String ? vehicleKey.firstMatch(key) : null;
    if (match == null ||
        int.parse(match[1]!) > 2147483647 ||
        v is! Map ||
        v.length != 2 ||
        !v.containsKey('rpm') ||
        !v.containsKey('nominalMaxRpm')) {
      throw const FormatException('Invalid limiter calibration');
    }
    final rpm = v['rpm'], nominal = v['nominalMaxRpm'];
    if (rpm is! num ||
        nominal is! num ||
        !validRpm(rpm) ||
        !validRpm(nominal)) {
      throw const FormatException('Invalid limiter RPM');
    }
    result[key] = LimiterCalibration(rpm.toDouble(), nominal.toDouble());
  }
  return result;
}

bool validRpm(num value) => value.isFinite && value > 0 && value <= 60000;
String? limiterVehicleKey(
  TelemetryFrame f, {
  HorizonGame game = HorizonGame.fh6,
}) => f.carId > 0 && f.carId <= 2147483647 && f.pi >= 0 && f.pi <= 99999
    ? '${game == HorizonGame.fh5 ? 'fh5:' : ''}${f.carId}:${f.pi}'
    : null;

class LimiterSnapshot {
  final bool available;
  final String? vehicleKey;
  final int bounces;
  final double? limiterRpm, shiftTargetRpm;
  const LimiterSnapshot({
    this.available = false,
    this.vehicleKey,
    this.bounces = 0,
    this.limiterRpm,
    this.shiftTargetRpm,
  });
}

class RevLimiterLearner {
  static const _dropRpm = 40;
  static double _target(double rpm, int gear) => rpm - (gear <= 3 ? 750 : 500);

  String? _key;
  TelemetryFrame? _previous;
  double _peak = 0;
  double _cyclePeak = 0;
  double _firstPeak = 0;
  int _bounces = 0;
  double? _trough;

  void interrupt() {
    _previous = null;
    _peak = 0;
    _cyclePeak = 0;
    _firstPeak = 0;
    _bounces = 0;
    _trough = null;
  }

  /// Returns whether the persistent calibration map changed.
  bool update(
    TelemetryFrame f,
    Map<String, LimiterCalibration> saved, {
    bool interrupted = false,
    HorizonGame game = HorizonGame.fh6,
  }) {
    final key = limiterVehicleKey(f, game: game);
    if (key != _key) {
      interrupt();
      _key = key;
    }
    if (key == null || !validRpm(f.maxRpm)) {
      interrupt();
      return false;
    }
    var changed = false;
    final calibration = saved[key];
    if (calibration != null &&
        (calibration.nominalMaxRpm - f.maxRpm).abs() > 250) {
      saved.remove(key);
      interrupt();
      changed = true;
    }
    final previous = _previous;
    if (interrupted ||
        !f.driving ||
        !validRpm(f.rpm) ||
        !f.throttle.isFinite ||
        f.throttle < 0 ||
        f.throttle > 1 ||
        f.gear < 1 ||
        f.gear > 10) {
      interrupt();
      return changed;
    }
    if (previous != null &&
        (!freshTimestamp(previous.timestamp, f.timestamp) ||
            f.receivedAt.isBefore(previous.receivedAt))) {
      interrupt();
      return changed;
    }
    if (previous != null &&
        (previous.gear != f.gear ||
            f.receivedAt.difference(previous.receivedAt).inMilliseconds >
                1000)) {
      interrupt();
      // Start fresh in the new gear; never compare across the transition.
    }
    // Even partial throttle can disprove a low estimate. Compare against
    // the learned peak, not the earlier, gear-dependent shift target.
    if (calibration != null && !changed) {
      if (f.rpm * 100 > calibration.rpm * 115) {
        saved.remove(key);
        interrupt();
        changed = true;
      } else if (f.rpm >=
          _target(calibration.rpm, f.gear) - ShiftLights.leadRpm) {
        // Only probe for a lower limiter while the old lights stay dark.
        interrupt();
        return false;
      }
    }
    if (f.throttle < 250 / 255) {
      interrupt();
      return changed;
    }
    // Anchor tolerance to the first bounce so a steady climb cannot ratchet
    // the accepted range upward by a few RPM on every packet.
    if (_bounces > 0 && f.rpm > _firstPeak + _dropRpm) {
      _bounces = 0;
      _trough = null;
    }
    if (f.rpm > _peak) _peak = f.rpm;
    final trough = _trough;
    if (trough != null) {
      if (f.rpm < trough) {
        _trough = f.rpm;
      } else if (f.rpm - trough > _dropRpm && f.rpm >= _peak * .98) {
        _trough = null;
        _cyclePeak = f.rpm;
      }
    } else if (f.rpm > _cyclePeak) {
      _cyclePeak = f.rpm;
    } else if (_cyclePeak - f.rpm > _dropRpm) {
      // A cut may span several packets. Count once until RPM recovers.
      if (_bounces == 0) _firstPeak = _cyclePeak;
      if (calibration != null &&
          !changed &&
          (_cyclePeak - _firstPeak).abs() > _dropRpm) {
        interrupt();
        return false;
      }
      _bounces++;
      _trough = f.rpm;
      if (_bounces >= 3) {
        // Bound the cache without evicting other cars implicitly.
        if (_target(_peak, f.gear) > 0 &&
            (saved.length < 2048 || saved.containsKey(key))) {
          saved[key] = LimiterCalibration(_peak, f.maxRpm);
          interrupt();
          return true;
        }
      }
    }
    _previous = f;
    return changed;
  }

  LimiterSnapshot snapshot(
    TelemetryFrame f,
    Map<String, LimiterCalibration> saved, {
    required bool available,
    HorizonGame game = HorizonGame.fh6,
  }) {
    final key = limiterVehicleKey(f, game: game);
    final candidate = saved[key];
    final calibration =
        candidate != null &&
            validRpm(f.maxRpm) &&
            (candidate.nominalMaxRpm - f.maxRpm).abs() <= 250
        ? candidate
        : null;
    final active = available && key != null && validRpm(f.maxRpm);
    final target = active && calibration != null && f.gear >= 1 && f.gear <= 10
        ? _target(calibration.rpm, f.gear)
        : null;
    return LimiterSnapshot(
      available: active,
      vehicleKey: key,
      bounces: key == _key ? _bounces : 0,
      limiterRpm: calibration?.rpm,
      shiftTargetRpm: target != null && target > 0 ? target : null,
    );
  }
}
