part of 'tuning_page.dart';

class TuneResult extends StatefulWidget {
  const TuneResult(this.app, this.plan, {super.key, this.saved = false});
  final AppController app;
  final TunePlan plan;
  final bool saved;
  @override
  State<TuneResult> createState() => _ResultState();
}

class _ResultState extends State<TuneResult> {
  late TunePlan p = widget.plan;
  late bool dirty = !widget.saved;
  bool busy = false, steps = false, leaving = false;
  int at = 0;
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void update(VoidCallback fn) {
    setState(() {
      dirty = true;
      fn();
    });
  }

  Future<void> leave() async {
    final action = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        title: const LText('保存当前调校？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const LText('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, 0),
            child: const LText('放弃'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, 1),
            child: const LText('保存'),
          ),
        ],
      ),
    );
    if (action == null || !mounted) return;
    if (action == 1 && !await save()) return;
    if (mounted) {
      setState(() => leaving = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
    }
  }

  Future<bool> save({bool fork = false}) async {
    final name = await _name(context, p.name);
    if (!mounted || name == null) return false;
    final next = p.copy(fork: fork)..name = name;
    setState(() => busy = true);
    final ok = await _store(context, widget.app, next);
    if (!mounted) return false;
    setState(() {
      busy = false;
      if (ok) {
        p = next;
        dirty = false;
      }
    });
    if (ok) _notice(context, '方案已保存到本地');
    return ok;
  }

  Future<void> edit(Item i) async {
    final value = await showDialog<double>(
      context: context,
      builder: (_) => _ValueDialog(p, i),
    );
    if (mounted && value != null && value != p.value(i.id)) {
      update(() => p.change(i.id, value));
    }
  }

  void jump(int index, {bool step = true}) {
    setState(() {
      at = index;
      steps = step;
    });
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Widget row(Item i) {
    final k = i.id, unit = p.input.unit(i);
    final theme = Theme.of(context).textTheme;

    final checked = p.done.contains(k);
    final modified = p.edits.containsKey(k);
    final rawValue = p.value(k);
    final value =
        i.group == 1 &&
            p.input.scale(k)?.step == .01 &&
            (rawValue * 100).round() / 100 == rawValue
        ? rawValue.toStringAsFixed(2)
        : display(rawValue);
    final note = p.notes[k] ?? '';
    final label = LText(i.title, style: theme.titleMedium);
    final reading = Text.rich(
      TextSpan(
        text: value,
        children: [
          if (unit.isNotEmpty)
            TextSpan(
              text: ' $unit',
              style: (steps ? theme.titleMedium : theme.bodyMedium)?.copyWith(
                color: context.appMuted,
              ),
            ),
        ],
      ),
      style: (steps ? theme.headlineMedium : theme.titleLarge)?.copyWith(
        fontFeatures: _figures,
        color: context.appAccentText,
      ),
    );
    final stacked =
        (steps && MediaQuery.sizeOf(context).width < 560) ||
        MediaQuery.textScalerOf(context).scale(16) > 20 ||
        MediaQuery.sizeOf(context).width < 350 ||
        value.length + unit.length > 8;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Checkbox(
            value: checked,
            semanticLabel: '${context.tr('已核对')} ${context.tr(i.title)}',
            onChanged: (v) => update(() {
              if (v == true) {
                p.done.add(k);
              } else {
                p.done.remove(k);
              }
            }),
          ),
        ),
        Expanded(
          child: InkWell(
            onTap: () => edit(i),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(0, 14, 12, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: label),
                      if (!stacked) ...[const SizedBox(width: 8), reading],
                      const SizedBox(width: 10),
                      Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: context.appMuted,
                        semanticLabel: context.tr('修改数值'),
                      ),
                    ],
                  ),
                  if (stacked) ...[const SizedBox(height: 5), reading],
                  if (!modified &&
                      (note.contains('已限幅') || note.contains('单位未识别')))
                    LText(
                      note.contains('已限幅') ? '已限幅' : '单位未识别，保留原值',
                      style: theme.bodySmall,
                    ),
                  if (modified) ...[
                    const SizedBox(height: 4),
                    LText(
                      '原推荐 ${display(p.recommended[k]!)} $unit',
                      style: theme.bodyMedium?.copyWith(fontFeatures: _figures),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget stepControls(int total) {
    final large =
        MediaQuery.textScalerOf(context).scale(16) > 21 ||
        MediaQuery.sizeOf(context).width < 340;
    return _TuneFooter(
      Row(
        children: [
          if (large)
            IconButton(
              tooltip: context.tr('上一项'),
              onPressed: at > 0 ? () => jump(at - 1) : null,
              icon: const Icon(Icons.arrow_back_rounded),
            )
          else
            Expanded(
              child: TextButton(
                onPressed: at > 0 ? () => jump(at - 1) : null,
                child: const LText('上一项'),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              '${at + 1} / $total',
              style: const TextStyle(fontFeatures: _figures),
            ),
          ),
          Expanded(
            child: FilledButton(
              onPressed: at + 1 < total
                  ? () => jump(at + 1)
                  : () => jump(0, step: false),
              child: LText(
                at + 1 < total ? '下一项' : '返回列表',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = p.input;
    final theme = Theme.of(context).textTheme;
    final tip = theme.bodySmall?.copyWith(color: context.appMuted);
    final groups = <int, List<Item>>{};
    for (final item in items) {
      if (p.recommended.containsKey(item.id)) {
        (groups[item.group] ??= []).add(item);
      }
    }
    final keys = groups.keys.toList();
    final missing = p.notes.keys.where((k) => !p.recommended.containsKey(k));
    final done = p.done.length, total = p.recommended.length;
    final compact =
        steps &&
        (MediaQuery.sizeOf(context).height < 500 ||
            MediaQuery.textScalerOf(context).scale(16) > 21);
    return PopScope<void>(
      canPop: (!dirty && !busy) || leaving,
      onPopInvokedWithResult: (ok, _) {
        if (!ok && !busy) leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          actions: [
            IconButton(
              tooltip: context.tr('保存方案'),
              onPressed: busy ? null : () => save(),
              icon: const Icon(Icons.save_outlined),
            ),
          ],
        ),
        bottomNavigationBar: !steps
            ? null
            : AbsorbPointer(absorbing: busy, child: stepControls(keys.length)),
        body: SafeArea(
          child: AbsorbPointer(
            absorbing: busy,
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(appGutter, 8, appGutter, 26),
              children: [
                if (!compact) ...[
                  Row(
                    children: [
                      _CarMark(t),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            DefaultTextStyle.merge(
                              style: theme.titleMedium,
                              child: tuneCarName(t.game, t.car),
                            ),
                            const SizedBox(height: 3),
                            LText(_details(t), style: tip),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                ],
                SegmentedButton<bool>(
                  showSelectedIcon:
                      MediaQuery.textScalerOf(context).scale(16) <= 20,
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: LText('完整列表', textAlign: TextAlign.center),
                    ),
                    ButtonSegment(
                      value: true,
                      label: LText('分步调校', textAlign: TextAlign.center),
                    ),
                  ],
                  selected: {steps},
                  onSelectionChanged: (v) {
                    final next = keys.indexWhere(
                      (g) =>
                          groups[g]!.any((item) => !p.done.contains(item.id)),
                    );
                    jump(next < 0 ? 0 : next, step: v.single);
                  },
                ),
                SizedBox(height: compact ? 6 : 14),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    LText(
                      '已核对 $done/$total',
                      style: theme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontFeatures: _figures,
                      ),
                    ),

                    if (compact)
                      Semantics(
                        header: true,
                        child: LText(
                          sections[keys[at]],
                          style: theme.titleMedium,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 7),
                LinearProgressIndicator(
                  value: done / total,
                  borderRadius: BorderRadius.circular(3),
                  backgroundColor: context.appLine,
                  color: context.appAccentText,
                  semanticsLabel: context.tr('已核对'),
                ),
                for (final g in steps ? [keys[at]] : keys) ...[
                  if (!compact) ...[
                    const SizedBox(height: 21),
                    Semantics(
                      header: true,
                      child: LText(sections[g], style: theme.titleMedium),
                    ),
                  ],
                  const SizedBox(height: 8),
                  AppGroup(
                    children: [
                      for (final i in groups[g]!) ...[
                        if (i != groups[g]!.first)
                          const Divider(indent: 48, endIndent: 12),
                        row(i),
                      ],
                    ],
                  ),
                ],
                if (!steps) ...[
                  if (missing.isNotEmpty)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: LText('待补充 · ${missing.length}'),
                      children: [
                        for (final k in missing)
                          ListTile(
                            title: LText(byId[k]?.title ?? k),
                            subtitle: LText(p.notes[k]!),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.push<void>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => TuneForm(
                                  widget.app,
                                  t,
                                  initialItem: byId[k],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 20),
                  if (p.edits.isNotEmpty)
                    TextButton(
                      onPressed: () async {
                        if (await _confirm(
                              context,
                              '将 ${p.edits.length} 项修改恢复为原始推荐值？',
                              '恢复',
                            ) &&
                            mounted) {
                          update(p.reset);
                        }
                      },
                      child: const LText('恢复全部推荐值'),
                    ),
                  FilledButton(
                    onPressed: () => save(),
                    child: const LText('保存到本地'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton(
                    onPressed: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TuneForm(widget.app, t),
                      ),
                    ),
                    child: const LText(
                      '补充信息或重算为新草稿',
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    alignment: WrapAlignment.spaceEvenly,
                    children: [
                      TextButton(
                        onPressed: () => save(fork: true),
                        child: const LText('另存为'),
                      ),
                      TextButton(
                        onPressed: () => postTune(
                          context,
                          widget.app.workshop,
                          t.game,
                          t.car,
                          (name: p.name, type: t.type, pi: t.pi),
                        ),
                        child: const LText('发布到创意工坊'),
                      ),
                    ],
                  ),
                  LText('投稿需要游戏生成的 9 位分享码，调校参数只保存在本地。', style: tip),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ValueDialog extends StatefulWidget {
  const _ValueDialog(this.plan, this.item);
  final TunePlan plan;
  final Item item;
  @override
  State<_ValueDialog> createState() => _ValueDialogState();
}

class _ValueDialogState extends State<_ValueDialog> {
  late final k = widget.item.id;
  late final scale = widget.plan.input.scale(k)!;
  late final controller = TextEditingController(
    text: display(widget.plan.value(k)),
  );
  bool invalid = false;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void submit() {
    final v = number(controller.text);
    if (v != null && scale.accepts(v)) {
      Navigator.pop(context, v);
    } else {
      setState(() => invalid = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.plan;
    final value = number(controller.text);
    Widget step(int delta) {
      final next = value == null || !scale.accepts(value)
          ? null
          : scale.snap(value + delta * scale.step);
      return IconButton(
        tooltip: context.tr(delta < 0 ? '减少一格' : '增加一格'),
        onPressed: next == null || next == value
            ? null
            : () => setState(() {
                controller.text = display(next);
                invalid = false;
              }),
        icon: Icon(delta < 0 ? Icons.remove : Icons.add),
      );
    }

    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      title: LText(widget.item.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LText('推荐 ${display(p.recommended[k]!)} · 步长 ${display(scale.step)}'),
          if (p.notes[k] != null)
            LText(
              p.notes[k]!,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: context.appMuted),
            ),
          const SizedBox(height: 15),
          Text(
            '${display(scale.lo)} – ${display(scale.hi)} ${p.input.unit(widget.item)}',
            style: const TextStyle(fontFeatures: _figures),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: controller,
            inputFormatters: [_decimalInput],
            onChanged: (_) => setState(() => invalid = false),
            onFieldSubmitted: (_) => submit(),
            keyboardType: const TextInputType.numberWithOptions(
              decimal: true,
              signed: true,
            ),
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontFeatures: _figures),
            textAlign: TextAlign.center,
            decoration: InputDecoration(
              prefixIcon: step(-1),
              suffixIcon: step(1),
              errorText: invalid ? context.tr('请按范围和步长填写') : null,
              errorMaxLines: 4,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, p.recommended[k]),
          child: const LText('恢复推荐'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const LText('取消'),
        ),
        FilledButton(onPressed: submit, child: const LText('确定')),
      ],
    );
  }
}
