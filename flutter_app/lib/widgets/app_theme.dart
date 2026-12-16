import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n.dart';
import 'liquid_glass.dart';
export '../l10n.dart';

const appBackground = Color(0xff101215),
    appSurface = Color(0xff191c20),
    appAccent = Color(0xffc0f35b),
    appMuted = Color(0xffa3aab2);

const appGutter = 20.0;

Color _accentTextColor(Color accent, Color surface, Color foreground) {
  final a = accent.computeLuminance(), b = surface.computeLuminance();
  final contrast = a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05);
  return contrast >= 4.5 ? accent : foreground;
}

/// Fixed colors above remain available to the black-background racing canvases.
extension AppPalette on BuildContext {
  bool get isDark => Theme.of(this).brightness == Brightness.dark;
  Color get appSurface => Theme.of(this).colorScheme.surface;
  Color get appAccent => Theme.of(this).colorScheme.primary;
  Color get appAccentText {
    final scheme = Theme.of(this).colorScheme;
    return _accentTextColor(scheme.primary, scheme.surface, scheme.onSurface);
  }

  Color get appMuted => Theme.of(this).colorScheme.onSurfaceVariant;
  Color get appLine => Theme.of(this).colorScheme.outlineVariant;

  OutlinedBorder panelShape(
    double radius, {
    BorderSide side = BorderSide.none,
  }) {
    if (LiquidGlass.enabledOf(this)) {
      return RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(radius + 4),
        side: side,
      );
    }
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: side,
    );
  }
}

ThemeData buildTheme({
  Brightness brightness = Brightness.dark,
  int? themeColor,
}) {
  final dark = brightness == Brightness.dark;
  final background = dark ? appBackground : const Color(0xffeef0ee);
  final surface = dark ? appSurface : Colors.white;
  final raised = dark ? const Color(0xff22262b) : const Color(0xfff5f6f4);
  final line = dark ? const Color(0xff343b42) : const Color(0xffdce0dd);
  final outline = dark ? const Color(0xff737d86) : const Color(0xff68736e);
  final defaultAccent = dark ? appAccent : const Color(0xff426916);
  final accent = themeColor == null
      ? defaultAccent
      : Color(0xff000000 | themeColor);
  final muted = dark ? appMuted : const Color(0xff505c59);
  final foreground = dark ? const Color(0xfff3f5f4) : const Color(0xff171d1b);
  // Keep selected RGB for fills/icons; use readable foregrounds for text.
  final accentText = _accentTextColor(accent, surface, foreground);
  final scheme =
      ColorScheme.fromSeed(
        seedColor: accent,
        brightness: brightness,
        surface: surface,
        primary: accent,
      ).copyWith(
        onSurface: foreground,
        onSurfaceVariant: muted,
        surfaceContainerLow: background,
        surfaceContainer: raised,
        surfaceContainerHigh: raised,
        outline: outline,
        outlineVariant: line,
        primaryContainer: Color.alphaBlend(
          accent.withValues(alpha: .15),
          surface,
        ),
        onPrimaryContainer: accentText,
        onPrimary: accent.computeLuminance() > .179
            ? Colors.black
            : Colors.white,
      );
  return ThemeData(
    brightness: brightness,
    useMaterial3: true,
    fontFamily: 'Chinese',
    scaffoldBackgroundColor: background,
    colorScheme: scheme,
    textTheme: const TextTheme(
      headlineMedium: TextStyle(
        fontSize: 32,
        fontWeight: FontWeight.w700,
        height: 1.15,
      ),
      headlineSmall: TextStyle(
        fontSize: 25,
        fontWeight: FontWeight.w700,
        height: 1.22,
      ),
      titleLarge: TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        height: 1.25,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        height: 1.35,
      ),
      bodyMedium: TextStyle(fontSize: 14, height: 1.45),
      bodySmall: TextStyle(fontSize: 12, height: 1.45),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: foreground,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: appGutter,
      centerTitle: false,
      systemOverlayStyle: dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      titleTextStyle: TextStyle(
        fontFamily: 'Chinese',
        color: foreground,
        fontSize: 24,
        height: 1.25,
        fontWeight: FontWeight.w800,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: surface,
      elevation: 0,
      indicatorColor: scheme.primaryContainer,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          size: 22,
          color: s.contains(WidgetState.selected) ? accent : muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => TextStyle(
          fontFamily: 'Chinese',
          fontSize: 11,
          fontWeight: s.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: s.contains(WidgetState.selected) ? foreground : muted,
        ),
      ),
    ),
    dividerTheme: DividerThemeData(color: line, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: accent,
        foregroundColor: scheme.onPrimary,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(
          fontFamily: 'Chinese',
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: accentText,
        iconColor: accent,
        disabledIconColor: foreground.withValues(alpha: .38),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: accentText,
        iconColor: accent,
        disabledIconColor: foreground.withValues(alpha: .38),
        minimumSize: const Size(0, 48),
        side: BorderSide(color: outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStatePropertyAll(BorderSide(color: outline)),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? scheme.primaryContainer
              : surface,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? foreground.withValues(alpha: .45)
              : states.contains(WidgetState.selected)
              ? accentText
              : foreground,
        ),
      ),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      horizontalTitleGap: 12,
      iconColor: muted,
      titleTextStyle: TextStyle(
        fontFamily: 'Chinese',
        color: foreground,
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      subtitleTextStyle: TextStyle(
        fontFamily: 'Chinese',
        color: muted,
        fontSize: 12,
        height: 1.45,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surface,
      selectedColor: scheme.primaryContainer,
      checkmarkColor: accentText,
      side: BorderSide(color: line),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: raised,
      labelStyle: TextStyle(color: muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: accentText, width: 1.5),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      titleTextStyle: TextStyle(
        fontFamily: 'Chinese',
        fontSize: 20,
        height: 1.25,
        fontWeight: FontWeight.w700,
        color: foreground,
      ),
      contentTextStyle: TextStyle(
        fontFamily: 'Chinese',
        fontSize: 15,
        height: 1.5,
        color: foreground,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      dragHandleColor: outline,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      showDragHandle: true,
    ),
  );
}

class SectionLabel extends StatelessWidget {
  final String text, trailing;
  const SectionLabel(this.text, {super.key, this.trailing = ''});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 10),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: LText(text, style: Theme.of(context).textTheme.titleLarge),
          ),
        ),
        if (trailing.isNotEmpty) ...[
          const SizedBox(width: 16),
          Flexible(
            child: LText(
              trailing,
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: context.appMuted),
            ),
          ),
        ],
      ],
    ),
  );
}

class AppGroup extends StatelessWidget {
  final List<Widget> children;
  const AppGroup({super.key, required this.children});
  @override
  Widget build(BuildContext context) => Material(
    color: context.appSurface,
    shape: context.panelShape(13, side: BorderSide(color: context.appLine)),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}
