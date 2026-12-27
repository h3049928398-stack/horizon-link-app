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
    this.thumbnailBounds,
    this.brandIcon,
  });

  final String name;
  final String brand;
  final bool hasThumbnail;
  final String? simplifiedChinese;
  final String? simplifiedChineseBrand;

  /// Normalized visible artwork bounds, excluding transparent margins.
  final Rect? thumbnailBounds;
  final String? brandIcon;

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

  Iterable<MapEntry<int, CarCatalogEntry>> get entries => _entries.entries;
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
      thumbnailBounds: _bounds(json['thumbnailBounds']),
      brandIcon:
          json['brandIcon'] is String &&
              RegExp(r'^[A-Z0-9]+$').hasMatch(json['brandIcon'] as String)
          ? json['brandIcon'] as String
          : null,
    );
  }

  static Rect? _bounds(Object? value) {
    if (value is! List ||
        value.length != 4 ||
        value.any((v) => v is! num || !v.isFinite || v < 0 || v > 1)) {
      return null;
    }
    final rect = Rect.fromLTRB(
      (value[0] as num).toDouble(),
      (value[1] as num).toDouble(),
      (value[2] as num).toDouble(),
      (value[3] as num).toDouble(),
    );
    return rect.width > 0 && rect.height > 0 ? rect : null;
  }
}
