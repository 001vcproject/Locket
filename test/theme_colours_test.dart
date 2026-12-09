import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:locket/features/dashboard/daily_rates_card.dart';
import 'package:locket/features/dashboard/dashboard_charts.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';

/// Theme colours after the Ocean Blue palette (R-142 Phase B, D-159):
/// pale blue `#F4F8FF` page with navy `#12263F` text in light, deep
/// navy `#0D1B2E` page with pale blue `#EAF2FC` text in dark, the blue
/// primary action fill (`#2563EB` light / `#3B82F6` dark, navy label in
/// dark), the accent as text (`#2563EB` light / `#38BDF8` dark) for
/// links, focus and selection, the mitigated status colours, and the
/// chart-ready categorical ramp. Contrast is checked in code rather
/// than by eye.
void main() {
  const paper = Color(0xFFF4F8FF); // --bg (light)
  const ink = Color(0xFF12263F); // --text (light)
  const accent = Color(0xFF2563EB); // --accent (light)
  const night = Color(0xFF0D1B2E); // --bg (dark)
  const nightInk = Color(0xFFEAF2FC); // --text (dark)
  const accentDark = Color(0xFF38BDF8); // --accent (dark)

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

  group('palette base (R-139, D-154, D-159)', () {
    test('light scheme is pale-blue-based with navy text', () {
      final scheme = LocketTheme.lightTheme.colorScheme;
      expect(scheme.surface, paper);
      expect(scheme.onSurface, ink);
      expect(scheme.inverseSurface, const Color(0xFF12263F));
      expect(scheme.onInverseSurface, const Color(0xFFFFFFFF));
    });

    test('dark scheme is deep-navy-based with pale-blue text', () {
      final scheme = LocketTheme.darkTheme.colorScheme;
      expect(scheme.surface, night);
      expect(scheme.onSurface, nightInk);
      expect(scheme.inverseSurface, const Color(0xFFEAF2FC));
      expect(scheme.onInverseSurface, const Color(0xFF0D1B2E));
    });

    test('the primary is the blue action fill, stepped per theme '
        '(R-139, D-159)', () {
      expect(LocketTheme.lightTheme.colorScheme.primary,
          const Color(0xFF2563EB));
      expect(LocketTheme.darkTheme.colorScheme.primary,
          const Color(0xFF3B82F6));
      expect(LocketTheme.lightTheme.colorScheme.primary,
          isNot(LocketTheme.darkTheme.colorScheme.primary));
      expect(LocketTheme.lightTheme.colorScheme.onPrimary,
          const Color(0xFFFFFFFF));
      expect(LocketTheme.darkTheme.colorScheme.onPrimary,
          const Color(0xFF0D1B2E));
    });

    test('the container tones are blue, deepest last in light and '
        'lightest last in dark', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        final tones = [
          scheme.surfaceContainerLowest,
          scheme.surfaceContainerLow,
          scheme.surfaceContainer,
          scheme.surfaceContainerHigh,
          scheme.surfaceContainerHighest,
        ];
        // The tones never step back toward the page surface: the
        // deepest tone is distinct from the fill above it, so the
        // nav indicator and the selected chip stay visible. The one
        // exception is the dark Low step, which is the `--sidebar`
        // token `#10233B` — one step BELOW the card surface by
        // design (D-159), so the rail/bar reads as the sidebar
        // surface. Every other step is monotonic.
        final luminances = tones.map(luminance).toList();
        final light = scheme.brightness == Brightness.light;
        for (var i = 1; i < luminances.length; i++) {
          if (!light && i == 1) {
            expect(luminances[i], lessThan(luminances[i - 1]),
                reason: 'dark Low is the sidebar token');
            continue;
          }
          expect(
            luminances[i],
            light ? lessThanOrEqualTo(luminances[i - 1]) : greaterThanOrEqualTo(luminances[i - 1]),
          );
        }
        // The deepest tone differs from the variant fill.
        expect(
          luminances.last,
          light ? lessThan(luminances.first) : greaterThan(luminances.first),
        );
      }
    });

    test('there is one accent: the accent token, in both themes', () {
      // The accent carries links, focus and selection (the token
      // file's --accent); its soft container is --accent-container.
      expect(LocketColorScheme.light.primaryText, accent);
      expect(LocketColorScheme.dark.primaryText, accentDark);
      expect(LocketTheme.lightTheme.colorScheme.primaryContainer,
          const Color(0xFFDBEAFE));
      expect(LocketTheme.darkTheme.colorScheme.primaryContainer,
          const Color(0xFF172A52));
    });

    test('the chart tokens are the token file ramp, first six for the '
        'donut (R-139, D-154)', () {
      expect(
        LocketColorScheme.light.charts.categorical.first,
        const Color(0xFF2563EB),
      );
      expect(
        LocketColorScheme.dark.charts.categorical.first,
        const Color(0xFF5B8DFF),
      );
      expect(donutSliceColors(LocketColorScheme.light),
          LocketColorScheme.light.charts.categorical.sublist(0, 6));
      expect(donutSliceColors(LocketColorScheme.dark),
          LocketColorScheme.dark.charts.categorical.sublist(0, 6));
    });
  });

  group('selected states use the accent; primary stays the action fill (D-156)',
      () {
    test('the selected segment is the accent container, not the primary fill',
        () {
      for (final theme in [LocketTheme.lightTheme, LocketTheme.darkTheme]) {
        final style = theme.segmentedButtonTheme.style;
        expect(
          style?.backgroundColor?.resolve({WidgetState.selected}),
          theme.colorScheme.primaryContainer,
        );
        expect(
          style?.foregroundColor?.resolve({WidgetState.selected}),
          theme.colorScheme.onPrimaryContainer,
        );
        expect(
          style?.backgroundColor?.resolve({WidgetState.selected}),
          isNot(theme.colorScheme.primary),
        );
      }
    });

    test('the tab indicator and progress are the accent', () {
      for (final theme in [LocketTheme.lightTheme, LocketTheme.darkTheme]) {
        final accentToken =
            LocketColors.scheme(theme.brightness).primaryText;
        expect(theme.tabBarTheme.indicatorColor, accentToken);
        expect(theme.progressIndicatorTheme.color, accentToken);
      }
    });

    // No FAB pin: the app has no FloatingActionButton anywhere (see
    // the findsNothing assertions in the page tests), so R-D3 deleted
    // the FAB theme block as dead weight — a pin on a theme no widget
    // reads would be dead too. The "primary is the action fill" rule
    // is pinned by the primary-button tests below.
    test('switch, checkbox and radio fills are the accent when on', () {
      for (final theme in [LocketTheme.lightTheme, LocketTheme.darkTheme]) {
        final selected = {WidgetState.selected};
        final accentToken =
            LocketColors.scheme(theme.brightness).primaryText;
        expect(theme.switchTheme.trackColor?.resolve(selected), accentToken);
        expect(
            theme.checkboxTheme.fillColor?.resolve(selected), accentToken);
        expect(theme.radioTheme.fillColor?.resolve(selected), accentToken);
      }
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

      test('$name: button text on the primary fill is at least 4.5:1 '
          '(R-139)', () {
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
        // The navigation indicator is neutral (D-051): the selected
        // nav icon sits inside the highest container tone, so it must
        // read on that; the selected label sits below the pill on the
        // bar background (surfaceContainer), so it must read on that
        // instead.
        expect(
            contrast(scheme.onSurface, scheme.surfaceContainerHighest),
            greaterThanOrEqualTo(4.5));
        expect(contrast(scheme.onSurface, scheme.surfaceContainer),
            greaterThanOrEqualTo(4.5));
      });
    }

    test('ink on paper is about 14.3:1', () {
      // Pinned against the scheme, not the local consts above, so
      // this test fails if the library values ever drift from them.
      final light = LocketColorScheme.light;
      expect(contrast(light.onSurface, light.surface),
          closeTo(14.34, 0.05));
      expect(contrast(light.onSurface, light.surface),
          greaterThanOrEqualTo(14.0));
    });
  });

  group('dashboard donut against the card background', () {
    test('every slice colour is visible on the card in both themes',
        () {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        final colors = LocketColors.scheme(brightness);
        // R-123: the card surface is cardSurface, not the old
        // surfaceContainerLowest panel.
        final card = colors.cardSurface;
        // Slices are graphics, not text: 3:1 is the bar to clear.
        for (final slice in donutSliceColors(colors)) {
          expect(contrast(slice, card), greaterThanOrEqualTo(3.0));
        }
      }
    });
  });

  group('daily rates card gradient starts at the other cards\' surface (R-065, R-071, R-145)', () {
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

    /// The gradient painted by the rates card (R-145): its stops.
    List<LinearGradient> cardGradients(WidgetTester tester) {
      return tester
          .widgetList<Ink>(
            find.descendant(
              of: find.byType(DailyRatesCard),
              matching: find.byType(Ink),
            ),
          )
          .map((ink) => ink.decoration)
          .whereType<BoxDecoration>()
          .map((decoration) => decoration.gradient)
          .whereType<LinearGradient>()
          .toList();
    }

    testWidgets('light mode: gradient starts at the other cards\' surface',
        (tester) async {
      await pumpCard(tester, theme: LocketTheme.lightTheme);
      // R-145: the rates card is the one gradient card — it starts
      // at the same card surface as the other cards and fades into
      // surfaceContainer, so it still reads as a sibling, never as
      // a loud primary card (R-071) and never as the sample's dark
      // green. The sibling card stays flat.
      final surface =
          LocketColors.scheme(Brightness.light).cardSurface;
      final container =
          LocketColors.scheme(Brightness.light).surfaceContainer;
      final gradients = cardGradients(tester);
      expect(gradients, hasLength(1));
      expect(gradients.first.colors, [surface, container]);
      expect(surface, isNot(accent));
      expect(surface, isNot(const Color(0xFF14532D)));
      expect(cardSurface(tester, find.byType(LocketCard).last), surface);
    });

    testWidgets('dark mode: gradient starts at the other cards\' surface',
        (tester) async {
      await pumpCard(tester, theme: LocketTheme.darkTheme);
      final surface =
          LocketColors.scheme(Brightness.dark).cardSurface;
      final container =
          LocketColors.scheme(Brightness.dark).surfaceContainer;
      final gradients = cardGradients(tester);
      expect(gradients, hasLength(1));
      expect(gradients.first.colors, [surface, container]);
      expect(surface, isNot(accent));
      expect(surface, isNot(const Color(0xFF14532D)));
      expect(cardSurface(tester, find.byType(LocketCard).last), surface);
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
      expect(app.darkTheme?.colorScheme.surface, night);
      expect(app.darkTheme?.colorScheme.primary, const Color(0xFF3B82F6));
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
      expect(app.theme?.colorScheme.primary, const Color(0xFF2563EB));
    });
  });
}
