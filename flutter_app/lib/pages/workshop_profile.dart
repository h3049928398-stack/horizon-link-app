part of 'workshop_page.dart';

class WorkshopProfile extends StatefulWidget {
  const WorkshopProfile({
    super.key,
    required this.api,
    required this.game,
    this.app,
  });
  final AppController? app;
  final WorkshopApi? api;
  final HorizonGame game;

  @override
  State<WorkshopProfile> createState() => _WorkshopProfileState();
}

class _WorkshopProfileState extends State<WorkshopProfile>
    with WidgetsBindingObserver {
  String? _account;
  Future<AuthorProfile?>? _profile;
  bool _active = false;

  WorkshopApi? get api => widget.api;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    api?.addListener(_accountChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = TickerMode.valuesOf(context).enabled;
    if (_active != active) {
      _active = active;
      if (active) _refreshProfile();
    }
  }

  @override
  void didUpdateWidget(WorkshopProfile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api != api) {
      oldWidget.api?.removeListener(_accountChanged);
      api?.addListener(_accountChanged);
      _account = null;
      _profile = null;
      _refreshProfile();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _active) {
      setState(_refreshProfile);
    }
  }

  void _accountChanged() {
    if (_account == api?.author) return;
    setState(() {
      _profile = null;
      _refreshProfile();
    });
  }

  void _refreshProfile() {
    final service = api;
    _account = service?.author;
    _profile = _active && service != null && _account != null
        ? service.profile().then<AuthorProfile?>(
            (profile) => profile,
            onError: (Object _) => null,
          )
        : null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    api?.removeListener(_accountChanged);
    super.dispose();
  }

  Future<void> _manage(BuildContext context, bool cancel) async {
    if (cancel && !await _confirm(context, '注销账号', '注销将删除账号和作品，无法恢复。')) return;
    if (!context.mounted) return;
    try {
      if (cancel) {
        await api!.cancelAccount();
      } else {
        await api!.logout();
      }
    } catch (e) {
      if (context.mounted) _message(context, _error(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AuthorProfile?>(
      key: ObjectKey(_account),
      future: _profile,
      builder: (context, snapshot) => _header(
        context,
        _account == null ? null : snapshot.data?.public.displayName ?? _account,
        snapshot.data?.public.badges ?? const {},
      ),
    );
  }

  Widget _header(
    BuildContext context,
    String? author,
    Set<AuthorBadge> badges,
  ) {
    final service = api;
    final signed = author != null;
    final scheme = Theme.of(context).colorScheme;
    final color = scheme.primary;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AppGroup(
        children: [
          InkWell(
            onTap: service == null || signed
                ? null
                : () async {
                    try {
                      final available = await service.available();
                      if (!context.mounted) return;
                      if (!available) {
                        _message(context, '创意工坊暂未开放');
                        return;
                      }
                      if (!service.signedIn) {
                        await _open<bool>(context, _Login(service));
                      }
                    } catch (e) {
                      if (context.mounted) _message(context, _error(e));
                    }
                  },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    color.withValues(alpha: .15),
                    color.withValues(alpha: 0),
                  ],
                ),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundColor: color,
                    foregroundColor: scheme.onPrimary,
                    child: signed
                        ? Text(
                            author.characters.first.toUpperCase(),
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                            ),
                          )
                        : const Icon(Icons.person_rounded, size: 40),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          author ??
                              context.tr(service == null ? '创意工坊' : '登录账号'),
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 5),
                        if (signed && badges.isNotEmpty) _AuthorBadges(badges),
                        LText(
                          service == null
                              ? '创意工坊暂未开放'
                              : signed
                              ? (service is WorkshopMock ? '模拟账号' : '工坊创作者')
                              : '登录后可投稿和管理作品',
                          style: TextStyle(
                            fontSize: 13,
                            color: context.appMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (signed)
                    AppMenu<bool>(
                      name: context.tr('账号管理'),
                      icon: const Icon(Icons.more_horiz),
                      options: [
                        (false, context.tr('退出登录')),
                        (true, context.tr('注销账号')),
                      ],
                      destructive: 1,
                      onChanged: (v) => _manage(context, v),
                    )
                  else if (service != null)
                    const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ),
          if (signed) ...[
            const Divider(indent: 16, endIndent: 16),
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const LText('修改工坊名称'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                await _open<void>(context, _EditDisplayName(service!));
                if (mounted) setState(_refreshProfile);
              },
            ),
            ListTile(
              leading: const Icon(Icons.folder_open_outlined),
              title: const LText('我的作品'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _open<void>(
                context,
                WorkshopPage(game: widget.game, api: service, mine: true),
              ),
            ),
          ],
          if (widget.app case final app?) ...[
            if (!signed) const Divider(indent: 16, endIndent: 16),
            ListTile(
              leading: const Icon(Icons.star_outline_rounded),
              title: const LText('我的收藏'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () =>
                  _open<void>(context, _WorkshopFavorites(app, service)),
            ),
          ],
        ],
      ),
    );
  }
}

class _AuthorBadges extends StatelessWidget {
  const _AuthorBadges(this.badges, {this.featured = false});
  final Set<AuthorBadge> badges;
  final bool featured;

  @override
  Widget build(BuildContext context) {
    if (badges.isEmpty && !featured) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        spacing: 5,
        runSpacing: 5,
        children: [
          for (final badge in AuthorBadge.values)
            if (badges.contains(badge)) _BadgeLabel(badge),
          if (featured) const _BadgeLabel(null),
        ],
      ),
    );
  }
}

class _BadgeLabel extends StatelessWidget {
  const _BadgeLabel(this.badge);
  final AuthorBadge? badge;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (lightInk, darkInk, icon) = switch (badge) {
      AuthorBadge.officialCreator => (
        0xff854400,
        0xffffcf75,
        Icons.workspace_premium,
      ),
      AuthorBadge.tuner => (0xff154ca6, 0xffa8ccff, Icons.build_rounded),
      AuthorBadge.liveryArtist => (0xff6733a6, 0xffd8b7ff, Icons.brush_rounded),
      null => (0xff775000, 0xffffd990, Icons.star_rounded),
    };
    final ink = Color(dark ? darkInk : lightInk);
    final fallback = Icon(icon, size: 16, color: ink);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: ink.withValues(alpha: dark ? .13 : .08),
        borderRadius: BorderRadius.circular(7),
        border: Border.all(color: ink.withValues(alpha: .16)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(3, 2, 6, 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (badge case final value?)
              Image.asset(
                'assets/workshop_${value.name}.png',
                width: 19,
                height: 19,
                cacheWidth: 76,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => fallback,
              )
            else
              fallback,
            const SizedBox(width: 3),
            Flexible(
              child: LText(
                badge?.label ?? '作品推荐',
                style: TextStyle(
                  color: ink,
                  fontSize: 11,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EditDisplayName extends StatefulWidget {
  const _EditDisplayName(this.api);
  final WorkshopApi api;

  @override
  State<_EditDisplayName> createState() => _EditDisplayNameState();
}

class _EditDisplayNameState extends State<_EditDisplayName> {
  final _name = TextEditingController();
  AuthorProfile? _profile;
  String? _errorText;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _load({String? submit}) async {
    setState(() {
      _busy = true;
      _errorText = null;
    });
    try {
      final profile = submit == null
          ? await widget.api.profile()
          : await widget.api.requestDisplayName(submit);
      if (!mounted) return;
      _profile = profile;
      if (submit != null) _name.clear();
    } catch (e) {
      if (!mounted) return;
      _errorText = switch (e) {
        WorkshopError.missing => '服务暂未开放改名功能',
        WorkshopError.conflict => '已有改名申请，请刷新查看审核状态',
        _ => _error(e),
      };
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submit(AuthorProfile profile) {
    final name = _name.text.trim();
    if (!Rules.validDisplayName(name) || name == profile.public.displayName) {
      setState(() => _errorText = '请输入不同的工坊名称，最多 30 字');
      return;
    }
    _load(submit: name);
  }

  @override
  Widget build(BuildContext context) {
    final profile = _profile;
    final request = profile?.nameRequest;
    return Scaffold(
      appBar: AppBar(
        title: const LText('修改工坊名称'),
        actions: [
          IconButton(
            tooltip: context.tr('刷新'),
            icon: const Icon(Icons.refresh),
            onPressed: _busy ? null : () => _load(),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (profile != null) ...[
              const LText('当前公开名称'),
              Text(
                profile.public.displayName,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              _AuthorBadges(profile.public.badges),
              const SizedBox(height: 24),
              if (request != null) ...[
                LText(switch (request.state) {
                  NameReview.pending => '改名待审核',
                  NameReview.approved => '改名审核通过',
                  NameReview.rejected => '改名审核未通过',
                }),
                Text(request.displayName),
                const SizedBox(height: 16),
              ],
              if (request?.state != NameReview.pending) ...[
                TextField(
                  controller: _name,
                  enabled: !_busy,
                  maxLength: Rules.playerName,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) {
                    if (!_busy) _submit(profile);
                  },
                  decoration: InputDecoration(
                    labelText: context.tr('新工坊名称'),
                    helperText: context.tr('建议和游戏名称一致'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                FilledButton(
                  onPressed: _busy ? null : () => _submit(profile),
                  child: const LText('提交审核'),
                ),
              ],
              const LText('审核通过后才会展示新名称。'),
            ],
            if (_errorText case final text?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: LText(
                  text,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
