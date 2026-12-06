import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/colors.dart';
import 'package:locket/core/design_system/contrast.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:material_ui/material_ui.dart';

/// R-096 (U-M02, C-S04): the Dashboard hero text pairs and the chart
/// bar colours, pinned against the WCAG formula in both themes.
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
    test('white on the pill fill clears 4.5:1 in both themes', () {
      for (final scheme in schemes) {
        // The pill paints translucent black over the solid cobalt
        // hero, so the pair is white on the alpha-blended composite.
        final fill = Color.alphaBlend(heroCountChipFill, scheme.primary);
        expect(
          contrast(Colors.white, fill),
          greaterThanOrEqualTo(4.5),
          reason: '${scheme.brightness} pill',
        );
        expect(meetsTextContrast(Colors.white, fill), isTrue);
      }
    });

    test('solid white on the cobalt hero clears 4.5:1 in both themes',
        () {
      for (final scheme in schemes) {
        expect(
          contrast(Colors.white, scheme.primary),
          greaterThanOrEqualTo(4.5),
          reason: '${scheme.brightness} scope line',
        );
        expect(meetsTextContrast(Colors.white, scheme.primary), isTrue);
      }
    });

    test('the pinned ratios', () {
      final lightPill = Color.alphaBlend(
        heroCountChipFill,
        LocketColorScheme.light.primary,
      );
      final darkPill = Color.alphaBlend(
        heroCountChipFill,
        LocketColorScheme.dark.primary,
      );
      // White at 20% over cobalt only reached 4.05:1 (light) /
      // 3.31:1 (dark); black at 20% must stay at these values.
      expect(contrast(Colors.white, lightPill), closeTo(8.29, 0.05));
      expect(contrast(Colors.white, darkPill), closeTo(6.62, 0.05));
      expect(
        contrast(Colors.white, LocketColorScheme.light.primary),
        closeTo(6.06, 0.05),
      );
      expect(
        contrast(Colors.white, LocketColorScheme.dark.primary),
        closeTo(4.69, 0.05),
      );
    });
  });

  group('chart bars (C-S04)', () {
    test('every bar step clears 3:1 on its card surface', () {
      for (final scheme in schemes) {
        final bars = dashboardBarColors(scheme);
        expect(bars, hasLength(5));
        // The first bar is the solid primary, like the monthly
        // report's bars.
        expect(bars.first, scheme.primary);
        for (final bar in bars) {
          // R-123: the bars live on the card surface (cardSurface),
          // not the old surfaceContainerLowest panel.
          expect(
            contrast(bar, scheme.cardSurface),
            greaterThanOrEqualTo(3.0),
            reason: '${scheme.brightness} bar $bar',
          );
          expect(
            meetsLargeTextContrast(bar, scheme.cardSurface),
            isTrue,
          );
        }
      }
    });
  });
}
