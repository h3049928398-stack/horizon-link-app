import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/brand_emblem.dart';

/// Uses original RGB/alpha; light mode adapts only audited white artwork.
class BrandEmblem extends StatelessWidget {
  const BrandEmblem({
    super.key,
    required this.code,
    required this.data,
    required this.dark,
    this.displayScale = 1,
  });

  final String code;
  final BrandEmblemData data;
  final bool dark;
  final double displayScale;
  static const _ink = Color(0xff19212b);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      Widget art({Color? color}) => Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -data.bounds.left / data.bounds.width * constraints.maxWidth,
            top: -data.bounds.top / data.bounds.height * constraints.maxHeight,
            width: constraints.maxWidth / data.bounds.width,
            height: constraints.maxHeight / data.bounds.height,
            child: Image.asset(
              'assets/brands/$code.png',
              fit: BoxFit.fill,
              color: color,
              colorBlendMode: BlendMode.srcIn,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ],
      );
      return Stack(
        fit: StackFit.expand,
        children: [
          if (!dark && data.lightOutline)
            ImageFiltered(
              imageFilter: ui.ImageFilter.dilate(
                radiusX: 1 / displayScale,
                radiusY: 1 / displayScale,
              ),
              child: art(color: _ink),
            ),
          art(color: !dark && data.lightTint ? _ink : null),
        ],
      );
    },
  );
}
