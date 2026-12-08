import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// The single source of truth is the Design System's LocketTheme,
/// LocketTypography and LocketSpacing (R-075, D-052).
void main() {
  group('LocketTheme', () {
    test('uses the owner token palette as the surfaces (R-139, D-154, '
        'D-159)', () {
      expect(LocketColors.paper, const Color(0xFFF4F8FF));
      expect(LocketColors.ink, const Color(0xFF12263F));
      expect(LocketColors.accent, const Color(0xFF2563EB));
      expect(LocketColors.night, const Color(0xFF0D1B2E));
      expect(LocketColors.nightInk, const Color(0xFFEAF2FC));
      expect(LocketColors.accentDark, const Color(0xFF38BDF8));
      expect(LocketTheme.lightTheme.colorScheme.brightness, Brightness.light);
      expect(LocketTheme.darkTheme.colorScheme.brightness, Brightness.dark);
      // Light: pale-blue page with navy text; dark: deep-navy page
      // with pale-blue text. The primary is the Ocean Blue `--primary`:
      // the blue action fill in light and dark, each with its
      // `--on-primary` label clearing 4.5:1 (white in light, deep
      // navy in dark).
      expect(LocketTheme.lightTheme.colorScheme.surface, LocketColors.paper);
      expect(LocketTheme.lightTheme.colorScheme.onSurface,
          LocketColors.ink);
      expect(LocketTheme.darkTheme.colorScheme.surface,
          LocketColors.night);
      expect(LocketTheme.darkTheme.colorScheme.onSurface,
          LocketColors.nightInk);
      expect(LocketTheme.lightTheme.colorScheme.primary,
          const Color(0xFF2563EB));
      expect(LocketTheme.darkTheme.colorScheme.primary,
          const Color(0xFF3B82F6));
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
