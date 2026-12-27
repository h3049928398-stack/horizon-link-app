import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_controller.dart';
import '../core/brand_emblem.dart';
import '../core/car_catalog.dart';
import '../core/horizon_game.dart';
import '../core/tuning/tuning.dart';
import '../core/workshop.dart';
import '../widgets/app_menu.dart';
import '../widgets/app_theme.dart';
import '../widgets/brand_emblem.dart';
import 'workshop_page.dart';

part 'tuning_form.dart';
part 'tuning_result.dart';

const _figures = [FontFeature.tabularFigures()];

class _TuneFooter extends StatelessWidget {
  const _TuneFooter(this.child);
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: context.appSurface,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Divider(),
        SafeArea(
          top: false,
          // Some Android keyboards clear the gesture inset as they close.
          maintainBottomViewPadding: true,
          minimum: const EdgeInsets.only(bottom: 16),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: appGutter,
              vertical: 10,
            ),
            child: child,
          ),
        ),
      ],
    ),
  );
}

class _CarMark extends StatelessWidget {
  const _CarMark(this.input);
  final TuneInput input;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 42,
    height: 34,
    child: FutureBuilder<CarCatalog>(
      key: ValueKey(input.game),
      future: CarCatalog.load(input.game),
      builder: (context, snapshot) {
        final code = snapshot.data?[input.car]?.brandIcon;
        final fallback = Icon(
          Icons.directions_car_outlined,
          color: context.appMuted,
        );
        if (code == null) return fallback;
        return FutureBuilder<BrandEmblemCatalog>(
          future: BrandEmblemCatalog.load(),
          builder: (context, emblems) {
            final art = emblems.data?[code];
            if (art == null) return fallback;
            return Center(
              child: AspectRatio(
                aspectRatio: art.aspect,
                child: BrandEmblem(code: code, data: art, dark: context.isDark),
              ),
            );
          },
        );
      },
    ),
  );
}

String _details(TuneInput t) =>
    '${t.game.label} · ${drives[t.drive]} · ${t.type.label}${t.pi == null ? "" : " · PI ${t.pi}"}';

void _notice(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: LText(text)));
}

Future<bool> _confirm(
  BuildContext context,
  String question,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: LText(question),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const LText('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: LText(action),
          ),
        ],
      ),
    ) ??
    false;

Future<String?> _name(BuildContext context, String name) async {
  final form = GlobalKey<FormState>();
  var value = name;
  return showDialog<String>(
    context: context,
    builder: (c) {
      void submit() {
        if (form.currentState!.validate()) Navigator.pop(c, value.trim());
      }

      return AlertDialog(
        scrollable: true,
        title: const LText('方案名称'),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: name,
            maxLength: Rules.title,
            autofocus: true,
            onChanged: (s) => value = s,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            validator: (v) =>
                v == null || v.trim().isEmpty ? c.tr('请输入方案名称') : null,
            onFieldSubmitted: (_) => submit(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const LText('取消'),
          ),
          FilledButton(onPressed: submit, child: const LText('保存')),
        ],
      );
    },
  );
}

Future<bool> _store(
  BuildContext context,
  AppController app,
  TunePlan p, {
  bool remove = false,
}) async {
  try {
    p.updated = DateTime.now().microsecondsSinceEpoch;
    await app.storeTune(p, remove: remove);
    return true;
  } catch (_) {
    if (context.mounted) _notice(context, '本地写入失败，请检查存储状态后重试');
    return false;
  }
}

class TuningPage extends StatefulWidget {
  const TuningPage(this.app, {super.key});
  final AppController app;
  @override
  State<TuningPage> createState() => _Library();
}

class _Library extends State<TuningPage> {
  late HorizonGame game = widget.app.game;
  int? car;
  Future<void> open([TunePlan? p]) async {
    final a = widget.app;
    final previous = a.tuningPlans.firstOrNull?.updated;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => p == null
            ? TuneForm(
                a,
                TuneInput(game, car ?? 0, 1, TuneType.general, {}, {}),
              )
            : TuneResult(a, p, saved: true),
      ),
    );
    if (!mounted) return;
    final latest = a.tuningPlans.firstOrNull;
    setState(() {
      if (latest != null && latest.updated != previous) {
        game = latest.input.game;
        if (car != latest.input.car) car = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = widget.app.tuningPlans;
    final plans = all
        .where(
          (p) => p.input.game == game && (car == null || p.input.car == car),
        )
        .toList();
    final theme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const LText('车辆调校')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(appGutter, 8, appGutter, 24),
          children: [
            tuningVehicle(
              game,
              car,
              (g, id) => setState(() {
                game = g;
                car = id;
              }),
            ),
            if (plans.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 52, 16, 24),
                child: Column(
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 42,
                      color: context.appAccentText,
                    ),
                    const SizedBox(height: 18),
                    LText(
                      all.isEmpty ? '创建你的第一份调校' : '没有匹配的调校',
                      textAlign: TextAlign.center,
                      style: theme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    LText(
                      all.isEmpty
                          ? '按车上的可调项目生成建议值。方案保存在本机，离线也能使用。'
                          : '当前筛选下暂无方案，请切换游戏或车型。',
                      textAlign: TextAlign.center,
                      style: theme.bodyMedium?.copyWith(
                        color: context.appMuted,
                      ),
                    ),
                    if (car != null)
                      TextButton(
                        onPressed: () => setState(() => car = null),
                        child: const LText('全部车型'),
                      ),
                  ],
                ),
              )
            else ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: LText(
                        '我的调校 · ${plans.length}',
                        style: theme.titleMedium,
                      ),
                    ),
                  ),
                  if (car != null)
                    TextButton(
                      onPressed: () => setState(() => car = null),
                      child: const LText('全部车型'),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              AppGroup(
                children: [
                  for (final p in plans) ...[
                    if (p != plans.first)
                      const Divider(indent: 14, endIndent: 14),
                    InkWell(
                      onTap: () => open(p),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
                        child: Row(
                          children: [
                            if (MediaQuery.textScalerOf(context).scale(16) <=
                                22) ...[
                              _CarMark(p.input),
                              const SizedBox(width: 12),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    p.name,
                                    style: theme.titleMedium,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 3),
                                  tuneCarName(game, p.input.car),
                                  const SizedBox(height: 5),
                                  LText(
                                    '${p.input.type.label} · ${drives[p.input.drive]} · 已核对 ${p.done.length}/${p.recommended.length}',
                                    style: theme.bodySmall?.copyWith(
                                      color:
                                          p.done.length == p.recommended.length
                                          ? context.appAccentText
                                          : context.appMuted,
                                      fontFeatures: _figures,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            AppMenu<String>(
                              name: context.tr('管理方案'),
                              icon: const Icon(Icons.more_horiz),
                              options: [
                                ('rename', context.tr('重命名')),
                                ('delete', context.tr('删除')),
                              ],
                              destructive: 1,
                              onChanged: (v) async {
                                if (v == 'delete') {
                                  if (await _confirm(
                                        context,
                                        '删除「${p.name}」？',
                                        '删除',
                                      ) &&
                                      context.mounted) {
                                    await _store(
                                      context,
                                      widget.app,
                                      p,
                                      remove: true,
                                    );
                                  }
                                } else {
                                  final name = await _name(context, p.name);
                                  if (name != null && context.mounted) {
                                    await _store(
                                      context,
                                      widget.app,
                                      p..name = name,
                                    );
                                  }
                                }
                                if (mounted) setState(() {});
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: _TuneFooter(
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: () => open(),
            icon: const Icon(Icons.add),
            label: const LText('新建调校'),
          ),
        ),
      ),
    );
  }
}
