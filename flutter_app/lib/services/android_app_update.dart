import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_version_check.dart';
import 'release_info.dart';

class AndroidAppUpdate {
  static const platform = MethodChannel('horizon_link/app_update');
  static final instance = AndroidAppUpdate();

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<AndroidUpdateChannel> channel() async {
    if (!supported) return AndroidUpdateChannel.disabled;
    try {
      final value = await platform.invokeMethod<String>('channel');
      return AndroidUpdateChannel.values.byName(value ?? 'disabled');
    } on MissingPluginException {
      return AndroidUpdateChannel.disabled;
    }
  }

  Future<AppUpdate?> check(String installed) async =>
      checkAppUpdate(installed, channel: await channel());

  Future<AppUpdate?> checkAutomatically({
    Future<String> Function() installedVersion = ReleaseInfo.installedVersion,
    Future<AppUpdate?> Function(String, AndroidUpdateChannel) check = _check,
    DateTime Function() clock = DateTime.now,
  }) async {
    final distribution = await channel();
    if (distribution == AndroidUpdateChannel.disabled) return null;
    final prefs = await platform.invokeMapMethod<String, Object>('preferences');
    final lastCheck = prefs?['lastCheck'] as int? ?? 0;
    final now = clock().millisecondsSinceEpoch;
    if (lastCheck <= now &&
        now - lastCheck < const Duration(hours: 12).inMilliseconds) {
      return null;
    }
    await remember('lastCheck');
    final installed = await installedVersion();
    final update = await check(installed, distribution);
    final lastPrompt = prefs?['lastPrompt'] as int? ?? 0;
    final recentlyPrompted =
        prefs?['prompted'] == update?.version &&
        lastPrompt <= now &&
        now - lastPrompt < const Duration(days: 7).inMilliseconds;
    if (update == null ||
        !update.managed ||
        prefs?['skipped'] == update.version ||
        recentlyPrompted) {
      return null;
    }
    return update;
  }

  static Future<AppUpdate?> _check(
    String installed,
    AndroidUpdateChannel channel,
  ) => checkAppUpdate(installed, channel: channel);

  Future<void> remember(String field, [String? version]) => platform
      .invokeMethod<void>('remember', {'field': field, 'version': version});

  Map<String, Object?> _metadata(AppUpdate update) => {
    'version': update.version,
    'bytes': update.bytes,
    'sha256': update.sha256,
  };

  Future<void> download(AppUpdate update, UpdateSource source) =>
      platform.invokeMethod<void>('download', {
        ..._metadata(update),
        'url': source.url.toString(),
        'redirectHosts': source.redirectHosts,
      });

  Future<Map<String, Object>> progress() async =>
      await platform.invokeMapMethod<String, Object>('progress') ?? {};

  Future<void> cancel() => platform.invokeMethod<void>('cancel');

  Future<String?> install(AppUpdate update) =>
      platform.invokeMethod<String>('install', _metadata(update));

  Future<void> openStore() => platform.invokeMethod<void>('openStore');
}
