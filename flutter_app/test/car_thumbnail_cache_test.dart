import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/services/car_thumbnail.dart';
import 'package:horizon_link/services/car_thumbnail_disk_io.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory directory;
  late Uint8List image;
  final uri = Uri.parse('https://cars.example.com/cars/fh6/1034.webp');

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('vehicle-cache-test-');
    image = base64Decode(
      'UklGRh4AAABXRUJQVlA4TBEAAAAvB8AAAAdQhVqWov+BiOh/AAA=',
    );
  });
  tearDown(() => directory.delete(recursive: true));

  CarThumbnailDiskCache disk({int maxBytes = 64 * 1024 * 1024}) =>
      CarThumbnailDiskCache(
        directory: () async => directory,
        maxBytes: maxBytes,
      );

  test(
    'new loader reuses disk after restart without a network request',
    () async {
      var requests = 0;
      Future<Uint8List> fetch() async {
        requests++;
        return image;
      }

      final first = CarThumbnailLoader(diskCache: disk());
      expect(await first.load(uri, fetch: fetch, canceled: () => false), image);
      final restarted = CarThumbnailLoader(diskCache: disk());
      expect(
        await restarted.load(
          uri,
          fetch: () async => throw StateError('offline'),
          canceled: () => false,
        ),
        image,
      );
      expect(requests, 1);
    },
  );

  test('URL identity separates games and changed COS sources', () async {
    final cache = disk();
    await cache.write(uri, image);
    expect(await cache.read(uri.replace(path: '/cars/fh5/1034.webp')), isNull);
    expect(await cache.read(uri.replace(host: 'other.example.com')), isNull);
  });

  test('corrupt cached bytes are replaced with a validated download', () async {
    final cache = disk();
    await cache.write(uri, Uint8List.fromList([1, 2, 3]));
    var requests = 0;
    final loader = CarThumbnailLoader(diskCache: cache);
    expect(
      await loader.load(
        uri,
        fetch: () async {
          requests++;
          return image;
        },
        canceled: () => false,
      ),
      image,
    );
    expect(requests, 1);
    expect(await disk().read(uri), image);
  });

  test(
    'bad downloads and canceled requests never become cached images',
    () async {
      final loader = CarThumbnailLoader(diskCache: disk());
      expect(
        await loader.load(
          uri,
          fetch: () async => Uint8List(20),
          canceled: () => false,
        ),
        isNull,
      );
      expect(await disk().read(uri), isNull);
      expect(
        await loader.load(
          uri,
          fetch: () async => throw StateError('unexpected'),
          canceled: () => true,
        ),
        isNull,
      );
    },
  );

  test('disk capacity evicts the least recently used file', () async {
    // Three envelopes total 994 bytes; 900 must evict exactly one.
    final cache = disk(maxBytes: 900);
    final a = uri;
    final b = uri.replace(path: '/cars/fh6/363.webp');
    final c = uri.replace(path: '/cars/fh6/461.webp');
    await cache.write(a, Uint8List(200));
    await cache.write(b, Uint8List(200));
    await cache.read(a);
    await cache.write(c, Uint8List(200));
    expect(await cache.read(a), isNotNull);
    expect(await cache.read(b), isNull);
    expect(await cache.read(c), isNotNull);
    final files = await directory
        .list()
        .where((e) => e.path.endsWith('.json'))
        .toList();
    var total = 0;
    for (final file in files) {
      total += await File(file.path).length();
    }
    expect(total, lessThanOrEqualTo(900));
  });

  test(
    'malformed envelope is replaced and oversized downloads are rejected',
    () async {
      final cache = disk();
      await cache.write(uri, image);
      final file = await directory.list().single as File;
      await file.writeAsString('{broken');
      final loader = CarThumbnailLoader(diskCache: cache);
      expect(
        await loader.load(uri, fetch: () async => image, canceled: () => false),
        image,
      );
      expect(await disk().read(uri), image);
      final other = uri.replace(path: '/cars/fh6/999.webp');
      expect(
        await loader.load(
          other,
          fetch: () async => Uint8List(192 * 1024 + 1),
          canceled: () => false,
        ),
        isNull,
      );
      expect(await disk().read(other), isNull);
    },
  );

  test('cancellation during download does not persist the result', () async {
    var canceled = false;
    final loader = CarThumbnailLoader(diskCache: disk());
    expect(
      await loader.load(
        uri,
        fetch: () async {
          canceled = true;
          return image;
        },
        canceled: () => canceled,
      ),
      isNull,
    );
    expect(await disk().read(uri), isNull);
  });

  test('disk failure still permits a downloaded image', () async {
    final file = File('${directory.path}/blocked')..writeAsStringSync('file');
    final cache = CarThumbnailDiskCache(
      directory: () async => Directory(file.path),
    );
    final loader = CarThumbnailLoader(diskCache: cache);
    expect(
      await loader.load(uri, fetch: () async => image, canceled: () => false),
      image,
    );
  });

  test('cancellation while waiting for disk does not commit a file', () async {
    final writing = Completer<void>();
    final resume = Completer<void>();
    var directoryCalls = 0;
    var canceled = false;
    final cache = CarThumbnailDiskCache(
      directory: () async {
        if (++directoryCalls == 2) {
          writing.complete();
          await resume.future;
        }
        return directory;
      },
    );
    final result = CarThumbnailLoader(diskCache: cache)
        .load(uri, fetch: () async => image, canceled: () => canceled);
    await writing.future;
    canceled = true;
    resume.complete();
    expect(await result, isNull);
    expect(await disk().read(uri), isNull);
  });
}
