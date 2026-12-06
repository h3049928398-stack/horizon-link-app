import 'dart:convert';

import 'package:flutter/services.dart';

import 'horizon_game.dart';

class CarCatalogEntry {
  const CarCatalogEntry({
    required this.name,
    required this.brand,
    required this.hasThumbnail,
    this.simplifiedChinese,
    this.simplifiedChineseBrand,
  });

  final String name;
  final String brand;
  final bool hasThumbnail;
  final String? simplifiedChinese;
  final String? simplifiedChineseBrand;

  String nameFor(String language) =>
      language == 'zh' ? simplifiedChinese ?? name : name;

  String brandFor(String language) {
    final chinese = simplifiedChineseBrand?.trim();
    return language == 'zh' && chinese != null && chinese.isNotEmpty
        ? chinese
        : brand;
  }
}

class CarCatalog {
  CarCatalog._(Map<int, CarCatalogEntry> entries)
    : _entries = Map.unmodifiable(entries);

  static final _loaded = <HorizonGame, Future<CarCatalog>>{};
  final Map<int, CarCatalogEntry> _entries;

  int get length => _entries.length;
  CarCatalogEntry? operator [](int ordinal) => _entries[ordinal];

  static Future<CarCatalog> load(HorizonGame game) =>
      _loaded.putIfAbsent(game, () async {
        try {
          final source = await rootBundle.loadString(
            'assets/cars/${game.name}.json',
          );
          final json = jsonDecode(source) as Map<String, Object?>;
          return CarCatalog._({
            for (final entry in json.entries)
              int.parse(entry.key): _decodeEntry(entry.value),
          });
        } catch (_) {
          _loaded.remove(game);
          rethrow;
        }
      });

  static CarCatalogEntry _decodeEntry(Object? value) {
    final json = value as Map<String, Object?>;
    return CarCatalogEntry(
      name: json['name'] as String,
      brand: json['brand'] as String? ?? '',
      hasThumbnail: json['thumbnail'] == true,
      simplifiedChinese: json['zh'] as String?,
      simplifiedChineseBrand: json['brandZh'] as String?,
    );
  }
}
