import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/colors.dart';
import 'package:locket/core/design_system/contrast.dart';
import 'package:locket/core/design_system/typography.dart';
import 'package:material_ui/material_ui.dart';

/// Design System colour tokens (R-139, D-154, D-159): the Ocean Blue
/// palette (owner 2026-12-08, R-142 Phase B) — pale blue `#F4F8FF`
/// page with navy `#12263F` text in light, deep navy `#0D1B2E` page
/// with pale blue `#EAF2FC` text in dark, a blue primary action fill
/// (`#2563EB` light / `#3B82F6` dark) and the accent as text
/// (`#2563EB` light / `#38BDF8` dark) — with every text pair checked
/// to WCAG 4.5:1 in code, in both themes. The palette as supplied
/// cannot be used literally for text: the raw light accent `#0EA5E9`,
/// success `#059669` and warning `#D97706` all fail 4.5:1, white on
/// the dark primary `#3B82F6` fails, and the dark primary fails as
/// text — so the scheme carries the mitigations (darker text variants
/// `#047857` / `#B45309` / `#B91C1C`, navy `#0D1B2E` on-colours, dark
/// text-accent `#38BDF8`) and the raw values never appear as text.
/// The pairs that still sit below the bar are pinned as documented
/// D-159 floors below, never silently.
///
/// The luminance/contrast helpers below are computed independently
/// from the library's own [contrastRatio], so the test checks the
/// token values, not the library against itself; a second group then
/// checks the library helper agrees with the independent computation.
void main() {
  double luminance(Color color) {
    double linear(int channel) {
      final c = channel / 255.0;
      return c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
    }

    return 0.2126 * linear((color.r * 255.0).round().clamp(0, 255)) +
        0.7152 * linear((color.g * 255.0).round().clamp(0, 255)) +
        0.0722 * linear((color.b * 255.0).round().clamp(0, 255));
  }

  double contrast(Color a, Color b) {
    final la = luminance(a);
    final lb = luminance(b);
    final hi = math.max(la, lb);
    final lo = math.min(la, lb);
    return (hi + 0.05) / (lo + 0.05);
  }

  group('token palette base (R-139, D-154, D-159)', () {
    test('light base is pale blue with navy text', () {
      expect(LocketColors.paper, const Color(0xFFF4F8FF));
      expect(LocketColors.ink, const Color(0xFF12263F));
      expect(LocketColorScheme.light.surface, LocketColors.paper);
      expect(LocketColorScheme.light.onSurface, LocketColors.ink);
    });

    test('dark base is deep navy with pale blue text, never pure black',
        () {
      expect(LocketColors.night, const Color(0xFF0D1B2E));
      expect(LocketColors.nightInk, const Color(0xFFEAF2FC));
      expect(LocketColorScheme.dark.surface, LocketColors.night);
      expect(LocketColorScheme.dark.onSurface, LocketColors.nightInk);
      expect(LocketColorScheme.dark.surface, isNot(const Color(0xFF000000)));
    });

    test('the single accent is the accent token in both themes', () {
      expect(LocketColors.accent, const Color(0xFF2563EB));
      expect(LocketColors.accentDark, const Color(0xFF38BDF8));
      expect(LocketColorScheme.light.primaryText, LocketColors.accent);
      expect(LocketColorScheme.dark.primaryText, LocketColors.accentDark);
    });

    test('the primary fill is the blue action fill in both themes', () {
      expect(LocketColorScheme.light.primary, const Color(0xFF2563EB));
      expect(LocketColorScheme.dark.primary, const Color(0xFF3B82F6));
      expect(LocketColorScheme.light.onPrimary, const Color(0xFFFFFFFF));
      expect(LocketColorScheme.dark.onPrimary, const Color(0xFF0D1B2E));
    });

    test('no former accent tokens remain', () {
      // The old bases are gone: the palette is the owner's token
      // file, not the former bold palette (D-091) and not the
      // older Ledgerly warm palette.
      expect(LocketColorScheme.light.primary,
          isNot(const Color(0xFF494FDF)));
      expect(LocketColorScheme.dark.primary,
          isNot(const Color(0xFF5B61F5)));
      expect(LocketColorScheme.light.surface,
          isNot(const Color(0xFFFAF8F4)));
      expect(LocketColorScheme.dark.surface,
          isNot(const Color(0xFF12191D)));
      expect(LocketColorScheme.light.surface,
          isNot(const Color(0xFFFEFBED)));
      expect(LocketColorScheme.dark.surface,
          isNot(const Color(0xFF343A40)));
    });
  });

  group('primary button clears 4.5:1 in both themes, no exception', () {
    test('light: white text on the blue fill clears AA', () {
      expect(
        contrast(
          LocketColorScheme.light.onPrimary,
          LocketColorScheme.light.primary,
        ),
        closeTo(5.17, 0.2),
      );
      expect(
        contrast(
          LocketColorScheme.light.onPrimary,
          LocketColorScheme.light.primary,
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('dark: navy text on the blue fill clears AA', () {
      expect(
        contrast(
          LocketColorScheme.dark.onPrimary,
          LocketColorScheme.dark.primary,
        ),
        closeTo(4.71, 0.2),
      );
      expect(
        contrast(
          LocketColorScheme.dark.onPrimary,
          LocketColorScheme.dark.primary,
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('accent text on the theme surface clears 4.5:1 in both themes',
        () {
      // The Ocean Blue accent works as text on its backgrounds in
      // BOTH themes (5.17:1 light, 6.78:1 dark), so one token serves
      // fill text and links. The dark text-accent is the accent
      // `#38BDF8`, not the primary `#3B82F6` (3.95:1 on the card —
      // fails); the light text-accent is the primary `#2563EB`.
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        expect(
          contrast(scheme.primaryText, scheme.surface),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('accent text on its soft container clears 4.5:1 in both themes',
        () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        expect(
          contrast(scheme.onPrimaryContainer, scheme.primaryContainer),
          greaterThanOrEqualTo(4.5),
        );
      }
    });
  });

  group('text pairs in both themes are at least 4.5:1', () {
    for (final scheme in [
      LocketColorScheme.light,
      LocketColorScheme.dark,
    ]) {
      final name = scheme.brightness == Brightness.light
          ? 'light'
          : 'dark';
      test('$name: body text on surface', () {
        expect(contrast(scheme.onSurface, scheme.surface),
            greaterThanOrEqualTo(4.5));
      });
      test('$name: secondary text on surface', () {
        expect(contrast(scheme.onSurfaceVariant, scheme.surface),
            greaterThanOrEqualTo(4.5));
      });
      test('$name: secondary text on every container level', () {
        for (final container in [
          scheme.surfaceContainerLowest,
          scheme.surfaceContainerLow,
          scheme.surfaceContainer,
          scheme.surfaceContainerHigh,
          scheme.surfaceContainerHighest,
        ]) {
          expect(contrast(scheme.onSurfaceVariant, container),
              greaterThanOrEqualTo(4.5));
        }
      });
      test('$name: accent text on surface and the text-bearing containers',
          () {
        // Accent *text* sits on the surface and on the containers
        // that carry text (cards, inputs, the nav bar background):
        // it clears 4.5:1 on all of those. The deepest container
        // level carries only graphics (the nav indicator icon on
        // Highest), so the accent there needs only the 3:1 graphics
        // bar. The High step is a D-159 floor in light (4.18:1 —
        // below the text bar; no accent text sits on the chart-grid
        // tone, and lightening it to pass would collapse the step
        // into surface-2), so light pins the floor and dark pins
        // the bar.
        expect(contrast(scheme.primaryText, scheme.surface),
            greaterThanOrEqualTo(4.5));
        for (final container in [
          scheme.surfaceContainerLowest,
          scheme.surfaceContainerLow,
          scheme.surfaceContainer,
        ]) {
          expect(contrast(scheme.primaryText, container),
              greaterThanOrEqualTo(4.5));
        }
        if (scheme.brightness == Brightness.light) {
          expect(
            contrast(scheme.primaryText, scheme.surfaceContainerHigh),
            closeTo(4.18, 0.05),
          );
        } else {
          expect(
            contrast(scheme.primaryText, scheme.surfaceContainerHigh),
            greaterThanOrEqualTo(4.5),
          );
        }
        expect(contrast(scheme.primaryText, scheme.surfaceContainerHighest),
            greaterThanOrEqualTo(3.0));
      });
      test('$name: button text on primary', () {
        expect(contrast(scheme.onPrimary, scheme.primary),
            greaterThanOrEqualTo(4.5));
      });
      test('$name: text on primary container', () {
        expect(
            contrast(scheme.onPrimaryContainer, scheme.primaryContainer),
            greaterThanOrEqualTo(4.5));
      });
      test('$name: text on secondary container', () {
        expect(
            contrast(scheme.onSecondaryContainer, scheme.secondaryContainer),
            greaterThanOrEqualTo(4.5));
      });
      test('$name: error text on surface', () {
        expect(contrast(scheme.error.color, scheme.surface),
            greaterThanOrEqualTo(4.5));
      });
      test('$name: text on error container', () {
        expect(contrast(scheme.onErrorContainer, scheme.errorContainer),
            greaterThanOrEqualTo(4.5));
      });
      test('$name: inverse text on inverse surface', () {
        expect(contrast(scheme.onInverseSurface, scheme.inverseSurface),
            greaterThanOrEqualTo(4.5));
      });
      test('$name: muted text on surface and card', () {
        // --text-muted is the placeholder/caption token; the palette
        // pins it AA on the page and the card. Its only use in the
        // app sits on the page surface (bank_accounts_page.dart),
        // so the High step is a D-159 floor, not a bar: light
        // 4.06:1, dark 4.41:1 (see the floors group below).
        expect(contrast(scheme.textMuted, scheme.surface),
            greaterThanOrEqualTo(4.5));
        expect(contrast(scheme.textMuted, scheme.cardSurface),
            greaterThanOrEqualTo(4.5));
      });
    }
  });

  group('one accent only: semantics are independent of the accent', () {
    test('success, warning, error and info differ from each other and '
        'from the accent', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        expect(
          {
            scheme.success.color,
            scheme.warning.color,
            scheme.error.color,
            scheme.info.color,
          }.length,
          4,
        );
        for (final semantic in [
          scheme.success,
          scheme.warning,
          scheme.error,
          scheme.info,
        ]) {
          expect(semantic.color, isNot(scheme.primaryText));
        }
      }
    });

    test('semantic text on surface is at least 4.5:1', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        for (final semantic in [
          scheme.success,
          scheme.warning,
          scheme.error,
          scheme.info,
        ]) {
          expect(contrast(semantic.color, scheme.surface),
              greaterThanOrEqualTo(4.5));
        }
      }
    });

    test('semantic text on its container is at least 4.5:1', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        for (final semantic in [
          scheme.success,
          scheme.warning,
          scheme.error,
          scheme.info,
        ]) {
          expect(contrast(semantic.onContainer, semantic.container),
              greaterThanOrEqualTo(4.5));
        }
      }
    });
  });

  group('tonal steps are five distinct steps (D-156)', () {
    test('no two container tones share a value in either theme', () {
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
        expect(tones.toSet().length, tones.length);
      }
    });

    test('light tones darken step by step, dark tones lighten except '
        'for the sidebar step', () {
      // Light: card surface -> page -> variant -> grid -> border.
      // Dark: card surface -> sidebar -> variant -> grid -> border.
      // The dark Low step is the `--sidebar` token `#10233B`, which
      // sits one step BELOW the card surface `#152A44` by design
      // (D-159): the rail/bar reads as the sidebar surface, darker
      // than the card. Every other step is monotonic, so each step
      // still reads.
      final light = [
        LocketColorScheme.light.surfaceContainerLowest,
        LocketColorScheme.light.surfaceContainerLow,
        LocketColorScheme.light.surfaceContainer,
        LocketColorScheme.light.surfaceContainerHigh,
        LocketColorScheme.light.surfaceContainerHighest,
      ];
      final dark = [
        LocketColorScheme.dark.surfaceContainerLowest,
        LocketColorScheme.dark.surfaceContainerLow,
        LocketColorScheme.dark.surfaceContainer,
        LocketColorScheme.dark.surfaceContainerHigh,
        LocketColorScheme.dark.surfaceContainerHighest,
      ];
      for (var i = 0; i < light.length - 1; i++) {
        expect(luminance(light[i]), greaterThan(luminance(light[i + 1])));
      }
      expect(luminance(dark[1]), lessThan(luminance(dark[0])),
          reason: 'dark Low is the sidebar token, below the card');
      for (var i = 1; i < dark.length - 1; i++) {
        expect(luminance(dark[i]), lessThan(luminance(dark[i + 1])));
      }
    });

    test('the tones are token values, not invented hex', () {
      expect(LocketColorScheme.light.surfaceContainerLowest,
          const Color(0xFFFFFFFF));
      expect(LocketColorScheme.light.surfaceContainerLow,
          const Color(0xFFF4F8FF));
      expect(LocketColorScheme.light.surfaceContainer,
          const Color(0xFFEAF1FE));
      expect(LocketColorScheme.light.surfaceContainerHigh,
          const Color(0xFFDCE8FB));
      expect(LocketColorScheme.light.surfaceContainerHighest,
          const Color(0xFFC9DBF5));
      expect(LocketColorScheme.dark.surfaceContainerLowest,
          const Color(0xFF152A44));
      expect(LocketColorScheme.dark.surfaceContainerLow,
          const Color(0xFF10233B));
      expect(LocketColorScheme.dark.surfaceContainer,
          const Color(0xFF1B3556));
      expect(LocketColorScheme.dark.surfaceContainerHigh,
          const Color(0xFF24405F));
      expect(LocketColorScheme.dark.surfaceContainerHighest,
          const Color(0xFF2E4A6B));
    });
  });

  group('contrast helpers in lib agree with the independent computation',
      () {
    test('contrastRatio matches for the key pairs', () {
      const pairs = [
        (Color(0xFF12263F), Color(0xFFF4F8FF)),
        (Color(0xFFFFFFFF), Color(0xFF2563EB)),
        (Color(0xFF0D1B2E), Color(0xFF3B82F6)),
        (Color(0xFF047857), Color(0xFFF4F8FF)),
        (Color(0xFFB91C1C), Color(0xFFF4F8FF)),
      ];
      for (final (a, b) in pairs) {
        expect(
          contrastRatio(a, b),
          closeTo(contrast(a, b), 0.01),
        );
      }
    });

    test('meetsTextContrast and meetsLargeTextContrast use the right bars',
        () {
      expect(
        meetsTextContrast(LocketColors.accent, LocketColors.paper),
        isTrue,
      );
      // The dark accent clears the text bar on the dark page too
      // (8.08:1) — one token serves as fill and text in dark.
      expect(
        meetsTextContrast(LocketColors.accentDark, LocketColors.night),
        isTrue,
      );
      expect(
        meetsTextContrast(
          LocketColorScheme.dark.primaryText,
          LocketColors.night,
        ),
        isTrue,
      );
      // The control-border colour is a UI-only 3:1 colour, not a text
      // colour: it passes the large-text bar, not the text bar.
      expect(
        meetsTextContrast(
          LocketColorScheme.light.outline,
          LocketColors.paper,
        ),
        isFalse,
      );
      expect(
        meetsLargeTextContrast(
          LocketColorScheme.light.outline,
          LocketColors.paper,
        ),
        isTrue,
      );
    });
  });

  group('Ocean Blue palette (R-142 Phase B, D-159)', () {
    test('light token values are the owner palette', () {
      final s = LocketColorScheme.light;
      expect(s.surface, const Color(0xFFF4F8FF));
      expect(s.cardSurface, const Color(0xFFFFFFFF));
      expect(s.surfaceContainerLow, const Color(0xFFF4F8FF));
      expect(s.surfaceContainer, const Color(0xFFEAF1FE));
      expect(s.surfaceContainerHigh, const Color(0xFFDCE8FB));
      expect(s.surfaceContainerHighest, const Color(0xFFC9DBF5));
      expect(s.surfaceRaised, const Color(0xFFFFFFFF));
      expect(s.onSurface, const Color(0xFF12263F));
      expect(s.onSurfaceVariant, const Color(0xFF33475F));
      expect(s.textMuted, const Color(0xFF5B718C));
      expect(s.textDisabled, const Color(0xFF8AA0B8));
      expect(s.borderSubtle, const Color(0xFFD9E4F5));
      expect(s.outline, const Color(0xFF64748B));
      expect(s.outlineVariant, const Color(0xFFD9E4F5));
      expect(s.inverseSurface, const Color(0xFF12263F));
      expect(s.onInverseSurface, const Color(0xFFFFFFFF));
      expect(s.primary, const Color(0xFF2563EB));
      expect(s.primaryHover, const Color(0xFF1D4ED8));
      expect(s.primaryActive, const Color(0xFF1E40AF));
      expect(s.onPrimary, const Color(0xFFFFFFFF));
      expect(s.primaryContainer, const Color(0xFFDBEAFE));
      expect(s.onPrimaryContainer, const Color(0xFF1D4ED8));
      expect(s.primaryText, const Color(0xFF2563EB));
      expect(s.accentHover, const Color(0xFF1D4ED8));
      expect(s.accentBorder, const Color(0xFFBFDBFE));
      expect(s.onAccent, const Color(0xFFFFFFFF));
      expect(s.link, const Color(0xFF2563EB));
      expect(s.focusRing, const Color(0xFF2563EB));
      expect(s.selection, const Color(0x2E2563EB));
      expect(s.stateHover, const Color(0x0D12263F));
      expect(s.statePressed, const Color(0x1712263F));
      expect(s.overlay, const Color(0x7312263F));
      expect(s.shadowTint, const Color(0xFF12263F));
      expect(s.heroFill, const Color(0xFF0D1B2E));
      expect(s.onHero, const Color(0xFFFFFFFF));
      expect(s.secondary, const Color(0xFF33475F));
      expect(s.onSecondary, const Color(0xFFFFFFFF));
      expect(s.secondaryContainer, const Color(0xFFEAF1FE));
      expect(s.onSecondaryContainer, const Color(0xFF12263F));
      expect(s.success.color, const Color(0xFF047857));
      expect(s.success.container, const Color(0xFFD1FAE5));
      expect(s.success.onContainer, const Color(0xFF047857));
      expect(s.warning.color, const Color(0xFFB45309));
      expect(s.warning.container, const Color(0xFFFEF3C7));
      expect(s.warning.onContainer, const Color(0xFFB45309));
      expect(s.error.color, const Color(0xFFB91C1C));
      expect(s.error.container, const Color(0xFFFEE2E2));
      expect(s.error.onContainer, const Color(0xFFB91C1C));
      expect(s.info.color, const Color(0xFF0369A1));
      expect(s.info.container, const Color(0xFFE0F2FE));
      expect(s.info.onContainer, const Color(0xFF0369A1));
      expect(s.onError, const Color(0xFFFFFFFF));
      expect(s.errorContainer, const Color(0xFFFEE2E2));
      expect(s.onErrorContainer, const Color(0xFFB91C1C));
      expect(s.charts.grid, const Color(0xFFD9E4F5));
      expect(s.charts.axis, const Color(0xFF6E8CB5));
      expect(s.charts.label, const Color(0xFF33475F));
      expect(s.charts.crosshair, const Color(0xFF5B718C));
      expect(s.charts.track, const Color(0xFFD9E4F5));
      expect(s.charts.tooltipBackground, const Color(0xFFFFFFFF));
      expect(s.charts.tooltipText, const Color(0xFF12263F));
      expect(s.charts.tooltipBorder, const Color(0xFFD9E4F5));
      expect(s.charts.positive, s.success.color);
      expect(s.charts.negative, s.error.color);
    });

    test('dark token values are the owner palette', () {
      final s = LocketColorScheme.dark;
      expect(s.surface, const Color(0xFF0D1B2E));
      expect(s.cardSurface, const Color(0xFF152A44));
      expect(s.surfaceContainerLow, const Color(0xFF10233B));
      expect(s.surfaceContainer, const Color(0xFF1B3556));
      expect(s.surfaceContainerHigh, const Color(0xFF24405F));
      expect(s.surfaceContainerHighest, const Color(0xFF2E4A6B));
      expect(s.surfaceRaised, const Color(0xFF1B3556));
      expect(s.onSurface, const Color(0xFFEAF2FC));
      expect(s.onSurfaceVariant, const Color(0xFFC3D4E8));
      expect(s.textMuted, const Color(0xFF93A9C4));
      expect(s.textDisabled, const Color(0xFF64748B));
      expect(s.borderSubtle, const Color(0xFF24405F));
      expect(s.outline, const Color(0xFF5B7FA6));
      expect(s.outlineVariant, const Color(0xFF24405F));
      expect(s.inverseSurface, const Color(0xFFEAF2FC));
      expect(s.onInverseSurface, const Color(0xFF0D1B2E));
      expect(s.primary, const Color(0xFF3B82F6));
      expect(s.primaryHover, const Color(0xFF60A5FA));
      expect(s.primaryActive, const Color(0xFF93C5FD));
      expect(s.onPrimary, const Color(0xFF0D1B2E));
      expect(s.primaryContainer, const Color(0xFF172A52));
      expect(s.onPrimaryContainer, const Color(0xFF60A5FA));
      expect(s.primaryText, const Color(0xFF38BDF8));
      expect(s.accentHover, const Color(0xFF7DD3FC));
      expect(s.accentBorder, const Color(0xFF1E3A5F));
      expect(s.onAccent, const Color(0xFF0D1B2E));
      expect(s.link, const Color(0xFF38BDF8));
      expect(s.focusRing, const Color(0xFF38BDF8));
      expect(s.selection, const Color(0x4D38BDF8));
      expect(s.stateHover, const Color(0x0FF3F3F0));
      expect(s.statePressed, const Color(0x1AF3F3F0));
      expect(s.overlay, const Color(0xA6000000));
      expect(s.shadowTint, const Color(0xFF000000));
      expect(s.heroFill, const Color(0xFF0D1B2E));
      expect(s.onHero, const Color(0xFFFFFFFF));
      expect(s.secondary, const Color(0xFF93A9C4));
      expect(s.onSecondary, const Color(0xFF0D1B2E));
      expect(s.secondaryContainer, const Color(0xFF1B3556));
      expect(s.onSecondaryContainer, const Color(0xFFEAF2FC));
      expect(s.success.color, const Color(0xFF34D399));
      expect(s.success.container, const Color(0xFF064E3B));
      expect(s.success.onContainer, const Color(0xFF34D399));
      expect(s.warning.color, const Color(0xFFFBBF24));
      expect(s.warning.container, const Color(0xFF451A03));
      expect(s.warning.onContainer, const Color(0xFFFBBF24));
      expect(s.error.color, const Color(0xFFF87171));
      expect(s.error.container, const Color(0xFF450A0A));
      expect(s.error.onContainer, const Color(0xFFF87171));
      expect(s.info.color, const Color(0xFF7DD3FC));
      expect(s.info.container, const Color(0xFF0C2E44));
      expect(s.info.onContainer, const Color(0xFF7DD3FC));
      expect(s.onError, const Color(0xFF111111));
      expect(s.errorContainer, const Color(0xFF450A0A));
      expect(s.onErrorContainer, const Color(0xFFF87171));
      expect(s.charts.grid, const Color(0xFF24405F));
      expect(s.charts.axis, const Color(0xFF5B7FA6));
      expect(s.charts.label, const Color(0xFF93A9C4));
      expect(s.charts.crosshair, const Color(0xFF93A9C4));
      expect(s.charts.track, const Color(0xFF24405F));
      expect(s.charts.tooltipBackground, const Color(0xFF1B3556));
      expect(s.charts.tooltipText, const Color(0xFFEAF2FC));
      expect(s.charts.tooltipBorder, const Color(0xFF24405F));
      expect(s.charts.positive, s.success.color);
      expect(s.charts.negative, s.error.color);
    });

    test('body text clears 4.5:1 on bg, surface, surface-2 and container',
        () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        for (final background in [
          scheme.surface,
          scheme.cardSurface,
          scheme.surfaceContainer,
          scheme.primaryContainer,
        ]) {
          expect(contrast(scheme.onSurface, background),
              greaterThanOrEqualTo(4.5));
        }
      }
    });

    test('secondary text clears 4.5:1 on bg, surface, surface-2 and '
        'container', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        for (final background in [
          scheme.surface,
          scheme.cardSurface,
          scheme.surfaceContainer,
          scheme.primaryContainer,
        ]) {
          expect(contrast(scheme.onSurfaceVariant, background),
              greaterThanOrEqualTo(4.5));
        }
      }
    });

    test('muted text clears 4.5:1 on bg and surface in both themes', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        expect(contrast(scheme.textMuted, scheme.surface),
            greaterThanOrEqualTo(4.5));
        expect(contrast(scheme.textMuted, scheme.surfaceContainerLow),
            greaterThanOrEqualTo(4.5));
      }
      // Light muted on surface-2 is a D-159 floor (4.42:1), pinned
      // in the floors group below, not here.
      expect(
        contrast(
          LocketColorScheme.dark.textMuted,
          LocketColorScheme.dark.surfaceContainer,
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('accent text clears 4.5:1 on bg, surface and surface-2', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        for (final background in [
          scheme.surface,
          scheme.cardSurface,
          scheme.surfaceContainer,
        ]) {
          expect(contrast(scheme.primaryText, background),
              greaterThanOrEqualTo(4.5));
        }
      }
    });

    test('button text clears 4.5:1 on primary, hover and active fills',
        () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        for (final fill in [
          scheme.primary,
          scheme.primaryHover,
          scheme.primaryActive,
        ]) {
          expect(contrast(scheme.onPrimary, fill),
              greaterThanOrEqualTo(4.5));
        }
      }
    });

    test('on-accent mark clears 4.5:1 on the accent fill (switch, '
        'checkbox, radio)', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        expect(contrast(scheme.onAccent, scheme.primaryText),
            greaterThanOrEqualTo(4.5));
        expect(contrast(scheme.onAccent, scheme.accentHover),
            greaterThanOrEqualTo(4.5));
      }
    });

    test('link clears 4.5:1 on surface; focus ring clears 3:1', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        expect(contrast(scheme.link, scheme.surface),
            greaterThanOrEqualTo(4.5));
        expect(contrast(scheme.focusRing, scheme.surface),
            greaterThanOrEqualTo(3.0));
      }
    });

    test('hero white on deep navy clears 4.5:1 in both themes', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        expect(contrast(scheme.onHero, scheme.heroFill),
            closeTo(17.31, 0.05));
        expect(contrast(scheme.onHero, scheme.heroFill),
            greaterThanOrEqualTo(4.5));
      }
    });

    test('semantic text clears 4.5:1 on surface and on its container',
        () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        for (final semantic in [
          scheme.success,
          scheme.warning,
          scheme.error,
          scheme.info,
        ]) {
          expect(contrast(semantic.color, scheme.surface),
              greaterThanOrEqualTo(4.5));
          expect(contrast(semantic.onContainer, semantic.container),
              greaterThanOrEqualTo(4.5));
        }
      }
    });

    test('control border clears 3:1 on surface and page', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        expect(contrast(scheme.outline, scheme.surface),
            greaterThanOrEqualTo(3.0));
        expect(contrast(scheme.outline, scheme.surfaceContainerLowest),
            greaterThanOrEqualTo(3.0));
      }
    });

    test('secondary pairs clear 4.5:1 in both themes', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        expect(contrast(scheme.onSecondary, scheme.secondary),
            greaterThanOrEqualTo(4.5));
        expect(
            contrast(scheme.onSecondaryContainer, scheme.secondaryContainer),
            greaterThanOrEqualTo(4.5));
      }
    });

    test('chart label clears 4.5:1 and chart axis clears 3:1', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        expect(contrast(scheme.charts.label, scheme.cardSurface),
            greaterThanOrEqualTo(4.5));
        expect(contrast(scheme.charts.axis, scheme.cardSurface),
            greaterThanOrEqualTo(3.0));
        expect(contrast(scheme.charts.axis, scheme.surface),
            greaterThanOrEqualTo(3.0));
      }
    });

    test('chart tooltip text clears 4.5:1 on its background', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        expect(
            contrast(scheme.charts.tooltipText, scheme.charts.tooltipBackground),
            greaterThanOrEqualTo(4.5));
      }
    });

    test('pinned ratios — verified passing, pinned so a later tweak '
        'cannot regress them', () {
      final light = LocketColorScheme.light;
      final dark = LocketColorScheme.dark;
      expect(contrast(light.onSurface, light.surface), closeTo(14.34, 0.05));
      expect(contrast(light.onSurface, light.cardSurface),
          closeTo(15.28, 0.05));
      expect(contrast(light.onSurface, light.surfaceContainer),
          closeTo(13.47, 0.05));
      expect(contrast(dark.onSurface, dark.surface), closeTo(15.33, 0.05));
      expect(contrast(dark.onSurface, dark.cardSurface),
          closeTo(12.86, 0.05));
      expect(contrast(dark.onSurface, dark.surfaceContainer),
          closeTo(11.01, 0.05));
      expect(contrast(dark.textMuted, dark.surface), closeTo(7.18, 0.05));
      expect(contrast(dark.textMuted, dark.cardSurface),
          closeTo(6.02, 0.05));
      expect(contrast(dark.textMuted, dark.surfaceContainer),
          closeTo(5.15, 0.05));
      expect(contrast(dark.success.color, dark.surface),
          closeTo(9.00, 0.05));
      expect(contrast(dark.warning.color, dark.surface),
          closeTo(10.37, 0.05));
      expect(contrast(dark.error.color, dark.surface), closeTo(6.26, 0.05));
      expect(contrast(light.onPrimary, light.primary), closeTo(5.17, 0.05));
      expect(contrast(dark.onPrimary, dark.primary), closeTo(4.71, 0.05));
      expect(contrast(dark.onAccent, dark.primaryText),
          closeTo(8.08, 0.05));
    });
  });

  group('Ocean Blue floors (D-159) — below the bar, disclosed, not '
      'silently darkened', () {
    test('light muted on surface-2 is 4.42:1', () {
      // The owner's muted `#5B718C` on the owner's surface-2
      // `#EAF1FE`. Muted text on surface-2 is rare (secondary text
      // on chips/inputs); darkening the owner's muted was not done.
      expect(
        contrast(
          LocketColorScheme.light.textMuted,
          LocketColorScheme.light.surfaceContainer,
        ),
        closeTo(4.42, 0.05),
      );
    });

    test('muted on the High step is below 4.5:1 in both themes', () {
      // No muted text sits on the High (chart-grid) step in the
      // app — the only textMuted use sits on the page surface, and
      // chip labels use onSurfaceVariant (7.69 / 7.04 on High).
      // Lightening High to pass would collapse the step into
      // surface-2 (1.02:1 apart), breaking the five-step rule.
      expect(
        contrast(
          LocketColorScheme.light.textMuted,
          LocketColorScheme.light.surfaceContainerHigh,
        ),
        closeTo(4.06, 0.05),
      );
      expect(
        contrast(
          LocketColorScheme.dark.textMuted,
          LocketColorScheme.dark.surfaceContainerHigh,
        ),
        closeTo(4.41, 0.05),
      );
    });

    test('light accent text on the High step is 4.18:1', () {
      // No accent text sits on the High step; the tab indicator and
      // progress are graphics (3:1 bar — 4.18 clears it).
      expect(
        contrast(
          LocketColorScheme.light.primaryText,
          LocketColorScheme.light.surfaceContainerHigh,
        ),
        closeTo(4.18, 0.05),
      );
    });

    test('light warning on its container is 4.51:1 — a marginal pass',
        () {
      final s = LocketColorScheme.light;
      expect(contrast(s.warning.onContainer, s.warning.container),
          greaterThanOrEqualTo(4.5));
      expect(contrast(s.warning.onContainer, s.warning.container),
          closeTo(4.51, 0.05));
    });

    test('dark control border on the card surface is 3.48:1', () {
      // The dark border-strong `#5B7FA6` clears the 3:1 graphics
      // bar on the card (3.48) and the page (4.15), but not the
      // 4.5:1 text bar — it is a control border, never text.
      final s = LocketColorScheme.dark;
      expect(contrast(s.outline, s.cardSurface), closeTo(3.48, 0.05));
      expect(contrast(s.outline, s.cardSurface),
          greaterThanOrEqualTo(3.0));
      expect(contrast(s.outline, s.surface), closeTo(4.15, 0.05));
    });

    test('dark control border on the nav-bar fill is 2.98:1', () {
      // No control border sits on surfaceContainer (the nav-bar
      // fill): inputs sit on Lowest (3.48), buttons on the page
      // (4.15). Recorded so the value is pinned, not hidden.
      expect(
        contrast(
          LocketColorScheme.dark.outline,
          LocketColorScheme.dark.surfaceContainer,
        ),
        closeTo(2.98, 0.05),
      );
    });

    test('accent text on the Highest step needs only the 3:1 bar', () {
      // The nav indicator icon sits on Highest; the label sits on
      // the bar background. Light 3.68 and dark 4.25 both clear 3:1.
      expect(
        contrast(
          LocketColorScheme.light.primaryText,
          LocketColorScheme.light.surfaceContainerHighest,
        ),
        closeTo(3.68, 0.05),
      );
      expect(
        contrast(
          LocketColorScheme.dark.primaryText,
          LocketColorScheme.dark.surfaceContainerHighest,
        ),
        closeTo(4.25, 0.05),
      );
    });
  });

  group('raw palette values are never text (D-159)', () {
    test('light accent #0EA5E9 fails even the 3:1 bar as text', () {
      // On the page `#F4F8FF` 2.60:1, on the card `#FFFFFF` 2.77:1.
      expect(
        contrast(const Color(0xFF0EA5E9),
            LocketColorScheme.light.surface),
        closeTo(2.60, 0.05),
      );
      expect(
        contrast(const Color(0xFF0EA5E9),
            LocketColorScheme.light.cardSurface),
        closeTo(2.77, 0.05),
      );
      expect(LocketColorScheme.light.primaryText,
          isNot(const Color(0xFF0EA5E9)));
      expect(LocketColorScheme.light.link,
          isNot(const Color(0xFF0EA5E9)));
      expect(
        contrast(const Color(0xFFFFFFFF), const Color(0xFF0EA5E9)),
        lessThan(4.5),
      );
    });

    test('light success #059669 and warning #D97706 fail as text', () {
      // On the page: 3.54 / 2.99. On the card: 3.77 / 3.19.
      expect(
        contrast(const Color(0xFF059669),
            LocketColorScheme.light.surface),
        closeTo(3.54, 0.05),
      );
      expect(
        contrast(const Color(0xFF059669),
            LocketColorScheme.light.cardSurface),
        closeTo(3.77, 0.05),
      );
      expect(
        contrast(const Color(0xFFD97706),
            LocketColorScheme.light.surface),
        closeTo(2.99, 0.05),
      );
      expect(
        contrast(const Color(0xFFD97706),
            LocketColorScheme.light.cardSurface),
        closeTo(3.19, 0.05),
      );
      expect(LocketColorScheme.light.success.color,
          isNot(const Color(0xFF059669)));
      expect(LocketColorScheme.light.warning.color,
          isNot(const Color(0xFFD97706)));
    });

    test('light danger #DC2626 fails on its own container', () {
      expect(
        contrast(const Color(0xFFDC2626),
            LocketColorScheme.light.error.container),
        closeTo(3.95, 0.05),
      );
      expect(LocketColorScheme.light.error.color,
          isNot(const Color(0xFFDC2626)));
    });

    test('light primary #2563EB fails on its own container', () {
      expect(
        contrast(const Color(0xFF2563EB),
            LocketColorScheme.light.primaryContainer),
        closeTo(4.24, 0.05),
      );
      expect(LocketColorScheme.light.onPrimaryContainer,
          isNot(const Color(0xFF2563EB)));
    });

    test('white fails on the dark primary and the dark accent', () {
      expect(
        contrast(const Color(0xFFFFFFFF),
            LocketColorScheme.dark.primary),
        closeTo(3.68, 0.05),
      );
      expect(
        contrast(const Color(0xFFFFFFFF),
            LocketColorScheme.dark.primaryText),
        closeTo(2.14, 0.05),
      );
      expect(LocketColorScheme.dark.onPrimary,
          isNot(const Color(0xFFFFFFFF)));
      expect(LocketColorScheme.dark.onAccent,
          isNot(const Color(0xFFFFFFFF)));
    });

    test('dark primary #3B82F6 fails as text on the card surface', () {
      expect(
        contrast(const Color(0xFF3B82F6),
            LocketColorScheme.dark.cardSurface),
        closeTo(3.95, 0.05),
      );
      expect(LocketColorScheme.dark.primaryText,
          isNot(const Color(0xFF3B82F6)));
    });
  });

  group('typography stays Vazirmatn only (R-040)', () {
    test('every type style uses the Vazirmatn family', () {
      const styles = [
        LocketTypography.displaySmall,
        LocketTypography.headlineMedium,
        LocketTypography.headlineSmall,
        LocketTypography.titleLarge,
        LocketTypography.titleMedium,
        LocketTypography.titleSmall,
        LocketTypography.bodyLarge,
        LocketTypography.bodyMedium,
        LocketTypography.bodySmall,
        LocketTypography.labelLarge,
        LocketTypography.labelMedium,
        LocketTypography.labelSmall,
        LocketTypography.pageTitle,
        LocketTypography.sectionTitle,
        LocketTypography.cardTitle,
        LocketTypography.balanceHero,
        LocketTypography.balanceLarge,
        LocketTypography.balanceMedium,
        LocketTypography.balanceSmall,
        LocketTypography.balanceCompact,
        LocketTypography.caption,
        LocketTypography.overlineLabel,
        LocketTypography.numberText,
        LocketTypography.signedAmount,
        LocketTypography.displayNumeral,
        LocketTypography.sectionLabel,
      ];
      for (final style in styles) {
        expect(style.fontFamily, LocketTypography.fontFamily);
        expect(style.fontFamily, 'Vazirmatn');
      }
    });

    test('bold weights: heavy display numerals, nothing heavier than w800',
        () {
      expect(
        LocketTypography.displaySmall.fontWeight,
        FontWeight.w800,
      );
      expect(
        LocketTypography.balanceHero.fontWeight,
        FontWeight.w800,
      );
      expect(
        LocketTypography.displayNumeral.fontWeight,
        FontWeight.w800,
      );
      expect(
        LocketTypography.pageTitle.fontWeight,
        FontWeight.w800,
      );
      const styles = [
        LocketTypography.displaySmall,
        LocketTypography.headlineMedium,
        LocketTypography.headlineSmall,
        LocketTypography.titleLarge,
        LocketTypography.titleMedium,
        LocketTypography.titleSmall,
        LocketTypography.bodyLarge,
        LocketTypography.bodyMedium,
        LocketTypography.bodySmall,
        LocketTypography.labelLarge,
        LocketTypography.labelMedium,
        LocketTypography.labelSmall,
        LocketTypography.pageTitle,
        LocketTypography.sectionTitle,
        LocketTypography.cardTitle,
        LocketTypography.balanceHero,
        LocketTypography.balanceLarge,
        LocketTypography.balanceMedium,
        LocketTypography.balanceSmall,
        LocketTypography.balanceCompact,
        LocketTypography.caption,
        LocketTypography.overlineLabel,
        LocketTypography.numberText,
        LocketTypography.signedAmount,
        LocketTypography.displayNumeral,
        LocketTypography.sectionLabel,
      ];
      for (final style in styles) {
        expect(
          const [
            FontWeight.w900,
          ].contains(style.fontWeight),
          isFalse,
          reason: 'no style heavier than w800',
        );
      }
    });

    test('display styles keep tight tracking; section labels are untracked (U-S7)',
        () {
      expect(
        LocketTypography.displaySmall.letterSpacing,
        lessThanOrEqualTo(0),
      );
      // U-S7: letter-spacing on section labels put spacing on Persian
      // text, which breaks Persian letter joins; labels carry none.
      expect(LocketTypography.sectionLabel.letterSpacing, isNull);
      expect(LocketTypography.overlineLabel.letterSpacing, isNull);
    });
  });
}
