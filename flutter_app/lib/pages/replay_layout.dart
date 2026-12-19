part of 'replay_page.dart';

enum _Kind {
  map('路线回放'),
  chart('同步曲线'),
  inputs('驾驶输入');

  final String label;
  const _Kind(this.label);
}

class _Panel {
  _Panel(this.kind, this.box);
  final _Kind kind;
  Rect box;
  Set<ReplayChannel> channels = {ReplayChannel.speed, ReplayChannel.throttle};
  int lap = -1, compare = -1;
  bool follow = false;
  double zoom = 1, start = 0, base = 1, anchor = 0;
  bool pinching = false;
  void reset() {
    zoom = 1;
    start = 0;
    follow = false;
  }

  _Panel copy() => _Panel(kind, box)
    ..channels = {...channels}
    ..lap = lap
    ..compare = compare
    ..follow = follow
    ..zoom = zoom
    ..start = start;
  Map<String, Object> toJson() => {
    'kind': kind.name,
    'box': [box.left, box.top, box.width, box.height],
    'channels': [for (final c in channels) c.name],
  };
  static _Panel decode(Map json) {
    final values = (json['box'] as List)
        .cast<num>()
        .map((n) => n.toDouble())
        .toList();
    if (values.length != 4 ||
        values.any((v) => !v.isFinite || v < 0 || v > 1) ||
        values[2] <= 0 ||
        values[3] <= 0) {
      throw const FormatException();
    }
    return _Panel(
        _Kind.values.byName(json['kind']),
        Rect.fromLTWH(values[0], values[1], values[2], values[3]),
      )
      ..channels = {
        for (final name in json['channels']) ReplayChannel.values.byName(name),
      };
  }

  Rect pixels(Size size) {
    final w = (box.width * size.width)
        .clamp(math.min(204.0, size.width), size.width)
        .toDouble();
    final h = (box.height * size.height)
        .clamp(
          math.min(kind == _Kind.inputs ? 94.0 : 122.0, size.height),
          size.height,
        )
        .toDouble();
    return Rect.fromLTWH(
      (box.left * size.width).clamp(0.0, size.width - w).roundToDouble(),
      (box.top * size.height).clamp(0.0, size.height - h).roundToDouble(),
      w.roundToDouble(),
      h.roundToDouble(),
    );
  }

  void adjust(Size size, Offset delta, bool resize) {
    final r = pixels(size);
    final next = resize
        ? Rect.fromLTWH(
            r.left,
            r.top,
            (r.width + delta.dx).clamp(
              math.min(204.0, r.width),
              size.width - r.left + .00001,
            ),
            (r.height + delta.dy).clamp(
              math.min(kind == _Kind.inputs ? 94.0 : 122.0, r.height),
              size.height - r.top + .00001,
            ),
          )
        : r.shift(delta);
    box = Rect.fromLTWH(
      next.left.clamp(0.0, math.max(0.0, size.width - next.width)) / size.width,
      next.top.clamp(0.0, math.max(0.0, size.height - next.height)) /
          size.height,
      math.min(1, next.width / size.width),
      math.min(1, next.height / size.height),
    );
  }
}

List<_Panel> _defaults() => [
  _Panel(_Kind.map, const Rect.fromLTWH(0, 0, .6, 1)),
  _Panel(_Kind.chart, const Rect.fromLTWH(.6, 0, .4, .61)),
  _Panel(_Kind.inputs, const Rect.fromLTWH(.6, .61, .4, .39)),
];

class _LayoutStore {
  static Future<File> file() async => File(
    '${(await getApplicationSupportDirectory()).path}/replay-layout-v1.json',
  );
  static Future<List<_Panel>?> load() async {
    try {
      final data = jsonDecode(await (await file()).readAsString()) as List;
      if (data.isNotEmpty && data.length <= 12) {
        return [for (final item in data) _Panel.decode(item)];
      }
    } catch (_) {
      /* Old or unreadable local layout. Keep the recording intact. */
    }
    return null;
  }

  static Future<void> pending = Future.value();
  static Future<void> save(List<_Panel> panels) {
    final data = jsonEncode(panels);
    final task = pending.then((_) async {
      final target = await file();
      final temp = File('${target.path}.tmp');
      await temp.writeAsString(data, flush: true);
      await temp.rename(target.path);
    });
    pending = task.catchError((Object _) {});
    return task;
  }
}
