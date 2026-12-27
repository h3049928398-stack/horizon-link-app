import 'dart:ui' as ui;
import 'package:image/image.dart' as img;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:horizon_link/services/workshop_image.dart';
import 'package:horizon_link/core/workshop.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('Native engine decodes all three WebP sizes', (tester) async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xff00ff00), ui.BlendMode.src);
    final pic = recorder.endRecording();
    final source = await pic.toImage(2048, 1024);
    pic.dispose();
    final png = await source.toByteData(format: ui.ImageByteFormat.png);
    source.dispose();
    final photo = await prepareImage(png!.buffer.asUint8List());
    for (final size in PhotoSize.values) {
      final file = photo.variants![size]!;
      expect(file.length, lessThanOrEqualTo(size.limit));
      expect(String.fromCharCodes(file, 8, 12), 'WEBP');
      final codec = await ui.instantiateImageCodec(file);
      final image = (await codec.getNextFrame()).image;
      expect(image.width, size.edge);
      expect(image.height, size.edge ~/ 2);
      final rgba = await image.toByteData();
      for (final offset in [0, (image.width * (image.height ~/ 2) + image.width ~/ 2) * 4]) {
        expect(rgba!.getUint8(offset + 1), greaterThan(240), reason: '$size offset $offset');
      }
      image.dispose();
      codec.dispose();
    }
  });
  testWidgets('Rotate EXIF JPEG once and never enlarge', (tester) async {
    final source = img.Image(width: 96, height: 48);
    source.exif.imageIfd.orientation = 6;
    final photo = await prepareImage(img.encodeJpg(source));
    for (final file in photo.variants!.values) {
      expect(String.fromCharCodes(file), isNot(contains('EXIF')));
      final codec = await ui.instantiateImageCodec(file);
      final image = (await codec.getNextFrame()).image;
      expect((image.width, image.height), (48, 96));
      image.dispose();
      codec.dispose();
    }
  });
}
