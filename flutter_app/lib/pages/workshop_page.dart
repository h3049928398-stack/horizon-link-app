import 'dart:io' show Platform;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter/material.dart';

import 'privacy_page.dart';

import 'package:flutter/services.dart';

import '../core/car_catalog.dart';
import '../core/car_model_years.dart';
import '../core/brand_emblem.dart';
import '../widgets/brand_emblem.dart';
import '../core/horizon_game.dart';
import '../core/workshop.dart';
import '../services/workshop.dart';
import '../services/workshop_image.dart';
import '../widgets/app_theme.dart';
import '../widgets/app_menu.dart';

part 'workshop_login.dart';
part 'workshop_editor.dart';
part 'workshop_profile.dart';
part 'workshop_filter.dart';
part 'workshop_details.dart';

String _kind(Kind k) => k == Kind.tune ? '车辆调校' : '车辆涂装';
String _error(Object? e) => switch (e) {
  WorkshopError.auth => '请重新登录',
  WorkshopError.gameIdUnavailable => '服务暂未支持游戏 ID 投稿，请使用分享代码',
  WorkshopError.invalid => '请检查输入内容',
  WorkshopThrottle(:final seconds) => '操作频繁，请稍后重试 ($seconds s)',
  WorkshopError.forbidden => '无法操作',
  WorkshopError.conflict => '请检查重复投稿或刷新后重试',
  WorkshopError.stale => '作品已更新，请刷新后重试',
  WorkshopError.missing => '作品已不可用',
  WorkshopError.rateLimited => '操作频繁，请稍后重试',
  WorkshopError.unavailable => '创意工坊暂未开放',
  _ => '加载失败，请检查网络后重试',
};
void _message(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..removeCurrentSnackBar()
    ..showSnackBar(SnackBar(content: LText(text)));
}

Future<T?> _open<T>(BuildContext context, Widget page) =>
    Navigator.of(context).push<T>(MaterialPageRoute(builder: (_) => page));

Widget tuneCarName(HorizonGame game, int id) => _CarText(game, id);
Widget tuningVehicle(
  HorizonGame game,
  int? car,
  void Function(HorizonGame, int?) change,
) => _Vehicle(game, car, (g, id, _) => change(g, id));

typedef TuneSeed = ({TuneType type, String name, int? pi});
Future<void> postTune(
  BuildContext context,
  WorkshopApi? api,
  HorizonGame game,
  int car,
  TuneSeed seed,
) async {
  try {
    if (api == null || !await api.available()) {
      if (context.mounted) _message(context, '创意工坊暂未开放');
      return;
    }
    if (!context.mounted) return;
    if (!api.signedIn && await _open<bool>(context, _Login(api)) != true) {
      return;
    }
    if (context.mounted) {
      await _open<void>(
        context,
        _Editor(api, game, Kind.tune, car, seed: seed),
      );
    }
  } catch (e) {
    if (context.mounted) _message(context, _error(e));
  }
}

class WorkshopPage extends StatefulWidget {
  const WorkshopPage({
    super.key,
    required this.game,
    this.api,
    this.mine = false,
  });
  final HorizonGame game;
  final WorkshopApi? api;
  final bool mine;
  @override
  State<WorkshopPage> createState() => _WorkshopPageState();
}

class _WorkshopPageState extends State<WorkshopPage> {
  WorkshopApi? get api => widget.api;
  late HorizonGame game = widget.game;
  Kind kind = Kind.tune;
  int? car;
  String? performance;
  TuneType? tuneType;
  CarCatalogEntry? brand;
  final search = TextEditingController();
  String query = '';
  final items = <Work>[];
  String? next, problem;
  bool failedRefresh = false;
  bool ready = false, loading = false;
  int sequence = 0;
  @override
  void initState() {
    super.initState();
    api?.addListener(_serviceChanged);
    _load();
  }

  void _serviceChanged() {
    if (widget.mine && api?.signedIn != true) {
      sequence++;
      setState(() {
        ready = false;
        loading = false;
        problem = _error(WorkshopError.auth);
        items.clear();
        next = null;
      });
    } else {
      _load();
    }
  }

  @override
  void dispose() {
    api?.removeListener(_serviceChanged);
    search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false, bool refresh = false}) async {
    final changeBatch = refresh && !widget.mine;
    final cursor = more || changeBatch ? next : null;
    final previous = changeBatch ? items.firstOrNull?.id : null;
    final ticket = ++sequence;
    setState(() {
      loading = true;
      problem = null;
      if (!more && !changeBatch) {
        items.clear();
        next = null;
      }
    });
    try {
      final service = api;
      if (service == null || !await service.available()) {
        if (mounted && ticket == sequence) {
          setState(() {
            ready = false;
            items.clear();
            next = null;
          });
        }
        return;
      }
      if (!mounted || ticket != sequence) return;
      ready = true;
      final filters = widget.mine
          ? const WorkQuery.mine()
          : WorkQuery(
              game,
              kind,
              ordinal: car,
              tuneType: tuneType,
              performance: performance,
              brand: brand?.brand,
              search: query,
            );
      var result = await service.list(filters, cursor: cursor);
      if (!mounted || ticket != sequence) return;
      if (changeBatch && cursor != null && result.items.isEmpty) {
        result = await service.list(filters);
      }
      if (!mounted || ticket != sequence) return;
      if (!more) items.clear();
      final seen = items.map((w) => w.id).toSet();
      items.addAll(
        result.items.where((w) => (widget.mine || w.visible) && seen.add(w.id)),
      );
      if (changeBatch && items.length > 1) {
        items.shuffle();
        if (items.first.id == previous) items.add(items.removeAt(0));
      }
      next = result.next;
    } catch (e) {
      if (mounted && ticket == sequence) {
        failedRefresh = changeBatch;
        problem = _error(e);
        if (e == WorkshopError.unavailable || e == WorkshopError.auth) {
          ready = false;
          items.clear();
          next = null;
        }
      }
    } finally {
      if (mounted && ticket == sequence) setState(() => loading = false);
    }
  }

  Future<void> _personal(bool post) async {
    final service = api!;
    if (!service.signedIn &&
        await _open<bool>(context, _Login(service)) != true) {
      return;
    }
    if (!mounted) return;
    await _open<void>(
      context,
      post
          ? _Editor(service, game, kind, car)
          : WorkshopPage(game: game, api: service, mine: true),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final service = api;
    return Scaffold(
      appBar: AppBar(
        title: LText(widget.mine ? '我的作品' : '创意工坊'),
        actions: [
          if (ready && !widget.mine)
            IconButton(
              tooltip: context.tr('我的作品'),
              icon: const Icon(Icons.folder_open_outlined),
              onPressed: () => _personal(false),
            ),
        ],
      ),
      body: SafeArea(
        child: !ready
            ? Center(
                child: loading
                    ? const CircularProgressIndicator()
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.palette_outlined,
                            size: 48,
                            color: context.appMuted,
                          ),
                          const SizedBox(height: 16),
                          LText(problem ?? '创意工坊暂未开放'),
                          if (problem != null)
                            TextButton(
                              onPressed: _load,
                              child: const LText('重试'),
                            ),
                        ],
                      ),
              )
            : RefreshIndicator(
                onRefresh: () => _load(refresh: true),
                child: ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(
                    appGutter,
                    8,
                    appGutter,
                    32,
                  ),
                  itemCount: items.length + 2,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (service is WorkshopMock)
                            const Padding(
                              padding: EdgeInsets.only(bottom: 12),
                              child: LText('开发模拟 · 数据仅在本次运行中保留'),
                            ),
                          if (!widget.mine) ...[
                            _Category(kind, (k) {
                              if (kind != k) {
                                performance = null;
                                tuneType = null;
                              }
                              kind = k;
                              _load();
                            }),
                            const SizedBox(height: 12),
                            _Vehicle(
                              game,
                              car,
                              (g, id, selectedBrand) {
                                brand = selectedBrand;
                                if (game != g) performance = null;
                                game = g;
                                car = id;
                                _load();
                              },
                              filter: true,
                              typeMenu: kind == Kind.tune
                                  ? AppMenu<String>(
                                      key: const ValueKey('filter-tune-type'),
                                      name: context.tr('调校类型'),
                                      value: tuneType?.name ?? '',
                                      expanded: true,
                                      textStyle: _filterStyle(context),
                                      options: [
                                        (
                                          '',
                                          context.tr(
                                            tuneType == null ? '调校类型' : '全部类型',
                                          ),
                                        ),
                                        for (final type in TuneType.values)
                                          (type.name, context.tr(type.label)),
                                      ],
                                      onChanged: (value) {
                                        tuneType = TuneType.parse(value);
                                        _load();
                                      },
                                    )
                                  : null,
                              performanceMenu: kind == Kind.tune
                                  ? _PerformanceMenu(game, performance, (
                                      value,
                                    ) {
                                      performance = value;
                                      _load();
                                    }, filter: true)
                                  : null,
                              brand: brand,
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: search,
                              maxLength: 60,
                              textInputAction: TextInputAction.search,
                              onSubmitted: (s) {
                                query = s.trim();
                                _load();
                              },
                              decoration: InputDecoration(
                                counterText: '',
                                labelText: context.tr('名称、分享代码或游戏 ID'),
                                prefixIcon: IconButton(
                                  tooltip: context.tr('搜索'),
                                  icon: const Icon(Icons.search),
                                  onPressed: () {
                                    query = search.text.trim();
                                    _load();
                                  },
                                ),
                                suffixIcon: IconButton(
                                  tooltip: context.tr('清空'),
                                  icon: const Icon(Icons.close),
                                  onPressed: () {
                                    search.clear();
                                    query = '';
                                    _load();
                                  },
                                ),
                              ),
                            ),
                          ],
                        ],
                      );
                    }
                    if (index <= items.length) {
                      final w = items[index - 1];
                      return Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: AppGroup(
                          children: [
                            InkWell(
                              onTap: () async {
                                await _open<void>(
                                  context,
                                  _Details(service!, w, widget.mine),
                                );
                                if (mounted) _load();
                              },
                              child: _Summary(w, widget.mine),
                            ),
                            const Divider(height: 1),
                            _Code(w.draft),
                          ],
                        ),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: loading
                            ? const CircularProgressIndicator()
                            : problem != null
                            ? Column(
                                children: [
                                  LText(problem!),
                                  TextButton(
                                    onPressed: () => _load(
                                      more: items.isNotEmpty && !failedRefresh,
                                      refresh: failedRefresh,
                                    ),
                                    child: const LText('重试'),
                                  ),
                                ],
                              )
                            : next != null
                            ? TextButton(
                                onPressed: () => _load(more: true),
                                child: const LText('加载更多'),
                              )
                            : items.isEmpty
                            ? LText(widget.mine ? '还没有投稿' : '没有符合条件的作品')
                            : null,
                      ),
                    );
                  },
                ),
              ),
      ),
      bottomNavigationBar: !ready || widget.mine
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(appGutter, 8, appGutter, 12),
                child: FilledButton.icon(
                  onPressed: () => _personal(true),
                  icon: const Icon(Icons.add),
                  label: const LText('投稿'),
                ),
              ),
            ),
    );
  }
}

class _Category extends StatelessWidget {
  const _Category(this.value, this.change);
  final Kind value;
  final ValueChanged<Kind> change;
  @override
  Widget build(BuildContext context) => SegmentedButton<Kind>(
    showSelectedIcon: false,
    segments: [
      for (final k in Kind.values)
        ButtonSegment(value: k, label: LText(_kind(k))),
    ],
    selected: {value},
    onSelectionChanged: (v) => change(v.single),
  );
}

String _carName(BuildContext context, CarCatalogEntry entry) {
  final lang = _language(context);
  final name = entry.nameFor(lang);
  final brand = entry.brandFor(lang);
  return name.contains(brand) ? name : '$brand $name';
}

class _CarText extends StatelessWidget {
  const _CarText(this.game, this.id, {this.style});
  final TextStyle? style;
  final HorizonGame game;
  final int id;
  @override
  Widget build(BuildContext context) => FutureBuilder<CarCatalog>(
    key: ValueKey(game),
    future: CarCatalog.load(game),
    builder: (context, s) {
      final entry = s.data?[id];
      return Text(
        entry == null
            ? '$gameLabel #$id'
            : _carName(context, entry) + modelSuffix(game, id),
        style: style ?? TextStyle(color: context.appMuted),
      );
    },
  );
  String get gameLabel => game.label;
}
