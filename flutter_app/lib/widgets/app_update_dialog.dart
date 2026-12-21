import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/android_app_update.dart';
import '../services/app_version_check.dart';

bool _showing = false;
String? _lastShown;

Future<void> showAppUpdate(
  BuildContext context,
  String installed,
  AppUpdate update, {
  bool automatic = false,
}) async {
  if (_showing ||
      !context.mounted ||
      (automatic && _lastShown == update.version))
    return;
  _showing = true;
  try {
    await AndroidAppUpdate.instance.remember('prompted', update.version);
    if (!context.mounted) return;
    _lastShown = update.version;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _AppUpdateDialog(installed: installed, update: update),
    );
  } finally {
    _showing = false;
  }
}

class _AppUpdateDialog extends StatefulWidget {
  const _AppUpdateDialog({required this.installed, required this.update});

  final String installed;
  final AppUpdate update;

  @override
  State<_AppUpdateDialog> createState() => _AppUpdateDialogState();
}

class _AppUpdateDialogState extends State<_AppUpdateDialog> {
  final _service = AndroidAppUpdate.instance;
  late UpdateSource? _selected = widget.update.sources.firstOrNull;
  UpdateSource? _active;
  UpdateSource? _switchTo;
  Timer? _poller;
  bool _busy = false;
  bool _installing = false;
  bool _cancelled = false;
  bool _ready = false;
  bool _verifying = false;
  bool _polling = false;
  bool _tried = false;
  int _bytes = 0;
  int _speed = 0;
  String? _message;

  bool get _english => Localizations.localeOf(context).languageCode == 'en';
  String _text(String chinese, String english) => _english ? english : chinese;

  String _sourceName(UpdateSource source) =>
      source.name == 'atomgit' ? 'AtomGit' : 'Gitee';

  String _size(int size) {
    if (size >= 1048576) return '${(size / 1048576).toStringAsFixed(1)} MiB';
    if (size >= 1024) return '${(size / 1024).toStringAsFixed(1)} KiB';
    return '$size B';
  }

  Future<void> _poll() async {
    if (_polling) return;
    _polling = true;
    final source = _active;
    try {
      final progress = await _service.progress();
      if (!mounted || source != _active || !_busy || _installing) return;
      setState(() {
        _bytes = progress['bytes'] as int? ?? 0;
        _speed = progress['speed'] as int? ?? 0;
        _verifying = progress['verifying'] == true;
      });
    } on PlatformException {
      // The download result reports any terminal error.
    } finally {
      _polling = false;
    }
  }

  Future<void> _download(UpdateSource first) async {
    setState(() {
      _busy = true;
      _tried = true;
      _cancelled = false;
      _message = null;
    });
    _poller = Timer.periodic(const Duration(milliseconds: 500), (_) => _poll());
    final sources = [
      first,
      ...widget.update.sources.where((source) => source != first),
    ];
    try {
      for (final source in sources) {
        if (!mounted || _cancelled) break;
        setState(() {
          _active = source;
          _bytes = 0;
          _speed = 0;
          _verifying = false;
        });
        try {
          await _service.download(widget.update, source);
          if (!mounted || _cancelled) break;
          setState(() {
            _ready = true;
            _message = null;
          });
          break;
        } on PlatformException catch (error) {
          if (!mounted || _cancelled || error.code == 'cancelled') break;
          setState(() => _message = _error(error.code));
          if (!const {
            'source',
            'rateLimit',
            'incomplete',
            'integrity',
            'download',
          }.contains(error.code)) {
            break;
          }
        }
      }
    } finally {
      _poller?.cancel();
      if (mounted) {
        final next = _switchTo;
        _switchTo = null;
        setState(() {
          _busy = false;
          _active = null;
          if (_cancelled) {
            _message = _text(
              '下载已取消，可以重试。',
              'Download cancelled. You can retry.',
            );
          }
        });
        if (next != null) unawaited(_download(next));
      }
    }
  }

  String _error(String code) => switch (code) {
    'source' => _text(
      '下载源不可用或返回了无效响应。',
      'The source is unavailable or returned an invalid response.',
    ),
    'rateLimit' => _text(
      '下载源请求过于频繁，请稍后重试。',
      'The source rate limit was reached. Try again later.',
    ),
    'incomplete' => _text(
      '下载中断，可以重试。',
      'The download was interrupted. You can retry.',
    ),
    'storage' => _text(
      '空间不足或无法写入安装包。',
      'Insufficient storage or the APK could not be saved.',
    ),
    'integrity' => _text(
      '安装包大小或 SHA-256 校验失败。',
      'APK size or SHA-256 verification failed.',
    ),
    'package' => _text(
      '安装包无效或包名不匹配。',
      'Invalid APK or mismatched package name.',
    ),
    'version' => _text('安装包版本不匹配。', 'The APK version does not match.'),
    'signature' => _text(
      '安装包签名与当前应用不匹配。',
      'The APK signer does not match the installed app.',
    ),
    'store' => _text(
      '无法打开 vivo 应用商店，请在商店内检查更新。',
      'Could not open vivo App Store. Check for updates in the store.',
    ),
    'installer' => _text(
      '无法打开系统安装器，请重试。',
      'Could not open the system installer. Try again.',
    ),
    _ => _text(
      '下载失败，请检查网络后重试。',
      'Download failed. Check your connection and retry.',
    ),
  };

  Future<void> _stop([UpdateSource? next]) async {
    _switchTo = next;
    setState(() => _cancelled = true);
    try {
      await _service.cancel();
    } on PlatformException {
      // The running download still settles before a new source starts.
    }
  }

  Future<void> _installOrOpenStore() async {
    setState(() {
      _busy = true;
      _installing = true;
      _message = null;
    });
    try {
      if (widget.update.store) {
        await _service.openStore();
      } else {
        final result = await _service.install(widget.update);
        if (!mounted) return;
        setState(
          () => _message = result == 'permission'
              ? _text(
                  '允许此来源安装应用后，返回并点击安装。',
                  'Allow installs from this source, then return and tap Install.',
                )
              : _text(
                  '请在 Android 系统安装器中确认。',
                  'Confirm the update in the Android installer.',
                ),
        );
      }
    } on PlatformException catch (error) {
      if (mounted) {
        setState(() {
          _message = _error(error.code);
          if (const {
            'integrity',
            'package',
            'version',
            'signature',
          }.contains(error.code)) {
            _ready = false;
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _installing = false;
        });
      }
    }
  }

  Future<void> _skip() async {
    try {
      await _service.remember('skipped', widget.update.version);
      if (mounted) Navigator.of(context).pop();
    } on PlatformException {
      if (mounted)
        setState(
          () => _message = _text(
            '无法保存选择，请重试。',
            'Could not save your choice. Try again.',
          ),
        );
    }
  }

  @override
  void dispose() {
    _poller?.cancel();
    if (_busy && !_installing) unawaited(_service.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final update = widget.update;
    final total = update.bytes;
    final eta = total == null || _speed <= 0
        ? null
        : ((total - _bytes) / _speed).ceil();
    final canStart = update.store || _selected != null;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(_text('发现新版本', 'Update available')),
        scrollable: true,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _text(
                '当前版本 ${widget.installed}',
                'Installed ${widget.installed}',
              ),
            ),
            Text(_text('最新版本 ${update.version}', 'Latest ${update.version}')),
            Text(
              total == null
                  ? _text('安装包大小以应用商店为准', 'See the store for download size')
                  : _text(
                      '安装包大小 ${_size(total)}',
                      'Download size ${_size(total)}',
                    ),
            ),
            if (update.notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(update.notes),
            ],
            if (update.sources.isNotEmpty && !_ready)
              DropdownButton<UpdateSource>(
                value: _active ?? _selected,
                isExpanded: true,
                items: [
                  for (final source in update.sources)
                    DropdownMenuItem(
                      value: source,
                      child: Text(_sourceName(source)),
                    ),
                ],
                onChanged: _installing || _cancelled && _busy || _verifying
                    ? null
                    : (source) {
                        if (source == null || source == _active) return;
                        setState(() => _selected = source);
                        if (_busy) unawaited(_stop(source));
                      },
              ),
            if (!canStart)
              Text(_text('当前没有可用下载源。', 'No download source is available.')),
            if (_busy && !_installing && total != null) ...[
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: _verifying ? null : (_bytes / total).clamp(0.0, 1.0),
              ),
              Text(
                _verifying
                    ? _text('正在校验安装包', 'Verifying APK')
                    : '${_size(_bytes)} / ${_size(total)} · ${_size(_speed)}/s',
              ),
              if (eta != null)
                Text(
                  _text(
                    '预计剩余 ${Duration(seconds: eta).inMinutes} 分 ${eta % 60} 秒',
                    'About ${eta ~/ 60} min ${eta % 60} sec remaining',
                  ),
                ),
            ],
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(_message!),
            ],
          ],
        ),
        actions: _busy
            ? [
                if (!_installing)
                  TextButton(
                    onPressed: _cancelled ? null : () => _stop(),
                    child: Text(
                      _cancelled
                          ? _text('正在取消…', 'Cancelling…')
                          : _text('取消下载', 'Cancel download'),
                    ),
                  ),
              ]
            : [
                if (!_ready)
                  TextButton(
                    onPressed: _skip,
                    child: Text(_text('跳过当前版本', 'Skip this version')),
                  ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(_text('稍后更新', 'Later')),
                ),
                FilledButton(
                  onPressed: canStart
                      ? () => _ready || update.store
                            ? _installOrOpenStore()
                            : _download(_selected!)
                      : null,
                  child: Text(
                    _ready
                        ? _text('安装', 'Install')
                        : _tried
                        ? _text('重试', 'Retry')
                        : _text('立即更新', 'Update now'),
                  ),
                ),
              ],
      ),
    );
  }
}
