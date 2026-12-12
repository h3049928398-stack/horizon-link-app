import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Registration stays inside the SDK. No token, telemetry or secret crosses Dart.
class VivoPush extends ChangeNotifier {
  static final instance = VivoPush();
  static const channel = MethodChannel('horizon_link/vivo_push');
  Future<void> _queue = Future.value();
  String status = 'idle';
  bool enabled = false;
  bool systemEnabled = false;
  bool? _consent;
  final notificationOpened = ChangeNotifier();
  bool _listening = false;
  bool get supportedPlatform =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<void> setConsent(bool accepted) {
    if (supportedPlatform && !_listening) {
      _listening = true;
      channel.setMethodCallHandler((call) async {
        if (call.method == 'notificationOpened' && _consent == true) {
          notificationOpened.notifyListeners();
        }
      });
    }
    if (_consent == accepted) return _queue;
    _consent = accepted;
    return _call('setConsent', accepted);
  }

  Future<void> setEnabled(bool value) async {
    if (value) {
      await _call('requestPermission', null);
      if (!systemEnabled) {
        await _call('setEnabled', false);
        return;
      }
    }
    await _call('setEnabled', value);
  }

  Future<void> refresh() =>
      _consent == true ? _call('getState', null) : Future.value();
  Future<void> openSystemSettings() =>
      _consent == true ? _call('openSettings', null) : Future.value();

  Future<void> _call(String method, bool? value) {
    if (!supportedPlatform) return Future.value();
    final next = _queue.then((_) async {
      try {
        if (method == 'setConsent' && value == true) {
          final permission = await channel.invokeMapMethod<String, dynamic>(
            'initializePermission',
          );
          enabled = permission?['enabled'] as bool? ?? false;
          systemEnabled = permission?['systemEnabled'] as bool? ?? false;
          // Withdrawal while the system dialog is open must not start a SDK.
          if (_consent != true) return;
        }
        final result = await channel.invokeMapMethod<String, dynamic>(
          method,
          value,
        );
        status = result?['status'] as String? ?? 'error';
        enabled = result?['enabled'] as bool? ?? enabled;
        systemEnabled = result?['systemEnabled'] as bool? ?? systemEnabled;
      } on MissingPluginException {
        status = 'unavailable';
      } on PlatformException {
        status = 'error';
      }
      notifyListeners();
    });
    _queue = next;
    return next;
  }
}
