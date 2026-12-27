part of 'workshop_page.dart';

class _Login extends StatefulWidget {
  const _Login(this.api);
  final WorkshopApi api;
  @override
  State<_Login> createState() => _LoginState();
}

class _LoginState extends State<_Login> {
  final phone = TextEditingController(), otp = TextEditingController();
  static const channel = MethodChannel('horizon_link/carrier');
  bool busy = false, agreed = false, supported = false, carrier = false;
  @override
  void initState() {
    super.initState();
    if (widget.api case HttpWorkshopApi(carrierEnabled: true)) {
      carrier = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _probe());
    }
  }

  Future<void> _probe() async {
    if (!mounted) return;
    try {
      supported = await channel.invokeMethod<bool>('ready') == true;
    } on PlatformException {
      supported = false;
    } on MissingPluginException {
      supported = false;
    }
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (supported) {
      await _authorize();
    } else {
      setState(() => carrier = false);
    }
  }

  void _changeConsent(bool? value) {
    setState(() {
      agreed = value == true;
      error = null;
    });
  }

  bool _consented() {
    if (agreed) return true;
    setState(() => error = '请先阅读并同意用户协议和隐私政策');
    return false;
  }

  final _brandKey = GlobalKey();
  bool checkSettings = false;

  // Render the same non-interactive wordmark on both screens. The SDK alone
  // renders the masked number, operator agreement and authorization controls.
  Future<Uint8List?> _brandImage() async {
    if (!Platform.isAndroid && !Platform.isIOS) return null;
    await WidgetsBinding.instance.endOfFrame;
    final boundary = _brandKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary) return null;
    final image = await boundary.toImage(pixelRatio: 3);
    try {
      return (await image.toByteData(format: ui.ImageByteFormat.png))?.buffer
          .asUint8List();
    } finally {
      image.dispose();
    }
  }

  Future<void> _authorize() async {
    if (busy) return;
    FocusScope.of(context).unfocus();
    carrier = true;
    agreed = false;
    setState(() {
      busy = true;
      error = null;
      carrierDiagnostic = null;
      checkSettings = false;
    });
    try {
      final brand = await _brandImage();
      if (!mounted) return;
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final screen = MediaQuery.sizeOf(context);
      final height =
          screen.height -
          MediaQuery.paddingOf(context).vertical -
          kToolbarHeight;
      final token = await channel.invokeMethod<String>('authorize', {
        'brand': brand,
        'style': {
          'surface': theme.scaffoldBackgroundColor.toARGB32(),
          'ink': colors.onSurface.toARGB32(),
          'muted': colors.onSurfaceVariant.toARGB32(),
          'accent': colors.primary.toARGB32(),
          'buttonInk': colors.onPrimary.toARGB32(),
          'divider': colors.outlineVariant.toARGB32(),
          'height': height.round(),
          'width': screen.width.round(),
        },
        '用户协议': _Agreement.lines.map((line) => context.tr(line)).join('\n\n'),
        '隐私政策': privacyText(english),
      });
      if (!mounted) return;
      if (token == null || token.isEmpty) {
        Navigator.pop(context, false);
        return;
      }
      await (widget.api as HttpWorkshopApi).loginWithCarrier(token);
      if (mounted) Navigator.pop(context, true);
    } on PlatformException catch (e) {
      if (!mounted) return;
      if (e.code == 'cancel') {
        Navigator.pop(context, false);
      } else {
        carrier = false;
        if (e.code != 'switch') {
          error = '本机号码认证不可用，请使用短信登录';
          carrierDiagnostic = _diagnostic(e);
          checkSettings =
              e.details is Map && e.details['checkSettings'] == true;
          if (checkSettings) {
            error = '运营商取号失败。请检查移动数据和系统权限管理中的一键登录取号权限，返回后重新取号。';
          }
        }
      }
    } catch (e) {
      error = e is WorkshopThrottle || e is WorkshopError
          ? _error(e)
          : '本机号码认证不可用，请使用短信登录';
      carrier = false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  String? error, sentTo, carrierDiagnostic;

  String? _diagnostic(PlatformException error) {
    if (!error.code.startsWith('carrier-')) return null;
    final details = error.details;
    final rawCode = details is Map ? details['sdkCode'] : null;
    final rawId = details is Map ? details['bundleId'] : null;
    final sdk = rawCode is String && RegExp(r'^\d{6}$').hasMatch(rawCode)
        ? rawCode
        : error.code;
    final bundle =
        rawId is String && RegExp(r'^[a-zA-Z0-9.\-]+$').hasMatch(rawId)
        ? rawId
        : null;
    return [error.code, if (sdk != error.code) sdk, ?bundle].join(' · ');
  }

  @override
  void dispose() {
    phone.dispose();
    otp.dispose();
    super.dispose();
  }

  Future<void> submit(bool verify) async {
    if (busy || !_consented()) return;
    final number = phone.text.trim();
    if (!Rules.phone.hasMatch(number)) {
      setState(() => error = '请输入中国大陆手机号');
      return;
    }
    if (verify &&
        (number != sentTo || !RegExp(r'^\d{6}$').hasMatch(otp.text))) {
      setState(() => error = '请获取并填写六位验证码');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (verify) {
        await widget.api.login(number, otp.text);
        if (mounted) Navigator.pop(context, true);
      } else {
        await widget.api.send(number);
        if (mounted) {
          sentTo = number;
          _message(context, widget.api is WorkshopMock ? '模拟验证码已生成' : '验证码已发送');
        }
      }
    } catch (e) {
      error = e == WorkshopError.auth ? '请获取并填写六位验证码' : _error(e);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  bool get english =>
      Localizations.of<AppCopy>(context, AppCopy)?.language == 'en';
  Widget _link(String label, Widget page) => TextButton(
    onPressed: busy ? null : () => _open<void>(context, page),
    style: TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 6),
    ),
    child: LText(
      label,
      style: const TextStyle(decoration: TextDecoration.underline),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final short =
        MediaQuery.sizeOf(context).height < 680 ||
        MediaQuery.viewInsetsOf(context).bottom > 0;
    final brand = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.speed_rounded, size: short ? 32 : 46, color: colors.primary),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            'Horizon Link',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -1,
            ),
          ),
        ),
      ],
    );
    if (carrier) {
      return PopScope(
        canPop: false,
        child: Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            leading: const SizedBox.shrink(),
            title: const LText('本机号码登录'),
          ),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final top = ((constraints.maxHeight - (short ? 390 : 430)) / 2)
                    .clamp(8.0, 180.0);
                return Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    Positioned(
                      top: top,
                      child: RepaintBoundary(key: _brandKey, child: brand),
                    ),
                    const Center(child: CircularProgressIndicator()),
                  ],
                );
              },
            ),
          ),
        ),
      );
    }
    InputDecoration field(String title) => InputDecoration(
      labelText: context.tr(title),
      filled: true,
      fillColor: colors.surfaceContainerLow,
      counterText: '',
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none,
      ),
    );
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(title: const LText('短信登录')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 410),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(child: brand),
                    SizedBox(height: short ? 20 : 52),
                    if (widget.api is WorkshopMock)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          english
                              ? 'Test only. Use 13800000000 and code 123456. No SMS will be sent.'
                              : '仅限模拟账号 13800000000，验证码 123456。不会发送短信。',
                        ),
                      ),
                    TextField(
                      controller: phone,
                      enabled: !busy,
                      keyboardType: TextInputType.phone,
                      maxLength: 11,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: field('中国大陆手机号')
                          .copyWith(prefixText: '+86  '),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: otp,
                      enabled: !busy,
                      maxLength: 6,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      autofillHints: const [AutofillHints.oneTimeCode],
                      decoration: field('短信验证码').copyWith(
                        suffixIcon: TextButton(
                          onPressed: busy ? null : () => submit(false),
                          child: const LText('获取验证码'),
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: busy ? null : () => submit(true),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(54),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                      child: busy
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const LText('验证并继续'),
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: LText(
                          error!,
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                    if (checkSettings)
                      Wrap(
                        children: [
                          TextButton(
                            onPressed: busy
                                ? null
                                : () async {
                                    final opened = await channel
                                        .invokeMethod<bool>('appSettings');
                                    if (context.mounted && opened != true) {
                                      _message(
                                        context,
                                        '请在系统设置中打开 Horizon Link 的权限管理',
                                      );
                                    }
                                  },
                            child: const Text('打开应用设置'),
                          ),
                          TextButton(
                            onPressed: busy ? null : _authorize,
                            child: const Text('重新取号'),
                          ),
                        ],
                      ),
                    if (carrierDiagnostic case final diagnostic?)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: SelectableText(
                          diagnostic,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Checkbox(
                          shape: const CircleBorder(),
                          semanticLabel: context.tr('同意用户协议和隐私政策'),
                          value: agreed,
                          onChanged: busy ? null : _changeConsent,
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                LText(
                                  '获取验证码时将向开发者及阿里云提交手机号。首次登录将自动注册工坊账号。请阅读并同意',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    height: 1.6,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                Wrap(
                                  children: [
                                    _link('用户协议', const _Agreement()),
                                    _link(
                                      '隐私政策',
                                      PrivacyPage(english: english),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (supported) ...[
                      SizedBox(height: short ? 8 : 36),
                      Row(
                        children: [
                          const Expanded(child: Divider()),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: LText(
                              '更多登录方式',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          const Expanded(child: Divider()),
                        ],
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.sim_card_outlined),
                        label: const LText('本机号码登录'),
                        onPressed: busy ? null : _authorize,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Agreement extends StatelessWidget {
  const _Agreement();
  static const lines = [
    '游客可浏览和举报。首次验证手机号后创建工坊账号，请使用本人号码并妥善保管验证码。',
    '请仅投稿原创或获授权的车辆调校和涂装。图片、说明须与作品相关，不得侵权、泄露隐私或发布违法内容。',
    '投稿即授权我们为审核和展示作品保存和展示相关内容。通过审核后作品公开，修改后重新审核。违规作品可被下架，违规账号可被限制使用。',
    '你可在我的作品中撤回和删除作品，在设置中注销账号。申诉或咨询请联系隐私政策中的邮箱。',
  ];
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const LText('用户协议')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Horizon Link · ${context.tr("创意工坊")}',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 20),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: LText(line, style: const TextStyle(height: 1.6)),
            ),
        ],
      ),
    ),
  );
}
