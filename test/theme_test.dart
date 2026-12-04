import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// The single source of truth is the Design System's LocketTheme,
/// LocketTypography and LocketSpacing (R-075, D-052).
void main() {
  group('LocketTheme', () {
    test('uses the researched Electric Cobalt palette as the surfaces (D-091)',
        () {
      expect(LocketColors.paper, const Color(0xFFFFFFFF));
      expect(LocketColors.ink, const Color(0xFF191C1F));
      expect(LocketColors.cobalt, const Color(0xFF494FDF));
      expect(LocketColors.night, const Color(0xFF0A0A12));
      expect(LocketColors.nightInk, const Color(0xFFFFFFFF));
      expect(LocketColors.cobaltLight, const Color(0xFF5B61F5));
      expect(LocketTheme.lightTheme.colorScheme.brightness, Brightness.light);
      expect(LocketTheme.darkTheme.colorScheme.brightness, Brightness.dark);
      // Light: white surface with ink text; dark: night surface
      // with white text. The primary is stepped per theme — cobalt
      // in light, lighter cobalt in dark — so its white label clears
      // 4.5:1 in both (D-091): 6.06:1 light, 4.69:1 dark.
      expect(LocketTheme.lightTheme.colorScheme.surface, LocketColors.paper);
      expect(LocketTheme.lightTheme.colorScheme.onSurface,
          LocketColors.ink);
      expect(LocketTheme.darkTheme.colorScheme.surface,
          LocketColors.night);
      expect(LocketTheme.darkTheme.colorScheme.onSurface,
          LocketColors.nightInk);
      expect(LocketTheme.lightTheme.colorScheme.primary, LocketColors.cobalt);
      expect(LocketTheme.darkTheme.colorScheme.primary,
          LocketColors.cobaltLight);
    });

    test('uses Vazirmatn as the only font family', () {
      expect(LocketTheme.lightTheme.textTheme.bodyMedium?.fontFamily,
          'Vazirmatn');
      expect(LocketTheme.darkTheme.textTheme.bodyMedium?.fontFamily,
          'Vazirmatn');
      expect(LocketTheme.lightTheme.textTheme.bodyMedium?.fontFamily,
          'Vazirmatn');
    });

    test('defines one page transition for Android and Windows (D-073)',
        () {
      final builders = LocketTheme.lightTheme.pageTransitionsTheme.builders;
      expect(
        builders[TargetPlatform.android],
        isA<LocketPageTransitionsBuilder>(),
      );
      expect(
        builders[TargetPlatform.windows],
        isA<LocketPageTransitionsBuilder>(),
      );
      expect(
        builders[TargetPlatform.linux],
        isA<LocketPageTransitionsBuilder>(),
      );
    });

    test('rounds cards and sheets from the central radii scale', () {
      final cardShape =
          LocketTheme.lightTheme.cardTheme.shape as RoundedRectangleBorder;
      expect(
        cardShape.borderRadius,
        BorderRadius.circular(LocketRadii.large),
      );
    });
  });

  group('LocketTypography', () {
    test('has a clear hierarchy for titles, sections and balances', () {
      expect(LocketTypography.pageTitle.fontSize, 32);
      expect(LocketTypography.pageTitle.fontWeight, FontWeight.w800);
      expect(LocketTypography.sectionTitle.fontSize, 20);
      expect(LocketTypography.balanceLarge.fontSize, 36);
      expect(LocketTypography.balanceMedium.fontSize, 24);
      expect(
        LocketTypography.balanceLarge.fontSize! >
            LocketTypography.sectionTitle.fontSize!,
        isTrue,
      );
      expect(
        LocketTypography.sectionTitle.fontSize! >
            LocketTypography.bodyMedium.fontSize!,
        isTrue,
      );
    });

    test('keeps every style in Vazirmatn', () {
      for (final style in [
        LocketTypography.pageTitle,
        LocketTypography.sectionTitle,
        LocketTypography.balanceLarge,
        LocketTypography.balanceMedium,
        LocketTypography.caption,
        LocketTypography.numberText,
        LocketTypography.bodyMedium,
      ]) {
        expect(style.fontFamily, 'Vazirmatn');
      }
    });
  });

  group('LocketSpacing', () {
    test('minimum touch target is 48dp', () {
      expect(LocketSpacing.minTouchTarget, 48);
    });

    test('spacing scale grows in 4-point steps', () {
      expect(LocketSpacing.xs, 4);
      expect(LocketSpacing.sm, 8);
      expect(LocketSpacing.md, 12);
      expect(LocketSpacing.lg, 16);
    });
  });
}
