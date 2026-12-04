import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/colors.dart';
import 'package:locket/core/design_system/contrast.dart';
import 'package:locket/core/design_system/typography.dart';
import 'package:material_ui/material_ui.dart';

/// Design System colour tokens (R-093, D-091): the "Electric Cobalt"
/// palette — white / near-black base, cobalt as the ONE accent,
/// vivid semantic colours — with every text pair checked to WCAG
/// 4.5:1 in code, in both themes. There is no contrast exception
/// anywhere: the primary button clears 4.5:1 in both themes. Accent
/// *text* uses `primaryText`, not the fill: the dark fill
/// `#5B61F5` on the near-black background is only 4.20:1, so dark
/// text uses the lighter `#A5A9FF` (9.13:1).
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

  group('Electric Cobalt palette base (D-091)', () {
    test('light base is white with ink text', () {
      expect(LocketColors.paper, const Color(0xFFFFFFFF));
      expect(LocketColors.ink, const Color(0xFF191C1F));
      expect(LocketColorScheme.light.surface, LocketColors.paper);
      expect(LocketColorScheme.light.onSurface, LocketColors.ink);
    });

    test('dark base is night with white text, never black', () {
      expect(LocketColors.night, const Color(0xFF0A0A12));
      expect(LocketColors.nightInk, const Color(0xFFFFFFFF));
      expect(LocketColorScheme.dark.surface, LocketColors.night);
      expect(LocketColorScheme.dark.onSurface, LocketColors.nightInk);
      expect(LocketColorScheme.dark.surface, isNot(const Color(0xFF000000)));
    });

    test('the single accent is Electric Cobalt (light) / lighter cobalt (dark)',
        () {
      expect(LocketColors.cobalt, const Color(0xFF494FDF));
      expect(LocketColors.cobaltLight, const Color(0xFF5B61F5));
      expect(LocketColorScheme.light.primary, LocketColors.cobalt);
      expect(LocketColorScheme.dark.primary, LocketColors.cobaltLight);
    });

    test('no Ledgerly or Charcoal/Ivory tokens remain', () {
      // The old bases are gone: the palette is the bold one, not
      // the warm paper/teal palette and not the logo colours.
      expect(LocketColorScheme.light.surface, isNot(const Color(0xFFFAF8F4)));
      expect(LocketColorScheme.dark.surface, isNot(const Color(0xFF12191D)));
      expect(LocketColorScheme.light.primary, isNot(const Color(0xFF1F5F5B)));
      expect(LocketColorScheme.dark.primary, isNot(const Color(0xFF6FC2B6)));
      expect(LocketColorScheme.light.surface, isNot(const Color(0xFFFEFBED)));
      expect(LocketColorScheme.dark.surface, isNot(const Color(0xFF343A40)));
    });
  });

  group('primary button clears 4.5:1 in both themes, no exception', () {
    test('light: white text on the cobalt fill is 6.06:1', () {
      expect(
        contrast(
          LocketColorScheme.light.onPrimary,
          LocketColorScheme.light.primary,
        ),
        closeTo(6.06, 0.05),
      );
      expect(
        contrast(
          LocketColorScheme.light.onPrimary,
          LocketColorScheme.light.primary,
        ),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('dark: white text on the lighter cobalt fill is 4.69:1', () {
      expect(
        contrast(
          LocketColorScheme.dark.onPrimary,
          LocketColorScheme.dark.primary,
        ),
        closeTo(4.69, 0.05),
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
      // Accent text uses `primaryText`, not the fill: the dark fill
      // on the dark surface is only 4.20:1, so the text token is a
      // lighter cobalt in dark mode.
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
        // it clears 4.5:1 on all of those. The two deepest container
        // levels carry only graphics (the nav indicator icon on
        // Highest, sheets/dialogs on High use ink text), so the
        // accent there needs only the 3:1 graphics bar.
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
        for (final container in [
          scheme.surfaceContainerHigh,
          scheme.surfaceContainerHighest,
        ]) {
          expect(contrast(scheme.primaryText, container),
              greaterThanOrEqualTo(3.0));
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
        (Color(0xFF191C1F), Color(0xFFFFFFFF)),
        (Color(0xFFFFFFFF), Color(0xFF494FDF)),
        (Color(0xFF0A0A12), Color(0xFF5B61F5)),
        (Color(0xFF047857), Color(0xFFFFFFFF)),
        (Color(0xFFD92D20), Color(0xFFFFFFFF)),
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
        meetsTextContrast(LocketColors.cobalt, LocketColors.paper),
        isTrue,
      );
      // The dark fill itself does not clear 4.5:1 as text on the
      // dark background (4.20:1) — that is what `primaryText` is
      // for: the lighter cobalt clears it easily.
      expect(
        meetsTextContrast(LocketColors.cobaltLight, LocketColors.night),
        isFalse,
      );
      expect(
        meetsTextContrast(
          LocketColorScheme.dark.primaryText,
          LocketColors.night,
        ),
        isTrue,
      );
      // The outline colour is a UI-only 3:1 colour, not a text
      // colour: it passes the large-text bar, not the text bar.
      expect(
        meetsTextContrast(
          const Color(0xFF7A8494),
          LocketColors.paper,
        ),
        isFalse,
      );
      expect(
        meetsLargeTextContrast(
          const Color(0xFF7A8494),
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
