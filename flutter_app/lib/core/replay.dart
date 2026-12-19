import 'dart:math' as math;

import 'horizon_game.dart';
import 'racing.dart';
import 'telemetry.dart';

/// A detached, read-only view of the retained recording. Playback never ingests
/// frames into the live controller or interpolates driving inputs.
class ReplayTimeline {
  final HorizonGame game;
  final List<Sample> samples;
  final List<double> times = [0];
  final Set<int> breaks = {};

  final List<double> distances = [0];
  late final List<(int, int)> laps = _split();
  List<(int, int)> _split() {
    final result = <(int, int)>[];
    for (var start = 0; start < samples.length;) {
      final lap = samples[start].frame.lap;
      var end = start + 1;
      while (end < samples.length && samples[end].frame.lap == lap) {
        end++;
      }
      if (lap >= 0 && lap < 65535 && end - start >= 2) result.add((start, end));
      start = end;
    }
    return result.length < 2 ? [] : result;
  }

  ReplayTimeline slice(int lap) {
    final (start, end) = laps[lap];
    return ReplayTimeline._(
      game,
      List.unmodifiable(samples.sublist(start, end)),
    );
  }

  ReplayTimeline(DrivingSession session)
    : this._(
        session.game,
        List.unmodifiable(
          session.effective.map((s) => Sample.fromJson(s.toJson())),
        ),
      );
  ReplayTimeline._(this.game, this.samples) {
    for (var i = 1; i < samples.length; i++) {
      final previous = samples[i - 1], next = samples[i];
      final wall =
          next.frame.receivedAt
              .difference(previous.frame.receivedAt)
              .inMicroseconds /
          1000000;
      final race = next.frame.raceTime - previous.frame.raceTime;
      final hasRaceClock =
          previous.frame.raceTime > 0 && next.frame.raceTime > 0;
      final delta = hasRaceClock && race > 0 ? race : wall;
      final discontinuity =
          previous.segment != next.segment ||
          wall > 2 ||
          wall < 0 ||
          (hasRaceClock && race < -.01) ||
          !delta.isFinite ||
          delta <= 0 ||
          delta > 2;
      if (discontinuity) breaks.add(i);
      final a = previous.frame, b = next.frame;
      final dx = b.x - a.x, dz = b.z - a.z;
      final step = math.sqrt(dx * dx + dz * dz);
      distances.add(
        distances.last +
            (!discontinuity && a.driving && b.driving && step.isFinite
                ? step
                : 0),
      );
      times.add(times.last + (discontinuity ? .1 : delta));
    }
  }

  double get duration => samples.isEmpty ? 0 : times.last;
  double extent(bool distance) => distance ? distances.last : duration;
  int indexAt(double seconds, {bool distance = false}) {
    final axis = distance ? distances : times;
    if (seconds <= 0 && samples.isNotEmpty) return 0;
    if (samples.isEmpty) return -1;
    var low = 0, high = samples.length;
    while (low < high) {
      final mid = (low + high) ~/ 2;
      if (axis[mid] <= seconds) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return (low - 1).clamp(0, samples.length - 1);
  }

  // Only the map and its camera interpolate. Telemetry keeps the sampled values.
  double fraction(int index, double position, {bool distance = false}) {
    if (index < 0 || index + 1 >= samples.length || breaks.contains(index + 1)) {
      return 0;
    }
    final axis = distance ? distances : times;
    final span = axis[index + 1] - axis[index];
    if (span <= 0) return 0;
    return ((position - axis[index]) / span).clamp(0.0, 1.0);
  }

  double distanceAt(double seconds) {
    final index = indexAt(seconds);
    if (index < 0) return 0;
    final t = fraction(index, seconds);
    return t == 0
        ? distances[index]
        : distances[index] + (distances[index + 1] - distances[index]) * t;
  }

  TelemetryFrame? frameAt(double seconds) {
    final index = indexAt(seconds);
    return index < 0 ? null : samples[index].frame;
  }
}
