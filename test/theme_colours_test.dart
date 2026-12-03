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

/// Theme colours after the Phase 2 rebuild (R-072, D-047): the owner's
/// two brand colours, charcoal #343A40 and cream #FEFBED, as the
/// surfaces, with Electric Cobalt #536DFE as the single primary in
/// BOTH themes, one accent per module, and independent semantic
/// colours. Contrast is checked in code rather than by eye.
void main() {
  const charcoal = Color(0xFF343A40);
  const cream = Color(0xFFFEFBED);
  const cobalt = Color(0xFF536DFE);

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

  group('brand colours (R-067, R-072)', () {
    test('light scheme is cream-based with charcoal text', () {
      final scheme = LocketTheme.lightTheme.colorScheme;
      expect(scheme.surface, cream);
      expect(scheme.onSurface, charcoal);
      expect(scheme.inverseSurface, charcoal);
      expect(scheme.onInverseSurface, cream);
    });

    test('dark scheme is charcoal-based with cream text', () {
      final scheme = LocketTheme.darkTheme.colorScheme;
      expect(scheme.surface, charcoal);
      expect(scheme.onSurface, cream);
      expect(scheme.inverseSurface, cream);
      expect(scheme.onInverseSurface, charcoal);
    });

    test('the primary is the same raw cobalt in both themes (D-047)', () {
      expect(LocketTheme.lightTheme.colorScheme.primary, cobalt);
      expect(LocketTheme.darkTheme.colorScheme.primary, cobalt);
      expect(LocketTheme.lightTheme.colorScheme.primary,
          LocketTheme.darkTheme.colorScheme.primary);
      expect(LocketTheme.lightTheme.colorScheme.onPrimary,
          const Color(0xFFFFFFFF));
    });

    test('light container tones are cream tints, darkest last', () {
      final scheme = LocketTheme.lightTheme.colorScheme;
      final tones = [
        scheme.surfaceContainerLowest,
        scheme.surfaceContainerLow,
        scheme.surfaceContainer,
        scheme.surfaceContainerHigh,
        scheme.surfaceContainerHighest,
      ];
      // Each step is a deeper cream tint: luminance falls steadily.
      for (var i = 1; i < tones.length; i++) {
        expect(luminance(tones[i]), lessThan(luminance(tones[i - 1])));
      }
      expect(luminance(tones.last), greaterThan(luminance(charcoal)));
    });

    test('dark container tones are charcoal tints, lightest last', () {
      final scheme = LocketTheme.darkTheme.colorScheme;
      final tones = [
        scheme.surfaceContainerLowest,
        scheme.surfaceContainerLow,
        scheme.surfaceContainer,
        scheme.surfaceContainerHigh,
        scheme.surfaceContainerHighest,
      ];
      // Each step is a lighter charcoal tint: luminance rises steadily.
      for (var i = 1; i < tones.length; i++) {
        expect(luminance(tones[i]), greaterThan(luminance(tones[i - 1])));
      }
      expect(luminance(tones.last), lessThan(luminance(cream)));
    });

    test('each module has its own accent colour (D-047)', () {
      final light = LocketColors.scheme(Brightness.light);
      final dark = LocketColors.scheme(Brightness.dark);
      final lightAccents = LocketModule.values
          .map((m) => light.module(m).accent)
          .toSet();
      final darkAccents = LocketModule.values
          .map((m) => dark.module(m).accent)
          .toSet();
      // Five modules, five distinct accents per theme.
      expect(lightAccents.length, LocketModule.values.length);
      expect(darkAccents.length, LocketModule.values.length);
      expect(light.module(LocketModule.dashboard).accent,
          const Color(0xFF0369A1));
      expect(light.module(LocketModule.accounting).accent,
          const Color(0xFF0F766E));
      expect(light.module(LocketModule.notebook).accent,
          const Color(0xFF6D28D9));
      expect(light.module(LocketModule.authenticator).accent,
          const Color(0xFFBE185D));
      expect(light.module(LocketModule.more).accent,
          const Color(0xFF475569));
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

      test('$name: white button text on raw cobalt is the owner-chosen 4.21:1 (D-047)',
          () {
        // The owner pointed at this exact combination in the
        // Light/Dark reference: raw cobalt with white text. It is
        // below the 4.5:1 text bar and above the 3:1 large-text bar,
        // so pin the number instead of hiding it.
        final ratio = contrast(scheme.onPrimary, scheme.primary);
        expect(ratio, greaterThanOrEqualTo(4.2));
        expect(ratio, lessThan(4.5));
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
        // The selected nav icon sits inside the indicator pill, so it
        // must read on primaryContainer; the selected label sits below
        // the pill on the bar background (surfaceContainer), so it
        // must read on that instead.
        expect(contrast(scheme.onPrimaryContainer, scheme.primaryContainer),
            greaterThanOrEqualTo(4.5));
        expect(contrast(scheme.onSurface, scheme.surfaceContainer),
            greaterThanOrEqualTo(4.5));
      });
    }

    test('charcoal on cream and cream on charcoal are both about 11:1', () {
      expect(contrast(charcoal, cream), greaterThanOrEqualTo(10.5));
      expect(contrast(cream, charcoal), greaterThanOrEqualTo(10.5));
    });
  });

  group('dashboard chart bars against the card background', () {
    test('every bar colour is visible on the card in both themes', () {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        final colors = LocketColors.scheme(brightness);
        final card = colors.surfaceContainerLowest;
        final barColors = [
          colors.primary,
          colors.module(LocketModule.dashboard).accent,
          colors.module(LocketModule.accounting).accent,
          colors.module(LocketModule.notebook).accent,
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
      expect(ratesSurface, isNot(cobalt));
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
      expect(ratesSurface, isNot(cobalt));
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
      expect(app.darkTheme?.colorScheme.surface, charcoal);
      expect(app.darkTheme?.colorScheme.primary, cobalt);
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
      expect(app.theme?.colorScheme.surface, cream);
      expect(app.theme?.colorScheme.primary, cobalt);
    });
  });
}
