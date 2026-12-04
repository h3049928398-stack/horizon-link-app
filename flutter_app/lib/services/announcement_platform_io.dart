import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

class AnnouncementPlatform {
  final _clients = <HttpClient>{};
  bool _closed = false;
  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    await dir.create(recursive: true);
    return File('${dir.path}/horizon_link_announcement_v1.json');
  }

  Future<String?> read() async {
    final file = await _file();
    return await file.exists() ? file.readAsString() : null;
  }

  Future<void> write(String value) async {
    final file = await _file();
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(value, flush: true);
    if (Platform.isWindows && await file.exists()) await file.delete();
    await temp.rename(file.path);
  }

  Future<Uint8List> fetch(Uri uri, int maxBytes) async {
    if (_closed) throw StateError('Disposed');
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    _clients.add(client);
    try {
      return await (() async {
        final request = await client.getUrl(uri);
        request.followRedirects = false;
        request.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
        final response = await request.close();
        if (response.statusCode != 200 || response.contentLength > maxBytes) {
          throw const HttpException('Invalid announcement response');
        }
        final bytes = BytesBuilder(copy: false);
        await for (final chunk in response) {
          if (bytes.length + chunk.length > maxBytes) {
            throw const HttpException('Response too large');
          }
          bytes.add(chunk);
        }
        return bytes.takeBytes();
      })().timeout(const Duration(seconds: 8));
    } finally {
      _clients.remove(client);
      client.close(force: true);
    }
  }

  void close() {
    _closed = true;
    for (final client in _clients) {
      client.close(force: true);
    }
    _clients.clear();
  }
}
