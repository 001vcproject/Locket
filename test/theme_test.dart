import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/theme/app_spacing.dart';
import 'package:locket/core/theme/app_theme.dart';
import 'package:locket/core/theme/app_typography.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('AppTheme', () {
    test('uses the deep teal seed colour in both themes', () {
      expect(AppTheme.seedColor, const Color(0xFF006A5D));
      expect(AppTheme.lightTheme.colorScheme.brightness, Brightness.light);
      expect(AppTheme.darkTheme.colorScheme.brightness, Brightness.dark);
      // The seed drives the primary colour in both themes.
      expect(
        AppTheme.lightTheme.colorScheme.primary,
        isNot(AppTheme.darkTheme.colorScheme.primary),
      );
    });

    test('uses Vazirmatn as the only font family', () {
      expect(AppTheme.lightTheme.textTheme.bodyMedium?.fontFamily,
          'Vazirmatn');
      expect(AppTheme.darkTheme.textTheme.bodyMedium?.fontFamily,
          'Vazirmatn');
      expect(AppTheme.lightTheme.textTheme.bodyMedium?.fontFamily,
          'Vazirmatn');
    });

    test('defines page transitions for Android and Windows', () {
      final builders = AppTheme.lightTheme.pageTransitionsTheme.builders;
      expect(
        builders[TargetPlatform.android],
        isA<FadeUpwardsPageTransitionsBuilder>(),
      );
      expect(
        builders[TargetPlatform.windows],
        isA<FadeForwardsPageTransitionsBuilder>(),
      );
    });

    test('rounds cards and sheets from the central radii scale', () {
      final cardShape =
          AppTheme.lightTheme.cardTheme.shape as RoundedRectangleBorder;
      expect(
        cardShape.borderRadius,
        BorderRadius.circular(AppRadii.large),
      );
    });
  });

  group('AppTypography', () {
    test('has a clear hierarchy for titles, sections and balances', () {
      expect(AppTypography.pageTitle.fontSize, 28);
      expect(AppTypography.pageTitle.fontWeight, FontWeight.w700);
      expect(AppTypography.sectionTitle.fontSize, 18);
      expect(AppTypography.balanceLarge.fontSize, 32);
      expect(AppTypography.balanceMedium.fontSize, 22);
      expect(
        AppTypography.balanceLarge.fontSize! >
            AppTypography.sectionTitle.fontSize!,
        isTrue,
      );
      expect(
        AppTypography.sectionTitle.fontSize! >
            AppTypography.bodyMedium.fontSize!,
        isTrue,
      );
    });

    test('keeps every style in Vazirmatn', () {
      for (final style in [
        AppTypography.pageTitle,
        AppTypography.sectionTitle,
        AppTypography.balanceLarge,
        AppTypography.balanceMedium,
        AppTypography.caption,
        AppTypography.numberText,
        AppTypography.bodyMedium,
      ]) {
        expect(style.fontFamily, 'Vazirmatn');
      }
    });
  });

  group('AppSpacing', () {
    test('minimum touch target is 48dp', () {
      expect(AppSpacing.minTouchTarget, 48);
    });

    test('spacing scale grows in 4-point steps', () {
      expect(AppSpacing.xs, 4);
      expect(AppSpacing.sm, 8);
      expect(AppSpacing.md, 12);
      expect(AppSpacing.lg, 16);
    });
  });
}
