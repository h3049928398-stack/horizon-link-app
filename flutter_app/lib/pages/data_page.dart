import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../app_controller.dart';
import '../core/car_catalog.dart';
import '../core/horizon_game.dart';
import '../services/car_thumbnail.dart';
import '../widgets/app_theme.dart';
import '../widgets/app_menu.dart';
import '../widgets/ios_options.dart';
import '../widgets/liquid_glass.dart';
import '../widgets/vehicle_image_stage.dart';
import 'telemetry_page.dart';
import 'workshop_page.dart';
import 'tuning_page.dart';
import 'vehicle_detail_page.dart';

enum _DrivingSort {
  longest('时长从长到短'),
  shortest('时长从短到长'),
  name('按车辆名称');

  const _DrivingSort(this.label);
  final String label;
}

class DataPage extends StatefulWidget {
  const DataPage({super.key, required this.app, required this.active});

  final AppController app;
  final bool active;

  @override
  State<DataPage> createState() => _DataPageState();
}

class _DataPageState extends State<DataPage> {
  final _catalogs = <HorizonGame, Future<CarCatalog>>{};
  final _brandByGame = <HorizonGame, String>{};
  bool _showsStats = false;
  _DrivingSort _sort = _DrivingSort.longest;

  void _closeStats() => setState(() {
    _showsStats = false;
    _catalogs.clear();
  });

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return const SizedBox.shrink();

    final app = widget.app;
    final times = app.drivingTimes;
    return PopScope<Object?>(
      canPop: !_showsStats,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _showsStats) _closeStats();
      },
      child: _showsStats
          ? _stats(context, app, times)
          : _overview(context, times),
    );
  }

  Widget _overview(BuildContext context, Map<int, Duration> times) {
    var total = Duration.zero;
    var carCount = 0;
    for (final time in times.values) {
      if (time <= Duration.zero) continue;
      total += time;
      carCount++;
    }
    final summary = AppGroup(
      children: [
        _Summary('累计驾驶', _duration(context, total), featured: true),
        const Divider(indent: 18, endIndent: 18),
        _Summary('开过的车', _carCount(context, carCount)),
      ],
    );
    final entries = AppGroup(
      children: [
        _DataEntry(
          key: const ValueKey('open-driving-stats'),
          icon: Icons.directions_car_outlined,
          title: '驾驶统计',
          subtitle: '查看车型、品牌和驾驶时长',
          onTap: () => setState(() => _showsStats = true),
        ),
        const Divider(indent: 48, endIndent: 16),
        _DataEntry(
          key: const ValueKey('open-data-telemetry'),
          icon: Icons.show_chart_rounded,
          title: '驾驶遥测',
          subtitle: '记录、曲线与轨迹回放',
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => TelemetryPage(app: widget.app)),
          ),
        ),
        const Divider(indent: 48, endIndent: 16),
        _DataEntry(
          key: const ValueKey('open-tuning'),
          icon: Icons.tune_rounded,
          title: '车辆调校',
          subtitle: '计算参数与管理本地方案',
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute(builder: (_) => TuningPage(widget.app)),
          ),
        ),
        const Divider(indent: 48, endIndent: 16),
        _DataEntry(
          key: const ValueKey('open-workshop'),
          icon: Icons.palette_outlined,
          title: '创意工坊',
          subtitle: '车辆调校与涂装分享代码',
          onTap: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => WorkshopPage(
                game: widget.app.game,
                api: widget.app.workshop,
                app: widget.app,
              ),
            ),
          ),
        ),
      ],
    );
    final largeText = MediaQuery.textScalerOf(context).scale(16) > 23;
    return ListView(
      key: const ValueKey('data-overview'),
      padding: EdgeInsets.fromLTRB(
        appGutter,
        12,
        appGutter,
        _bottomPadding(context),
      ),
      children: [
        if (largeText) entries else summary,
        const SizedBox(height: 22),
        if (largeText) summary else entries,
      ],
    );
  }

  Widget _stats(
    BuildContext context,
    AppController app,
    Map<int, Duration> times,
  ) {
    final grid = app.settings.drivingGrid;
    final game = app.game;
    final language = app.settings.language;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Row(
            children: [
              IconButton(
                key: const ValueKey('back-to-data-overview'),
                tooltip: context.tr('返回数据总览'),
                onPressed: _closeStats,
                icon: const Icon(Icons.arrow_back_ios_new_rounded),
              ).forChoice(context, false, 'chevron.backward'),
              Expanded(
                child: Semantics(
                  header: true,
                  child: LText(
                    '驾驶统计',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
              ),
              IconButton(
                key: const ValueKey('driving-stats-layout'),
                tooltip: context.tr(grid ? '切换至紧凑列表' : '切换至双列车库'),
                onPressed: () => setState(
                  () => app.updateSettings(
                    (settings) => settings.drivingGrid = !grid,
                  ),
                ),
                icon: Icon(
                  grid ? Icons.view_list_rounded : Icons.grid_view_rounded,
                ),
              ).forChoice(
                context,
                false,
                grid ? 'list.bullet' : 'square.grid.2x2',
              ),
            ],
          ),
        ),
        Expanded(
          child: times.values.any((time) => time > Duration.zero)
              ? FutureBuilder<CarCatalog>(
                  key: ValueKey(game),
                  future: _catalogs.putIfAbsent(
                    game,
                    () => CarCatalog.load(game),
                  ),
                  builder: (context, snapshot) => _vehicles(
                    context,
                    times,
                    game,
                    language,
                    snapshot.data,
                    grid,
                    catalogFailed: snapshot.hasError,
                  ),
                )
              : ListView(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    0,
                    16,
                    _bottomPadding(context),
                  ),
                  children: [
                    _filters(context, game, const [], null),
                    const SizedBox(height: 24),
                    const _EmptyStats(),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _vehicles(
    BuildContext context,
    Map<int, Duration> times,
    HorizonGame game,
    String language,
    CarCatalog? catalog,
    bool grid, {
    required bool catalogFailed,
  }) {
    final cars = [
      for (final MapEntry(:key, :value) in times.entries)
        if (value > Duration.zero) _DrivenCar(key, value, catalog?[key]),
    ];
    final brands = {
      for (final car in cars)
        if (car.brand.isNotEmpty) car.brand,
    }.toList()..sort(_compareNames);
    final brandLabels = {
      for (final car in cars)
        if (car.brand.isNotEmpty) car.brand: car.entry!.brandFor(language),
    };
    final identityCounts = <(String, String), int>{};
    for (final car in cars) {
      identityCounts.update(
        car.identity(language),
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }

    final preferredBrand = _brandByGame[game];
    final brand = brands.contains(preferredBrand) ? preferredBrand : null;
    if (brand != null) cars.removeWhere((car) => car.brand != brand);
    cars.sort((a, b) {
      final order = switch (_sort) {
        _DrivingSort.longest => b.time.compareTo(a.time),
        _DrivingSort.shortest => a.time.compareTo(b.time),
        _DrivingSort.name => 0,
      };
      if (order != 0) return order;
      final names = _compareNames(a.name(language), b.name(language));
      return names != 0 ? names : a.ordinal.compareTo(b.ordinal);
    });

    return CustomScrollView(
      key: PageStorageKey((game, grid)),
      scrollCacheExtent: const ScrollCacheExtent.pixels(0),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          sliver: SliverToBoxAdapter(
            child: _filters(
              context,
              game,
              brands,
              brand,
              brandLabels: brandLabels,
            ),
          ),
        ),
        if (catalogFailed)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: LText(
                '车辆资料加载失败',
                style: TextStyle(color: context.appMuted),
              ),
            ),
          ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, _bottomPadding(context)),
          sliver: SliverList.builder(
            key: ValueKey(grid ? 'driving-stats-grid' : 'driving-stats-list'),
            itemCount: grid ? (cars.length + 1) ~/ 2 : cars.length,
            itemBuilder: (context, row) {
              Widget card(int index) {
                final car = cars[index];
                return _VehicleCard(
                  key: ValueKey((game, car.ordinal)),
                  car: car,
                  game: game,
                  language: language,
                  grid: grid,
                  showOrdinal: identityCounts[car.identity(language)]! > 1,
                  onTap: () => Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => VehicleDetailPage(
                        app: widget.app,
                        game: game,
                        ordinal: car.ordinal,
                      ),
                    ),
                  ),
                );
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: grid
                    ? IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(child: card(row * 2)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: row * 2 + 1 < cars.length
                                  ? card(row * 2 + 1)
                                  : const SizedBox.shrink(),
                            ),
                          ],
                        ),
                      )
                    : card(row),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _filters(
    BuildContext context,
    HorizonGame game,
    List<String> brands,
    String? selectedBrand, {
    Map<String, String> brandLabels = const {},
  }) {
    final brand = _Filter<String>(
      pickerKey: const ValueKey('driving-brand'),
      label: '品牌',
      value: selectedBrand ?? '',
      options: {
        '': context.tr('全部品牌'),
        for (final name in brands) name: brandLabels[name] ?? name,
      },
      onChanged: brands.isEmpty
          ? null
          : (brand) => setState(() {
              if (brand.isEmpty) {
                _brandByGame.remove(game);
              } else {
                _brandByGame[game] = brand;
              }
            }),
    );
    final order = _Filter<_DrivingSort>(
      pickerKey: const ValueKey('driving-sort'),
      label: '排序',
      value: _sort,
      options: {
        for (final item in _DrivingSort.values) item: context.tr(item.label),
      },
      onChanged: (order) => setState(() => _sort = order),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 275 ||
            MediaQuery.textScalerOf(context).scale(13) > 20) {
          return Column(children: [brand, const SizedBox(height: 8), order]);
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: brand),
            const SizedBox(width: 10),
            Expanded(child: order),
          ],
        );
      },
    );
  }
}

int _compareNames(String a, String b) =>
    a.toLowerCase().compareTo(b.toLowerCase());

double _bottomPadding(BuildContext context) =>
    16 + LiquidGlass.bottomClearanceOf(context);

bool _isEnglish(BuildContext context) =>
    Localizations.of<AppCopy>(context, AppCopy)?.language == 'en';

String _duration(BuildContext context, Duration duration) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  if (_isEnglish(context)) {
    if (hours > 0) return '$hours h $minutes min';
    return minutes > 0 ? '$minutes min' : '${duration.inSeconds} s';
  }
  if (hours > 0) return '$hours 时 $minutes 分';
  return minutes > 0 ? '$minutes 分' : '${duration.inSeconds} 秒';
}

String _carCount(BuildContext context, int count) =>
    _isEnglish(context) ? count.toString() : '$count 辆';

class _DrivenCar {
  const _DrivenCar(this.ordinal, this.time, this.entry);

  final int ordinal;
  final Duration time;
  final CarCatalogEntry? entry;

  String get brand => entry?.brand ?? '';
  String name(String language) => entry?.nameFor(language) ?? '#$ordinal';
  (String, String) identity(String language) => (brand, name(language));
}

class _Summary extends StatelessWidget {
  const _Summary(this.label, this.value, {this.featured = false});

  final String label;
  final String value;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    final caption = LText(label, style: TextStyle(color: context.appMuted));
    final readout = Text(value, style: _timeStyle(context, featured ? 37 : 21));
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 18,
        vertical: featured ? 20 : 13,
      ),
      child: featured
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [caption, const SizedBox(height: 6), readout],
            )
          : Row(
              children: [
                Expanded(child: caption),
                const SizedBox(width: 12),
                Flexible(child: readout),
              ],
            ),
    );
  }
}

class _DataEntry extends StatelessWidget {
  const _DataEntry({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: LText(title),
    subtitle: LText(subtitle, style: TextStyle(color: context.appMuted)),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}

class _Filter<T> extends StatelessWidget {
  const _Filter({
    required this.pickerKey,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final Key pickerKey;
  final String label;
  final T value;
  final Map<T, String> options;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      LText(label, style: TextStyle(fontSize: 12, color: context.appMuted)),
      const SizedBox(height: 4),
      Material(
        color: context.appSurface,
        shape: context.panelShape(10, side: BorderSide(color: context.appLine)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9),
          child: AppMenu<T>(
            key: pickerKey,
            name: context.tr(label),
            value: value,
            expanded: true,
            options: [
              for (final entry in options.entries) (entry.key, entry.value),
            ],
            onChanged: onChanged,
          ),
        ),
      ),
    ],
  );
}

class _EmptyStats extends StatelessWidget {
  const _EmptyStats();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Column(
      children: [
        Icon(Icons.directions_car_outlined, size: 32, color: context.appMuted),
        const SizedBox(height: 8),
        const LText('暂无驾驶统计'),
        const SizedBox(height: 4),
        LText(
          '开始驾驶并接收游戏遥测后，车辆会显示在这里。',
          textAlign: TextAlign.center,
          style: TextStyle(color: context.appMuted),
        ),
      ],
    ),
  );
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({
    super.key,
    required this.car,
    required this.game,
    required this.language,
    required this.grid,
    required this.showOrdinal,
    required this.onTap,
  });

  final _DrivenCar car;
  final HorizonGame game;
  final String language;
  final bool grid;
  final bool showOrdinal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final art = ExcludeSemantics(
      child: VehicleImageStage(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: grid ? 5 : 2),
          child: CarThumbnail(
            game: game,
            ordinal: car.ordinal,
            enabled: car.entry?.hasThumbnail ?? false,
          ),
        ),
      ),
    );
    final carDetail = [
      if (car.brand.isNotEmpty) car.entry!.brandFor(language),
      if (showOrdinal) '#${car.ordinal}',
    ].join(' · ');
    final identity = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          car.name(language),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        if (carDetail.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            carDetail,
            style: TextStyle(fontSize: 12, color: context.appMuted),
          ),
        ],
      ],
    );
    final time = Text(
      _duration(context, car.time),
      style: _timeStyle(context, 14),
    );
    return Material(
      color: context.appSurface,
      shape: context.panelShape(12, side: BorderSide(color: context.appLine)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: grid
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AspectRatio(aspectRatio: 1.82, child: art),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(11, 8, 11, 11),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [identity, const SizedBox(height: 5), time],
                    ),
                  ),
                ],
              )
            : Padding(
                padding: const EdgeInsets.all(9),
                child: Row(
                  children: [
                    SizedBox(
                      width: 78,
                      height: 48,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: art,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(child: identity),
                    const SizedBox(width: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 105),
                      child: time,
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

TextStyle _timeStyle(BuildContext context, double size) => TextStyle(
  color: context.appAccentText,
  fontSize: size,
  fontWeight: FontWeight.w700,
  fontFeatures: const [FontFeature.tabularFigures()],
);
