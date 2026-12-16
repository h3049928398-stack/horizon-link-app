import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../core/car_catalog.dart';
import '../core/horizon_game.dart';
import '../services/car_thumbnail.dart';
import '../widgets/app_theme.dart';
import '../widgets/ios_options.dart';
import '../widgets/vehicle_image_stage.dart';

class VehicleDetailPage extends StatefulWidget {
  const VehicleDetailPage({
    super.key,
    required this.app,
    required this.game,
    required this.ordinal,
  });

  final AppController app;
  final HorizonGame game;
  final int ordinal;

  @override
  State<VehicleDetailPage> createState() => _VehicleDetailPageState();
}

class _VehicleDetailPageState extends State<VehicleDetailPage> {
  late final _catalog = CarCatalog.load(widget.game);
  late int _revision;

  @override
  void initState() {
    super.initState();
    _revision = widget.app.drivingStatsRevision;
    widget.app.addListener(_changed);
  }

  void _changed() {
    if (_revision == widget.app.drivingStatsRevision || !mounted) return;
    _revision = widget.app.drivingStatsRevision;
    setState(() {});
  }

  @override
  void dispose() {
    widget.app.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final english = app.settings.language == 'en';
    String copy(String zh, String en) => english ? en : zh;
    final unknown = copy('暂无数据', 'No data yet');
    final detail = app.drivingDetailsFor(widget.game, widget.ordinal);
    final config = detail?.configuration;
    final drive = switch (config?.drivetrainType) {
      0 => copy('前轮驱动（FWD）', 'Front-wheel drive (FWD)'),
      1 => copy('后轮驱动（RWD）', 'Rear-wheel drive (RWD)'),
      2 => copy('四轮驱动（AWD）', 'All-wheel drive (AWD)'),
      _ => unknown,
    };
    return Scaffold(
      key: const ValueKey('vehicle-detail'),
      appBar: AppBar(
        title: Text(copy('车辆详情', 'Vehicle details')),
        leading: IconButton(
          tooltip: copy('返回驾驶统计', 'Back to driving stats'),
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_ios_new_rounded),
        ).forChoice(context, false, 'chevron.backward'),
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: FutureBuilder<CarCatalog>(
              future: _catalog,
              builder: (context, snapshot) {
                final car = snapshot.data?[widget.ordinal];
                return ListView(
                  padding: const EdgeInsets.fromLTRB(
                    appGutter,
                    10,
                    appGutter,
                    28,
                  ),
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        car?.nameFor(app.settings.language) ??
                            '#${widget.ordinal}',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                    ),
                    const SizedBox(height: 5),
                    DefaultTextStyle.merge(
                      style: TextStyle(color: context.appMuted),
                      child: Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        children: [
                          if (car?.brand.isNotEmpty == true)
                            Text(car!.brandFor(app.settings.language)),
                          Text(
                            '${widget.game.label} · ${copy('车辆编号', 'Car ID')} #${widget.ordinal}',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Semantics(
                      image: true,
                      label: copy('车辆图片', 'Car image'),
                      child: ExcludeSemantics(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(13),
                          child: VehicleImageStage(
                            child: AspectRatio(
                              aspectRatio: 1.55,
                              child: CarThumbnail(
                                game: widget.game,
                                ordinal: widget.ordinal,
                                enabled: car?.hasThumbnail ?? false,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    AppGroup(
                      children: [
                        _DetailValue(
                          label: copy('累计驾驶时间', 'Total driving time'),
                          value: _exactTime(
                            app.drivingTimeFor(widget.game, widget.ordinal),
                            english,
                          ),
                          accent: true,
                        ),
                        const Divider(indent: 14, endIndent: 14),
                        _DetailValue(
                          label: copy('连续最长驾驶时间', 'Longest continuous drive'),
                          value: detail?.longest == null
                              ? unknown
                              : _exactTime(detail!.longest!, english),
                          accent: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      copy(
                        '仅累计本应用收到的有效行驶遥测，显示到秒。停车、暂停、断流、回溯、换车或切后台会结束连续驾驶。',
                        'Counts valid moving telemetry received by this app, shown to the second. Stopping, pausing, loss of data, rewinding, changing cars or backgrounding ends a continuous drive.',
                      ),
                      style: TextStyle(fontSize: 12, color: context.appMuted),
                    ),
                    const SizedBox(height: 22),
                    Semantics(
                      header: true,
                      child: Text(
                        copy('最近驾驶配置', 'Last driven configuration'),
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(height: 8),
                    AppGroup(
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _DetailValue(
                                label: copy('性能等级', 'Performance class'),
                                value:
                                    config?.classLabel(widget.game) ?? unknown,
                              ),
                            ),
                            Expanded(
                              child: _DetailValue(
                                label: copy('性能指数', 'Performance index'),
                                value: config?.pi?.toString() ?? unknown,
                              ),
                            ),
                          ],
                        ),
                        const Divider(indent: 14, endIndent: 14),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _DetailValue(
                                label: copy('驱动方式', 'Drivetrain'),
                                value: drive,
                              ),
                            ),
                            Expanded(
                              child: _DetailValue(
                                label: copy('发动机气缸数', 'Cylinder count'),
                                value:
                                    config?.numCylinders?.toString() ?? unknown,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      copy(
                        '来自最近一次有效行驶遥测，改装后会随新数据更新。缺少历史数据时不推测配置或最长时长；气缸数为 0 时保留游戏上报值。',
                        'From the latest valid moving telemetry; updated after a tune is driven. Missing historical configuration and longest times are not inferred. A cylinder count of 0 is kept as reported by the game.',
                      ),
                      style: TextStyle(fontSize: 12, color: context.appMuted),
                    ),
                    if (snapshot.hasError) ...[
                      const SizedBox(height: 8),
                      Text(
                        copy('车辆资料加载失败', 'Vehicle catalog unavailable'),
                        style: TextStyle(color: context.appMuted),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

String _exactTime(Duration duration, bool english) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  final seconds = duration.inSeconds.remainder(60);
  return english
      ? '$hours h $minutes min $seconds s'
      : '$hours 时 $minutes 分 $seconds 秒';
}

class _DetailValue extends StatelessWidget {
  const _DetailValue({
    required this.label,
    required this.value,
    this.accent = false,
  });
  final String label, value;
  final bool accent;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 13, color: context.appMuted)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: accent ? 22 : 17,
            fontWeight: FontWeight.w600,
            color: accent ? context.appAccentText : null,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    ),
  );
}
