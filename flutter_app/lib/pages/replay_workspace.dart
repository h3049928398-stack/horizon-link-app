part of 'replay_page.dart';

extension _Workspace on _ReplayPageState {
  String _lap(int id) {
    if (id < 0) return context.tr('全程');
    final n = source.samples[source.laps[id].$1].frame.lap + 1;
    return Localizations.localeOf(context).languageCode == 'en'
        ? 'Lap $n'
        : '第$n圈';
  }

  List<Widget> _tools() => [
    if (!editing && timeline != source)
      AppMenu<bool>(
        value: distance,
        name: context.tr('同步方式'),
        options: [(false, context.tr('圈内时间')), (true, context.tr('估算距离'))],
        onChanged: (v) {
          _change(() {
            distance = v;
            _sync();
          });
          if (v && !distance) {
            ScaffoldMessenger.of(context)
                .showSnackBar(const SnackBar(content: LText('距离不足，按时间同步')));
          }
        },
        textStyle: const TextStyle(fontSize: 12),
      ),
    if (editing) ...[
      AppMenu<_Kind>(
        name: context.tr('添加组件'),
        icon: const Icon(Icons.add),
        options: [for (final k in _Kind.values) (k, context.tr(k.label))],
        onChanged: panels.length >= 12
            ? null
            : (k) => _add(_Panel(k, const Rect.fromLTWH(.25, .12, .5, .72))),
      ),
      TextButton(
        key: const ValueKey('replay-split'),
        onPressed: () => _change(() {
          panels = [
            for (var i = 0; i < 2; i++)
              _Panel(_Kind.map, Rect.fromLTWH(i * .5, 0, .5, 1))
                ..lap = source.laps.isEmpty ? -1 : i,
          ];
          _sync();
        }),
        child: const LText('双路线'),
      ),
      IconButton(
        tooltip: context.tr('恢复默认布局'),
        onPressed: () => _change(() {
          panels = _defaults();
          _sync();
        }),
        icon: const Icon(Icons.restore),
      ),
    ],
    IconButton(
      key: const ValueKey('replay-edit'),
      tooltip: context.tr(editing ? '保存布局' : '编辑布局'),
      icon: Icon(
        editing ? Icons.done : Icons.dashboard_customize_outlined,
        size: 21,
      ),
      onPressed: () {
        _change(() {
          _pause();
          touched = true;
          editing = !editing;
        });
        if (!editing) unawaited(_save());
      },
    ),
  ];
  _Panel? get _activeMap => panels.contains(linkedMap)
      ? linkedMap
      : panels.where((item) => item.kind == _Kind.map).firstOrNull;

  void _linkCharts(_Panel selected) {
    for (final item in panels.where((item) => item.kind == _Kind.chart)) {
      item.lap = selected.lap;
      item.compare = selected.compare;
    }
  }

  void _add(_Panel p) => _change(() {
    final current =
        _activeMap ??
        panels.where((item) => item.kind == _Kind.chart).firstOrNull;
    if (current != null && p.lap < 0 && p.kind != _Kind.inputs) {
      p.lap = current.lap;
      p.compare = current.compare;
    }
    panels.add(p);
    _sync();
  });
  Widget _editBar() => SizedBox(
    height: 54,
    child: Row(
      children: [
        const SizedBox(width: 12),
        const Expanded(
          child: LText('拖动组件移动，拖右下角缩放', style: TextStyle(fontSize: 12)),
        ),
        AppMenu<int>(
          name: context.tr('置于顶层'),
          icon: const Icon(Icons.layers_outlined),
          options: [
            for (var i = 0; i < panels.length; i++)
              (i, '${i + 1} · ${context.tr(panels[i].kind.label)}'),
          ],
          onChanged: (i) => _change(() {
            panels.add(panels.removeAt(i));
          }),
        ),
        TextButton(
          onPressed: () {
            _change(() => editing = false);
            unawaited(_save());
          },
          child: const LText('保存布局'),
        ),
      ],
    ),
  );
  Widget _workspace(Size size, TelemetryFrame frame) => Stack(
    children: [
      for (final p in panels)
        Positioned.fromRect(
          key: ObjectKey(p),
          rect: p.pixels(size).deflate(4),
          child: Stack(
            fit: StackFit.expand,
            children: [
              IgnorePointer(
                ignoring: editing,
                child: switch (p.kind) {
                  _Kind.inputs => _inputs(frame),
                  _Kind.chart => _chartPanel(
                    p,
                    _index(p.lap),
                    _line(p.lap).samples[_index(p.lap)].frame,
                  ),
                  _Kind.map => _mapPanel(p),
                },
              ),
              if (editing) ...[
                GestureDetector(
                  key: const ValueKey('move-panel'),
                  behavior: HitTestBehavior.opaque,
                  onPanUpdate: (d) =>
                      _change(() => p.adjust(size, d.delta, false)),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: context.appAccent, width: 2),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.open_with, color: Colors.white),
                  ),
                ),
                Positioned(
                  left: 4,
                  top: 0,
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: context.tr('复制组件'),
                        color: Colors.white,
                        icon: const Icon(Icons.copy, size: 19),
                        onPressed: panels.length >= 12
                            ? null
                            : () => _add(
                                p.copy()
                                  ..adjust(size, const Offset(26, 22), false),
                              ),
                      ),
                      IconButton(
                        tooltip: context.tr('删除组件'),
                        color: Colors.white,
                        icon: const Icon(Icons.close, size: 19),
                        onPressed: panels.length == 1
                            ? null
                            : () => _change(() {
                                final relink = p == _activeMap;
                                panels.remove(p);
                                if (relink && _activeMap != null) {
                                  _linkCharts(_activeMap!);
                                }
                                _sync();
                              }),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  bottom: 0,
                  right: 0,
                  child: GestureDetector(
                    key: const ValueKey('resize-panel'),
                    behavior: HitTestBehavior.opaque,
                    onPanUpdate: (d) =>
                        _change(() => p.adjust(size, d.delta, true)),
                    child: Semantics(
                      label: context.tr('调整大小'),
                      child: const SizedBox.square(
                        dimension: 46,
                        child: Icon(Icons.south_east, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
    ],
  );
  Widget _lapButton(_Panel p) {
    final title = p.lap < 0
        ? (p.kind == _Kind.map ? context.tr('全程') : context.tr('同步曲线'))
        : p.kind == _Kind.map
        ? _lap(p.lap)
        : '— ${_lap(p.lap)}${p.compare < 0 ? '' : '   - - ${_lap(p.compare)}'}';
    return InkWell(
      key: const ValueKey('replay-laps'),
      onTap: source.laps.isEmpty ? null : () => _choose(p),
      child: Row(
        children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (source.laps.isNotEmpty) const Icon(Icons.expand_more, size: 17),
        ],
      ),
    );
  }

  Future<void> _choose(_Panel p) async {
    touched = true;
    _change(_pause);
    var lap = p.lap, compare = p.compare;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => LiquidGlassAlertDialog(
          title: const LText('选择回放圈次'),
          content: SizedBox(
            width: 380,
            height: 220,
            child: ListView.builder(
              itemCount: source.laps.length + 2,
              itemBuilder: (_, i) {
                if (i == 0) {
                  return ListTile(
                    title: const LText('全程（所有组件）'),
                    selected: lap < 0,
                    onTap: () => update(() {
                      lap = compare = -1;
                    }),
                  );
                }
                if (i == 1) {
                  return const LText(
                    '点选主圈，勾选对比圈。时间和距离从首个采样起算。',
                    style: TextStyle(fontSize: 12),
                  );
                }
                final id = i - 2;
                final (a, b) = source.laps[id];
                return ListTile(
                  key: ValueKey('lap-$id'),
                  selected: lap == id,
                  leading: Icon(
                    lap == id
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                  ),
                  title: Text(
                    '${_lap(id)} · ${_clock(source.times[b - 1] - source.times[a])}',
                  ),
                  onTap: () => update(() {
                    lap = id;
                    if (compare == lap) compare = -1;
                  }),
                  trailing: Checkbox(
                    key: ValueKey('compare-$id'),
                    value: compare == id,
                    onChanged: lap < 0 || lap == id
                        ? null
                        : (v) => update(() => compare = v == true ? id : -1),
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const LText('取消'),
            ),
            FilledButton(
              key: const ValueKey('apply-laps'),
              onPressed: () => Navigator.pop(ctx, true),
              child: const LText('应用'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || ok != true) return;
    _change(() {
      for (final item in panels) {
        if (lap < 0 || item.lap < 0) {
          item.lap = lap;
          item.compare = -1;
        }
      }
      linkedMap = p.kind == _Kind.map ? p : _activeMap;
      p.lap = lap;
      p.compare = compare;
      linkedMap?.lap = lap;
      linkedMap?.compare = compare;
      _linkCharts(p);
      _sync();
    });
  }

  Widget _mapPanel(_Panel p) {
    final route = _route(p.lap), index = _index(p.lap);
    final f = _line(p.lap).samples[index].frame;
    final otherIndex = p.compare < 0 ? -1 : _index(p.compare);
    return ClipRRect(
      key: const ValueKey('replay-map-panel'),
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            onScaleStart: (_) => p.base = p.zoom,
            onScaleUpdate: (d) {
              if (d.pointerCount > 1) {
                _change(() => p.zoom = (p.base * d.scale).clamp(1.0, 48.0));
              }
            },
            child: CustomPaint(
              key: const ValueKey('replay-track'),
              painter: ReplayTrackPainter(
                route,
                index,
                map,
                roads: roads,
                zoom: p.zoom,
                follow: p.follow,
                overlay: p.compare < 0 ? null : _route(p.compare),
                otherIndex: otherIndex,
                fraction: _fractionForLap(p.lap, index),
                otherFraction: otherIndex < 0
                    ? 0
                    : _fractionForLap(p.compare, otherIndex),
              ),
            ),
          ),
          if (route.points[index] == null || !route.hasMovement)
            Center(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: LText(
                    route.points[index] == null ? '此采样无有效驾驶位置' : '轨迹位置未变化',
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ),
            ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: ColoredBox(
              color: Colors.black54,
              child: IconTheme(
                data: const IconThemeData(color: Colors.white),
                child: DefaultTextStyle(
                  style: const TextStyle(
                    color: Colors.white,
                    fontFamily: "Chinese",
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 10),
                      Expanded(
                        child: SizedBox(height: 48, child: _lapButton(p)),
                      ),
                      if (p.zoom > 1)
                        Text(
                          '${p.zoom.toStringAsFixed(1)}×',
                          style: const TextStyle(fontSize: 11),
                        ),
                      IconButton(
                        key: const ValueKey('replay-follow'),
                        tooltip: context.tr(p.follow ? '全程' : '跟随车辆'),
                        color: p.follow ? raceCyan : Colors.white,
                        onPressed: () => _change(() {
                          if (p.follow) {
                            p.reset();
                          } else {
                            p.follow = true;
                            p.zoom = math.max(3, p.zoom);
                          }
                        }),
                        icon: Icon(
                          p.follow ? Icons.gps_fixed : Icons.gps_not_fixed,
                          size: 19,
                        ),
                      ),
                      IconButton(
                        tooltip: context.tr('恢复比例'),
                        color: Colors.white,
                        onPressed: () => _change(p.reset),
                        icon: const Icon(Icons.zoom_out_map, size: 18),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: ColoredBox(
              color: Colors.black54,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        alignment: Alignment.centerLeft,
                        fit: BoxFit.scaleDown,
                        child: Text(
                          ReplayChannel.speed.display(f, widget.mph),
                          key: const ValueKey('replay-speed'),
                          style: const TextStyle(
                            fontFamily: 'Dashboard',
                            fontSize: 16,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    if (p.compare >= 0)
                      Flexible(
                        flex: 2,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            children: [
                              for (final lap in [p.lap, p.compare])
                                Text(
                                  '  ${_lap(lap)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: lap == p.lap
                                        ? ReplayTrackPainter.primary
                                        : ReplayTrackPainter.comparison,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      )
                    else
                      for (final i in [1, 2])
                        Text(
                          i == 1
                              ? ' ↑ ${context.tr('加速')}'
                              : ' ↓ ${context.tr('减速')}',
                          style: TextStyle(
                            fontSize: 11,
                            color: ReplayTrackPainter.colors[i],
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
