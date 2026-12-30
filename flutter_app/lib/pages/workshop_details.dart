part of 'workshop_page.dart';

Future<bool> _confirm(BuildContext context, String action, String text) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: LText(action),
        content: LText(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const LText('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: LText(action),
          ),
        ],
      ),
    ) ??
    false;

// Only mounted public thumbnails share a request across layout changes.
typedef _Thumbnails = Map<Preview, _Thumbnail>;

class _Thumbnail {
  _Thumbnail(Future<Uint8List> Function() read)
    : pending = Future<Uint8List>.sync(read);
  final Future<Uint8List> pending;
  int users = 0;
}

class _Photo extends StatefulWidget {
  const _Photo(
    this.image, {
    this.small = false,
    this.full = false,
    this.fit = BoxFit.contain,
  });
  final BoxFit fit;
  final bool small, full;
  final Preview image;
  @override
  State<_Photo> createState() => _PhotoState();
}

class _PhotoState extends State<_Photo> {
  late Future<Uint8List>? pending;
  MemoryImage? provider;
  _Thumbnails? _thumbnails;
  _Thumbnail? _request;
  _Thumbnails? get _currentThumbnails => widget.small
      ? context.findAncestorStateOfType<_WorkshopPageState>()?._thumbnails
      : null;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    provider?.evict();
    provider = null;
    final image = widget.image;
    final load = widget.small
        ? image.thumbnail
        : widget.full
        ? image.hd
        : null;
    final read = load ?? image.load;
    final thumbnails = _thumbnails = _currentThumbnails;
    if (thumbnails == null || read == null) {
      pending = read == null ? null : Future<Uint8List>.sync(read);
      return;
    }
    final request = thumbnails[image] ??= _Thumbnail(read);
    request.users++;
    _request = request;
    pending = request.pending;
  }

  void _release(Preview image) {
    final request = _request;
    if (request != null && --request.users == 0) _thumbnails!.remove(image);
    _request = null;
  }

  @override
  void didUpdateWidget(_Photo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.image != widget.image || _thumbnails != _currentThumbnails) {
      _release(oldWidget.image);
      _load();
    }
  }

  @override
  void dispose() {
    _release(widget.image);
    provider?.evict();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final compact = widget.fit == BoxFit.cover;
    Widget failed() {
      _release(widget.image);
      return Center(
        child: Icon(
          Icons.broken_image_outlined,
          size: compact ? 20 : null,
          semanticLabel: context.tr('图片加载失败'),
        ),
      );
    }

    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: FutureBuilder<Uint8List>(
          key: ValueKey((widget.image, _thumbnails)),
          future: pending,
          initialData:
              widget.image.variants?[widget.small
                  ? PhotoSize.thumb
                  : widget.full
                  ? PhotoSize.hd
                  : PhotoSize.preview],
          builder: (context, s) {
            if (s.hasError || pending == null && !s.hasData) return failed();
            if (!s.hasData) {
              return Center(
                child: compact
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const CircularProgressIndicator(),
              );
            }
            return Image(
              image: provider ??= MemoryImage(s.requireData),
              fit: widget.fit,
              errorBuilder: (context, error, stack) => failed(),
              semanticLabel: context.tr('预览图片'),
            );
          },
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary(this.work, this.mine, {this.details = false});
  final Work work;
  final bool mine, details;
  @override
  Widget build(BuildContext context) {
    final d = work.draft;
    final date = work.publishedAt?.toLocal();
    final status = switch (work.state) {
      Review.pending => '待审核',
      Review.approved => '审核通过',
      Review.rejected => '审核未通过',
      Review.removed => '已下架',
      Review.withdrawn => '已撤回',
    };
    final type = Theme.of(context).textTheme;
    final meta = type.bodySmall?.copyWith(color: context.appMuted);
    String two(int n) => n.toString().padLeft(2, '0');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _AuthorBadges(
                          work.authorProfile?.badges ?? const {},
                          featured:
                              work.recommended && work.state == Review.approved,
                        ),
                        Text(
                          work.displayAuthor,
                          semanticsLabel:
                              '${context.tr('工坊作者')} ${work.displayAuthor}',
                          maxLines: details ? null : 1,
                          overflow: details ? null : TextOverflow.ellipsis,
                          style: type.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    if (date != null)
                      Text(
                        '${date.year}.${two(date.month)}.${two(date.day)}  ${two(date.hour)}:${two(date.minute)}',
                        style: meta,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.name,
                          maxLines: details ? null : 2,
                          overflow: details ? null : TextOverflow.ellipsis,
                          style: type.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            height: 1.25,
                          ),
                        ),
                        const SizedBox(height: 4),
                        _CarText(d.game, d.ordinal),
                        if (d.tuneType case final type?)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: LText(type.label, style: meta),
                          ),
                      ],
                    ),
                  ),
                  if (d.performance != null || d.pi != null) ...[
                    const SizedBox(width: 8),
                    _PerformanceBadge(d),
                  ],
                ],
              ),
              if (d.description.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  d.description,
                  maxLines: details ? null : 2,
                  overflow: details ? null : TextOverflow.ellipsis,
                  style: type.bodyMedium?.copyWith(height: 1.55),
                ),
              ],
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    d.game.label,
                    style: meta?.copyWith(
                      color: context.appAccentText,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  LText(_kind(d.kind), style: meta),
                  if (mine)
                    LText(
                      status,
                      style: meta?.copyWith(
                        color: context.appAccentText,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                ],
              ),
              if (d.gamertag != null) ...[
                const SizedBox(height: 4),
                Text('${context.tr('地平线玩家')}  ${d.gamertag}', style: meta),
              ],
              if (mine && work.reason != null) Text(work.reason!),
            ],
          ),
        ),
        for (final image in d.images.take(details ? d.images.length : 1))
          if (details && (image.hd != null || image.variants != null))
            InkWell(
              onTap: () => showDialog<void>(
                context: context,
                builder: (ctx) => Dialog.fullscreen(
                  child: Scaffold(
                    appBar: AppBar(),
                    body: InteractiveViewer(
                      maxScale: 6,
                      child: Center(child: _Photo(image, full: true)),
                    ),
                  ),
                ),
              ),
              child: _Photo(image),
            )
          else
            _Photo(image, small: !details),
      ],
    );
  }
}

class _PerformanceBadge extends StatelessWidget {
  const _PerformanceBadge(this.draft);
  final Draft draft;
  @override
  Widget build(BuildContext context) {
    final grade = draft.performance == Rules.custom
        ? Rules.gradeForPi(draft.game, draft.pi) ?? Rules.custom
        : draft.performance;
    final tone = switch (grade) {
      'D' => const Color(0xff40cde2),
      'C' => const Color(0xffffd435),
      'B' => const Color(0xffff922a),
      'A' => const Color(0xffce2339),
      'S1' => const Color(0xff8638cb),
      'S2' => const Color(0xff2063d0),
      'R' => const Color(0xffbe1477),
      'X' => const Color(0xff57d46d),
      _ => Theme.of(context).colorScheme.primary,
    };
    final label = grade == null ? 'PI' : _performanceLabel(context, grade);
    final ink = tone.computeLuminance() > .18 ? Colors.black : Colors.white;
    return Semantics(
      label: 'PI $label ${draft.pi ?? ''}',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: tone,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  label,
                  style: TextStyle(
                    color: ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              if (draft.pi != null)
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  child: Text(
                    '${draft.pi}',
                    style: const TextStyle(
                      color: Color(0xff151820),
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Code extends StatelessWidget {
  const _Code(this.draft, {this.compact = false});
  final bool compact;
  final Draft draft;
  String get code => draft.code;
  bool get byId => draft.codeType == CodeType.gamertag;
  @override
  Widget build(BuildContext context) {
    final copy = IconButton(
      tooltip: context.tr(byId ? '复制游戏 ID' : '复制分享代码'),
      icon: const Icon(Icons.copy_rounded),
      iconSize: compact ? 20 : null,
      color: compact ? context.appAccentText : null,
      onPressed: () async {
        try {
          await Clipboard.setData(ClipboardData(text: code));
          if (context.mounted) {
            _message(context, byId ? '游戏 ID 已复制' : '分享代码已复制');
          }
        } catch (_) {
          if (context.mounted) _message(context, '复制失败');
        }
      },
    );
    if (compact) {
      return SizedBox.square(dimension: kMinInteractiveDimension, child: copy);
    }
    return ListTile(
      subtitle: byId ? const LText('游戏 ID') : null,
      title: Text(
        byId
            ? code
            : [
                code.substring(0, 3),
                code.substring(3, 6),
                code.substring(6),
              ].join(' '),
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          letterSpacing: 1,
        ),
      ),
      trailing: copy,
    );
  }
}

Future<Work> _publicWork(WorkshopApi api, String id) async {
  final work = await api.detail(id);
  if (!work.visible || work.id != id) throw WorkshopError.missing;
  return work;
}

class _Details extends StatefulWidget {
  const _Details(this.api, this.work, this.mine, {this.app});
  final AppController? app;
  final WorkshopApi api;
  final Work work;
  final bool mine;
  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> {
  late Future<Work> result = fetch();
  bool busy = false, reported = false;
  final reportKeys = <Reason, String>{};
  Future<Work> fetch() async {
    if (widget.mine) return widget.api.ownDetail(widget.work.id);
    return _publicWork(widget.api, widget.work.id);
  }

  void _reload() {
    setState(() {
      result = fetch();
    });
  }

  Future<void> _act(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await task();
    } catch (e) {
      if (mounted) {
        if (e == WorkshopError.forbidden ||
            e == WorkshopError.stale ||
            e == WorkshopError.conflict ||
            e == WorkshopError.auth ||
            e == WorkshopError.missing) {
          _reload();
        }
        _message(context, _error(e));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _report() async {
    final reason = await showModalBottomSheet<Reason>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final r in Reason.values)
              ListTile(
                title: LText(switch (r) {
                  Reason.invalid =>
                    widget.work.draft.codeType == CodeType.gamertag
                        ? '游戏 ID 无效'
                        : '分享代码无效',
                  Reason.rights => '侵权或未经授权',
                  Reason.inappropriate => '内容不当',
                }),
                onTap: () => Navigator.pop(context, r),
              ),
          ],
        ),
      ),
    );
    if (reason == null || !mounted) return;
    await _act(() async {
      await widget.api.report(
        widget.work.id,
        reason,
        reportKeys.putIfAbsent(reason, Rules.requestId),
      );
      if (mounted) {
        reported = true;
        _message(context, '举报已提交');
      }
    });
  }

  Future<void> _remove(Work w, bool delete) async {
    if (!await _confirm(
          context,
          delete ? '删除作品' : '撤回作品',
          delete ? '删除后无法恢复。' : '撤回后作品将不再公开。',
        ) ||
        !mounted) {
      return;
    }
    await _act(() async {
      if (delete) {
        await widget.api.delete(w);
      } else {
        await widget.api.withdraw(w);
      }
      if (mounted) Navigator.pop(context);
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const LText('作品详情'),
      actions: [
        if (!widget.mine && widget.app != null)
          FutureBuilder<Work>(
            future: result,
            builder: (context, snapshot) {
              final work = snapshot.data;
              if (snapshot.connectionState != ConnectionState.done ||
                  work == null) {
                return const SizedBox.shrink();
              }
              final app = widget.app!;
              final saved = app.settings.workshopFavorites.contains(work.id);
              return IconButton(
                tooltip: context.tr(saved ? '取消收藏' : '收藏作品'),
                isSelected: saved,
                icon: const Icon(Icons.star_outline_rounded),
                selectedIcon: Icon(
                  Icons.star_rounded,
                  color: context.appAccentText,
                ),
                onPressed: () {
                  app.toggleWorkshopFavorite(work.id);
                  setState(() {});
                },
              );
            },
          ),
        if (widget.api is HttpWorkshopApi)
          IconButton(
            tooltip: context.tr('刷新'),
            onPressed: busy ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
      ],
    ),
    body: SafeArea(
      child: FutureBuilder<Work>(
        future: result,
        builder: (context, s) {
          if (s.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LText(_error(s.error)),
                  TextButton(
                    onPressed: _reload,
                    child: const LText('重试'),
                  ),
                ],
              ),
            );
          }
          final w = s.connectionState == ConnectionState.done ? s.data : null;
          if (w == null) {
            return const Center(child: CircularProgressIndicator());
          }
          final d = w.draft;
          return ListView(
            padding: const EdgeInsets.all(appGutter),
            children: [
              AppGroup(
                children: [
                  _Summary(w, widget.mine, details: true),
                  Divider(height: 1, color: context.appLine),
                  _Code(d),
                ],
              ),
              const SizedBox(height: 16),
              if (busy)
                const LinearProgressIndicator()
              else if (!widget.mine)
                TextButton.icon(
                  onPressed: reported ? null : _report,
                  icon: const Icon(Icons.flag_outlined),
                  label: LText(reported ? '举报已提交' : '举报作品'),
                )
              else ...[
                if (w.state != Review.removed)
                  FilledButton(
                    onPressed: () async {
                      final saved = await _open<bool>(
                        context,
                        _Editor(
                          widget.api,
                          d.game,
                          d.kind,
                          d.ordinal,
                          previous: w,
                        ),
                      );
                      if (!context.mounted) return;
                      if (saved == true) {
                        Navigator.pop(context);
                      } else {
                        _reload();
                      }
                    },
                    child: const LText('修改作品'),
                  ),
                if (w.state == Review.pending || w.state == Review.approved)
                  TextButton(
                    onPressed: () => _remove(w, false),
                    child: const LText('撤回作品'),
                  ),
                if (w.state == Review.withdrawn)
                  TextButton(
                    onPressed: () => _remove(w, true),
                    child: const LText('删除作品'),
                  ),
              ],
            ],
          );
        },
      ),
    ),
  );
}
