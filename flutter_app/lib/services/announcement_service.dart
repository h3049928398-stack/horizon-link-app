import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../core/announcement.dart';
import 'announcement_platform.dart';

class AnnouncementService extends ChangeNotifier {
  static const configuredUrl = String.fromEnvironment('ANNOUNCEMENT_URL');
  final String url;
  final bool persist;
  final AnnouncementPlatform _platform;
  final Future<String?> Function() read;
  final Future<void> Function(String) write;
  final Future<Uint8List> Function(Uri, int) fetch;
  bool _loaded = false, _disposed = false;
  bool checking = false, failed = false;
  int opening = 0;
  int? _acknowledged;
  String? _raw;
  Future<void>? _pending;
  Future<void>? _ackPending;
  Announcement? content;
  Announcement? get unread =>
      content?.enabled == true && content!.revision != _acknowledged
      ? content
      : null;

  factory AnnouncementService({
    String url = configuredUrl,
    bool persist = true,
    Future<String?> Function()? read,
    Future<void> Function(String)? write,
    Future<Uint8List> Function(Uri, int)? fetch,
  }) {
    final platform = AnnouncementPlatform();
    return AnnouncementService._(
      !persist && fetch == null ? '' : url,
      persist,
      platform,
      read ?? platform.read,
      write ?? platform.write,
      fetch ?? platform.fetch,
    );
  }
  AnnouncementService._(
    this.url,
    this.persist,
    this._platform,
    this.read,
    this.write,
    this.fetch,
  );

  /// No six-hour throttle: each cold start or actual background return checks.
  Future<void> open({bool automatic = true}) {
    if (_disposed) return Future.value();
    if (_ackPending case final pending?) {
      return pending.then(
        (_) => open(automatic: automatic),
        onError: (Object _, StackTrace _) => open(automatic: automatic),
      );
    }
    if (automatic) opening++;
    return _pending ??= _open().whenComplete(() {
      _pending = null;
    });
  }

  Future<void> _open() async {
    checking = true;
    failed = false;
    _emit();
    final uri = Uri.tryParse(url);
    try {
      if (uri == null || !publicContentUri(uri)) return;
      if (!_loaded && persist) {
        try {
          final saved = await read();
          if (_disposed) return;
          if (saved != null) {
            final data = jsonDecode(saved) as Map<String, dynamic>;
            if (data['url'] == url) {
              final raw = data['content'] as String;
              content = Announcement.parse(raw, uri);
              _raw = raw;
              _acknowledged = data['acknowledged'] is int
                  ? data['acknowledged'] as int
                  : null;
            }
          }
        } catch (_) {
          /* Invalid cache is isolated from user recordings. */
        }
      }
      _loaded = true;
      final bytes = await fetch(uri, announcementMaxBytes);
      if (_disposed) return;
      final raw = utf8.decode(bytes);
      final parsed = Announcement.parse(raw, uri);
      if (content != null &&
          (parsed.revision < content!.revision ||
              (parsed.revision == content!.revision &&
                  parsed.identity != content!.identity))) {
        throw const FormatException('Announcement revision must increase');
      }
      if (persist) {
        await write(_state(raw, _acknowledged));
        if (_disposed) return;
      }
      content = parsed;
      _raw = raw;
    } catch (_) {
      if (!_disposed) failed = true;
    } finally {
      checking = false;
      _emit();
    }
  }

  String _state(String raw, int? ack) =>
      jsonEncode({'url': url, 'content': raw, 'acknowledged': ack});

  Future<void> acknowledge(Announcement shown) =>
      _ackPending ??= _acknowledge(shown).whenComplete(() {
        _ackPending = null;
      });
  Future<void> _acknowledge(Announcement shown) async {
    if (_disposed || content?.identity != shown.identity || _raw == null) {
      return;
    }
    // Serialize with an in-flight refresh, then recheck the exact version.
    await _pending;
    if (_disposed || content?.identity != shown.identity) return;
    if (persist) await write(_state(_raw!, shown.revision));
    if (_disposed) return;
    _acknowledged = shown.revision;
    _emit();
  }

  Future<Uint8List> image(Uri uri) {
    final source = Uri.tryParse(url);
    if (_disposed ||
        source == null ||
        !publicContentUri(uri) ||
        uri.origin != source.origin) {
      return Future.error(StateError('Invalid announcement image'));
    }
    return fetch(uri, announcementImageMaxBytes);
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _platform.close();
    super.dispose();
  }
}
