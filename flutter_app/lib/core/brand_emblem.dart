import 'dart:convert';

import 'package:flutter/services.dart';

class BrandEmblemData {
  const BrandEmblemData({
    required this.width,
    required this.height,
    required this.bounds,
    required this.lightTint,
    required this.lightOutline,
  });

  final double width;
  final double height;
  final Rect bounds;
  final bool lightTint;
  final bool lightOutline;

  double get aspect => width * bounds.width / (height * bounds.height);
}

class BrandEmblemCatalog {
  BrandEmblemCatalog._(this._entries);

  static Future<BrandEmblemCatalog>? _loaded;
  final Map<String, BrandEmblemData> _entries;

  BrandEmblemData? operator [](String? code) => _entries[code];

  static Future<BrandEmblemCatalog> load() => _loaded ??= _load();

  static Future<BrandEmblemCatalog> _load() async {
    try {
      final value = jsonDecode(
        await rootBundle.loadString('assets/brands/presentation.json'),
      ) as Map<String, dynamic>;
      if (value['version'] != 1) throw const FormatException('Emblem version');
      final entries = <String, BrandEmblemData>{};
      for (final entry in (value['emblems'] as Map<String, dynamic>).entries) {
        final row = entry.value as Map<String, dynamic>;
        final b = (row['bounds'] as List).cast<num>();
        final width = (row['width'] as num).toDouble();
        final height = (row['height'] as num).toDouble();
        if (!RegExp(r'^[A-Z0-9]+$').hasMatch(entry.key) ||
            width <= 0 ||
            height <= 0 ||
            !width.isFinite ||
            !height.isFinite ||
            b.length != 4 ||
            b.any((v) => !v.isFinite || v < 0 || v > 1) ||
            b[2] <= b[0] ||
            b[3] <= b[1]) {
          throw const FormatException('Emblem geometry');
        }
        entries[entry.key] = BrandEmblemData(
          width: width,
          height: height,
          bounds: Rect.fromLTRB(
            b[0].toDouble(),
            b[1].toDouble(),
            b[2].toDouble(),
            b[3].toDouble(),
          ),
          lightTint: row['lightTint'] == true,
          lightOutline: row['lightOutline'] == true,
        );
      }
      return BrandEmblemCatalog._(Map.unmodifiable(entries));
    } catch (_) {
      _loaded = null;
      rethrow;
    }
  }
}
