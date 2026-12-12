import 'dart:async';

import 'package:flutter/material.dart';

import '../services/vivo_push.dart';

/// A single system-aware notification preference for every Android vendor.
class VivoPushTile extends StatefulWidget {
  const VivoPushTile({super.key, required this.english});
  final bool english;
  @override
  State<VivoPushTile> createState() => _NotificationTileState();
}

class _NotificationTileState extends State<VivoPushTile>
    with WidgetsBindingObserver {
  final push = VivoPush.instance;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(push.refresh());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(push.refresh());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> change(bool value) async {
    setState(() => busy = true);
    try {
      await push.setEnabled(value);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final en = widget.english;
    return ListenableBuilder(
      listenable: push,
      builder: (context, _) => ListTile(
        key: const ValueKey('message-notifications'),
        title: Text(en ? 'Message notifications' : '消息通知'),
        subtitle: Text(
          !push.systemEnabled
              ? (en
                    ? 'System notifications are off. Tap to open settings.'
                    : '系统通知已关闭，点击前往设置')
              : !push.enabled
              ? (en ? 'Off' : '已关闭')
              : push.status == 'enabled'
              ? (en
                    ? 'On. Tap to manage system notifications.'
                    : '已开启，点击管理系统通知')
              : (en
                    ? 'System permission granted. Push service unavailable.'
                    : '系统已允许通知，推送服务暂不可用'),
        ),
        onTap: busy ? null : push.openSystemSettings,
        trailing: Switch.adaptive(
          value: push.enabled,
          onChanged: busy ? null : change,
        ),
      ),
    );
  }
}
