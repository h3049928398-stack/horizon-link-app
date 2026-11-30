import 'dart:ui';

import 'horizon_game.dart';

/// Project world X/Z onto the 1024-unit square used by the map painters.
class MapProjection {
  const MapProjection(this.scale, this.origin);

  final double scale;
  final Offset origin;

  static const fh6 = MapProjection(.046504, Offset(582.896, 499.376));
  static const fh5 = MapProjection(.044417, Offset(598.127, 563.950));

  static MapProjection forGame(HorizonGame game) => switch (game) {
    HorizonGame.fh6 => fh6,
    HorizonGame.fh5 => fh5,
  };

  Offset toMap(double x, double z) =>
      Offset(origin.dx + x * scale, origin.dy - z * scale);

  Offset toWorld(Offset map) =>
      Offset((map.dx - origin.dx) / scale, (origin.dy - map.dy) / scale);
}
