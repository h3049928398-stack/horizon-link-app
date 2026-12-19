import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show Endian;

import 'package:path_provider/path_provider.dart';

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../widgets/ios_options.dart';
import '../widgets/app_menu.dart';

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../core/racing.dart';
import '../core/car_catalog.dart';
import '../core/map_projection.dart';
import '../core/replay.dart';
import '../core/road_graph.dart';
import '../core/horizon_game.dart';
import '../core/telemetry.dart';
import '../widgets/app_theme.dart';
import '../widgets/dash_canvas.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/replay_chart.dart';

part 'replay_layout.dart';
part 'replay_workspace.dart';

class ReplayPage extends StatefulWidget {
  final DrivingSession session;
  final bool mph;
  final RoadGraph? roadGraph;
  const ReplayPage({
    super.key,
    this.roadGraph,
    required this.session,
    this.mph = false,
  });

  @override
  State<ReplayPage> createState() => _ReplayPageState();
}

class _ReplayPageState extends State<ReplayPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  void _change(VoidCallback action) => setState(action);
  late final ReplayTimeline source;
  late ReplayTimeline timeline;
  final slices = <int, ReplayTimeline>{};
  final routes = <int, ReplayTrack>{};
  final graphs = <(_Panel, bool), ReplayChartData>{};
  List<_Panel> panels = _defaults();
  bool editing = false, distance = false, touched = false;
  ReplayTimeline _line(int lap) =>
      lap < 0 ? source : slices.putIfAbsent(lap, () => source.slice(lap));
  ReplayTrack _route(int lap) =>
      lap < 0 ? track : routes.putIfAbsent(lap, () => ReplayTrack(_line(lap)));
  ReplayChartData _graph(_Panel panel, [bool dashed = false]) =>
      graphs.putIfAbsent(
        (panel, dashed),
        () => ReplayChartData(
          _line(dashed ? panel.compare : panel.lap),
          mph: widget.mph,
          reference: chart,
          distance: distance,
          extent: timeline.extent(distance),
          dashed: dashed,
        ),
      );
  double get progress => distance ? timeline.distanceAt(seconds) : seconds;
  int _index(int lap) {
    final line = _line(lap);
    return line == timeline
        ? line.indexAt(seconds)
        : line.indexAt(progress, distance: distance);
  }

  double _fractionForLap(int lap, int index) {
    final line = _line(lap);
    return line == timeline
        ? line.fraction(index, seconds)
        : line.fraction(index, progress, distance: distance);
  }

  void _sync() {
    _pause();
    final selected = {
      for (final p in panels)
        if (p.kind != _Kind.inputs) ...[p.lap, p.compare],
    }..remove(-1);
    if (selected.isEmpty ||
        selected.any((id) => _line(id).distances.last == 0)) {
      distance = false;
    }
    timeline = selected.isEmpty
        ? source
        : selected
              .map(_line)
              .reduce(
                (a, b) => a.extent(distance) >= b.extent(distance) ? a : b,
              );
    seconds = 0;
    graphs.clear();
    for (final p in panels) {
      if (p.kind == _Kind.chart) p.reset();
    }
  }

  Future<void> _save() async {
    touched = true;
    try {
      await _LayoutStore.save(panels);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: LText('布局仅本次有效')));
      }
    }
  }

  late final ReplayTrack track;
  late final ReplayChartData chart;

  late final Ticker ticker;
  ui.Image? map;
  ReplayRoads? roads;
  _Panel? linkedMap;
  Duration lastTick = Duration.zero;
  double seconds = 0, rate = 1;
  bool playing = false;

  @override
  void initState() {
    super.initState();
    source = timeline = ReplayTimeline(widget.session);
    _LayoutStore.load().then((saved) {
      if (mounted && !touched && saved != null) setState(() => panels = saved);
    });
    track = ReplayTrack(timeline);
    chart = ReplayChartData(timeline, mph: widget.mph);
    unawaited(
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]),
    );
    unawaited(
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky),
    );
    ticker = createTicker((elapsed) {
      final delta = (elapsed - lastTick).inMicroseconds / 1000000;
      lastTick = elapsed;
      setState(() {
        seconds = math.min(timeline.duration, seconds + delta * rate);
        _followCharts();
        if (seconds >= timeline.duration) _pause();
      });
    });
    WidgetsBinding.instance.addObserver(this);
    _loadMap();
    if (source.samples.isNotEmpty) {
      unawaited(_loadRoads());
    }
  }

  Future<void> _loadRoads() async {
    final mexico = source.game == HorizonGame.fh5;
    try {
      final data = await rootBundle.load(
        mexico
            ? 'assets/map_fh5/hendrix_surface.bin'
            : 'assets/map/brio_surface.bin',
      );
      if (!mounted) return;
      final layer = mexico
          ? ReplayRoads.mexico(data)
          : ReplayRoads.surface(data);
      setState(() => roads = layer);
      return;
    } catch (error) {
      debugPrint('Replay surface unavailable: $error');
    }
    try {
      final graph =
          widget.roadGraph ??
          await (source.game == HorizonGame.fh5
              ? RoadGraph.loadFh5()
              : RoadGraph.load());
      if (!mounted) return;
      final layer = ReplayRoads(graph, MapProjection.forGame(source.game));
      setState(() => roads = layer);
    } catch (error) {
      debugPrint('Replay roads unavailable: $error');
    }
  }

  Future<void> _loadMap() async {
    try {
      final bytes = await rootBundle.load(timeline.game.mapImage('summer'));
      final codec = await ui.instantiateImageCodec(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      if (!mounted) {
        image.dispose();
        return;
      }
      setState(() => map = image);
    } catch (_) {
      // The coordinate track remains usable if the optional background fails.
    }
  }

  void _followCharts() {
    final extent = timeline.extent(distance);
    if (extent <= 0) return;
    final cursor = progress / extent;
    for (final panel in panels) {
      if (panel.kind != _Kind.chart || panel.zoom <= 1) continue;
      final span = 1 / panel.zoom;
      panel.start = (cursor - .8 * span).clamp(0.0, 1 - span);
    }
  }

  void _pause() {
    ticker.stop();
    playing = false;
  }

  void _seek(double value) => setState(() {
    _pause();
    seconds = value.clamp(0, timeline.duration);
    _followCharts();
  });

  void _toggle() => setState(() {
    if (playing) {
      _pause();
    } else if (timeline.duration > 0) {
      if (seconds >= timeline.duration) seconds = 0;
      _followCharts();
      lastTick = Duration.zero;
      playing = true;
      ticker.start();
    }
  });

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && playing) {
      setState(_pause);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    ticker.dispose();
    unawaited(
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]),
    );
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    map?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final index = timeline.indexAt(seconds);
    final frame = timeline.frameAt(seconds);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 40,
              child: Row(
                children: [
                  IconButton(
                    tooltip: context.tr('退出回放'),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  ),
                  const Expanded(
                    child: FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: LText(
                        '比赛轨迹回放',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  if (frame != null && timeline != source)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Text(
                        _lap(
                          slices.entries
                              .firstWhere((e) => e.value == timeline)
                              .key,
                        ),
                        style: TextStyle(
                          color: context.appAccentText,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  if (frame != null) ..._tools(),
                  if (MediaQuery.sizeOf(context).width >= 760 && !editing)
                    LText(
                      widget.session.source == 'demo'
                          ? '历史测试记录 · 回放'
                          : '本地记录 · 回放',
                      style: TextStyle(
                        fontSize: 10,
                        color: context.appAccentText,
                      ),
                    ),
                  const SizedBox(width: 8),
                  if (!editing)
                    Text(
                      index < 0
                          ? '0 / 0'
                          : '${index + 1} / ${timeline.samples.length}',
                      key: const ValueKey('replay-sample'),
                      style: TextStyle(fontSize: 10, color: context.appMuted),
                    ),
                  IconButton(
                    tooltip: context.tr('采样详情'),
                    onPressed: frame == null ? null : () => _showDetails(frame),
                    icon: const Icon(Icons.info_outline_rounded, size: 19),
                  ),
                ],
              ),
            ),
            Expanded(
              child: frame == null
                  ? const Center(child: LText('暂无可回放采样'))
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        if (constraints.maxWidth < constraints.maxHeight) {
                          return const Center(child: LText('请横屏查看回放'));
                        }
                        return _workspace(constraints.biggest, frame);
                      },
                    ),
            ),
            if (frame != null) editing ? _editBar() : _transport(index),
          ],
        ),
      ),
    );
  }

  Widget _transport(int index) => SizedBox(
    height: 54,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          IconButton(
            tooltip: context.tr('重新开始'),
            onPressed: () => _seek(0),
            icon: const Icon(Icons.replay_rounded, size: 21),
          ),
          IconButton(
            tooltip: context.tr('上一采样'),
            onPressed: index > 0
                ? () => _seek(timeline.times[index - 1])
                : null,
            icon: const Icon(Icons.skip_previous_rounded, size: 22),
          ),
          FilledButton(
            key: const ValueKey('replay-play'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(48, 40),
              padding: EdgeInsets.zero,
            ),
            onPressed: timeline.duration > 0 ? _toggle : null,
            child: Tooltip(
              message: context.tr(playing ? '暂停回放' : '播放回放'),
              child: Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 24,
              ),
            ),
          ),
          IconButton(
            tooltip: context.tr('下一采样'),
            onPressed: index + 1 < timeline.samples.length
                ? () => _seek(timeline.times[index + 1])
                : null,
            icon: const Icon(Icons.skip_next_rounded, size: 22),
          ),
          const SizedBox(width: 6),
          SizedBox(
            width: 76,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _clock(seconds),
                    key: const ValueKey('replay-time'),
                    maxLines: 1,
                    style: const TextStyle(
                      fontFamily: 'Dashboard',
                      fontSize: 17,
                    ),
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _clock(timeline.duration),
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: 'Dashboard',
                      fontSize: 11,
                      color: context.appMuted,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Slider(
              key: const ValueKey('replay-progress'),
              value: seconds,
              max: math.max(timeline.duration, .001),
              onChanged: timeline.duration > 0 ? _seek : null,
              label: _clock(seconds),
            ),
          ),
          AppMenu<double>(
            key: const ValueKey('replay-rate'),
            name: Localizations.localeOf(context).languageCode == 'en'
                ? 'Playback speed'
                : '回放速度',
            value: rate,
            textStyle: const TextStyle(fontSize: 13),
            options: const [
              (.5, '0.5×'),
              (1.0, '1×'),
              (2.0, '2×'),
              (4.0, '4×'),
            ],
            onChanged: (value) => setState(() => rate = value),
          ),
        ],
      ),
    ),
  );

  Widget _chartPanel(_Panel panel, int index, TelemetryFrame frame) {
    final channels = panel.channels;
    final other = panel.compare < 0
        ? null
        : _line(panel.compare).samples[_index(panel.compare)].frame;
    return Container(
      key: const ValueKey('replay-chart-panel'),
      padding: const EdgeInsets.fromLTRB(8, 2, 8, 5),
      decoration: BoxDecoration(
        color: context.appSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.appLine),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 40,
            child: Row(
              children: [
                Expanded(child: _lapButton(panel)),
                if (panel.zoom > 1)
                  IconButton(
                    padding: EdgeInsets.zero,
                    tooltip: context.tr('恢复比例'),
                    onPressed: () => setState(panel.reset),
                    icon: const Icon(Icons.zoom_out_map, size: 17),
                  ),
                IconButton(
                  key: const ValueKey('replay-select-channels'),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 30,
                  ),
                  tooltip: context.tr('选择曲线数据'),
                  onPressed: () => _selectChannels(panel),
                  icon: const Icon(Icons.tune_rounded, size: 17),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 22,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final channel in channels)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: Tooltip(
                        message: _rangeLabel(channel),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 9,
                              height: 2,
                              color: channel.chartColor(context.isDark),
                            ),
                            const SizedBox(width: 4),
                            LText(
                              channel.label,
                              style: TextStyle(
                                fontSize: 10,
                                color: context.appMuted,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              channel.display(frame, widget.mph),
                              key: ValueKey(
                                'replay-chart-value-${channel.name}',
                              ),
                              style: TextStyle(
                                fontSize: 11,
                                color: channel.chartColor(context.isDark),
                                fontFamily: 'Dashboard',
                              ),
                            ),
                            if (other != null)
                              Text(
                                '  - - ${channel.display(other, widget.mph)}',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: channel.chartColor(context.isDark),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Expanded(
            child: channels.isEmpty
                ? Center(
                    child: LText(
                      '请选择曲线数据',
                      style: TextStyle(color: context.appMuted, fontSize: 11),
                    ),
                  )
                : LayoutBuilder(
                    builder: (context, constraints) => GestureDetector(
                      onTapUp: (d) => _seekPlot(
                        panel,
                        d.localPosition,
                        constraints.biggest,
                      ),
                      onScaleStart: (d) {
                        if (playing) {
                          setState(_pause);
                        }
                        panel.base = panel.zoom;
                        panel.anchor =
                            panel.start +
                            _fraction(d.localFocalPoint, constraints.biggest) /
                                panel.zoom;
                        panel.pinching = d.pointerCount > 1;
                      },
                      onScaleUpdate: (d) {
                        if (d.pointerCount > 1) panel.pinching = true;
                        if (!panel.pinching && panel.zoom == 1) {
                          _seekPlot(
                            panel,
                            d.localFocalPoint,
                            constraints.biggest,
                          );
                          return;
                        }
                        setState(() {
                          if (d.pointerCount > 1) {
                            panel.zoom = (panel.base * d.scale).clamp(
                              1.0,
                              32.0,
                            );
                          }
                          panel.start =
                              (panel.anchor -
                                      _fraction(
                                            d.localFocalPoint,
                                            constraints.biggest,
                                          ) /
                                          panel.zoom)
                                  .clamp(0.0, 1 - 1 / panel.zoom);
                        });
                      },
                      child: RepaintBoundary(
                        child: CustomPaint(
                          key: const ValueKey('replay-chart'),
                          size: Size.infinite,
                          painter: ReplayChartPainter(
                            _graph(panel),
                            Set.of(channels),
                            index,
                            zoom: panel.zoom,
                            start: panel.start,
                            progress: progress,
                            overlay: other == null ? null : _graph(panel, true),
                            otherIndex: other == null
                                ? -1
                                : _index(panel.compare),
                            dark: context.isDark,
                            surface: context.appSurface,
                            ink: context.appMuted,
                            grid: context.appLine,
                          ),
                        ),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  double _fraction(Offset point, Size size) {
    final rect = ReplayChartPainter.plotRect(size);
    return ((point.dx - rect.left) / rect.width).clamp(0.0, 1.0);
  }

  void _seekPlot(_Panel panel, Offset point, Size size) {
    final value =
        (panel.start + _fraction(point, size) / panel.zoom) *
        timeline.extent(distance);
    _seek(
      distance
          ? timeline.times[timeline.indexAt(value, distance: true)]
          : value,
    );
  }

  String _rangeLabel(ReplayChannel channel) {
    final (low, high) = chart.range(channel);
    return '${context.tr(channel.label)} · ${low.toStringAsFixed(0)}–${high.toStringAsFixed(0)} ${channel.unit(widget.mph)}';
  }

  Future<void> _selectChannels(_Panel panel) async {
    setState(_pause);
    final pending = Set<ReplayChannel>.of(panel.channels);
    final result = await showDialog<Set<ReplayChannel>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) => LiquidGlassAlertDialog(
          title: const LText('选择曲线数据'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final channel in ReplayChannel.values)
                    CheckboxListTile(
                      key: ValueKey('replay-channel-${channel.name}'),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      activeColor: channel.color,
                      title: LText(
                        channel.label,
                        style: const TextStyle(fontSize: 13),
                      ),
                      subtitle: Text(
                        _rangeLabel(channel),
                        style: TextStyle(fontSize: 10, color: context.appMuted),
                      ),
                      value: pending.contains(channel),
                      onChanged: (value) => update(() {
                        if (value == true) {
                          pending.add(channel);
                        } else {
                          pending.remove(channel);
                        }
                      }),
                    ).forPhone(context),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const LText('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, pending),
              child: const LText('应用'),
            ),
          ],
        ),
      ),
    );
    if (mounted && result != null) {
      setState(() => panel.channels = result);
      unawaited(_save());
    }
  }

  void _showDetails(TelemetryFrame frame) {
    setState(_pause);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .85,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const LText(
                  '采样详情',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                FutureBuilder<CarCatalog>(
                  future: CarCatalog.load(source.game),
                  builder: (context, snapshot) {
                    final car = snapshot.data?[frame.carId];
                    final language = Localizations.localeOf(context)
                        .languageCode;
                    final name = car == null
                        ? (frame.carId > 0 ? 'ID ${frame.carId}' : '--')
                        : '${car.brandFor(language)} ${car.nameFor(language)}'
                              .trim();
                    return _details(frame, name);
                  },
                ),
                const SizedBox(height: 12),
                LText(
                  '轨迹来自记录坐标，底图对齐待实测；转向为归一化输入。',
                  style: TextStyle(fontSize: 10, color: context.appMuted),
                ),
                if (timeline.breaks.isNotEmpty || track.points.contains(null))
                  LText(
                    '分段、断流或非驾驶位置不连线；等待时间已压缩。',
                    style: TextStyle(fontSize: 10, color: context.appMuted),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color get _steeringColor =>
      context.isDark ? raceCyan : const Color(0xff006d7b);

  Widget _inputs(TelemetryFrame frame) => Container(
    key: const ValueKey('replay-input-panel'),
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: context.appSurface,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        SizedBox(
          width: 72,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Transform.rotate(
                    key: const ValueKey('replay-wheel'),
                    angle: frame.steer.clamp(-1, 1) * math.pi * .75,
                    child: const RepaintBoundary(
                      child: CustomPaint(painter: _SteeringWheelPainter()),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LText(
                      '转向',
                      style: TextStyle(fontSize: 9, color: context.appMuted),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${(frame.steer * 100).round()}%',
                      key: const ValueKey('replay-steer'),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: _steeringColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 5),
              SizedBox(
                height: 4,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final value = frame.steer.clamp(-1.0, 1.0);
                    return Stack(
                      children: [
                        Container(
                          color: Theme.of(context).colorScheme.onSurface
                              .withValues(alpha: .1),
                        ),
                        Positioned(
                          left:
                              constraints.maxWidth *
                              (value < 0 ? (1 + value) / 2 : .5),
                          width: constraints.maxWidth * value.abs() / 2,
                          top: 0,
                          bottom: 0,
                          child: ColoredBox(color: _steeringColor),
                        ),
                        Align(
                          alignment: Alignment.center,
                          child: Container(
                            width: 1,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _pedal('油门', 'throttle', frame.throttle, context.appAccent),
              const SizedBox(height: 12),
              _pedal('刹车', 'brake', frame.brake, raceRed),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _pedal(String label, String id, double value, Color color) => Column(
    children: [
      Row(
        children: [
          Expanded(
            child: LText(
              label,
              style: TextStyle(fontSize: 10, color: context.appMuted),
            ),
          ),
          Text(
            '${(value * 100).round()}%',
            key: ValueKey('replay-$id'),
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
      const SizedBox(height: 3),
      LinearProgressIndicator(
        value: value.clamp(0, 1),
        color: color,
        backgroundColor: Theme.of(context).colorScheme.onSurface
            .withValues(alpha: .1),
        minHeight: 6,
        borderRadius: BorderRadius.circular(4),
      ),
    ],
  );

  Widget _details(TelemetryFrame f, String name) {
    final tires = [
      for (var i = 0; i < 4; i++)
        i < f.tires.length ? f.tires[i].toStringAsFixed(1) : '--',
    ];
    final fields = <(String, String, String)>[
      ('车辆名称', name, 'car'),
      (
        '车速',
        '${(f.speed * (widget.mph ? 2.236936 : 3.6)).round()} ${widget.mph ? 'mph' : 'km/h'}',
        'speed',
      ),
      ('转速', '${f.rpm.round()} rpm', 'rpm'),
      ('挡位', f.gear == 0 ? 'R' : '${f.gear}', 'gear'),
      ('名次', f.position > 0 ? 'P${f.position}' : '--', 'position'),
      ('赛事计时', lapTime(f.raceTime), 'race-time'),
      ('当前圈速', lapTime(f.currentLap), 'lap-time'),
      ('圈数', '${f.lap + 1}', 'lap'),
      ('最佳圈速', lapTime(f.bestLap), 'best-lap'),
      ('上一圈速', lapTime(f.lastLap), 'last-lap'),
      ('功率', '${f.power.round()} kW', 'power'),
      ('扭矩', '${f.torque.round()} Nm', 'torque'),
      ('增压', f.boost.toStringAsFixed(2), 'boost'),
      ('燃油', '${(f.fuel * 100).round()}%', 'fuel'),
      ('轮胎前左 / 前右', '${tires[0]} / ${tires[1]}', 'tires-front'),
      ('轮胎后左 / 后右', '${tires[2]} / ${tires[3]}', 'tires-rear'),
      (
        '坐标 X / Y / Z',
        '${f.x.toStringAsFixed(1)} / ${f.y.toStringAsFixed(1)} / ${f.z.toStringAsFixed(1)}',
        'coordinates',
      ),
    ];
    return Column(
      children: [
        for (final field in fields)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                Expanded(
                  child: LText(
                    field.$1,
                    style: TextStyle(color: context.appMuted, fontSize: 12),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    field.$2,
                    key: ValueKey('replay-detail-${field.$3}'),
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        LText(
          '轮胎温度与增压显示记录原始值，单位待确认。',
          style: TextStyle(fontSize: 10, color: context.appMuted),
        ),
      ],
    );
  }
}

String _clock(double seconds) {
  final ms = (seconds * 1000).round();
  return '${ms ~/ 60000}:${(ms ~/ 1000 % 60).toString().padLeft(2, '0')}.${(ms % 1000).toString().padLeft(3, '0')}';
}

/// Geometry is built once, separate from the playback cursor.
class ReplayTrack {
  final List<Offset?> points;
  late final start = points.whereType<Offset>().firstOrNull;
  final Set<int> breaks;
  final path = Path();
  final paths = List.generate(3, (_) => Path());
  Offset? position(int index, double fraction) {
    final point = points[index];
    if (point == null ||
        fraction <= 0 ||
        index + 1 >= points.length ||
        breaks.contains(index + 1)) {
      return point;
    }
    final next = points[index + 1];
    return next == null ? point : Offset.lerp(point, next, fraction);
  }

  late final Rect bounds;
  late final bool hasMovement;
  ReplayTrack(ReplayTimeline timeline)
    : points = timeline.samples.map((s) {
        final f = s.frame;
        return f.driving && f.x.isFinite && f.z.isFinite
            ? MapProjection.forGame(timeline.game).toMap(f.x, f.z)
            : null;
      }).toList(),
      breaks = timeline.breaks {
    Rect? rect;
    Offset? previous;
    Path? last;
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      if (p == null) {
        previous = null;
        continue;
      }
      rect = rect == null
          ? Rect.fromPoints(p, p)
          : rect.expandToInclude(Rect.fromPoints(p, p));
      if (previous != null && !breaks.contains(i)) {
        path.lineTo(p.dx, p.dy);
        final change =
            timeline.samples[i].frame.speed -
            timeline.samples[i - 1].frame.speed;
        final segment =
            paths[change > 0
                ? 1
                : change < 0
                ? 2
                : 0];
        if (segment != last) segment.moveTo(previous.dx, previous.dy);
        segment.lineTo(p.dx, p.dy);
        last = segment;
      } else {
        last = null;
        path.moveTo(p.dx, p.dy);
      }
      previous = p;
    }
    hasMovement = rect != null && rect.longestSide > .05;
    final center = rect?.center ?? const Offset(512, 512);
    bounds = Rect.fromCenter(
      center: center,
      width: math.max(rect?.width ?? 0, 12) + 16,
      height: math.max(rect?.height ?? 0, 12) + 16,
    );
  }
}

/// Project once and cull groups of road segments outside the camera.
class ReplayRoads {
  final _tiles = <(int, int), Path>{};
  final bool hasSurface;
  ReplayRoads.mexico(ByteData data) : hasSurface = true {
    if (data.lengthInBytes <= 4 || data.getUint32(0) != 0x4d585231) {
      throw const FormatException('Invalid Mexico surface');
    }
    Offset point(int offset) => MapProjection.fh5.toMap(
      data.getFloat32(offset, Endian.little),
      data.getFloat32(offset + 4, Endian.little),
    );
    var offset = 4;
    while (offset < data.lengthInBytes) {
      final count = data.getUint8(offset++);
      final end = offset + count * 16;
      if (count < 2 || end > data.lengthInBytes) {
        throw const FormatException('Invalid Mexico road strip');
      }
      final first = point(offset);
      final path = _tiles.putIfAbsent((
        (first.dx / 64).floor(),
        (first.dy / 64).floor(),
      ), Path.new);
      path.moveTo(first.dx, first.dy);
      for (var i = offset + 16; i < end; i += 16) {
        final edge = point(i);
        path.lineTo(edge.dx, edge.dy);
      }
      for (var i = end - 8; i >= offset; i -= 16) {
        final edge = point(i);
        path.lineTo(edge.dx, edge.dy);
      }
      path.close();
      offset = end;
    }
  }
  ReplayRoads.surface(ByteData data) : hasSurface = true {
    if (data.lengthInBytes <= 4 ||
        data.getUint32(0) != 0x52445331 ||
        (data.lengthInBytes - 4) % 48 != 0) {
      throw const FormatException('Invalid replay surface');
    }
    const projection = MapProjection.fh6;
    for (var offset = 4; offset < data.lengthInBytes; offset += 48) {
      double value(int index) =>
          data.getFloat32(offset + index * 4, Endian.little);
      Offset point(int index) =>
          projection.toMap(value(index), value(index + 1));
      Offset lateral(int index) =>
          Offset(value(index), -value(index + 1)) * projection.scale;
      final a = point(0), b = point(2), c = point(4), d = point(6);
      final left = lateral(8), right = lateral(10);
      // A linearly varying transverse vector expressed in the cubic basis.
      final u = (left * 2 + right) / 3, v = (left + right * 2) / 3;
      final path = _tiles.putIfAbsent((
        (a.dx / 64).floor(),
        (a.dy / 64).floor(),
      ), Path.new);
      path.moveTo(a.dx + left.dx, a.dy + left.dy);
      path.cubicTo(
        b.dx + u.dx,
        b.dy + u.dy,
        c.dx + v.dx,
        c.dy + v.dy,
        d.dx + right.dx,
        d.dy + right.dy,
      );
      path.lineTo(d.dx - right.dx, d.dy - right.dy);
      path.cubicTo(
        c.dx - v.dx,
        c.dy - v.dy,
        b.dx - u.dx,
        b.dy - u.dy,
        a.dx - left.dx,
        a.dy - left.dy,
      );
      path.close();
    }
  }
  ReplayRoads(RoadGraph graph, MapProjection projection) : hasSurface = false {
    final points = [for (final p in graph.points) projection.toMap(p.x, p.z)];
    final seen = <(int, int)>{};
    for (final segment in graph.segments) {
      final i = segment.from, j = segment.to;
      if (!seen.add((math.min(i, j), math.max(i, j)))) continue;
      final a = points[i], b = points[j];
      final path = _tiles.putIfAbsent((
        (a.dx / 64).floor(),
        (a.dy / 64).floor(),
      ), Path.new);
      path.moveTo(a.dx, a.dy);
      path.lineTo(b.dx, b.dy);
    }
  }
  late final _paths = [
    for (final path in _tiles.values) (path.getBounds().inflate(1), path),
  ];
  void paint(Canvas canvas, Rect viewport, double scale) {
    final paint = Paint()
      ..style = hasSurface ? PaintingStyle.fill : PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = hasSurface ? const Color(0xff707980) : const Color(0xff929ba3)
      ..strokeWidth = (scale * .085).clamp(.8, 4.0) / scale;
    for (final (bounds, path) in _paths) {
      if (bounds.overlaps(viewport)) {
        canvas.drawPath(path, paint);
      }
    }
  }
}

class ReplayTrackPainter extends CustomPainter {
  final ReplayTrack track;
  final int index;
  final ui.Image? map;
  final ReplayRoads? roads;
  final ReplayTrack? overlay;
  final int otherIndex;
  final double fraction, otherFraction;
  static const primary = Color(0xff42aeff), comparison = Color(0xffffd447);
  double get lineWidth => 2.8 / math.pow(zoom, .28).clamp(1.0, 2.5);
  Offset? get vehicle => track.position(index, fraction);
  Offset? get otherVehicle => overlay?.position(otherIndex, otherFraction);
  final bool follow;
  final double zoom;
  ReplayTrackPainter(
    this.track,
    this.index,
    this.map, {
    this.roads,
    this.overlay,
    this.otherIndex = -1,
    this.fraction = 0,
    this.otherFraction = 0,
    this.follow = false,
    this.zoom = 1,
  });
  static const colors = [
    Color(0xffc2ccd4),
    Color(0xff41f5b0),
    Color(0xffff7456),
  ];
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = appSurface);
    final bounds = overlay == null
        ? track.bounds
        : track.bounds.expandToInclude(overlay!.bounds);
    final scale =
        math.min(
          math.max(1, size.width - 24) / bounds.width,
          math.max(1, size.height - 94) / bounds.height,
        ) *
        zoom;
    final center = follow ? vehicle ?? bounds.center : bounds.center;
    canvas.translate(size.width / 2, size.height / 2 + 7);
    canvas.scale(scale);
    canvas.translate(-center.dx, -center.dy);
    if (map != null) {
      const area = Rect.fromLTWH(0, 0, 1024, 1024);
      canvas.drawImageRect(
        map!,
        Rect.fromLTWH(0, 0, map!.width.toDouble(), map!.height.toDouble()),
        area,
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.drawRect(area, Paint()..color = Colors.black54);
    }
    roads?.paint(
      canvas,
      Rect.fromCenter(
        center: center.translate(0, -7 / scale),
        width: size.width / scale,
        height: size.height / scale,
      ).inflate(4 / scale),
      scale,
    );
    void stroke(Path path, Color color, double width) {
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..strokeWidth = width / scale
          ..color = color,
      );
    }

    final second = overlay;
    if (second == null) {
      stroke(track.path, Colors.black87, lineWidth * 1.8);
      for (var i = 0; i < track.paths.length; i++) {
        stroke(track.paths[i], colors[i], lineWidth);
      }
    } else {
      // Keep a blue edge visible where both lines coincide.
      stroke(track.path, Colors.black87, lineWidth * 2.4);
      stroke(second.path, Colors.black87, lineWidth * 1.65);
      stroke(track.path, primary, lineWidth * 1.7);
      stroke(second.path, comparison, lineWidth);
    }
    final start = track.start;
    if (start != null) {
      canvas.drawCircle(start, 3 / scale, Paint()..color = Colors.white);
    }
    void marker(Offset? point, Color color) {
      if (point == null) return;
      canvas.drawCircle(point, 10 / scale, Paint()..color = Colors.black45);
      canvas.drawCircle(point, 7 / scale, Paint()..color = Colors.white);
      canvas.drawCircle(point, 5 / scale, Paint()..color = color);
    }

    marker(otherVehicle, comparison);
    marker(vehicle, second == null ? raceCyan : primary);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ReplayTrackPainter old) =>
      old.roads != roads ||
      old.track != track ||
      old.index != index ||
      old.map != map ||
      old.overlay != overlay ||
      old.otherIndex != otherIndex ||
      old.fraction != fraction ||
      old.otherFraction != otherFraction ||
      old.zoom != zoom ||
      old.follow != follow;
}

/// Draw once in a centred 100-unit square. Only the parent transform moves.
class _SteeringWheelPainter extends CustomPainter {
  const _SteeringWheelPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.shortestSide / 100);

    const black = Color(0xff11161c);
    const silver = Color(0xffbbc7d0);
    final metal = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xfff2f6fa), silver, Color(0xff667787), silver],
        stops: [0, .24, .68, 1],
      ).createShader(const Rect.fromLTRB(-42, -12, 42, 41));
    final ink = Paint()..color = black;

    // Three swept spokes, with a cutout in the lower fork.
    final spokes = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(-41, -11)
      ..quadraticBezierTo(0, -5, 41, -11)
      ..lineTo(39, 5)
      ..cubicTo(15, 6, 9, 13, 9, 40)
      ..lineTo(-9, 40)
      ..cubicTo(-9, 13, -15, 6, -39, 5)
      ..close()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-4, 19, 4, 31),
          const Radius.circular(3),
        ),
      );
    canvas.drawPath(spokes, metal);
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.scale(side, 1);
      canvas.drawPath(
        Path()
          ..moveTo(16, -5)
          ..lineTo(37, -7)
          ..lineTo(37, 1)
          ..lineTo(17, 4)
          ..close(),
        ink,
      );
      canvas.restore();
    }

    // A flattened rim and thumb rests stay inside the rotation envelope.
    final rim = Path()
      ..moveTo(-16, 40)
      ..cubicTo(-30, 40, -43, 21, -43, 0)
      ..cubicTo(-43, -24, -24, -43, 0, -43)
      ..cubicTo(24, -43, 43, -24, 43, 0)
      ..cubicTo(43, 21, 30, 40, 16, 40)
      ..close();
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13
      ..color = silver;
    canvas.drawPath(rim, edge);
    canvas.drawPath(
      rim,
      edge
        ..strokeWidth = 10
        ..color = black,
    );
    canvas.drawPath(
      rim,
      edge
        ..strokeWidth = 6
        ..color = const Color(0xff39434d),
    );
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.scale(side, 1);
      canvas.drawPath(
        Path()
          ..moveTo(37, -25)
          ..quadraticBezierTo(30, -20, 34, -12)
          ..quadraticBezierTo(38, 0, 32, 18)
          ..lineTo(43, 24)
          ..quadraticBezierTo(54, 0, 42, -25)
          ..close(),
        ink,
      );
      canvas.drawLine(
        const Offset(39, -20),
        const Offset(44, -12),
        edge
          ..strokeWidth = 3
          ..color = const Color(0xff667787),
      );
      canvas.restore();
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-5, -50, 5, -36),
        const Radius.circular(1.5),
      ),
      Paint()..color = raceCyan,
    );
    canvas.drawCircle(Offset.zero, 17, ink);
    canvas.drawCircle(Offset.zero, 14, metal);
    canvas.drawCircle(Offset.zero, 11, ink);
    canvas.drawCircle(Offset.zero, 6, Paint()..color = const Color(0xff46515d));
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SteeringWheelPainter old) => false;
}
