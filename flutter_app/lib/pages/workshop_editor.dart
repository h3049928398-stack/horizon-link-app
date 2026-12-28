part of 'workshop_page.dart';

class _Editor extends StatefulWidget {
  const _Editor(
    this.api,
    this.game,
    this.kind,
    this.car, {
    this.previous,
    this.seed,
  });
  final TuneSeed? seed;
  final WorkshopApi api;
  final HorizonGame game;
  final Kind kind;
  final int? car;
  final Work? previous;
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  final form = GlobalKey<FormState>();
  late HorizonGame game = widget.game;
  late Kind kind = widget.kind;
  late int? car = widget.car;
  late final photos = [...?widget.previous?.draft.images];
  late TuneType? tuneType =
      widget.previous?.draft.tuneType ?? widget.seed?.type;
  late String? performance =
      widget.previous?.draft.performance ??
      (widget.seed?.pi != null ? Rules.custom : null);
  late CodeType codeType = widget.previous?.draft.codeType ?? CodeType.shareCode;
  String alternateCode = '';
  late String gamertag = widget.previous?.draft.gamertag ?? '';
  late String name = widget.previous?.draft.name ?? widget.seed?.name ?? '',
      description = widget.previous?.draft.description ?? '',
      code = widget.previous?.draft.code ?? '',
      pi =
          widget.previous?.draft.pi?.toString() ??
          widget.seed?.pi?.toString() ??
          '';
  bool checked = false, busy = false, attempted = false;
  String? request;
  void change(VoidCallback update) {
    retryBytes = null;
    setState(() {
      request = null;
      update();
    });
  }

  int? completed;
  bool cancelled = false;
  Uint8List? retryBytes;
  int? retryIndex;
  Future<void> pick([int? index, Uint8List? retry]) async {
    if (busy || index == null && photos.length >= Rules.images) return;
    cancelled = false;
    setState(() {
      busy = true;
      retryBytes = null;
    });
    Uint8List? bytes;
    try {
      bytes = retry ?? await pickPreview();
      if (bytes == null || !mounted) return;
      setState(() => completed = 0);
      final image = await prepareImage(
        bytes,
        progress: (n) {
          if (mounted) setState(() => completed = n);
        },
        cancelled: () => cancelled || !mounted,
      );
      if (!mounted || cancelled) return;
      change(() {
        if (index == null) {
          photos.add(image);
        } else {
          photos[index] = image;
        }
      });
    } catch (_) {
      if (mounted && !cancelled) {
        retryBytes = bytes;
        retryIndex = index;
        _message(context, '无法读取图片，请检查格式和大小');
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          completed = null;
        });
      }
    }
  }

  Future<void> save() async {
    if (busy) return;
    setState(() => attempted = true);
    if (!form.currentState!.validate() ||
        car == null ||
        (kind == Kind.tune && (performance == null || tuneType == null)) ||
        !checked) {
      _message(context, '请检查必填项和授权声明');
      return;
    }
    final draft = Draft(
      game: game,
      kind: kind,
      ordinal: car!,
      name: name.trim(),
      code: codeType.normalize(code)!,
      codeType: codeType,
      description: description.trim(),
      authorized: checked,
      gamertag: gamertag.trim().isEmpty ? null : gamertag.trim(),
      tuneType: kind == Kind.tune ? tuneType : null,
      performance: kind == Kind.tune ? performance : null,
      pi: kind != Kind.tune
          ? null
          : performance == Rules.custom
          ? int.tryParse(pi)
          : Rules.maxPi(game, performance!),
      images: photos,
    );
    if (!draft.valid) {
      _message(context, '请检查输入内容');
      return;
    }
    setState(() => busy = true);
    try {
      final result = await widget.api.save(
        draft,
        request ??= Rules.requestId(),
        previous: widget.previous,
      );
      if (result.state != Review.pending) throw WorkshopError.conflict;
      if (mounted) {
        _message(context, '已提交，等待审核');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (!mounted) return;
      _message(context, _error(e));
      if (e == WorkshopError.auth ||
          (widget.previous != null && e == WorkshopError.conflict) ||
          e == WorkshopError.stale ||
          e == WorkshopError.missing ||
          (widget.previous != null && e == WorkshopError.forbidden)) {
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(
    String label,
    String initial,
    ValueChanged<String> changeValue, {
    int? limit,
    int lines = 1,
    bool number = false,
    String? Function(String)? check,
  }) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: TextFormField(
      key: ValueKey(label),
      initialValue: initial,
      maxLength: limit,
      maxLines: lines,
      keyboardType: number
          ? TextInputType.number
          : lines > 1
          ? TextInputType.multiline
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: context.tr(label),
        errorMaxLines: 3,
      ),
      onChanged: (s) {
        request = null;
        changeValue(s);
      },
      validator: (value) {
        final msg = check?.call(value ?? '');
        return msg == null ? null : context.tr(msg);
      },
    ),
  );
  @override
  Widget build(BuildContext context) {
    final warning = TextStyle(color: Theme.of(context).colorScheme.error);
    return Scaffold(
      appBar: AppBar(title: LText(widget.previous == null ? '作品投稿' : '修改作品')),
      bottomNavigationBar: completed == null
          ? null
          : SafeArea(
              child: ListTile(
                title: Text('${context.tr('正在处理图片')}  $completed/3'),
                subtitle: LinearProgressIndicator(value: completed! / 3),
                trailing: TextButton(
                  onPressed: cancelled
                      ? null
                      : () => setState(() => cancelled = true),
                  child: const LText('取消'),
                ),
              ),
            ),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: busy,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(appGutter),
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.api is WorkshopMock)
                    const LText('开发模拟 · 数据仅在本次运行中保留'),
                  _Category(kind, (v) => change(() => kind = v)),
                  const SizedBox(height: 12),
                  _Vehicle(
                    game,
                    car,
                    (g, id, _) => change(() {
                      if (game != g) performance = null;
                      game = g;
                      car = id;
                    }),
                  ),
                  if (attempted && car == null) LText('请选择车辆', style: warning),
                  const SizedBox(height: 16),
                  SegmentedButton<CodeType>(
                    segments: const [
                      ButtonSegment(value: CodeType.shareCode, label: LText('分享代码')),
                      ButtonSegment(value: CodeType.gamertag, label: LText('游戏 ID')),
                    ],
                    selected: {codeType},
                    onSelectionChanged: (values) => change(() {
                      codeType = values.single;
                      final previousCode = code;
                      code = alternateCode;
                      alternateCode = previousCode;
                    }),
                  ),
                  field(
                    codeType == CodeType.shareCode ? '分享代码' : 'Xbox 游戏玩家代号',
                    code,
                    (s) => code = s,
                    number: codeType == CodeType.shareCode,
                    limit: codeType == CodeType.gamertag ? Rules.playerName : null,
                    check: (s) => codeType.normalize(s) != null ? null :
                      codeType == CodeType.shareCode ? '请输入九位分享代码' : '请输入有效的游戏 ID',
                  ),
                  if (codeType == CodeType.gamertag)
                    const LText('审核通过后将公开游戏 ID，玩家可在游戏中搜索该创作者。'),
                  field(
                    '作品名称',
                    name,
                    (s) => name = s,
                    limit: Rules.title,
                    check: (s) => s.trim().isEmpty
                        ? '请填写作品名称'
                        : Rules.plain(s, Rules.title)
                        ? null
                        : '请使用纯文本，不含链接',
                  ),
                  field(
                    '地平线玩家名称（选填）',
                    gamertag,
                    (s) => gamertag = s,
                    limit: Rules.playerName,
                    check: (s) =>
                        Rules.plain(s, Rules.playerName) ? null : '请使用纯文本，不含链接',
                  ),
                  if (kind == Kind.tune) ...[
                    const SizedBox(height: 14),
                    const LText(
                      '调校类型',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final type in TuneType.values)
                          ChoiceChip(
                            label: LText(type.label),
                            selected: tuneType == type,
                            showCheckmark: false,
                            onSelected: (_) => change(() => tuneType = type),
                          ),
                      ],
                    ),
                    if (attempted && tuneType == null)
                      LText('请选择调校类型', style: warning),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Expanded(
                          child: LText(
                            '性能等级',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Flexible(
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: _PerformanceMenu(
                              game,
                              performance,
                              (v) => change(() {
                                performance = v;
                                if (v != null && v != Rules.custom) {
                                  pi = Rules.maxPi(game, v).toString();
                                } else {
                                  pi = '';
                                }
                              }),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (attempted && performance == null)
                      LText('请选择性能等级', style: warning),
                    if (performance == Rules.custom)
                      field(
                        '自定义 PI',
                        pi,
                        (s) => pi = s,
                        number: true,
                        limit: 3,
                        check: (s) => RegExp(r'^[1-9]\d{0,2}$').hasMatch(s)
                            ? null
                            : '请输入 1 至 999',
                      ),
                  ],
                  field(
                    '作品说明（选填）',
                    description,
                    (s) => description = s,
                    lines: 4,
                    limit: Rules.description,
                    check: (s) => Rules.plain(s, Rules.description)
                        ? null
                        : '请使用纯文本，不含链接',
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${context.tr('预览图片')}  ${photos.length}/${Rules.images}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    'JPEG · PNG · HEIC · WebP   ≤ ${Rules.maxBytes ~/ 1048576} MB',
                    style: TextStyle(color: context.appMuted),
                  ),
                  if (retryBytes != null)
                    TextButton(
                      onPressed: () => pick(retryIndex, retryBytes),
                      child: const LText('重试'),
                    ),
                  for (var i = 0; i < photos.length; i++) ...[
                    _Photo(photos[i]),
                    Wrap(
                      alignment: WrapAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => pick(i),
                          child: const LText('重新选择'),
                        ),
                        TextButton(
                          onPressed: () => change(() => photos.removeAt(i)),
                          child: const LText('删除图片'),
                        ),
                      ],
                    ),
                  ],
                  if (photos.length < Rules.images)
                    OutlinedButton.icon(
                      onPressed: () => pick(),
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: const LText('选择图片'),
                    ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: checked,
                    onChanged: (v) => change(() => checked = v == true),
                    title: LText(
                      '我确认作品及图片为原创或已获授权',
                      style: attempted && !checked ? warning : null,
                    ),
                  ),
                  if (widget.previous?.state == Review.approved)
                    const LText('修改后将暂停公开，审核通过后重新展示。'),
                  if (busy) const LinearProgressIndicator(),
                  FilledButton(
                    onPressed: busy ? null : save,
                    child: const LText('提交审核'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
