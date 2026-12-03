import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/core/map_projection.dart';
import 'package:horizon_link/core/road_graph.dart';
import 'package:horizon_link/main.dart';

void main() {
  testWidgets('landmark artwork follows the map game and the selected place', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const label = 'Landmark';
    RoadGraph graph(HorizonGame game) {
      final world = MapProjection.forGame(game).toWorld(const Offset(512, 512));
      return RoadGraph(
        [],
        [],
        [],
        places: [
          MapPlace('landmark', label, '地标', MapPoint(world.dx, 0, world.dy)),
        ],
      );
    }

    final app = AppController(
      persist: false,
      tick: false,
      loadRoadGraph: () async => graph(HorizonGame.fh6),
      loadFh5RoadGraph: () async => graph(HorizonGame.fh5),
    );
    addTearDown(app.dispose);
    await app.initialize();
    await app.mapLoaded;
    final frame = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: frame,
        child: HorizonApp(controller: app),
      ),
    );
    await tester.tap(find.widgetWithText(NavigationDestination, '地图'));
    await tester.pumpAndSettle();

    Rect pinArea() => Rect.fromCenter(
      center: tester
          .getCenter(find.byType(InteractiveViewer))
          .translate(0, -14),
      width: 40,
      height: 40,
    );

    const tower = 0xff8c67ff;
    const pyramid = 0xffd38cff;
    Future<void> expectSymbol(
      Rect area,
      int expected,
      int other, {
      bool preview = false,
    }) async {
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(frame),
      );
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 2);
        try {
          final pixels = (await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          ))!;
          var expectedPixels = 0, otherPixels = 0;
          for (
            int y = (area.top * 2).floor();
            y < (area.bottom * 2).ceil();
            y++
          ) {
            for (
              int x = (area.left * 2).floor();
              x < (area.right * 2).ceil();
              x++
            ) {
              final rgba = pixels.getUint32((y * image.width + x) * 4);
              if (rgba == expected) expectedPixels++;
              if (rgba == other) otherPixels++;
            }
          }
          expect(expectedPixels, greaterThan(0));
          expect(otherPixels, 0);
          if (preview && Platform.environment['RENDER_LANDMARK_PIN'] == '1') {
            final recorder = ui.PictureRecorder();
            Canvas(recorder).drawImageRect(
              image,
              Rect.fromLTRB(
                area.left * 2,
                area.top * 2,
                area.right * 2,
                area.bottom * 2,
              ),
              const Rect.fromLTWH(0, 0, 160, 160),
              Paint()..filterQuality = FilterQuality.medium,
            );
            final picture = recorder.endRecording();
            final pin = await picture.toImage(160, 160);
            try {
              final png = (await pin.toByteData(
                format: ui.ImageByteFormat.png,
              ))!;
              final file = File('../artifacts/fh5-landmark-pin.png');
              await file.parent.create(recursive: true);
              await file.writeAsBytes(png.buffer.asUint8List());
            } finally {
              pin.dispose();
              picture.dispose();
            }
          }
        } finally {
          image.dispose();
        }
      });
    }

    await expectSymbol(pinArea(), tower, pyramid);
    await tester.tap(find.text('FH5'));
    await tester.pumpAndSettle();
    await expectSymbol(pinArea(), pyramid, tower, preview: true);

    await tester.tap(find.text('浏览 1 个地点'));
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(ListTile, label);
    final row = tester.getRect(tile);
    await expectSymbol(
      Rect.fromLTRB(row.left, row.top, row.left + 52, row.bottom),
      pyramid,
      tower,
    );
    await tester.tap(tile);
    await tester.pumpAndSettle();
    final title = tester.getRect(find.text(label));
    await expectSymbol(
      Rect.fromCenter(
        center: Offset(title.left - 22, title.center.dy),
        width: 28,
        height: 28,
      ),
      pyramid,
      tower,
    );
    await expectSymbol(pinArea(), pyramid, tower);
  });
}
