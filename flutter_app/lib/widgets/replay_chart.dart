import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../core/replay.dart';
import '../core/telemetry.dart';
import 'app_theme.dart';
import 'dash_canvas.dart';

enum ReplayChannel {
  speed('车速', raceCyan),
  throttle('油门', appAccent),
  brake('刹车', raceRed),
  steer('转向', Color(0xffffb75e)),
  rpm('转速', Color(0xffc59bff)),
  gear('挡位', Colors.white),
  power('功率', Color(0xff67b5ff)),
  torque('扭矩', Color(0xffff86bd)),
  boost('增压', Color(0xffffdb78)),
  fuel('燃油', Color(0xff68dfb1)),
  position('名次', Color(0xffc5bcff)),
  tireFL('轮胎前左', Color(0xff4dcdd1)),
  tireFR('轮胎前右', Color(0xff76a8ff)),
  tireRL('轮胎后左', Color(0xffe3a5f5)),
  tireRR('轮胎后右', Color(0xfff7a38f));

  final String label;
  final Color color;
  const ReplayChannel(this.label, this.color);

  Color chartColor(bool dark) =>
      dark ? color : Color.lerp(color, Colors.black, .58)!;

  String unit(bool mph) => switch (this) {
    speed => mph ? 'mph' : 'km/h',
    throttle || brake || steer || fuel => '%',
    rpm => 'rpm',
    power => 'kW',
    torque => 'Nm',
    _ => '',
  };

  double value(TelemetryFrame f, bool mph) => switch (this) {
    speed => f.speed * (mph ? 2.236936 : 3.6),
    throttle => f.throttle * 100,
    brake => f.brake * 100,
    steer => f.steer * 100,
    rpm => f.rpm,
    gear => f.gear.toDouble(),
    power => f.power,
    torque => f.torque,
    boost => f.boost,
    fuel => f.fuel * 100,
    position => f.position.toDouble(),
    tireFL => f.tires.elementAtOrNull(0) ?? 0,
    tireFR => f.tires.elementAtOrNull(1) ?? 0,
    tireRL => f.tires.elementAtOrNull(2) ?? 0,
    tireRR => f.tires.elementAtOrNull(3) ?? 0,
  };

  String display(TelemetryFrame f, bool mph) {
    final v = value(f, mph);
    if (!v.isFinite) return '--';
    if (this == gear && v == 0) return 'R';
    if (this == position && v <= 0) return '--';
    return '${this == boost ? v.toStringAsFixed(2) : v.round()}${unit(mph).isEmpty ? '' : ' ${unit(mph)}'}';
  }
}

/// Stable per-channel ranges and paths are computed from the detached snapshot.
/// Playback only moves a clip and cursor, avoiding rebuilding 12,000-point paths.
class ReplayChartData {
  final ReplayTimeline timeline;
  final bool mph;
  final Map<ReplayChannel, (double, double)> _ranges = {};
  final Map<ReplayChannel, Path> _paths = {};
  Size? _pathSize;
  final ReplayChartData? reference;
  final bool distance;
  final double? extent;
  final bool dashed;
  ReplayChartData(
    this.timeline, {
    this.mph = false,
    this.reference,
    this.distance = false,
    this.extent,
    this.dashed = false,
  });
  double get length => extent ?? timeline.extent(distance);
  double at(int index) =>
      (distance ? timeline.distances : timeline.times)[index];

  (double, double) range(ReplayChannel channel) =>
      reference?.range(channel) ??
      _ranges.putIfAbsent(channel, () {
        if ([
          ReplayChannel.throttle,
          ReplayChannel.brake,
          ReplayChannel.fuel,
        ].contains(channel)) {
          return (0, 100);
        }
        if (channel == ReplayChannel.steer) return (-100, 100);
        var low = 0.0,
            high = channel == ReplayChannel.speed ? (mph ? 120.0 : 200.0) : 1.0;
        for (final sample in timeline.samples) {
          final value = channel.value(sample.frame, mph);
          if (value.isFinite) {
            low = math.min(low, value);
            high = math.max(high, value);
          }
        }
        return (low, high);
      });

  double normalized(ReplayChannel channel, TelemetryFrame frame) {
    final (low, high) = range(channel);
    return ((channel.value(frame, mph) - low) / (high - low)).clamp(0.0, 1.0);
  }

  Path path(ReplayChannel channel, Size size) {
    if (_pathSize != size) {
      _paths.clear();
      _pathSize = size;
    }
    return _paths.putIfAbsent(channel, () {
      final result = Path();
      var connected = false;
      for (var i = 0; i < timeline.samples.length; i++) {
        final frame = timeline.samples[i].frame;
        if (!channel.value(frame, mph).isFinite) {
          connected = false;
          continue;
        }
        final x = at(i) / math.max(length, .001) * size.width;
        final y = (1 - normalized(channel, frame)) * size.height;
        if (!connected || timeline.breaks.contains(i)) {
          result.moveTo(x, y);
        } else {
          result.lineTo(x, y);
        }
        connected = true;
      }
      return dashed ? dashedPath(result) : result;
    });
  }
}

Path dashedPath(Path path, {double dash = 5}) {
  final result = Path();
  for (final metric in path.computeMetrics()) {
    for (double i = 0; i < metric.length; i += dash * 1.8) {
      result.addPath(
        metric.extractPath(i, math.min(i + dash, metric.length)),
        Offset.zero,
      );
    }
  }
  return result;
}

class ReplayChartPainter extends CustomPainter {
  final ReplayChartData data;
  final Set<ReplayChannel> channels;
  final int index;
  final bool dark;
  final double zoom, start;
  final double? progress;
  final ReplayChartData? overlay;
  final int otherIndex;
  final Color surface, ink, grid;
  ReplayChartPainter(
    this.data,
    this.channels,
    this.index, {
    this.dark = true,
    this.zoom = 1,
    this.start = 0,
    this.progress,
    this.overlay,
    this.otherIndex = -1,
    this.surface = appSurface,
    this.ink = appMuted,
    this.grid = const Color(0xff343b42),
  });

  static Rect plotRect(Size size) => Rect.fromLTRB(
    30,
    6,
    math.max(31, size.width - 8),
    math.max(7, size.height - 18),
  );

  @override
  void paint(Canvas canvas, Size size) {
    // CustomPaint may share a canvas with the header and map. Never clear
    // the ancestor canvas or let plot labels draw over sibling controls.
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    try {
      _paintChart(canvas, size);
    } finally {
      canvas.restore();
    }
  }

  void _paintChart(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = surface);
    final rect = plotRect(size);
    final rule = Paint()
      ..color = grid
      ..strokeWidth = .7;
    for (final percent in [0, 50, 100]) {
      final y = rect.bottom - rect.height * percent / 100;
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), rule);
      _label(canvas, '$percent%', Offset(0, y - 5));
    }
    String tick(double fraction) =>
        '${(fraction * data.length).toStringAsFixed(data.distance ? 0 : 2)}${data.distance ? 'm' : 's'}';
    _label(canvas, tick(start), Offset(rect.left, rect.bottom + 4));
    _label(
      canvas,
      tick(start + 1 / zoom),
      Offset(rect.right, rect.bottom + 4),
      right: true,
    );
    if (index < 0 || channels.isEmpty) return;
    final frame = data.timeline.samples[index].frame;
    final width = rect.width * zoom;
    final origin = rect.left - start * width;
    double cursor(ReplayChartData series, int i) =>
        origin + series.at(i) / math.max(.001, series.length) * width;
    final x = progress == null
        ? cursor(data, index)
        : origin + progress! / math.max(.001, data.length) * width;
    for (final series in [data, ?overlay]) {
      final end = progress == null
          ? cursor(series, series == data ? index : otherIndex)
          : math.min(x, cursor(series, series.timeline.samples.length - 1));
      if (end < rect.left) continue;
      canvas.save();
      canvas.clipRect(
        Rect.fromLTRB(
          rect.left,
          rect.top - 1,
          math.min(rect.right, end + .01),
          rect.bottom + 1,
        ),
      );
      canvas.translate(origin, rect.top);
      for (final channel in channels) {
        final path = series.path(channel, Size(width, rect.height));
        if (series.dashed) {
          canvas.drawPath(
            path,
            Paint()
              ..color = surface
              ..strokeWidth = 4
              ..style = PaintingStyle.stroke,
          );
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = channel.chartColor(dark)
            ..strokeWidth = series.dashed ? 2.4 : 1.6
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round,
        );
      }
      canvas.restore();
      if (series.dashed && end <= rect.right) {
        for (final channel in channels) {
          final y =
              rect.bottom -
              series.normalized(
                    channel,
                    series.timeline.samples[otherIndex].frame,
                  ) *
                  rect.height;
          canvas.drawRect(
            Rect.fromCenter(center: Offset(end, y), width: 6, height: 6),
            Paint()..color = channel.chartColor(dark),
          );
        }
      }
    }
    if (x < rect.left || x > rect.right) return;
    canvas.drawLine(
      Offset(x, rect.top),
      Offset(x, rect.bottom),
      Paint()
        ..color = ink
        ..strokeWidth = 1,
    );
    for (final channel in channels) {
      if (!channel.value(frame, data.mph).isFinite) continue;
      final y = rect.bottom - data.normalized(channel, frame) * rect.height;
      canvas.drawCircle(Offset(x, y), 3.5, Paint()..color = surface);
      canvas.drawCircle(
        Offset(x, y),
        2.5,
        Paint()..color = channel.chartColor(dark),
      );
    }
  }

  void _label(
    Canvas canvas,
    String text,
    Offset position, {
    bool right = false,
  }) {
    final label = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(fontSize: 10, color: ink, fontFamily: 'Dashboard'),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, position - Offset(right ? label.width : 0, 0));
  }

  @override
  bool shouldRepaint(covariant ReplayChartPainter old) =>
      old.data != data ||
      old.overlay != overlay ||
      old.otherIndex != otherIndex ||
      old.zoom != zoom ||
      old.start != start ||
      old.progress != progress ||
      old.index != index ||
      old.dark != dark ||
      old.surface != surface ||
      old.ink != ink ||
      old.grid != grid ||
      !setEquals(old.channels, channels);
}
