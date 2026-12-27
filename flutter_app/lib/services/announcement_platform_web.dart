import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

class AnnouncementPlatform {
  final String _key;
  AnnouncementPlatform() : _key = 'horizon-link-announcement-v1';
  AnnouncementPlatform.creators() : _key = 'horizon-link-creators-v1';
  final _requests = <web.AbortController>{};
  bool _closed = false;

  Future<String?> read() async => web.window.localStorage.getItem(_key);
  Future<void> write(String value) async =>
      web.window.localStorage.setItem(_key, value);
  Future<Uint8List> fetch(Uri uri, int maxBytes) async {
    if (_closed) throw StateError('Disposed');
    final abort = web.AbortController();
    _requests.add(abort);
    final timer = Timer(const Duration(seconds: 8), () => abort.abort());
    try {
      final response = await web.window
          .fetch(
            uri.toString().toJS,
            web.RequestInit(
              cache: 'no-cache',
              redirect: 'error',
              signal: abort.signal,
            ),
          )
          .toDart;
      if (response.status != 200) {
        throw StateError('Invalid announcement response');
      }
      final reader =
          response.body?.getReader() as web.ReadableStreamDefaultReader?;
      if (reader == null) throw StateError('Empty response');
      final bytes = BytesBuilder(copy: false);
      while (true) {
        final chunk = await reader.read().toDart;
        if (chunk.done) break;
        final data = (chunk.value as JSUint8Array).toDart;
        if (bytes.length + data.length > maxBytes) {
          await reader.cancel().toDart;
          throw StateError('Response too large');
        }
        bytes.add(data);
      }
      return bytes.takeBytes();
    } finally {
      timer.cancel();
      _requests.remove(abort);
    }
  }

  void close() {
    _closed = true;
    for (final request in _requests) {
      request.abort();
    }
    _requests.clear();
  }
}
