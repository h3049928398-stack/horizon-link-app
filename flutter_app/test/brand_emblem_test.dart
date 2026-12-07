import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/core/brand_emblem.dart';
import 'package:horizon_link/widgets/brand_emblem.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BrandEmblemCatalog catalog;
  setUpAll(() async => catalog = await BrandEmblemCatalog.load());

  Future<List<int>> render(WidgetTester tester, String code, bool dark) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 300,
              height: 200,
              child: ColoredBox(
                color: dark ? const Color(0xff34363b) : Colors.white,
                child: Center(
                  child: AspectRatio(
                    aspectRatio: catalog[code]!.aspect,
                    child: BrandEmblem(
                      code: code,
                      data: catalog[code]!,
                      dark: dark,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => precacheImage(
        AssetImage('assets/brands/$code.png'),
        tester.element(find.byType(BrandEmblem)),
      ),
    );
    await tester.pump();
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await tester.runAsync(() => boundary.toImage(pixelRatio: 1));
    final data = await tester.runAsync(
      () => image!.toByteData(format: ui.ImageByteFormat.rawRgba),
    );
    final png = await tester.runAsync(
      () => image!.toByteData(format: ui.ImageByteFormat.png),
    );
    final output = Directory('../artifacts/brand-intro-20261207/rendered');
    output.createSync(recursive: true);
    File('${output.path}/$code-${dark ? 'dark' : 'light'}.png')
        .writeAsBytesSync(png!.buffer.asUint8List());
    image!.dispose();
    return data!.buffer.asUint8List();
  }

  int pixels(List<int> bytes, bool Function(int, int, int) test) {
    var count = 0;
    for (var i = 0; i < bytes.length; i += 4) {
      if (bytes[i + 3] > 200 && test(bytes[i], bytes[i + 1], bytes[i + 2])) {
        count++;
      }
    }
    return count;
  }

  for (final code in ['AUD', 'VW', 'NIS']) {
    testWidgets('$code white emblem has visible dark ink on a light backdrop', (
      tester,
    ) async {
      final rgba = await render(tester, code, false);
      expect(
        pixels(rgba, (r, g, b) => r < 60 && g < 60 && b < 60),
        greaterThan(1000),
      );
    });
  }
  testWidgets('dark mode keeps the original white emblem', (tester) async {
    final rgba = await render(tester, 'AUD', true);
    expect(
      pixels(rgba, (r, g, b) => r > 220 && g > 220 && b > 220),
      greaterThan(1000),
    );
  });
  testWidgets('light mixed emblem retains original gold and red', (
    tester,
  ) async {
    final rgba = await render(tester, 'POR', false);
    expect(
      pixels(
        rgba,
        (r, g, b) => r > 100 && g > 70 && r > b * 1.4 && g > b * 1.3,
      ),
      greaterThan(100),
    );
    expect(
      pixels(rgba, (r, g, b) => r > 90 && r > g * 1.5 && r > b * 1.5),
      greaterThan(50),
    );
  });
}
