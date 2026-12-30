import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_link/widgets/app_theme.dart';
import 'package:horizon_link/widgets/floating_tab_bar.dart';
import 'package:horizon_link/app_controller.dart';
import 'package:horizon_link/pages/dashboard_library.dart';

void main() {
  testWidgets(
    'selected tab follows theme changes without tinting other icons',
    (tester) async {
      for (final brightness in Brightness.values) {
        Color? capsule;
        for (final rgb in [
          0x03a9f4,
          0xffffff,
          0x000000,
          0x426916,
          0xffeb3b,
          0xff4081,
        ]) {
          final theme = buildTheme(brightness: brightness, themeColor: rgb);
          await tester.pumpWidget(
            MaterialApp(
              theme: theme,
              home: Center(
                child: FloatingTabBar(
                  selectedIndex: 1,
                  onDestinationSelected: (_) {},
                  destinations: const [
                    NavigationDestination(icon: Icon(Icons.map), label: 'Map'),
                    NavigationDestination(
                      icon: Icon(Icons.settings),
                      label: 'Settings',
                    ),
                  ],
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final scheme = theme.colorScheme;
          Color? iconColor(IconData icon) =>
              IconTheme.of(tester.element(find.byIcon(icon))).color;
          expect(iconColor(Icons.map), scheme.onSurfaceVariant);
          final selected = iconColor(Icons.settings)!;
          expect(
            tester.widget<Text>(find.text('Settings')).style!.color,
            selected,
          );
          final bg = tester
              .widget<FloatingTabButton>(find.byType(FloatingTabButton).last)
              .indicator;
          capsule ??= bg;
          expect(bg, capsule);
          expect(bg, isNot(anyOf(Colors.black, Colors.white)));
          final original =
              (bg.computeLuminance() + .05) /
              (scheme.primary.computeLuminance() + .05);
          if (original >= 4.5 || 1 / original >= 4.5) {
            expect(selected, scheme.primary);
          } else if (rgb != 0xffffff && rgb != 0) {
            expect(
              HSLColor.fromColor(selected).hue,
              closeTo(HSLColor.fromColor(scheme.primary).hue, 1),
            );
          }
          final ratio =
              (bg.computeLuminance() + .05) /
              (selected.computeLuminance() + .05);
          expect(ratio >= 4.5 || 1 / ratio >= 4.5, isTrue);
        }
      }
    },
  );

  test(
    'custom accent matches selected RGB in both modes and filled controls',
    () {
      for (final brightness in Brightness.values) {
        for (final rgb in [
          0x03a9f4,
          0x2196f3,
          0x00bcd4,
          0xffeb3b,
          0x000000,
          0xffffff,
        ]) {
          final theme = buildTheme(brightness: brightness, themeColor: rgb);
          final selected = Color(0xff000000 | rgb);
          expect(
            theme.colorScheme.primary,
            selected,
            reason: 'selected RGB must not be converted to a different tone',
          );
          expect(
            theme.filledButtonTheme.style!.backgroundColor!.resolve({}),
            selected,
          );
          expect(
            theme.navigationBarTheme.iconTheme!.resolve({
              WidgetState.selected,
            })!.color,
            selected,
          );
          final text = theme.navigationBarTheme.labelTextStyle!.resolve({
            WidgetState.selected,
          })!.color!;
          final textLum = text.computeLuminance(),
              surfaceLum = theme.colorScheme.surface.computeLuminance();
          expect(
            textLum > surfaceLum
                ? (textLum + .05) / (surfaceLum + .05)
                : (surfaceLum + .05) / (textLum + .05),
            greaterThanOrEqualTo(4.5),
          );
          final a = selected.computeLuminance(),
              b = theme.colorScheme.onPrimary.computeLuminance();
          expect(
            (a > b ? (a + .05) / (b + .05) : (b + .05) / (a + .05)),
            greaterThanOrEqualTo(4.5),
          );
        }
      }
    },
  );
  test('unmodified default still keeps existing dark and light accents', () {
    expect(buildTheme().colorScheme.primary, const Color(0xffc0f35b));
    expect(
      buildTheme(brightness: Brightness.light).colorScheme.primary,
      const Color(0xff426916),
    );
  });

  test(
    'text-only button icons retain RGB while disabled icons remain muted',
    () {
      final theme = buildTheme(
        brightness: Brightness.light,
        themeColor: 0x03a9f4,
      );
      for (final style in [
        theme.textButtonTheme.style!,
        theme.outlinedButtonTheme.style!,
      ]) {
        expect(
          style.iconColor?.resolve({}) ?? style.foregroundColor?.resolve({}),
          const Color(0xff03a9f4),
        );
        expect(
          style.iconColor?.resolve({WidgetState.disabled}),
          isNot(const Color(0xff03a9f4)),
        );
      }
    },
  );
  testWidgets(
    'explicit connection label stays readable for a white accent on light cards',
    (tester) async {
      final app = AppController(persist: false, tick: false);
      addTearDown(app.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(brightness: Brightness.light, themeColor: 0xffffff),
          home: Scaffold(body: DashboardLibrary(app: app)),
        ),
      );
      await tester.pumpAndSettle();
      final label = tester.widget<LText>(
        find.byWidgetPredicate((w) => w is LText && w.data == '连接').first,
      );
      expect(label.style!.color, isNot(Colors.white));
    },
  );
}
