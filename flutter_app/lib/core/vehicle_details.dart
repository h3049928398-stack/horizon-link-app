import 'horizon_game.dart';
import 'telemetry.dart';

/// An observed tune, never a catalogue's assumed stock configuration.
class VehicleConfiguration {
  const VehicleConfiguration({
    required this.observedAt,
    this.carClass,
    this.pi,
    this.drivetrainType,
    this.numCylinders,
  });

  final DateTime observedAt;
  final int? carClass, pi, drivetrainType, numCylinders;

  static int? _range(int? value, int min, int max) =>
      value != null && value >= min && value <= max ? value : null;

  static VehicleConfiguration? fromFrame(TelemetryFrame frame) {
    final value = VehicleConfiguration(
      observedAt: frame.receivedAt,
      carClass: _range(frame.carClass, 0, 7),
      pi: _range(frame.pi, 100, 999),
      drivetrainType: _range(frame.drivetrainType, 0, 2),
      numCylinders: _range(frame.numCylinders, 0, 32),
    );
    return value.carClass == null &&
            value.pi == null &&
            value.drivetrainType == null &&
            value.numCylinders == null
        ? null
        : value;
  }

  bool sameValues(VehicleConfiguration? other) =>
      other != null &&
      carClass == other.carClass &&
      pi == other.pi &&
      drivetrainType == other.drivetrainType &&
      numCylinders == other.numCylinders;

  static List<String> classLabels(HorizonGame game) => game == HorizonGame.fh5
      ? const ['D', 'C', 'B', 'A', 'S1', 'S2', 'X']
      : const ['D', 'C', 'B', 'A', 'S1', 'S2', 'R', 'X'];

  String? classLabel(HorizonGame game) {
    final index = carClass;
    if (index == null) return null;
    final classes = classLabels(game);
    return index < classes.length ? classes[index] : null;
  }

  Map<String, Object> toJson() => {
    'observedAt': observedAt.toIso8601String(),
    'carClass': ?carClass,
    'pi': ?pi,
    'drivetrainType': ?drivetrainType,
    'numCylinders': ?numCylinders,
  };

  factory VehicleConfiguration.fromJson(Object? value) {
    if (value is! Map<String, dynamic> || value['observedAt'] is! String) {
      throw const FormatException('Invalid vehicle configuration');
    }
    final observedAt = DateTime.tryParse(value['observedAt'] as String);
    if (observedAt == null) {
      throw const FormatException('Invalid configuration date');
    }
    int? field(String key, int min, int max) {
      if (!value.containsKey(key)) return null;
      final number = value[key];
      if (number is! int || number < min || number > max) {
        throw FormatException('Invalid configuration $key');
      }
      return number;
    }

    final result = VehicleConfiguration(
      observedAt: observedAt,
      carClass: field('carClass', 0, 7),
      pi: field('pi', 100, 999),
      drivetrainType: field('drivetrainType', 0, 2),
      numCylinders: field('numCylinders', 0, 32),
    );
    if (result.carClass == null &&
        result.pi == null &&
        result.drivetrainType == null &&
        result.numCylinders == null) {
      throw const FormatException('Empty vehicle configuration');
    }
    return result;
  }
}

class DrivingCarDetails {
  const DrivingCarDetails({this.longest, this.configuration});
  final Duration? longest;
  final VehicleConfiguration? configuration;

  Map<String, Object> toJson() => {
    if (longest != null) 'longestMs': longest!.inMilliseconds,
    if (configuration != null) 'configuration': configuration!.toJson(),
  };

  factory DrivingCarDetails.fromJson(Object? value, Duration total) {
    if (value is! Map<String, dynamic> || value.isEmpty) {
      throw const FormatException('Invalid vehicle detail');
    }
    Duration? longest;
    if (value.containsKey('longestMs')) {
      final ms = value['longestMs'];
      if (ms is! int || ms <= 0 || ms > total.inMilliseconds) {
        throw const FormatException('Invalid longest driving time');
      }
      longest = Duration(milliseconds: ms);
    }
    final config = value.containsKey('configuration')
        ? VehicleConfiguration.fromJson(value['configuration'])
        : null;
    if (longest == null && config == null) {
      throw const FormatException('Empty vehicle detail');
    }
    return DrivingCarDetails(longest: longest, configuration: config);
  }
}
