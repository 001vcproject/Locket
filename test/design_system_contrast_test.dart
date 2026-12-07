import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/colors.dart';
import 'package:locket/core/design_system/contrast.dart';
import 'package:locket/core/design_system/typography.dart';
import 'package:material_ui/material_ui.dart';

/// Design System colour tokens (R-139, D-154, D-156): the owner's
/// design-tokens.css translated to Dart — neutral paper/night base,
/// the near-black / off-white primary action fill, blue as the
/// ONE accent, the token status colours — with every text pair
/// checked to WCAG 4.5:1 in code, in both themes. There is no
/// contrast exception anywhere: the primary button clears 4.5:1 in
/// both themes. Accent *text* uses `primaryText` (the `--accent`
/// token), which clears 4.5:1 on the page in both themes (5.77:1
/// light, 8.20:1 dark).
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

  group('token palette base (R-139, D-154)', () {
    test('light base is warm paper with ink text', () {
      expect(LocketColors.paper, const Color(0xFFF6F6F4));
      expect(LocketColors.ink, const Color(0xFF111111));
      expect(LocketColorScheme.light.surface, LocketColors.paper);
      expect(LocketColorScheme.light.onSurface, LocketColors.ink);
    });

    test('dark base is near-black with off-white text, never pure black',
        () {
      expect(LocketColors.night, const Color(0xFF0C0C0B));
      expect(LocketColors.nightInk, const Color(0xFFF3F3F0));
      expect(LocketColorScheme.dark.surface, LocketColors.night);
      expect(LocketColorScheme.dark.onSurface, LocketColors.nightInk);
      expect(LocketColorScheme.dark.surface, isNot(const Color(0xFF000000)));
    });

    test('the single accent is the accent token in both themes', () {
      expect(LocketColors.accent, const Color(0xFF2056D6));
      expect(LocketColors.accentDark, const Color(0xFF7AA7FF));
      expect(LocketColorScheme.light.primaryText, LocketColors.accent);
      expect(LocketColorScheme.dark.primaryText, LocketColors.accentDark);
    });

    test('the primary fill is the token action fill in both themes', () {
      expect(LocketColorScheme.light.primary, const Color(0xFF141414));
      expect(LocketColorScheme.dark.primary, const Color(0xFFF3F3F0));
      expect(LocketColorScheme.light.onPrimary, const Color(0xFFFFFFFF));
      expect(LocketColorScheme.dark.onPrimary, const Color(0xFF111111));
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
    test('light: white text on the near-black fill clears AA', () {
      expect(
        contrast(
          LocketColorScheme.light.onPrimary,
          LocketColorScheme.light.primary,
        ),
        closeTo(18.44, 0.2),
      );
      expect(
        contrast(
          LocketColorScheme.light.onPrimary,
          LocketColorScheme.light.primary,
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('dark: dark ink on the off-white fill clears AA', () {
      expect(
        contrast(
          LocketColorScheme.dark.onPrimary,
          LocketColorScheme.dark.primary,
        ),
        closeTo(16.99, 0.2),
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
      // The token file designed --accent to work as text on its
      // backgrounds in BOTH themes (5.77:1 light, 8.20:1 dark), so
      // one token serves fill text and links.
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
        // bar.
        expect(contrast(scheme.primaryText, scheme.surface),
            greaterThanOrEqualTo(4.5));
        for (final container in [
          scheme.surfaceContainerLowest,
          scheme.surfaceContainerLow,
          scheme.surfaceContainer,
          scheme.surfaceContainerHigh,
        ]) {
          expect(contrast(scheme.primaryText, container),
              greaterThanOrEqualTo(4.5));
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
        // --text-muted is the placeholder/caption token; the token
        // file pins it AA on the page and the variant fill.
        expect(contrast(scheme.textMuted, scheme.surface),
            greaterThanOrEqualTo(4.5));
        expect(contrast(scheme.textMuted, scheme.cardSurface),
            greaterThanOrEqualTo(4.5));
        expect(contrast(scheme.textMuted, scheme.surfaceContainerHigh),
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

    test('light tones darken step by step, dark tones lighten', () {
      // Light: card surface -> page -> variant -> grid -> border.
      // Dark: card surface -> raised -> variant -> grid -> border.
      // Either way the ramp is monotonic, so each step reads.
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
        expect(luminance(dark[i]), lessThan(luminance(dark[i + 1])));
      }
    });

    test('the tones are token values, not invented hex', () {
      expect(LocketColorScheme.light.surfaceContainerLowest,
          const Color(0xFFFFFFFF));
      expect(LocketColorScheme.light.surfaceContainerLow,
          const Color(0xFFF6F6F4));
      expect(LocketColorScheme.light.surfaceContainer,
          const Color(0xFFF1F1EF));
      expect(LocketColorScheme.light.surfaceContainerHigh,
          const Color(0xFFECECE8));
      expect(LocketColorScheme.light.surfaceContainerHighest,
          const Color(0xFFE9E9E6));
      expect(LocketColorScheme.dark.surfaceContainerLowest,
          const Color(0xFF151514));
      expect(LocketColorScheme.dark.surfaceContainerLow,
          const Color(0xFF1B1B19));
      expect(LocketColorScheme.dark.surfaceContainer,
          const Color(0xFF1F1F1D));
      expect(LocketColorScheme.dark.surfaceContainerHigh,
          const Color(0xFF232321));
      expect(LocketColorScheme.dark.surfaceContainerHighest,
          const Color(0xFF2A2A28));
    });
  });

  group('contrast helpers in lib agree with the independent computation',
      () {
    test('contrastRatio matches for the key pairs', () {
      const pairs = [
        (Color(0xFF111111), Color(0xFFF6F6F4)),
        (Color(0xFFFFFFFF), Color(0xFF141414)),
        (Color(0xFF111111), Color(0xFFF3F3F0)),
        (Color(0xFF17794F), Color(0xFFF6F6F4)),
        (Color(0xFFB93A31), Color(0xFFF6F6F4)),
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
      // (8.20:1) — one token serves as fill and text in dark.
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

  group('typography stays Vazirmatn only (R-040)', () {
    test('every type style uses the Vazirmatn family', () {
      const styles = [
        LocketTypography.displayLarge,
        LocketTypography.displayMedium,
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
        LocketTypography.displayLarge.fontWeight,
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
        LocketTypography.displayLarge,
        LocketTypography.displayMedium,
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
        LocketTypography.displayLarge.letterSpacing,
        lessThanOrEqualTo(0),
      );
      // U-S7: letter-spacing on section labels put spacing on Persian
      // text, which breaks Persian letter joins; labels carry none.
      expect(LocketTypography.sectionLabel.letterSpacing, isNull);
      expect(LocketTypography.overlineLabel.letterSpacing, isNull);
    });
  });
}
