import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/core/car_catalog.dart';
import 'package:horizon_link/core/horizon_game.dart';
import 'package:horizon_link/core/telemetry.dart';
import 'package:horizon_link/services/car_thumbnail.dart';
import 'package:horizon_link/widgets/vehicle_change_overlay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'slow or missing optional emblem metadata never hides a known car',
    (tester) async {
      final gate = Completer<ByteData?>();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMessageHandler('flutter/assets', (message) async {
        final name = utf8.decode(message!.buffer.asUint8List());
        if (name == 'assets/brands/presentation.json') return gate.future;
        final file = File('build/unit_test_assets/$name');
        return file.existsSync()
            ? ByteData.sublistView(file.readAsBytesSync())
            : null;
      });
      final app = AppController(persist: false, tick: false);
      try {
        final catalog = await tester.runAsync(
          () => CarCatalog.load(HorizonGame.fh6),
        );
        expect(catalog![1283]!.name, 'Thunderbird');
        await tester.pumpWidget(
          MaterialApp(
            home: VehicleChangeOverlay(
              app: app,
              child: const SizedBox.expand(),
            ),
          ),
        );
        app.ingest(TelemetryFrame(timestamp: 100, carId: 1034, driving: true));
        app.ingest(TelemetryFrame(timestamp: 200, carId: 1283, driving: true));
        await tester.pump();
        await tester.runAsync(() => Future<void>.delayed(Duration.zero));
        await tester.pump();
        void knownCarIsPreserved() {
          final info = tester.widget<Semantics>(
            find.byKey(const ValueKey('vehicle-change-overlay')),
          );
          expect(info.properties.label, '福特 Thunderbird');
          final car = tester.widget<CarThumbnail>(find.byType(CarThumbnail));
          expect(car.ordinal, 1283);
          expect(car.enabled, isTrue);
        }

        knownCarIsPreserved();
        gate.complete(null); // Optional local asset fails after being delayed.
        await tester.pump();
        await tester.pump();
        knownCarIsPreserved();
        expect(tester.takeException(), isNull);
      } finally {
        if (!gate.isCompleted) gate.complete(null);
        await tester.pumpWidget(const SizedBox.shrink());
        messenger.setMockMessageHandler('flutter/assets', null);
        app.dispose();
      }
    },
  );
}
