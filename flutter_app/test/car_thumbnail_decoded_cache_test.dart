import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/services/car_thumbnail.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
  });

  test('evicting artwork removes its resized decoded image', () async {
    final bytes = artwork();
    final cache = CarThumbnailDecodedCache()..retain(bytes);
    final provider = cache.imageProvider(bytes, 4);
    await cacheImage(provider);
    expect(
      (await provider.obtainCacheStatus(
        configuration: ImageConfiguration.empty,
      ))!.keepAlive,
      isTrue,
    );

    await cache.evict(bytes);

    expect(
      (await provider.obtainCacheStatus(
        configuration: ImageConfiguration.empty,
      ))!.keepAlive,
      isFalse,
    );
  });

  test('all retained display sizes are evicted together', () async {
    final bytes = artwork();
    final otherBytes = artwork();
    final cache = CarThumbnailDecodedCache()
      ..retain(bytes)
      ..retain(otherBytes);
    final small = cache.imageProvider(bytes, 2);
    final large = cache.imageProvider(bytes, 6);
    final other = cache.imageProvider(otherBytes, 2);
    for (final provider in [small, large, other]) {
      await cacheImage(provider);
    }
    await cache.evict(bytes);
    for (final provider in [small, large]) {
      expect(
        (await provider.obtainCacheStatus(
          configuration: ImageConfiguration.empty,
        ))!.keepAlive,
        isFalse,
      );
    }
    expect(
      (await other.obtainCacheStatus(configuration: ImageConfiguration.empty))!
          .keepAlive,
      isTrue,
    );
    await cache.evict(otherBytes);
  });

  test(
    'display size variants have a bounded least-recently-used set',
    () async {
      final bytes = artwork();
      final cache = CarThumbnailDecodedCache()..retain(bytes);
      final providers = [
        for (var width = 2; width <= 6; width++)
          ResizeImage.resizeIfNeeded(width, null, MemoryImage(bytes)),
      ];
      // Start with four sizes, then refresh the first before adding a fifth.
      for (var width = 2; width <= 5; width++) {
        await cacheImage(cache.imageProvider(bytes, width));
      }
      cache.imageProvider(bytes, 2);
      await cacheImage(cache.imageProvider(bytes, 6));
      expect(
        (await providers[0].obtainCacheStatus(
          configuration: ImageConfiguration.empty,
        ))!.keepAlive,
        isTrue,
      );
      expect(
        (await providers[1].obtainCacheStatus(
          configuration: ImageConfiguration.empty,
        ))!.keepAlive,
        isFalse,
      );
      await cache.evict(bytes);
      for (final provider in providers) {
        expect(
          (await provider.obtainCacheStatus(
            configuration: ImageConfiguration.empty,
          ))!.keepAlive,
          isFalse,
        );
      }
    },
  );

  test(
    'late rebuilds do not recreate tracking for evicted encoded bytes',
    () async {
      final bytes = artwork();
      final cache = CarThumbnailDecodedCache()..retain(bytes);
      await cache.evict(bytes);
      final late = cache.imageProvider(bytes, 4);
      await cacheImage(late);
      await cache.evict(bytes);
      expect(
        (await late.obtainCacheStatus(configuration: ImageConfiguration.empty))!
            .keepAlive,
        isTrue,
      );
      await late.evict();
    },
  );
}

Uint8List artwork() =>
    base64Decode('UklGRh4AAABXRUJQVlA4TBEAAAAvB8AAAAdQhVqWov+BiOh/AAA=');

Future<void> cacheImage(ImageProvider provider) async {
  final stream = provider.resolve(ImageConfiguration.empty);
  final loaded = Completer<void>();
  late ImageStreamListener listener;
  listener = ImageStreamListener(
    (image, synchronousCall) {
      image.dispose();
      if (!loaded.isCompleted) loaded.complete();
    },
    onError: (Object error, StackTrace? stack) {
      if (!loaded.isCompleted) loaded.completeError(error, stack);
    },
  );
  stream.addListener(listener);
  await loaded.future;
  stream.removeListener(listener);
}
