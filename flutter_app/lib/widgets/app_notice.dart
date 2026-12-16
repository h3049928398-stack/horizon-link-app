import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'ios_options.dart';
import 'liquid_glass.dart';

/// A single acknowledgement stays reachable while longer guidance scrolls.
class AppNotice extends StatelessWidget {
  const AppNotice({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    required this.onAccept,
    this.instruction,
  });

  final IconData icon;
  final String title, message;
  final String? instruction;
  final VoidCallback onAccept;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final label = context.tr('知道了');
    final button = FilledButton(onPressed: onAccept, child: Text(label));
    return LiquidGlassAlertDialog(
      scrollable: true,
      title: Row(
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Icon(icon, size: 22, color: colors.onPrimaryContainer),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(child: Text(title)),
        ],
      ),
      content: SizedBox(
        width: 336,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message, style: TextStyle(color: context.appMuted)),
            if (instruction != null) ...[
              const SizedBox(height: 14),
              Text(
                instruction!,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (LiquidGlass.enabledOf(context))
          button.forChoice(context, true, label)
        else
          SizedBox(width: double.infinity, child: button),
      ],
    );
  }
}
