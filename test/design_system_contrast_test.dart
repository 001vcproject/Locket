import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/colors.dart';
import 'package:locket/core/design_system/contrast.dart';
import 'package:locket/core/design_system/typography.dart';
import 'package:material_ui/material_ui.dart';

/// Design System colour tokens (R-075, D-052): the researched
/// "Ledgerly" personal-budgeting palette — warm Paper / Ink base,
/// Deep Teal as the ONE accent, muted semantic colours — with every
/// text pair checked to WCAG 4.5:1 in code, in both themes. There is
/// no contrast exception anywhere: the primary button clears 4.5:1
/// in both themes.
///
/// The luminance/contrast helpers below are computed independently
/// from the library's own [contrastRatio], so the test checks the
/// token values, not the library against itself; a second group then
/// checks the library helper agrees with the independent computation.
void main() {
  double luminance(Color color) {
    double linear(int channel) {
      final c = channel / 255.0;
      return c <= 0.04045
          ? c / 12.92
          : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
    }

    return 0.2126 * linear((color.r * 255.0).round().clamp(0, 255)) +
        0.7152 * linear((color.g * 255.0).round().clamp(0, 255)) +
        0.0722 * linear((color.b * 255.0).round().clamp(0, 255));
  }

  double contrast(Color a, Color b) {
    final la = luminance(a);
    final lb = luminance(b);
    return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
  }

  group('Ledgerly palette base (D-052)', () {
    test('light base is warm Paper with Ink text', () {
      expect(LocketColors.paper, const Color(0xFFFAF8F4));
      expect(LocketColors.ink, const Color(0xFF1E2A32));
      expect(LocketColorScheme.light.surface, LocketColors.paper);
      expect(LocketColorScheme.light.onSurface, LocketColors.ink);
    });

    test('dark base is Dark Paper with Dark Ink text, never black', () {
      expect(LocketColors.darkPaper, const Color(0xFF12191D));
      expect(LocketColors.darkInk, const Color(0xFFEDEFEA));
      expect(LocketColorScheme.dark.surface, LocketColors.darkPaper);
      expect(LocketColorScheme.dark.onSurface, LocketColors.darkInk);
      expect(LocketColorScheme.dark.surface, isNot(const Color(0xFF000000)));
    });

    test('the single accent is Deep Teal (light) / light teal (dark)', () {
      expect(LocketColors.teal, const Color(0xFF1F5F5B));
      expect(LocketColors.tealLight, const Color(0xFF6FC2B6));
      expect(LocketColorScheme.light.primary, LocketColors.teal);
      expect(LocketColorScheme.dark.primary, LocketColors.tealLight);
    });

    test('no Charcoal/Ivory or Cobalt tokens remain', () {
      // The old bases are gone: the palette is the researched one,
      // not the logo colours and not the rejected cobalt.
      expect(LocketColorScheme.light.surface, isNot(const Color(0xFFFEFBED)));
      expect(LocketColorScheme.dark.surface, isNot(const Color(0xFF343A40)));
      expect(LocketColorScheme.light.primary, isNot(const Color(0xFF536DFE)));
      expect(LocketColorScheme.dark.primary, isNot(const Color(0xFF536DFE)));
    });
  });

  group('primary button clears 4.5:1 in both themes, no exception', () {
    test('light: white text on the deep teal fill is 7.38:1', () {
      expect(
        contrast(
          LocketColorScheme.light.onPrimary,
          LocketColorScheme.light.primary,
        ),
        closeTo(7.38, 0.05),
      );
      expect(
        contrast(
          LocketColorScheme.light.onPrimary,
          LocketColorScheme.light.primary,
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('dark: dark-paper text on the light teal fill is 8.51:1', () {
      expect(
        contrast(
          LocketColorScheme.dark.onPrimary,
          LocketColorScheme.dark.primary,
        ),
        closeTo(8.51, 0.05),
      );
      expect(
        contrast(
          LocketColorScheme.dark.onPrimary,
          LocketColorScheme.dark.primary,
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('teal text on the theme surface clears 4.5:1 in both themes', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        expect(
          contrast(scheme.primary, scheme.surface),
          greaterThanOrEqualTo(4.5),
        );
      }
    });

    test('teal text on its soft container clears 4.5:1 in both themes',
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
    }
  });

  group('one accent only: semantics are independent of the accent', () {
    test('success, warning and error differ from each other and '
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
          }.length,
          3,
        );
        for (final semantic in [
          scheme.success,
          scheme.warning,
          scheme.error,
        ]) {
          expect(semantic.color, isNot(scheme.primary));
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
        ]) {
          expect(contrast(semantic.onContainer, semantic.container),
              greaterThanOrEqualTo(4.5));
        }
      }
    });
  });

  group('contrast helpers in lib agree with the independent computation',
      () {
    test('contrastRatio matches for the key pairs', () {
      const pairs = [
        (Color(0xFF1E2A32), Color(0xFFFAF8F4)),
        (Color(0xFFFFFFFF), Color(0xFF1F5F5B)),
        (Color(0xFF12191D), Color(0xFF6FC2B6)),
        (Color(0xFF2E7550), Color(0xFFFAF8F4)),
        (Color(0xFFA84530), Color(0xFFFAF8F4)),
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
        meetsTextContrast(LocketColors.teal, LocketColors.paper),
        isTrue,
      );
      expect(
        meetsTextContrast(LocketColors.tealLight, LocketColors.darkPaper),
        isTrue,
      );
      // The Ledgerly border colour is a UI-only 3:1 colour, not a
      // text colour: it passes the large-text bar, not the text bar.
      expect(
        meetsTextContrast(
          const Color(0xFF7D8A84),
          LocketColors.paper,
        ),
        isFalse,
      );
      expect(
        meetsLargeTextContrast(
          const Color(0xFF7D8A84),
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

    test('editorial weights: light display, nothing heavier than w600',
        () {
      expect(
        LocketTypography.displayLarge.fontWeight,
        FontWeight.w300,
      );
      expect(
        LocketTypography.balanceHero.fontWeight,
        FontWeight.w300,
      );
      expect(
        LocketTypography.displayNumeral.fontWeight,
        FontWeight.w300,
      );
      expect(
        LocketTypography.pageTitle.fontWeight,
        FontWeight.w600,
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
            FontWeight.w700,
            FontWeight.w800,
            FontWeight.w900,
          ].contains(style.fontWeight),
          isFalse,
          reason: 'no style heavier than w600',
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
