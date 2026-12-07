import 'dart:async';
import 'dart:collection';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/horizon_game.dart';
import 'announcement_platform.dart';
import 'car_thumbnail_disk.dart';

const _base = String.fromEnvironment('CAR_THUMBNAIL_BASE_URL');
const _maxEncodedBytes = 192 * 1024;
const _maxWidth = 512;
const _maxHeight = 288;
final _authorityCredentials = RegExp(
  r'^https://[^/?#]*@',
  caseSensitive: false,
);

Uri? carThumbnailUri(String base, HorizonGame game, int ordinal) {
  final uri = Uri.tryParse(base);
  if (ordinal <= 0 ||
      ordinal > 0x7fffffff ||
      uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      _authorityCredentials.hasMatch(base) ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.pathSegments.any(
        (part) =>
            part == '..' ||
            part == '.' ||
            part.contains('/') ||
            part.contains('\\'),
      )) {
    return null;
  }
  return uri.replace(
    pathSegments: [
      ...uri.pathSegments.where((part) => part.isNotEmpty),
      game.name,
      '$ordinal.webp',
    ],
  );
}

class CarThumbnail extends StatefulWidget {
  const CarThumbnail({
    super.key,
    required this.game,
    required this.ordinal,
    this.enabled = true,
    this.visibleBounds,
  });

  final HorizonGame game;
  final int ordinal;
  final bool enabled;

  /// Presentation-only crop. The shared encoded cache remains unchanged.
  final Rect? visibleBounds;

  @override
  State<CarThumbnail> createState() => _CarThumbnailState();
}

class _CarThumbnailState extends State<CarThumbnail> {
  static final _store = _ThumbnailStore();
  Uri? _uri;
  _ThumbnailRequest? _request;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _configure();
  }

  @override
  void didUpdateWidget(CarThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    _configure();
  }

  void _configure() {
    final uri = widget.enabled && TickerMode.valuesOf(context).enabled
        ? carThumbnailUri(_base, widget.game, widget.ordinal)
        : null;
    if (uri == _uri) return;
    _store.release(_request);
    _uri = uri;
    _request = uri == null ? null : _store.request(uri);
  }

  @override
  void dispose() {
    _store.release(_request);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final placeholder = Center(
      child: ExcludeSemantics(
        child: Icon(
          Icons.directions_car_filled_outlined,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
    final request = _request;
    if (request == null) return placeholder;
    return FutureBuilder<Uint8List?>(
      key: ValueKey(request.uri),
      future: request.result.future,
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null) return placeholder;
        final picture = Image.memory(
          bytes,
          fit: widget.visibleBounds == null ? BoxFit.contain : BoxFit.fill,
          excludeFromSemantics: true,
          errorBuilder: (context, error, stackTrace) => placeholder,
        );
        final bounds = widget.visibleBounds;
        if (bounds == null) return picture;
        return LayoutBuilder(
          // Use the visible body for layout, but retain the original soft
          // shadow outside those bounds. The presentation clips the viewport.
          builder: (context, constraints) => Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              Positioned(
                left: -bounds.left / bounds.width * constraints.maxWidth,
                top: -bounds.top / bounds.height * constraints.maxHeight,
                width: constraints.maxWidth / bounds.width,
                height: constraints.maxHeight / bounds.height,
                child: picture,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ThumbnailRequest {
  _ThumbnailRequest(this.uri);

  final Uri uri;
  final result = Completer<Uint8List?>();
  AnnouncementPlatform? client;
  int users = 0;
}

class _ThumbnailStore {
  static const _maxEntries = 20;
  static const _maxCacheBytes = 2 * 1024 * 1024;
  static const _maxConcurrent = 3;
  static const _maxPending = 24;
  static const _retryAfter = Duration(seconds: 45);

  final _cache = <Uri, (Uint8List?, DateTime)>{};
  final _requests = <Uri, _ThumbnailRequest>{};
  final _pending = Queue<_ThumbnailRequest>();
  int _cacheBytes = 0;
  int _active = 0;
  final _loader = CarThumbnailLoader();

  _ThumbnailRequest request(Uri uri) {
    final cached = _cache.remove(uri);
    if (cached != null &&
        (cached.$1 != null ||
            DateTime.now().difference(cached.$2) < _retryAfter)) {
      _cache[uri] = cached;
      return _ThumbnailRequest(uri)..result.complete(cached.$1);
    }
    final current = _requests[uri];
    if (current != null) {
      current.users += 1;
      return current;
    }
    final request = _ThumbnailRequest(uri)..users = 1;
    if (_pending.length >= _maxPending) {
      request.result.complete(null);
      return request;
    }
    _requests[uri] = request;
    _pending.add(request);
    _drain();
    return request;
  }

  void release(_ThumbnailRequest? request) {
    if (request == null || request.result.isCompleted || --request.users > 0) {
      return;
    }
    if (!identical(_requests[request.uri], request)) return;
    _requests.remove(request.uri);
    _pending.remove(request);
    request.client?.close();
    request.result.complete(null);
  }

  void _drain() {
    while (_active < _maxConcurrent && _pending.isNotEmpty) {
      final request = _pending.removeFirst();
      _active++;
      unawaited(_fetch(request));
    }
  }

  Future<void> _fetch(_ThumbnailRequest request) async {
    final client = request.client = AnnouncementPlatform();
    Uint8List? bytes;
    try {
      bytes = await _loader.load(
        request.uri,
        fetch: () => client.fetch(request.uri, _maxEncodedBytes),
        canceled: () => request.result.isCompleted,
      );
    } catch (_) {
      // Network and malformed images both use the same placeholder.
    } finally {
      client.close();
      _active--;
      if (!request.result.isCompleted) {
        _requests.remove(request.uri);
        _remember(request.uri, bytes);
        request.result.complete(bytes);
      }
      _drain();
    }
  }

  void _remember(Uri uri, Uint8List? bytes) {
    _cache[uri] = (bytes, DateTime.now());
    _cacheBytes += bytes?.length ?? 0;
    while (_cache.length > _maxEntries || _cacheBytes > _maxCacheBytes) {
      final evicted = _cache.remove(_cache.keys.first)?.$1;
      if (evicted != null) {
        _cacheBytes -= evicted.length;
        unawaited(MemoryImage(evicted).evict());
      }
    }
  }
}

/// Reads validated local artwork before making an on-demand network request.
class CarThumbnailLoader {
  CarThumbnailLoader({CarThumbnailDiskStore? diskCache})
    : _disk = diskCache ?? CarThumbnailDiskCache();

  final CarThumbnailDiskStore _disk;

  Future<Uint8List?> load(
    Uri uri, {
    required Future<Uint8List> Function() fetch,
    required bool Function() canceled,
  }) async {
    if (canceled()) return null;
    final cached = await _disk.read(uri);
    if (canceled()) return null;
    if (cached != null) {
      if (await _validWebP(cached)) return canceled() ? null : cached;
      await _disk.remove(uri);
    }
    if (canceled()) return null;
    final downloaded = await fetch();
    if (canceled() ||
        downloaded.length > _maxEncodedBytes ||
        !await _validWebP(downloaded)) {
      return null;
    }
    if (canceled()) return null;
    await _disk.write(uri, downloaded, canceled: canceled);
    return canceled() ? null : downloaded;
  }
}

Future<bool> _validWebP(Uint8List bytes) async {
  try {
    return await _decodeWebP(bytes);
  } catch (_) {
    return false;
  }
}

Future<bool> _decodeWebP(Uint8List bytes) async {
  if (bytes.length < 21 ||
      String.fromCharCodes(bytes.take(4)) != 'RIFF' ||
      String.fromCharCodes(bytes.skip(8).take(4)) != 'WEBP') {
    return false;
  }
  // Reject animations before they reach the Flutter image cache.
  if (String.fromCharCodes(bytes.skip(12).take(4)) == 'VP8X' &&
      (bytes[20] & 2) != 0) {
    return false;
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
  try {
    final descriptor = await ui.ImageDescriptor.encoded(buffer);
    try {
      return descriptor.width > 0 &&
          descriptor.height > 0 &&
          descriptor.width <= _maxWidth &&
          descriptor.height <= _maxHeight;
    } finally {
      descriptor.dispose();
    }
  } finally {
    buffer.dispose();
  }
}
