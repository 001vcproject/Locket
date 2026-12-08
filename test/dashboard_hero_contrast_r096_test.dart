import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/colors.dart';
import 'package:locket/core/design_system/contrast.dart';
import 'package:locket/features/dashboard/dashboard_charts.dart';
import 'package:material_ui/material_ui.dart';

/// R-096 (U-M02) checks, re-pinned to the Ocean Blue palette (R-142
/// Phase B, D-159): the Dashboard hero text pairs and the donut slice
/// colours, pinned against the WCAG formula in both themes.
///
/// The luminance/contrast helpers below are computed independently
/// from the library's own [contrastRatio], so the test checks the
/// token values, not the library against itself; the library helper
/// is then checked to agree with the independent computation.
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

  const schemes = [LocketColorScheme.light, LocketColorScheme.dark];

  group('hero count pills and scope line (U-M02)', () {
    test('the on-hero ink on the pill fill clears 4.5:1 in both themes',
        () {
      for (final scheme in schemes) {
        // The pill paints its token fill over the deep neutral hero,
        // so the pair is the on-hero ink on the alpha-blended
        // composite (translucent white over the near-black light
        // fill and over the deep dark fill).
        final fill = Color.alphaBlend(scheme.heroChipFill, scheme.heroFill);
        expect(
          contrast(scheme.onHero, fill),
          greaterThanOrEqualTo(4.5),
          reason: '${scheme.brightness} pill',
        );
        expect(meetsTextContrast(scheme.onHero, fill), isTrue);
      }
    });

    test('the on-hero ink on the deep hero fill clears 4.5:1 in both themes',
        () {
      for (final scheme in schemes) {
        expect(
          contrast(scheme.onHero, scheme.heroFill),
          greaterThanOrEqualTo(4.5),
          reason: '${scheme.brightness} scope line',
        );
        expect(meetsTextContrast(scheme.onHero, scheme.heroFill), isTrue);
      }
    });

    test('the hero is deep navy, never the bright accent flood (D-159)',
        () {
      // Both themes flood the deep navy `#0D1B2E` (D-159, plan Q6):
      // the D-156 deep-hero character, now blue. Neither theme
      // floods the primary or the accent.
      expect(LocketColorScheme.light.heroFill, const Color(0xFF0D1B2E));
      expect(LocketColorScheme.dark.heroFill, const Color(0xFF0D1B2E));
      expect(LocketColorScheme.light.heroFill,
          LocketColorScheme.dark.heroFill);
      expect(LocketColorScheme.light.heroFill,
          isNot(LocketColorScheme.light.primary));
      expect(LocketColorScheme.dark.heroFill,
          isNot(LocketColorScheme.dark.primary));
      expect(LocketColorScheme.light.heroFill,
          isNot(LocketColors.accent));
      expect(LocketColorScheme.dark.heroFill,
          isNot(LocketColors.accentDark));
    });

    test('the pinned ratios', () {
      final lightPill = Color.alphaBlend(
        LocketColorScheme.light.heroChipFill,
        LocketColorScheme.light.heroFill,
      );
      final darkPill = Color.alphaBlend(
        LocketColorScheme.dark.heroChipFill,
        LocketColorScheme.dark.heroFill,
      );
      // The token composites: white at 11.35:1 over the lightened
      // deep-navy hero, in both themes (the hero fill and the
      // on-hero ink are now the same in both themes).
      expect(contrast(const Color(0xFFFFFFFF), lightPill),
          closeTo(11.35, 0.05));
      expect(contrast(const Color(0xFFFFFFFF), darkPill),
          closeTo(11.35, 0.05));
      // The hero pair itself (D-159): white on the deep navy fill,
      // 17.31:1 in both themes.
      expect(
        contrast(
          const Color(0xFFFFFFFF),
          LocketColorScheme.light.heroFill,
        ),
        closeTo(17.31, 0.05),
      );
      expect(
        contrast(
          const Color(0xFFFFFFFF),
          LocketColorScheme.dark.heroFill,
        ),
        closeTo(17.31, 0.05),
      );
    });
  });

  group('donut slices (R-139, D-154, D-156)', () {
    test('every slice clears 3:1 on its card surface', () {
      for (final scheme in schemes) {
        final slices = donutSliceColors(scheme);
        expect(slices, hasLength(6));
        // The slices are the token file's categorical chart ramp,
        // in order, untouched.
        expect(slices, scheme.charts.categorical.sublist(0, 6));
        for (final slice in slices) {
          // R-123: the slices live on the card surface (cardSurface),
          // not the old surfaceContainerLowest panel.
          expect(
            contrast(slice, scheme.cardSurface),
            greaterThanOrEqualTo(3.0),
            reason: '${scheme.brightness} slice $slice',
          );
          expect(
            meetsLargeTextContrast(slice, scheme.cardSurface),
            isTrue,
          );
        }
      }
    });

    test('the categorical ramp is distinct: no duplicate series colours',
        () {
      for (final scheme in schemes) {
        expect(scheme.charts.categorical.toSet().length,
            scheme.charts.categorical.length);
      }
    });

    test('the positive and negative series alias the status tokens', () {
      expect(LocketColorScheme.light.charts.positive,
          LocketColorScheme.light.success.color);
      expect(LocketColorScheme.light.charts.negative,
          LocketColorScheme.light.error.color);
      expect(LocketColorScheme.dark.charts.positive,
          LocketColorScheme.dark.success.color);
      expect(LocketColorScheme.dark.charts.negative,
          LocketColorScheme.dark.error.color);
    });
  });
}
