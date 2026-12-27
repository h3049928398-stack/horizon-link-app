part of 'tuning_page.dart';

final _decimalInput = TextInputFormatter.withFunction(
  (_, v) => v.copyWith(text: normalizeDecimal(v.text)),
);

// Editable starting points, not per-car measurements. Variable-travel parts
// use an estimate around the installed value until the player sets limits.
Scale? _preset(Item i, TuneInput t) {
  final k = i.id;
  if (i.group == 0) {
    return switch (t.unit(i).trim().toLowerCase()) {
      'psi' => const Scale(15, 55, .5),
      'kpa' => const Scale(100, 380, 1),
      'bar' || 'atm' || '大气压' => const Scale(1, 3.8, .1),
      _ => null,
    };
  }
  if (i.group == 1) {
    return k == 'final' ? const Scale(1, 7, .01) : const Scale(.1, 10, .01);
  }
  if (i.group == 2) {
    return k == 'caster' ? const Scale(1, 7, .1) : const Scale(-5, 5, .1);
  }
  if (i.group == 3) return const Scale(1, 65, .1);
  if (i.group == 5) return const Scale(1, 20, .1);
  if (k == 'pressure') return const Scale(0, 200, 1);
  if (i.group >= 7) return const Scale(0, 100, 1);
  final b = t.n(k);
  if (b == null || b <= 0) return null;
  final step = i.group == 6 ? 1.0 : .1;
  final ticks = (b / step).round();
  if (ticks < 1) return null;
  final margin = (ticks * .2).ceil();
  return Scale(
    ((ticks - margin) * step * 10).round() / 10,
    ((ticks + margin) * step * 10).round() / 10,
    step,
  );
}

class TuneForm extends StatefulWidget {
  const TuneForm(this.app, this.input, {super.key, this.initialItem});
  final Item? initialItem;
  final AppController app;
  final TuneInput input;
  @override
  State<TuneForm> createState() => _FormState();
}

class _FormState extends State<TuneForm> {
  late final a = widget.app;
  late final t = widget.input.copy();
  int revision = 0;
  final scaleRevision = <String, int>{};
  late TuneInput preview;
  late Calculation previewResult;
  late bool sameTyres =
      !t.fields.containsKey('rearTyre') && !t.fields.containsKey('frontTyre');
  final advanced = <String>{};
  final separate = <String>{};
  final linked = <String>{};
  static const limits = ['lo', 'hi', 'step'];
  bool custom(String k) =>
      limits.any((part) => t.fields.containsKey('$k.$part'));
  String? shared(Item i) {
    if (!i.rear ||
        separate.contains(i.id) ||
        (!linked.contains(i.id) &&
            (custom(i.id) || (t.fields['${i.id}.unit'] ?? '').isNotEmpty))) {
      return null;
    }
    final front = '${i.id.substring(0, i.id.length - 1)}F';
    return t.active.contains(front) && t.available(byId[front]!) ? front : null;
  }

  final expanded = <int>{};
  bool dirty = false, leaving = false;
  bool submitted = false;
  final anchors = <String, GlobalKey>{};
  final inputs = <String, FocusNode>{};

  GlobalKey anchor(String k) => anchors.putIfAbsent(k, () => GlobalKey());

  @override
  void initState() {
    super.initState();
    final item = widget.initialItem;
    if (item != null && t.active.contains(item.id) && t.available(item)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) incomplete(item.id);
      });
    }
  }

  @override
  void dispose() {
    for (final node in inputs.values) {
      node.dispose();
    }
    super.dispose();
  }

  void update(VoidCallback action) {
    setState(() {
      dirty = true;
      action();
    });
  }

  Future<void> leave() async {
    if (await _confirm(context, '放弃未生成的调校输入？', '放弃') && mounted) {
      setState(() => leaving = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    }
  }

  Future<void> vehicle(HorizonGame game, int? id, {bool live = false}) async {
    final f = a.frame;
    if (live) {
      final catalog = await CarCatalog.load(game);
      if (!mounted) return;
      if (catalog[f.carId] == null) {
        _notice(context, '车辆目录中未找到当前车型');
        return;
      }
    }
    final reset = game != t.game || (t.car != 0 && id != t.car);
    var keep = false;
    if (reset &&
        !live &&
        game == t.game &&
        id != null &&
        t.car != 0 &&
        (t.fields.isNotEmpty || t.active.isNotEmpty)) {
      final catalog = await CarCatalog.load(game);
      if (!mounted) return;
      final previous = catalog[t.car], next = catalog[id];
      if (previous != null &&
          next != null &&
          previous.name == next.name &&
          previous.brand == next.brand) {
        keep = await _confirm(context, '更正同名车型并保留当前输入？', '保留输入');
        if (!keep || !mounted) return;
      }
    }
    if (reset &&
        !keep &&
        (t.fields.isNotEmpty || t.active.isNotEmpty) &&
        !await _confirm(context, '切换车辆会清空本页的改装输入，已保存方案不受影响。', '切换')) {
      return;
    }
    if (!mounted) return;
    if (live &&
        (!a.freshTuneFrame || game != a.game || a.frame.carId != f.carId)) {
      _notice(context, '当前遥测已变化，请重新读取');
      return;
    }
    update(() {
      if (reset && !keep) {
        sameTyres = true;
        advanced.clear();
        separate.clear();
        linked.clear();
        individual = false;
        useReference = false;
        t.fields.clear();
        t.active.clear();
        submitted = false;
        expanded.clear();
        t.drive = 1;
      }
      t.game = game;
      t.car = id ?? 0;
      if (live) {
        if (f.pi >= 1 && f.pi <= 999) t.fields['pi'] = '${f.pi}';
        if (f.drivetrainType != null &&
            f.drivetrainType! >= 0 &&
            f.drivetrainType! < 3) {
          t.drive = f.drivetrainType!;
        }
      }
      revision++;
    });
  }

  String? issue(String k) {
    final value = t.fields[k] ?? '';
    if (k == 'car') return t.car > 0 ? null : '请先选择车辆';
    if (k == 'rearTyre' && sameTyres) return null;
    if (submitted &&
        value.isEmpty &&
        t.active.contains('final') &&
        !useReference &&
        ((k == 'frontTyre' && (sameTyres || t.drive != 1)) ||
            (k == 'rearTyre' && t.drive != 0))) {
      return '请填写驱动轮规格';
    }
    if (k.endsWith('.unit')) return null;
    final id = k.split('.').first;
    final item = byId[id];
    if (k.contains('.') && item != null) {
      if (!custom(id)) return null;
      if (value.isEmpty) return '请填写';
      final range = t.scale(id);
      if (t.n(k) == null) return '请输入数字';
      if (range == null && limits.every((s) => t.n('$id.$s') != null)) {
        final lo = t.n('$id.lo')!, hi = t.n('$id.hi')!;
        if (k.endsWith('.hi') && hi <= lo) return '需大于下限';
        if (k.endsWith('.step') && (t.n(k)! <= 0 || t.n(k)! > hi - lo)) {
          return '步长无效';
        }
        if (k.endsWith('.lo') &&
            hi > lo &&
            t.n('$id.step')! > 0 &&
            t.n('$id.step')! <= hi - lo) {
          return '范围无效';
        }
      }
      return null;
    }
    if (value.isEmpty) {
      if (submitted &&
          ['first', 'last', 'ref', 'target', 'rpm', 'final'].contains(k)) {
        return '请填写';
      }
      if (submitted &&
          item != null &&
          item.group != 1 &&
          !previewResult.values.containsKey(k) &&
          (preview.scale(k) != null ||
              (!custom(k) && (item.group == 4 || item.group == 6)))) {
        return '请填写原值';
      }
      return null;
    }
    if (k == 'frontTyre' || k == 'rearTyre') {
      return validTyre(value) ? null : '规格格式有误';
    }
    if (t.n(k) == null) return '请输入数字';
    final n = t.n(k)!;
    if (['first', 'last', 'ref', 'target', 'rpm', 'final'].contains(k) &&
        n <= 0) {
      return '请输入大于 0 的数值';
    }
    if (k == 'first' && n <= (t.n('last') ?? 0)) return '需大于最高挡比';
    if (item != null && preview.scale(k)?.accepts(n) == false) {
      return '请按范围和步长填写';
    }
    return switch (k) {
      'pi' when (t.pi ?? 0) < 1 || t.pi! > 999 => 'PI 需为 1–999 的整数',
      'weight' || 'power' || 'referenceWeight' when n <= 0 => '请输入大于 0 的数值',
      'front' when n <= 0 || n >= 100 => '配重需在 0% 与 100% 之间',
      'gears' when t.gears < 1 || t.gears > 10 => '挡数需为 1–10 的整数',
      _ => null,
    };
  }

  void reveal(String key, {int? group, bool validate = true}) {
    setState(() {
      if (validate) submitted = true;
      if (group != null) expanded.add(group);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = anchors[key]?.currentContext;
      if (target == null) return;
      inputs[key]?.requestFocus();
      Scrollable.ensureVisible(
        target,
        alignment: .16,
        curve: Curves.easeOutCubic,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 230),
      );
    });
  }

  void incomplete(String k) {
    final item = byId[k]!;
    final effective = calculationInput();
    final source =
        shared(item) ?? (k.startsWith('gear') && !individual ? 'gear1' : k);
    String target = k;
    if (effective.scale(k) == null &&
        !custom(source) &&
        (item.group == 4 || item.group == 6)) {
      target = source;
    } else if (effective.scale(k) == null &&
        (custom(source) || _preset(byId[source]!, t) != null)) {
      advanced.add(source);
      target = limits
          .map((part) => '$source.$part')
          .firstWhere(
            (key) => issue(key) != null,
            orElse: () => 'param/$source',
          );
    } else if (k.startsWith('gear') &&
        ((t.fields[k] ?? '').isEmpty ||
            (t.n(k) != null && effective.scale(k)?.accepts(t.n(k)!) == true))) {
      target = (t.n('first') ?? 0) <= 0
          ? 'first'
          : (t.n('last') ?? 0) <= 0
          ? 'last'
          : 'first';
    } else if (k == 'final') {
      target =
          [
            'target',
            if (useReference) ...['ref', 'final'] else ...['last', 'rpm'],
          ].firstWhere(
            (key) => (t.n(key) ?? 0) <= 0,
            orElse: () => useReference
                ? 'final'
                : !sameTyres &&
                      (t.drive == 1 || (t.drive == 2 && t.frontWheel != null))
                ? 'rearTyre'
                : 'frontTyre',
          );
    }
    reveal(target, group: item.group);
  }

  Widget warning(String message) => Semantics(
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.only(top: 5),
      child: LText(
        message,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    ),
  );

  Widget selector<T>(
    String label,
    T value,
    List<(T, String)> options,
    ValueChanged<T> change,
  ) => InputDecorator(
    decoration: InputDecoration(
      labelText: context.tr(label),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      contentPadding: EdgeInsets.symmetric(
        horizontal: 12,
        vertical: MediaQuery.textScalerOf(context).scale(16) > 21 ? 10 : 2,
      ),
    ),
    child: AppMenu<T>(
      name: context.tr(label),
      expanded: true,
      value: value,
      options: options,
      onChanged: change,
    ),
  );

  Widget compoundMenu() {
    final saved = t.fields['tyre'] ?? '';
    final selected =
        compounds.entries
            .where(
              (e) =>
                  e.key.toLowerCase() == saved.toLowerCase() ||
                  e.value == saved,
            )
            .firstOrNull
            ?.key ??
        saved;
    return selector<String>('轮胎配方', selected, [
      ('', context.tr('请选择')),
      for (final e in compounds.entries) (e.key, context.tr(e.value)),
      if (selected.isNotEmpty && !compounds.containsKey(selected))
        (selected, selected),
    ], (v) => update(() => t.fields['tyre'] = v));
  }

  Widget field(
    String k,
    String label, {
    bool text = false,
    String? example,
    String? unit,
    String? hint,
  }) {
    final error = submitted || example != null || (t.fields[k] ?? '').isNotEmpty
        ? issue(k)
        : null;
    return Padding(
      key: anchor(k),
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: TextFormField(
        key: ValueKey(
          '${k.contains('.') && !text ? revision + (scaleRevision[k.split('.').first] ?? 0) : revision}/$k',
        ),
        initialValue: t.fields[k] ?? hint,
        focusNode: inputs.putIfAbsent(k, () => FocusNode()),
        style: const TextStyle(fontFeatures: _figures),
        autocorrect: false,
        enableSuggestions: false,
        inputFormatters: example == null
            ? (text ? null : [_decimalInput])
            : [
                TextInputFormatter.withFunction(
                  (_, v) => v.copyWith(
                    text: v.text
                        .replaceAll(RegExp(r'[、／]'), '/')
                        .replaceAll('r', 'R'),
                  ),
                ),
              ],
        keyboardType: text
            ? TextInputType.text
            : const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
        decoration: InputDecoration(
          labelText: context.tr(label),
          suffixText: unit,
          hintText: example == null ? hint : context.tr('如 $example'),
          floatingLabelBehavior: example == null
              ? FloatingLabelBehavior.auto
              : FloatingLabelBehavior.always,
          errorText: error == null ? null : context.tr(error),
          errorMaxLines: 4,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 14,
          ),
        ),
        onChanged: (s) => update(() {
          final auto =
              k == 'gears' &&
              !individual &&
              (!t.active.contains('final') ||
                  t.active.any((key) => key.startsWith('gear')));
          if (k.contains('.') && !text && !custom(k.split('.').first)) {
            final id = k.split('.').first;
            copyLimits(calculationInput(), id, t, id);
          }
          t.fields[k] = example == null
              ? s.trim()
              : s.toUpperCase().replaceAll(RegExp(r'\s+'), '');
          if (auto) selectGears(true);
          if ((k.endsWith('.unit') ||
                  byId[k]?.group == 4 ||
                  byId[k]?.group == 6) &&
              !custom(k.split('.').first)) {
            scaleRevision[k.split('.').first] =
                (scaleRevision[k.split('.').first] ?? 0) + 1;
          }
        }),
      ),
    );
  }

  Widget pair(Widget left, Widget right) =>
      MediaQuery.textScalerOf(context).scale(16) > 21 ||
          MediaQuery.sizeOf(context).width < 340
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [left, const SizedBox(height: 14), right],
        )
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: left),
            const SizedBox(width: 12),
            Expanded(child: right),
          ],
        );

  void copyLimits(
    TuneInput from,
    String src,
    TuneInput to,
    String dest, {
    bool unit = false,
  }) {
    for (final suffix in [...limits, if (unit) 'unit']) {
      final v = from.fields['$src.$suffix'];
      if (v == null) {
        to.fields.remove('$dest.$suffix');
      } else {
        to.fields['$dest.$suffix'] = v;
      }
    }
  }

  Widget rangeFields(Item i, {bool always = false}) {
    final k = i.id;
    final input = preview;
    final r = input.scale(k);
    final source = shared(i);
    final estimated = !custom(source ?? k) && (i.group == 4 || i.group == 6);
    final open =
        always ||
        advanced.contains(k) ||
        (submitted && source == null && custom(k) && r == null);
    final label = source != null
        ? '与前轴共用'
        : estimated
        ? '估算范围'
        : custom(k)
        ? '自定范围'
        : '默认范围';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!always)
          TextButton(
            key: ValueKey('range/$k'),
            onPressed: () => setState(() {
              if (open) {
                advanced.remove(k);
              } else {
                advanced.add(k);
              }
            }),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr(label) +
                        (r == null
                            ? ''
                            : '  ${display(r.lo)}–${display(r.hi)} · ${display(r.step)}'),
                    style: const TextStyle(fontFeatures: _figures),
                  ),
                ),
                Icon(open ? Icons.expand_less : Icons.expand_more),
              ],
            ),
          ),
        if (open) ...[
          if (i.rear &&
              t.active.contains('${k.substring(0, k.length - 1)}F') &&
              t.available(byId['${k.substring(0, k.length - 1)}F']!))
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const LText('与前轴共用'),
              value: source != null,
              onChanged: (on) => update(() {
                if (on) {
                  separate.remove(k);
                  linked.add(k);
                } else {
                  separate.add(k);
                  linked.remove(k);
                  if (!custom(k) && (t.fields['$k.unit'] ?? '').isEmpty) {
                    copyLimits(input, k, t, k, unit: true);
                  }
                }
                revision++;
              }),
            ),
          if (source == null) ...[
            if (i.group == 0)
              selector<String>(
                '单位',
                input.unit(i),
                [
                  for (final u in {'bar', 'atm', 'psi', 'kPa', input.unit(i)})
                    (u, u == 'atm' ? context.tr('大气压') : u),
                ],
                (v) => update(() {
                  t.fields['$k.unit'] = v;
                  scaleRevision[k] = (scaleRevision[k] ?? 0) + 1;
                }),
              )
            else if (i.unit.isNotEmpty)
              field(
                '$k.unit',
                '单位',
                text: true,
                unit: (t.fields['$k.unit'] ?? '').isEmpty ? i.unit : null,
              ),
            Column(
              children: [
                pair(
                  field('$k.lo', '下限', hint: input.fields['$k.lo']),
                  field('$k.hi', '上限', hint: input.fields['$k.hi']),
                ),
                field('$k.step', '步长', hint: input.fields['$k.step']),
              ],
            ),
            if (custom(k))
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => update(() {
                    for (final s in limits) {
                      t.fields.remove('$k.$s');
                    }
                    revision++;
                  }),
                  child: const LText('恢复默认范围'),
                ),
              ),
          ],
        ],
      ],
    );
  }

  Widget parameter(Item i, String? error) {
    final k = i.id;
    final unit = preview.unit(i);
    return Column(
      key: anchor('param/$k'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 22),
        field(k, i.title, unit: unit.isEmpty ? null : unit),
        rangeFields(i, always: individual && i.group == 1),
        if (error != null &&
            issue(k) == null &&
            preview.scale(k) == null &&
            !custom(k))
          warning(error),
      ],
    );
  }

  // Old drafts may contain separate ranges, baselines or a subset of gears.
  late bool individual = _individualInput();
  late bool useReference =
      (t.fields['ref'] ?? '').isNotEmpty &&
      !((t.n('rpm') ?? 0) > 0 &&
          (t.n('last') ?? 0) > 0 &&
          t.driveWheel != null);
  Iterable<Item> get gears =>
      items.where((i) => i.id.startsWith('gear') && t.available(i));
  bool _individualInput() {
    final selected = gears.where((i) => t.active.contains(i.id)).toList();
    if (selected.isNotEmpty && selected.length != gears.length) return true;
    return gears.any(
      (i) =>
          (t.fields[i.id] ?? '').isNotEmpty ||
          ['lo', 'hi', 'step'].any(
            (s) =>
                (t.fields['${i.id}.$s'] ?? '') != (t.fields['gear1.$s'] ?? ''),
          ),
    );
  }

  void selectGears(bool selected) {
    t.active.removeWhere((k) => k.startsWith('gear'));
    if (selected) t.active.addAll(gears.map((i) => i.id));
  }

  TuneInput calculationInput() {
    final input = t.copy();
    if (sameTyres) {
      input.fields.remove('rearTyre');
      if (t.frontWheel != null) {
        input.fields['rearTyre'] = t.fields['frontTyre']!;
      }
    }
    for (final i in items.where(
      (i) => t.active.contains(i.id) && t.available(i),
    )) {
      final k = i.id;
      final src = shared(i);
      if (src != null) {
        copyLimits(input, src, input, k, unit: true);
      } else if (!custom(k)) {
        final r = _preset(i, t);
        if (r != null) {
          input.fields.addAll({
            '$k.lo': display(r.lo),
            '$k.hi': display(r.hi),
            '$k.step': display(r.step),
          });
        }
      }
    }
    if (!individual) {
      for (final i in gears.where((i) => t.active.contains(i.id))) {
        for (final suffix in ['lo', 'hi', 'step']) {
          input.fields['${i.id}.$suffix'] = input.fields['gear1.$suffix'] ?? '';
        }
      }
    }
    if (t.active.contains('final')) {
      if (useReference) {
        input.fields.remove('rpm');
      } else {
        input.fields.remove('ref');
        input.fields.remove('final');
      }
    }
    return input;
  }

  Widget gearing(List<Item> selected, Calculation result) {
    final ratios = selected.where((i) => i.id.startsWith('gear')).toList();
    final hasFinal = t.active.contains('final');
    final all = gears.isNotEmpty && ratios.length == gears.length;
    final incomplete = ratios
        .where((i) => !result.values.containsKey(i.id))
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        field('gears', '总挡数'),
        Wrap(
          spacing: 8,
          children: [
            if (gears.isNotEmpty)
              FilterChip(
                label: const LText('全部挡位'),
                selected: all,
                onSelected: (on) => update(() => selectGears(on)),
              ),
            FilterChip(
              label: const LText('最终传动比'),
              selected: hasFinal,
              onSelected: (on) => update(() {
                if (on) {
                  t.active.add('final');
                } else {
                  t.active.remove('final');
                }
              }),
            ),
          ],
        ),
        if (gears.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () async {
                if (individual &&
                    _individualInput() &&
                    !await _confirm(context, '改用一挡范围并计算全部挡位？', '使用共用范围')) {
                  return;
                }
                if (!mounted) return;
                update(() {
                  if (individual) {
                    selectGears(true);
                    for (final i in gears) {
                      t.fields.remove(i.id);
                    }
                  } else {
                    t.fields.addAll(calculationInput().fields);
                  }
                  individual = !individual;
                  revision++;
                });
              },
              child: LText(individual ? '使用共用范围' : '逐挡设置'),
            ),
          ),
        if (individual)
          Wrap(
            spacing: 8,
            children: [
              for (final i in gears)
                FilterChip(
                  label: LText(i.title),
                  selected: t.active.contains(i.id),
                  onSelected: (on) => update(() {
                    if (on) {
                      t.active.add(i.id);
                    } else {
                      t.active.remove(i.id);
                    }
                  }),
                ),
            ],
          ),
        if (ratios.isNotEmpty) ...[
          pair(field('first', '首挡齿比'), field('last', '最高挡齿比')),
          if (!individual) ...[
            rangeFields(byId['gear1']!),
            if (submitted && incomplete != null)
              warning(result.reasons[incomplete.id]!),
          ] else
            for (final i in ratios)
              parameter(
                i,
                submitted && !result.values.containsKey(i.id)
                    ? result.reasons[i.id]
                    : null,
              ),
        ],
        if (hasFinal)
          Column(
            key: anchor('param/final'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Divider(height: 24),
              selector<bool>('最终传动比', useReference, [
                (false, context.tr('按转速')),
                (true, context.tr('按参考车速')),
              ], (v) => update(() => useReference = v)),
              field(
                'target',
                t.type == TuneType.drag ? '目标冲线速度 km/h' : '目标速度 km/h',
              ),
              if (useReference) ...[
                field('ref', '同挡同转速参考速度 km/h'),
                field('final', '原值'),
              ] else ...[
                if (ratios.isEmpty) field('last', '最高挡齿比'),
                field('rpm', '转速 rpm'),
              ],
              rangeFields(byId['final']!),
              if (submitted && !result.values.containsKey('final'))
                warning(
                  result.reasons['final'] == '补充原终传和参考车速，或转速、驱动轮规格及最高挡比'
                      ? (useReference ? '请填写原终传和参考车速' : '请填写转速、最高挡齿比和驱动轮规格')
                      : result.reasons['final']!,
                ),
            ],
          ),
      ],
    );
  }

  String pendingLabel(Iterable<String> pending) {
    if (!individual && pending.first.startsWith('gear')) {
      if (preview.scale('gear1') == null) return '检查齿比范围';
      final first = t.n('first') ?? 0, last = t.n('last') ?? 0;
      if (first <= 0 && last <= 0) return '填写首末挡';
      if (first <= 0) return '填写首挡';
      if (last <= 0) return '填写最高挡';
      return '检查首末挡';
    }
    return '${pending.length} 项待补充';
  }

  Widget group(int g, Calculation result) {
    final list = items.where((i) => i.group == g && t.available(i));
    final selected = list.where((i) => t.active.contains(i.id)).toList();
    final missing = selected
        .where((i) => !result.values.containsKey(i.id))
        .map((i) => i.id);
    final open = expanded.contains(g);
    final style = Theme.of(context).textTheme;

    return Column(
      key: anchor('group$g'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          expanded: open,
          button: true,
          child: InkWell(
            onTap: () => setState(() {
              if (open) {
                expanded.remove(g);
              } else {
                expanded.add(g);
              }
            }),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
              child: Row(
                children: [
                  Expanded(child: LText(sections[g], style: style.titleMedium)),
                  if (selected.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      child: LText(
                        missing.isNotEmpty
                            ? pendingLabel(missing)
                            : '已选 ${selected.length} 项',
                        textAlign: TextAlign.end,
                        style: style.bodySmall?.copyWith(
                          color: missing.isNotEmpty && submitted
                              ? Theme.of(context).colorScheme.error
                              : context.appAccentText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Icon(
                    open ? Icons.keyboard_arrow_up : Icons.keyboard_arrow_down,
                    color: context.appMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (g == 1)
                  gearing(selected, result)
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final i in list)
                        FilterChip(
                          label: LText(i.title),
                          selected: t.active.contains(i.id),
                          onSelected: (on) => update(() {
                            if (on) {
                              t.active.add(i.id);
                            } else {
                              t.active.remove(i.id);
                            }
                          }),
                        ),
                    ],
                  ),
                if (g == 4 &&
                    (selected.any((i) => i.id.startsWith('spring')) ||
                        (t.fields['referenceWeight'] ?? '').isNotEmpty)) ...[
                  const SizedBox(height: 8),

                  field('referenceWeight', '基准车重 kg（选填）'),
                ],
                if (g != 1)
                  for (final i in selected)
                    parameter(
                      i,
                      submitted && !result.values.containsKey(i.id)
                          ? result.reasons[i.id]
                          : null,
                    ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> generate() async {
    FocusScope.of(context).unfocus();
    for (final key in [
      'car',
      'weight',
      'front',
      'pi',
      'power',
      'frontTyre',
      'rearTyre',
      'gears',
      'referenceWeight',
    ]) {
      if (issue(key) != null &&
          (key == 'car' || (t.fields[key] ?? '').isNotEmpty)) {
        reveal(
          key,
          group: switch (key) {
            'gears' => 1,
            'referenceWeight' => 4,
            _ => null,
          },
        );
        return;
      }
    }
    final input = calculationInput();
    final result = calculate(input);
    if (result.values.isEmpty) {
      if (result.reasons.isEmpty) {
        reveal('items');
      } else {
        incomplete(result.reasons.keys.first);
      }
      return;
    }
    setState(() => submitted = true);
    final plan = TunePlan.create(
      input,
      '${t.game.label} · ${context.tr(t.type.label)} #${t.car}',
      result,
    );
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => TuneResult(a, plan)),
    );
    if (mounted && a.tuningPlans.any((p) => p.id == plan.id)) {
      setState(() => dirty = false);
    }
  }

  Widget heading(
    String title, {
    Widget? trailing,
    bool reserveAction = false,
  }) => Padding(
    padding: EdgeInsets.only(
      top: reserveAction ? 8 : 18,
      bottom: reserveAction ? 0 : 6,
    ),
    child: ConstrainedBox(
      constraints: BoxConstraints(minHeight: reserveAction ? 48 : 0),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: LText(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ),
          if (trailing != null)
            Flexible(
              child: Align(alignment: Alignment.centerRight, child: trailing),
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    preview = calculationInput();
    final result = previewResult = calculate(preview);
    final missing = result.reasons.keys.where(
      (k) => !result.values.containsKey(k),
    );

    final large =
        MediaQuery.textScalerOf(context).scale(16) > 21 ||
        MediaQuery.sizeOf(context).width < 340;
    return PopScope<void>(
      canPop: !dirty || leaving,
      onPopInvokedWithResult: (ok, _) {
        if (!ok) leave();
      },
      child: Scaffold(
        appBar: AppBar(title: const LText('新建调校')),
        bottomNavigationBar: _TuneFooter(
          Row(
            children: [
              if (!large) ...[
                Expanded(
                  flex: 2,
                  child: TextButton(
                    onPressed: () => missing.isNotEmpty
                        ? incomplete(missing.first)
                        : reveal('items', validate: false),
                    child: LText(
                      missing.isNotEmpty
                          ? pendingLabel(missing)
                          : result.values.isEmpty
                          ? '选择调校项'
                          : '已选 ${result.values.length} 项',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                flex: 3,
                child: FilledButton(
                  onPressed: generate,
                  child: const LText('生成调校方案', textAlign: TextAlign.center),
                ),
              ),
            ],
          ),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(appGutter, 8, appGutter, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KeyedSubtree(
                  key: anchor('car'),
                  child: tuningVehicle(
                    t.game,
                    t.car == 0 ? null : t.car,
                    vehicle,
                  ),
                ),
                if (submitted && issue('car') != null) warning(issue('car')!),
                if (a.freshTuneFrame && a.game == t.game)
                  TextButton.icon(
                    onPressed: () => vehicle(a.game, a.frame.carId, live: true),
                    icon: const Icon(Icons.sensors),
                    label: const LText('使用当前车型、PI 和驱动'),
                  ),
                const SizedBox(height: 18),
                pair(
                  selector<int>('驱动形式', t.drive, [
                    for (int j = 0; j < 3; j++) (j, context.tr(drives[j])),
                  ], (v) => update(() => t.drive = v)),
                  selector<TuneType>('调校方向', t.type, [
                    for (final type in TuneType.values)
                      (type, context.tr(type.label)),
                  ], (v) => update(() => t.type = v)),
                ),
                heading('改装后数据（选填）'),
                pair(field('weight', '车重 kg'), field('front', '前轴配重 %')),
                if ((widget.input.fields['power'] ?? '').isNotEmpty)
                  pair(field('pi', '性能指数 PI'), field('power', '功率 kW'))
                else
                  field('pi', '性能指数 PI'),
                heading(
                  '轮胎规格',
                  reserveAction: true,
                  trailing: FilterChip(
                    label: const LText('后轮同前轮'),
                    selected: sameTyres,
                    onSelected: (on) => update(() => sameTyres = on),
                  ),
                ),
                if (sameTyres)
                  field('frontTyre', '前后轮规格', text: true, example: '245/35R19')
                else
                  pair(
                    field(
                      'frontTyre',
                      '前轮规格',
                      text: true,
                      example: '245/35R19',
                    ),
                    field('rearTyre', '后轮规格', text: true, example: '275/35R19'),
                  ),
                const SizedBox(height: 9),
                compoundMenu(),
                KeyedSubtree(key: anchor('items'), child: heading('已解锁的调校项')),
                if (submitted && result.reasons.isEmpty) warning('请至少勾选一个可调项目'),
                const SizedBox(height: 12),
                AppGroup(
                  children: [
                    for (int g = 0; g < sections.length; g++) ...[
                      if (g > 0) const Divider(indent: 14, endIndent: 14),
                      group(g, result),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
