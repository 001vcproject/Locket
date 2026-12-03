import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// Phase 2 (R-072): the old AppTheme is gone; the single source of
/// truth is the Design System's LocketTheme, LocketTypography and
/// LocketSpacing.
void main() {
  group('LocketTheme', () {
    test('uses the owner\'s two brand colours as the surfaces (R-067)', () {
      expect(LocketColors.charcoal, const Color(0xFF343A40));
      expect(LocketColors.ivory, const Color(0xFFFEFBED));
      expect(LocketTheme.lightTheme.colorScheme.brightness, Brightness.light);
      expect(LocketTheme.darkTheme.colorScheme.brightness, Brightness.dark);
      // Light: cream surface with charcoal text; dark: charcoal
      // surface with cream text. The two themes are inverses of each
      // other — except the primary, which is the same cobalt in both.
      expect(LocketTheme.lightTheme.colorScheme.surface, LocketColors.ivory);
      expect(LocketTheme.lightTheme.colorScheme.onSurface,
          LocketColors.charcoal);
      expect(LocketTheme.darkTheme.colorScheme.surface,
          LocketColors.charcoal);
      expect(LocketTheme.darkTheme.colorScheme.onSurface, LocketColors.ivory);
      expect(LocketTheme.lightTheme.colorScheme.primary,
          LocketColors.cobalt);
      expect(LocketTheme.darkTheme.colorScheme.primary,
          LocketColors.cobalt);
    });

    test('uses Vazirmatn as the only font family', () {
      expect(LocketTheme.lightTheme.textTheme.bodyMedium?.fontFamily,
          'Vazirmatn');
      expect(LocketTheme.darkTheme.textTheme.bodyMedium?.fontFamily,
          'Vazirmatn');
      expect(LocketTheme.lightTheme.textTheme.bodyMedium?.fontFamily,
          'Vazirmatn');
    });

    test('defines page transitions for Android and Windows', () {
      final builders = LocketTheme.lightTheme.pageTransitionsTheme.builders;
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
          LocketTheme.lightTheme.cardTheme.shape as RoundedRectangleBorder;
      expect(
        cardShape.borderRadius,
        BorderRadius.circular(LocketRadii.large),
      );
    });
  });

  group('LocketTypography', () {
    test('has a clear hierarchy for titles, sections and balances', () {
      expect(LocketTypography.pageTitle.fontSize, 30);
      expect(LocketTypography.pageTitle.fontWeight, FontWeight.w800);
      expect(LocketTypography.sectionTitle.fontSize, 18);
      expect(LocketTypography.balanceLarge.fontSize, 32);
      expect(LocketTypography.balanceMedium.fontSize, 22);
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
