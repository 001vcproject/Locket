import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:locket/features/dashboard/daily_rates_card.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';

/// Theme colours after the R-075 rework (D-052): the researched
/// "Ledgerly" personal-budgeting palette — warm Paper #FAF8F4 with Ink
/// #1E2A32 text in light, Dark Paper #12191D with Dark Ink #EDEFEA
/// text in dark, Deep Teal #1F5F5B (light) / light teal #6FC2B6
/// (dark) as the single accent, muted semantic colours, no
/// per-module colours. Contrast is checked in code rather than by eye.
void main() {
  const paper = Color(0xFFFAF8F4);
  const ink = Color(0xFF1E2A32);
  const teal = Color(0xFF1F5F5B);
  const darkPaper = Color(0xFF12191D);
  const darkInk = Color(0xFFEDEFEA);
  const tealLight = Color(0xFF6FC2B6);

  /// WCAG 2.1 relative luminance of an opaque colour.
  double luminance(Color color) {
    double linear(int channel) {
      final c = channel / 255.0;
      return c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
    }

    return 0.2126 * linear((color.r * 255.0).round().clamp(0, 255)) +
        0.7152 * linear((color.g * 255.0).round().clamp(0, 255)) +
        0.0722 * linear((color.b * 255.0).round().clamp(0, 255));
  }

  /// WCAG 2.1 contrast ratio between two opaque colours.
  double contrast(Color a, Color b) {
    final la = luminance(a);
    final lb = luminance(b);
    final hi = math.max(la, lb);
    final lo = math.min(la, lb);
    return (hi + 0.05) / (lo + 0.05);
  }

  group('brand colours (D-052)', () {
    test('light scheme is paper-based with ink text', () {
      final scheme = LocketTheme.lightTheme.colorScheme;
      expect(scheme.surface, paper);
      expect(scheme.onSurface, ink);
      expect(scheme.inverseSurface, ink);
      expect(scheme.onInverseSurface, paper);
    });

    test('dark scheme is dark-paper-based with dark-ink text', () {
      final scheme = LocketTheme.darkTheme.colorScheme;
      expect(scheme.surface, darkPaper);
      expect(scheme.onSurface, darkInk);
      expect(scheme.inverseSurface, darkInk);
      expect(scheme.onInverseSurface, darkPaper);
    });

    test('the primary is the teal accent, stepped per theme (D-052)', () {
      expect(LocketTheme.lightTheme.colorScheme.primary, teal);
      expect(LocketTheme.darkTheme.colorScheme.primary, tealLight);
      expect(LocketTheme.lightTheme.colorScheme.primary,
          isNot(LocketTheme.darkTheme.colorScheme.primary));
      expect(LocketTheme.lightTheme.colorScheme.onPrimary,
          const Color(0xFFFFFFFF));
      expect(LocketTheme.darkTheme.colorScheme.onPrimary, darkPaper);
    });

    test('light container tones are paper tints, darkest last', () {
      final scheme = LocketTheme.lightTheme.colorScheme;
      final tones = [
        scheme.surfaceContainerLowest,
        scheme.surfaceContainerLow,
        scheme.surfaceContainer,
        scheme.surfaceContainerHigh,
        scheme.surfaceContainerHighest,
      ];
      // Each step is a deeper paper tint: luminance falls steadily.
      for (var i = 1; i < tones.length; i++) {
        expect(luminance(tones[i]), lessThan(luminance(tones[i - 1])));
      }
      expect(luminance(tones.last), greaterThan(luminance(ink)));
    });

    test('dark container tones are dark-paper tints, lightest last', () {
      final scheme = LocketTheme.darkTheme.colorScheme;
      final tones = [
        scheme.surfaceContainerLowest,
        scheme.surfaceContainerLow,
        scheme.surfaceContainer,
        scheme.surfaceContainerHigh,
        scheme.surfaceContainerHighest,
      ];
      // Each step is a lighter dark-paper tint: luminance rises
      // steadily.
      for (var i = 1; i < tones.length; i++) {
        expect(luminance(tones[i]), greaterThan(luminance(tones[i - 1])));
      }
      expect(luminance(tones.last), lessThan(luminance(darkInk)));
    });

    test('there is one accent: the primary, in both themes', () {
      // No per-module colours exist any more: the only accent token
      // is the primary (and its soft container).
      expect(LocketTheme.lightTheme.colorScheme.primary, teal);
      expect(LocketTheme.darkTheme.colorScheme.primary, tealLight);
      expect(LocketTheme.lightTheme.colorScheme.primaryContainer,
          const Color(0xFFE3F0EE));
      expect(LocketTheme.darkTheme.colorScheme.primaryContainer,
          const Color(0xFF24343A));
    });
  });

  group('contrast (WCAG, normal text needs 4.5:1)', () {
    for (final entry in {
      'light': LocketTheme.lightTheme.colorScheme,
      'dark': LocketTheme.darkTheme.colorScheme,
    }.entries) {
      final name = entry.key;
      final scheme = entry.value;

      test('$name: body text on surface is at least 4.5:1', () {
        expect(contrast(scheme.onSurface, scheme.surface),
            greaterThanOrEqualTo(4.5));
      });

      test('$name: button text on the teal fill is at least 4.5:1 (D-052)',
          () {
        // No contrast exception: the fill is theme-dependent so the
        // label clears 4.5:1 — 7.38:1 in light, 8.51:1 in dark.
        expect(contrast(scheme.onPrimary, scheme.primary),
            greaterThanOrEqualTo(4.5));
      });

      test('$name: text on primary container is at least 4.5:1', () {
        expect(contrast(scheme.onPrimaryContainer, scheme.primaryContainer),
            greaterThanOrEqualTo(4.5));
      });

      test('$name: text on secondary container is at least 4.5:1', () {
        expect(
            contrast(scheme.onSecondaryContainer, scheme.secondaryContainer),
            greaterThanOrEqualTo(4.5));
      });

      test('$name: text on tertiary container is at least 4.5:1', () {
        expect(
            contrast(scheme.onTertiaryContainer, scheme.tertiaryContainer),
            greaterThanOrEqualTo(4.5));
      });

      test('$name: secondary text on surface is at least 4.5:1', () {
        expect(
            contrast(scheme.onSurfaceVariant, scheme.surface),
            greaterThanOrEqualTo(4.5));
      });

      test('$name: selected navigation text on its indicator is readable',
          () {
        // The navigation indicator is neutral (D-051, kept by
        // D-052): the selected nav icon sits inside the highest
        // container tone, so it must read on that; the selected
        // label sits below the pill on the bar background
        // (surfaceContainer), so it must read on that instead.
        expect(
            contrast(scheme.onSurface, scheme.surfaceContainerHighest),
            greaterThanOrEqualTo(4.5));
        expect(contrast(scheme.onSurface, scheme.surfaceContainer),
            greaterThanOrEqualTo(4.5));
      });
    }

    test('ink on paper is about 13.8:1', () {
      expect(contrast(ink, paper), greaterThanOrEqualTo(13.5));
      expect(contrast(paper, ink), greaterThanOrEqualTo(13.5));
    });
  });

  group('dashboard chart bars against the card background', () {
    test('every bar colour is visible on the card in both themes', () {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        final colors = LocketColors.scheme(brightness);
        final card = colors.surfaceContainerLowest;
        // One teal accent bar, the rest neutral tones.
        final barColors = [
          colors.primary,
          colors.onSurface,
          colors.onSurfaceVariant,
          colors.outline,
        ];
        // Bars are graphics, not text: 3:1 is the bar to clear.
        for (final bar in barColors) {
          expect(contrast(bar, card), greaterThanOrEqualTo(3.0));
        }
      }
    });
  });

  group('daily rates card matches the other cards (R-065, R-071)', () {
    Future<void> pumpCard(
      WidgetTester tester, {
      required ThemeData theme,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  DailyRatesCard(
                    locale: 'en',
                    service: offlineRatesService(),
                  ),
                  // The sibling summary and chart cards are Design
                  // System cards with no colour override, so a plain
                  // LocketCard is the reference for "the other cards".
                  const LocketCard(child: SizedBox(height: 8)),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// The surface colours painted by the Design System cards under
    /// [finder]: LocketCard paints a Container in the system surface.
    // A Design System card paints its surface on its own top-level
    // Material (the first Material under the card). Deeper Materials
    // belong to the buttons inside the card and must not be counted.
    Color cardSurface(WidgetTester tester, Finder finder) {
      final material = tester.widget<Material>(
        find.descendant(of: finder, matching: find.byType(Material)).first,
      );
      return material.color!;
    }

    testWidgets('light mode: same surface as the other cards',
        (tester) async {
      await pumpCard(tester, theme: LocketTheme.lightTheme);
      final ratesSurface =
          cardSurface(tester, find.byType(DailyRatesCard));
      final siblingSurface =
          cardSurface(tester, find.byType(LocketCard).last);
      final surface =
          LocketColors.scheme(Brightness.light).surfaceContainerLowest;
      expect(ratesSurface, surface);
      expect(siblingSurface, surface);
      expect(ratesSurface, isNot(teal));
      expect(ratesSurface, isNot(const Color(0xFF14532D)));
    });

    testWidgets('dark mode: same surface as the other cards',
        (tester) async {
      await pumpCard(tester, theme: LocketTheme.darkTheme);
      final ratesSurface =
          cardSurface(tester, find.byType(DailyRatesCard));
      final siblingSurface =
          cardSurface(tester, find.byType(LocketCard).last);
      final surface =
          LocketColors.scheme(Brightness.dark).surfaceContainerLowest;
      expect(ratesSurface, surface);
      expect(siblingSurface, surface);
      expect(ratesSurface, isNot(teal));
      expect(ratesSurface, isNot(const Color(0xFF14532D)));
    });
  });

  group('theme switch still flips and persists (R-061)', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      // flutter_secure_storage has no test implementation; answer its
      // method channel so PinLock.hasPin() resolves to "no PIN set".
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (MethodCall call) async => null,
      );
    });

    test('a saved choice round-trips through the existing storage path',
        () async {
      // Reuses the same JsonStore + themeModeFromSaved path the app
      // itself uses on a cold start (see theme_switch_test.dart);
      // this only checks the recoloured themes still honour it.
      final store = JsonStore();
      await store.saveString('themeMode', 'dark');
      expect(themeModeFromSaved(await store.loadString('themeMode')),
          ThemeMode.dark);
      await store.saveString('themeMode', 'light');
      expect(themeModeFromSaved(await store.loadString('themeMode')),
          ThemeMode.light);
    });

    testWidgets('saved dark opens the dark theme', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MyApp(initialThemeMode: ThemeMode.dark),
      );
      await tester.pumpAndSettle();
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.dark);
      expect(app.darkTheme?.colorScheme.surface, darkPaper);
      expect(app.darkTheme?.colorScheme.primary, tealLight);
    });

    testWidgets('saved light opens the light theme', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MyApp(initialThemeMode: ThemeMode.light),
      );
      await tester.pumpAndSettle();
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.light);
      expect(app.theme?.colorScheme.surface, paper);
      expect(app.theme?.colorScheme.primary, teal);
    });
  });
}
