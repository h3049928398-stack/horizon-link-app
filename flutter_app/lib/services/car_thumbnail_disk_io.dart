import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'car_thumbnail_disk_api.dart';

/// Disposable artwork lives in the OS cache directory, outside user backups.
class CarThumbnailDiskCache implements CarThumbnailDiskStore {
  CarThumbnailDiskCache({
    Future<Directory> Function()? directory,
    this.maxBytes = 64 * 1024 * 1024,
  }) : _directory = directory ?? _defaultDirectory;

  final Future<Directory> Function() _directory;
  final int maxBytes;
  Future<void> _queue = Future<void>.value();
  static const _maxImageBytes = 384 * 1024;
  static const _maxFileBytes = 550 * 1024;
  DateTime _lastAccess = DateTime.fromMillisecondsSinceEpoch(0);

  static Future<Directory> _defaultDirectory() async => Directory(
    '${(await getApplicationCacheDirectory()).path}/car_thumbnails_v1',
  );

  // The complete URL is also checked in the envelope, so a hash collision is a
  // cache miss. The hash keeps filenames short even for long COS prefixes.
  String _key(Uri uri) {
    var hash = 0xcbf29ce484222325;
    for (final byte in utf8.encode(uri.toString())) {
      hash = ((hash ^ byte) * 0x100000001b3) & 0x7fffffffffffffff;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }

  Future<T> _serialized<T>(Future<T> Function() action) {
    final operation = _queue.then((_) => action());
    _queue = operation.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return operation;
  }

  Future<File> _file(Uri uri) async =>
      File('${(await _directory()).path}/${_key(uri)}.json');

  Future<void> _touch(File file) async {
    final now = DateTime.now();
    _lastAccess = now.isAfter(_lastAccess)
        ? now
        : _lastAccess.add(const Duration(milliseconds: 1));
    await file.setLastModified(_lastAccess);
  }

  @override
  Future<Uint8List?> read(Uri uri) => _serialized(() async {
    try {
      final file = await _file(uri);
      if (!await file.exists()) return null;
      if (await file.length() > _maxFileBytes) {
        await file.delete();
        return null;
      }
      final value = jsonDecode(await file.readAsString());
      if (value is! Map ||
          value['url'] != uri.toString() ||
          value['image'] is! String) {
        await file.delete();
        return null;
      }
      final bytes = base64Decode(value['image'] as String);
      if (bytes.isEmpty || bytes.length > _maxImageBytes) {
        await file.delete();
        return null;
      }
      await _touch(file);
      return bytes;
    } catch (_) {
      return null;
    }
  });

  @override
  Future<void> remove(Uri uri) => _serialized(() async {
    try {
      final file = await _file(uri);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Cache I/O never blocks viewing a car or downloading its artwork.
    }
  });

  @override
  Future<void> write(Uri uri, Uint8List bytes, {bool Function()? canceled}) =>
      _serialized(() async {
        File? temporary;
        try {
          if (canceled?.call() == true ||
              bytes.isEmpty ||
              bytes.length > _maxImageBytes) {
            return;
          }
          final content = utf8.encode(
            jsonEncode({'url': uri.toString(), 'image': base64Encode(bytes)}),
          );
          if (content.length > maxBytes || content.length > _maxFileBytes) {
            return;
          }
          final file = await _file(uri);
          if (canceled?.call() == true) return;
          await file.parent.create(recursive: true);
          temporary = File('${file.path}.tmp');
          await temporary.writeAsBytes(content, flush: true);
          if (canceled?.call() == true) return;
          if (Platform.isWindows && await file.exists()) await file.delete();
          if (canceled?.call() == true) return;
          await temporary.rename(file.path);
          await _touch(file);
          final files = <(File, int, DateTime)>[];
          var total = 0;
          await for (final entry in file.parent.list(followLinks: false)) {
            if (entry is! File) continue;
            if (entry.path.endsWith('.tmp')) {
              await entry.delete();
              continue;
            }
            if (!entry.path.endsWith('.json')) continue;
            final stat = await entry.stat();
            files.add((entry, stat.size, stat.modified));
            total += stat.size;
          }
          files.sort((a, b) => a.$3.compareTo(b.$3));
          for (final old in files) {
            if (total <= maxBytes) break;
            await old.$1.delete();
            total -= old.$2;
          }
        } catch (_) {
          // Storage may be full, inaccessible, or reclaimed by the OS.
        } finally {
          try {
            if (temporary != null && await temporary.exists()) {
              await temporary.delete();
            }
          } catch (_) {}
        }
      });
}
