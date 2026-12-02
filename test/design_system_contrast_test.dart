import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/colors.dart';
import 'package:locket/core/design_system/contrast.dart';
import 'package:locket/core/design_system/typography.dart';
import 'package:material_ui/material_ui.dart';

/// Design System colour tokens (R-072, D-047): Electric Cobalt
/// #536DFE primary, Charcoal/Ivory brand base, one accent per module,
/// independent semantic colours — with every text pair checked to
/// WCAG 4.5:1 in code, in both themes.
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

  group('brand base and primary (R-072, D-047)', () {
    test('charcoal and ivory are the brand base', () {
      expect(LocketColors.charcoal, const Color(0xFF343A40));
      expect(LocketColors.ivory, const Color(0xFFFEFBED));
      expect(LocketColorScheme.light.surface, LocketColors.ivory);
      expect(LocketColorScheme.light.onSurface, LocketColors.charcoal);
      expect(LocketColorScheme.dark.surface, LocketColors.charcoal);
      expect(LocketColorScheme.dark.onSurface, LocketColors.ivory);
    });

    test('primary interactive colour is Electric Cobalt #536DFE', () {
      expect(LocketColors.cobalt, const Color(0xFF536DFE));
    });
  });

  group('owner Light/Dark reference (design-ref-light-dark-cobalt.jpg)',
      () {
    test('the SAME cobalt is the primary in both themes', () {
      expect(LocketColorScheme.light.primary, LocketColors.cobalt);
      expect(LocketColorScheme.dark.primary, LocketColors.cobalt);
      expect(LocketColorScheme.light.primary,
          LocketColorScheme.dark.primary);
      expect(LocketColorScheme.light.onPrimary,
          const Color(0xFFFFFFFF));
      expect(LocketColorScheme.dark.onPrimary,
          const Color(0xFFFFFFFF));
    });

    test('Ivory is the light surface, Charcoal is the dark surface', () {
      expect(LocketColorScheme.light.surface, LocketColors.ivory);
      expect(LocketColorScheme.light.onSurface, LocketColors.charcoal);
      expect(LocketColorScheme.dark.surface, LocketColors.charcoal);
      expect(LocketColorScheme.dark.onSurface, LocketColors.ivory);
    });

    test('the "Active" pill is a cobalt tint in both themes', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        // A blue tint, not a green and not the plain surface: blue
        // is the strongest channel and the tint differs from the
        // surface it sits on.
        final tint = scheme.primaryContainer;
        final blue = (tint.b * 255.0).round();
        final red = (tint.r * 255.0).round();
        expect(blue, greaterThan(red));
        expect(tint, isNot(scheme.surface));
        // The pill text is the cobalt step, and it clears 4.5:1 on
        // its tint in both themes.
        expect(
          contrast(scheme.onPrimaryContainer, scheme.primaryContainer),
          greaterThanOrEqualTo(4.5),
        );
      }
      // The two tints are visibly different: pale blue in light,
      // dark blue in dark.
      expect(
        luminance(LocketColorScheme.light.primaryContainer),
        greaterThan(
          luminance(LocketColorScheme.dark.primaryContainer),
        ),
      );
    });

    test(
      'white on the cobalt button is the owner-chosen 4.21:1, '
      'documented, not hidden',
      () {
        // The reference shows white text on the raw cobalt button.
        // That is 4.21:1: below the 4.5:1 text bar, above the 3:1
        // large-text bar. The owner pointed at this exact
        // combination, so the button keeps raw cobalt and this test
        // pins the number instead of pretending it clears 4.5:1.
        // Every other text pair in the system clears 4.5:1.
        expect(
          contrast(const Color(0xFFFFFFFF), LocketColors.cobalt),
          closeTo(4.21, 0.05),
        );
        expect(
          contrast(const Color(0xFFFFFFFF), LocketColors.cobalt),
          greaterThanOrEqualTo(3.0),
        );
      },
    );

    test('cobalt steps clear 4.5:1 where they are used', () {
      // The steps are the text colours: on the pill tints and on
      // the theme surfaces.
      expect(
        contrast(
          LocketColorScheme.light.onPrimaryContainer,
          LocketColorScheme.light.primaryContainer,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(
          LocketColorScheme.dark.onPrimaryContainer,
          LocketColorScheme.dark.primaryContainer,
        ),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(LocketColors.cobaltStrong, LocketColors.ivory),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(LocketColors.cobaltLight, LocketColors.charcoal),
        greaterThanOrEqualTo(4.5),
      );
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
      test('$name: button text on primary is the reference 4.21:1', () {
        // White on raw cobalt is the owner's chosen button
        // combination (see the reference group above): 4.21:1, not
        // 4.5:1. Pinned here so a future change cannot silently
        // re-tint the button or hide the number.
        expect(contrast(scheme.onPrimary, scheme.primary),
            closeTo(4.21, 0.05));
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

  group('module accents (D-047)', () {
    test('every module has an accent in both themes', () {
      for (final module in LocketModule.values) {
        expect(
          LocketColorScheme.light.module(module).accent,
          isNot(LocketColorScheme.dark.module(module).accent),
        );
        expect(LocketColorScheme.light.module(module).container,
            isNot(LocketColorScheme.dark.module(module).container));
      }
    });

    test('no two modules share an accent in the same theme', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        final accents = LocketModule.values
            .map((m) => scheme.module(m).accent)
            .toList();
        expect(accents.toSet().length, accents.length);
      }
    });

    test('module accent as text on surface is at least 4.5:1', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        for (final module in LocketModule.values) {
          expect(
            contrast(scheme.module(module).accent, scheme.surface),
            greaterThanOrEqualTo(4.5),
            reason:
                '$module accent on ${scheme.brightness} surface',
          );
        }
      }
    });

    test('module accent as text on its container is at least 4.5:1', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        for (final module in LocketModule.values) {
          final colors = scheme.module(module);
          expect(
            contrast(colors.onContainer, colors.container),
            greaterThanOrEqualTo(4.5),
            reason:
                '$module onContainer on ${scheme.brightness} container',
          );
        }
      }
    });

    test('module accents are distinct from the semantic colours', () {
      for (final scheme in [
        LocketColorScheme.light,
        LocketColorScheme.dark,
      ]) {
        final semantic = {
          scheme.success.color,
          scheme.warning.color,
          scheme.error.color,
        };
        for (final module in LocketModule.values) {
          expect(
            semantic.contains(scheme.module(module).accent),
            isFalse,
            reason: '$module accent must not be a semantic colour',
          );
        }
      }
    });
  });

  group('semantic colours are independent of the modules', () {
    test('success, warning and error differ from each other', () {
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
        (Color(0xFF343A40), Color(0xFFFEFBED)),
        (Color(0xFF536DFE), Color(0xFFFEFBED)),
        (Color(0xFF3D4FE0), Color(0xFFFFFFFF)),
        (Color(0xFFA5B4FC), Color(0xFF343A40)),
        (Color(0xFF15803D), Color(0xFFFEFBED)),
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
        meetsTextContrast(
            LocketColors.cobaltStrong, LocketColors.ivory),
        isTrue,
      );
      // Raw cobalt passes the large-text bar but not the text bar.
      expect(
        meetsTextContrast(LocketColors.cobalt, LocketColors.ivory),
        isFalse,
      );
      expect(
        meetsLargeTextContrast(LocketColors.cobalt, LocketColors.ivory),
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
      ];
      for (final style in styles) {
        expect(style.fontFamily, LocketTypography.fontFamily);
        expect(style.fontFamily, 'Vazirmatn');
      }
    });

    test('display styles keep tight Swiss Modern tracking', () {
      expect(
        LocketTypography.displayLarge.letterSpacing,
        lessThanOrEqualTo(0),
      );
      expect(
        LocketTypography.pageTitle.fontWeight,
        FontWeight.w800,
      );
    });
  });
}
