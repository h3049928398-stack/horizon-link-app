import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/core/car_catalog.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/services/car_thumbnail.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'local catalogs identify cars and missing art separately by game',
    () async {
      final fh5 = await CarCatalog.load(HorizonGame.fh5);
      final fh6 = await CarCatalog.load(HorizonGame.fh6);

      expect(fh5.length, 933);
      expect(fh6.length, 705);
      expect(fh5[1006]?.name, 'FXX');
      expect(fh5[1006]?.brand, 'Ferrari');
      expect(fh6[1034]?.name, 'Celica GT-Four ST205');
      expect(fh6[1034]?.brand, 'Toyota');
      expect(fh6[1034]?.hasThumbnail, isTrue);
      expect(fh6[3249]?.brand, 'Formula Drift');
      expect(fh6[4254]?.brand, 'Honda');
      expect(fh5[9006]?.hasThumbnail, isFalse);
      expect(fh6[9006], isNull);
      expect(fh5[1215]?.brand, isEmpty);
      expect(fh6[1034]?.nameFor('en'), fh6[1034]?.name);
      expect(fh6[1034]?.nameFor('zh'), isNotEmpty);
    },
  );

  test('thumbnail paths are HTTPS game-scoped and reject invalid config', () {
    const base = 'https://cars.example.com/images';
    expect(
      carThumbnailUri(base, HorizonGame.fh5, 1034)?.toString(),
      'https://cars.example.com/images/fh5/1034.webp',
    );
    expect(
      carThumbnailUri('$base/', HorizonGame.fh6, 1034)?.toString(),
      'https://cars.example.com/images/fh6/1034.webp',
    );

    for (final value in [
      '',
      'http://cars.example.com/images',
      'https://user@cars.example.com/images',
      'https://@cars.example.com/images',
      '$base?x=1',
      '$base#x',
    ]) {
      expect(
        carThumbnailUri(value, HorizonGame.fh6, 1034),
        isNull,
        reason: value,
      );
    }
    expect(carThumbnailUri(base, HorizonGame.fh6, 0), isNull);
  });

  test('official Chinese brands display without changing model names or brand keys', () async {
    final fh6 = await CarCatalog.load(HorizonGame.fh6);
    final fh5 = await CarCatalog.load(HorizonGame.fh5);
    expect(fh6[1283]?.brandFor('zh'), '福特');
    expect(fh6[1283]?.brandFor('en'), 'Ford');
    expect(fh6[1283]?.brand, 'Ford');
    expect(fh5[260]?.brandFor('zh'), '保时捷');
    expect(fh5[260]?.brandFor('en'), 'Porsche');
    expect(fh5[260]?.name, '911 Carrera RS');
    expect(fh6[1034]?.nameFor('zh'), 'Celica GT-Four ST205');
    const entry = CarCatalogEntry(
      name: 'Original model name',
      brand: 'Untranslated brand',
      hasThumbnail: false,
      simplifiedChineseBrand: '  ',
    );
    expect(entry.brandFor('zh'), 'Untranslated brand');
  });

  testWidgets('a catalog entry without available art keeps its placeholder', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: CarThumbnail(
          game: HorizonGame.fh5,
          ordinal: 9006,
          enabled: false,
        ),
      ),
    );

    expect(find.byIcon(Icons.directions_car_filled_outlined), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });
}
