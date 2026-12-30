import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/app_controller.dart';

void main() {
  late AppController app;
  setUp(() {
    app = AppController(persist: false, tick: false)..ready = true;
    addTearDown(app.dispose);
  });

  test('favorites round-trip newest first and can be removed', () async {
    app.toggleWorkshopFavorite('work_1');
    app.toggleWorkshopFavorite('work-2');
    final backup = app.exportBackup();
    expect(jsonDecode(backup)['version'], 2);
    app.toggleWorkshopFavorite('work_1');
    expect(app.settings.workshopFavorites, ['work-2']);
    await app.restoreBackup(backup);
    expect(app.settings.workshopFavorites, ['work-2', 'work_1']);
    app.toggleWorkshopFavorite('work_1');
    app.toggleWorkshopFavorite('work_1');
    expect(app.settings.workshopFavorites, ['work_1', 'work-2']);
  });

  test('old version 2 settings restore without favorites', () async {
    app.toggleWorkshopFavorite('first');
    await app.restoreBackup(
      jsonEncode({
        'version': 2,
        'settings': {'mph': true},
        'sessions': [],
      }),
    );
    expect(app.settings.mph, isTrue);
    expect(app.settings.workshopFavorites, isEmpty);
    expect(app.settings.toJson(), isNot(contains('workshopFavorites')));
  });

  test('duplicate IDs keep their first position', () {
    final settings = AppSettings.fromJson({
      'workshopFavorites': ['b', 'a', 'b'],
    });
    expect(settings.workshopFavorites, ['b', 'a']);
  });

  test('invalid IDs cannot change existing data', () async {
    app.toggleWorkshopFavorite('first');
    app.toggleWorkshopFavorite('../bad');
    final backup = jsonDecode(app.exportBackup());
    for (final value in [
      'invalid',
      [42],
      [''],
      ['../bad'],
      ['id?x=1'],
    ]) {
      backup['settings']['workshopFavorites'] = value;
      await expectLater(
        app.restoreBackup(jsonEncode(backup)),
        throwsFormatException,
      );
      expect(app.settings.workshopFavorites, ['first']);
    }
  });
}
