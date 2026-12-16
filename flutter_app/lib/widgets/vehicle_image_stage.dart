import 'package:flutter/material.dart';

import 'app_theme.dart';

class VehicleImageStage extends StatelessWidget {
  const VehicleImageStage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: RadialGradient(
        center: const Alignment(.22, -.35),
        radius: 1.12,
        colors: context.isDark
            ? const [Color(0xff454e54), Color(0xff21272c), Color(0xff171a1e)]
            : const [Colors.white, Color(0xffe3e6e3), Color(0xffcdd3d0)],
        stops: const [0, .7, 1],
      ),
    ),
    child: child,
  );
}
