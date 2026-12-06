/// Theme wiring for the Locket Design System (R-093, D-091).
///
/// [LocketTheme] builds a Material 3 [ThemeData] from the Design
/// System tokens ([LocketColorScheme], [LocketTypography],
/// [LocketSpacing]) and resolves the token set for the current theme
/// brightness through [colorsOf].
///
/// This is the only theme the app runs on: `LocketTheme` is wired
/// into `main.dart` and every screen is built on it. The navigation
/// indicator is a neutral surface tone, never a colour tint (D-051,
/// kept by D-091); the single accent (Electric Cobalt) is used
/// boldly — primary actions, focus, selection, progress, hero
/// surfaces — with white on-accent text. Accent *text* uses
/// `primaryText`, not the fill, because the dark fill does not meet
/// 4.5:1 as text (see colors.dart).
library;

import 'package:material_ui/material_ui.dart';

import 'colors.dart';
import 'motion.dart';
import 'spacing.dart';
import 'typography.dart';

class LocketTheme {
  /// The Design System colour set for the current theme brightness.
  /// Components read their colours from here instead of
  /// `Theme.of(context).colorScheme`, so they render the same tokens
  /// in light and dark, RTL and LTR.
  static LocketColorScheme colorsOf(BuildContext context) {
    return LocketColors.scheme(Theme.of(context).brightness);
  }

  /// The light theme built from the Design System tokens.
  static ThemeData get lightTheme => themeData(Brightness.light);

  /// The dark theme built from the Design System tokens.
  static ThemeData get darkTheme => themeData(Brightness.dark);

  /// A [ThemeData] for one brightness, built from the tokens.
  static ThemeData themeData(Brightness brightness) {
    final colors = LocketColors.scheme(brightness);
    final scheme = ColorScheme(
      brightness: brightness,
      primary: colors.primary,
      onPrimary: colors.onPrimary,
      primaryContainer: colors.primaryContainer,
      onPrimaryContainer: colors.onPrimaryContainer,
      secondary: colors.secondary,
      onSecondary: colors.onSecondary,
      secondaryContainer: colors.secondaryContainer,
      onSecondaryContainer: colors.onSecondaryContainer,
      tertiary: colors.primary,
      onTertiary: colors.onPrimary,
      tertiaryContainer: colors.primaryContainer,
      onTertiaryContainer: colors.onPrimaryContainer,
      error: colors.error.color,
      onError: colors.onError,
      errorContainer: colors.errorContainer,
      onErrorContainer: colors.onErrorContainer,
      surface: colors.surface,
      onSurface: colors.onSurface,
      onSurfaceVariant: colors.onSurfaceVariant,
      surfaceContainerLowest: colors.surfaceContainerLowest,
      surfaceContainerLow: colors.surfaceContainerLow,
      surfaceContainer: colors.surfaceContainer,
      surfaceContainerHigh: colors.surfaceContainerHigh,
      surfaceContainerHighest: colors.surfaceContainerHighest,
      outline: colors.outline,
      outlineVariant: colors.outlineVariant,
      inverseSurface: colors.inverseSurface,
      onInverseSurface: colors.onInverseSurface,
      surfaceTint: colors.surface,
      shadow: const Color(0xFF000000),
      scrim: const Color(0xFF000000),
    );
    final hairline = colors.outlineVariant.withValues(alpha: 0.55);
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: colors.surface,
      fontFamily: LocketTypography.fontFamily,
      textTheme: LocketTypography.textThemeFor(colors.onSurface),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: colors.primary,
        selectionColor: colors.primary.withValues(alpha: 0.25),
        selectionHandleColor: colors.primary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        foregroundColor: colors.onSurface,
        surfaceTintColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleSpacing: LocketSpacing.pagePadding,
        titleTextStyle: LocketTypography.cardTitle.copyWith(
          color: colors.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        // R-123, D-144: the Material Card follows LocketCard —
        // plain card surface, subtle shadow, no border — so the
        // two never disagree.
        color: colors.cardSurface,
        surfaceTintColor: colors.cardSurface,
        elevation: 2,
        shadowColor: Colors.black.withValues(alpha: 0.12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LocketRadii.large),
        ),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surfaceContainer,
        indicatorColor: colors.surfaceContainerHighest,
        height: 72,
        elevation: 0,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        iconTheme: WidgetStateProperty.resolveWith((states) {
          // Round 3 (D-073): the selected destination is unmistakable
          // — its icon takes the single accent — while the indicator
          // stays the neutral surface tone (D-091). The icon uses
          // `primaryText`: the dark fill does not meet 4.5:1 as text.
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: colors.primaryText);
          }
          return IconThemeData(color: colors.onSurfaceVariant);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return LocketTypography.labelMedium.copyWith(
              color: colors.primaryText,
              fontWeight: FontWeight.w600,
            );
          }
          return LocketTypography.labelMedium.copyWith(
            color: colors.onSurfaceVariant,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: colors.surface,
        indicatorColor: colors.surfaceContainerHighest,
        groupAlignment: -1.0,
        useIndicator: true,
        // Round 3 (D-073): same active state as the bottom bar —
        // primary icon and label, neutral indicator — so the rail
        // and the bar read as one navigation.
        selectedIconTheme: IconThemeData(color: colors.primaryText),
        unselectedIconTheme:
            IconThemeData(color: colors.onSurfaceVariant),
        selectedLabelTextStyle: LocketTypography.labelMedium.copyWith(
          color: colors.primaryText,
          fontWeight: FontWeight.w600,
        ),
        unselectedLabelTextStyle: LocketTypography.labelMedium.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        // The label is accent text on the surface, so it uses
        // `primaryText`; the indicator is a graphic (3:1 bar) and
        // keeps the fill.
        labelColor: colors.primaryText,
        unselectedLabelColor: colors.onSurfaceVariant,
        labelStyle: LocketTypography.titleSmall,
        unselectedLabelStyle: LocketTypography.titleSmall,
        indicatorColor: colors.primary,
        indicatorSize: TabBarIndicatorSize.tab,
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          // U-S1: the selected segment used to fall back to the
          // Material default secondaryContainer (1.09:1 against the
          // page surface in light mode — invisible). The selected
          // segment is now the primary fill with contrasting text.
          // R-109: the label colour MUST be set through
          // foregroundColor, not only through textStyle. Flutter's
          // ButtonStyleButton builds the label as
          // textStyle.copyWith(color: foregroundColor), so
          // foregroundColor wins; without it the Material 3 default
          // (onSecondaryContainer, near-black ink) shows on the
          // cobalt fill even though textStyle says white. The icon
          // colour falls back to foregroundColor too, so the same
          // fix covers the segment icons.
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return colors.onPrimary;
            }
            return colors.onSurfaceVariant;
          }),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return colors.primary;
            }
            return null;
          }),
          side: WidgetStatePropertyAll(
            BorderSide(color: colors.outlineVariant),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(LocketRadii.medium),
            ),
          ),
          textStyle: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.selected)) {
              return LocketTypography.labelLarge.copyWith(
                fontWeight: FontWeight.w600,
                color: colors.onPrimary,
              );
            }
            return LocketTypography.labelLarge.copyWith(
              fontWeight: FontWeight.w500,
              color: colors.onSurfaceVariant,
            );
          }),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerLowest,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: LocketSpacing.lg,
          vertical: LocketSpacing.md,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(LocketRadii.medium),
          borderSide: BorderSide(color: hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(LocketRadii.medium),
          borderSide: BorderSide(color: hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(LocketRadii.medium),
          borderSide: BorderSide(color: colors.primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(LocketRadii.medium),
          borderSide: BorderSide(color: colors.error.color, width: 2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(LocketRadii.medium),
          borderSide: BorderSide(color: colors.error.color, width: 2),
        ),
        labelStyle: LocketTypography.bodyMedium.copyWith(
          color: colors.onSurfaceVariant,
        ),
        hintStyle: LocketTypography.bodyMedium.copyWith(
          color: colors.onSurfaceVariant,
        ),
        helperStyle: LocketTypography.caption.copyWith(
          color: colors.onSurfaceVariant,
        ),
        errorStyle: LocketTypography.caption.copyWith(
          color: colors.error.color,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(
            LocketSpacing.minTouchTarget,
            LocketSpacing.minTouchTarget,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LocketRadii.medium),
          ),
          textStyle: LocketTypography.labelLarge,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(
            LocketSpacing.minTouchTarget,
            LocketSpacing.minTouchTarget,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LocketRadii.medium),
          ),
          textStyle: LocketTypography.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(
            LocketSpacing.minTouchTarget,
            LocketSpacing.minTouchTarget,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LocketRadii.medium),
          ),
          side: BorderSide(color: colors.outlineVariant),
          textStyle: LocketTypography.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(
            LocketSpacing.minTouchTarget,
            LocketSpacing.minTouchTarget,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LocketRadii.medium),
          ),
          textStyle: LocketTypography.labelLarge,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.primaryContainer,
        foregroundColor: colors.onPrimaryContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LocketRadii.large),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(
            LocketSpacing.minTouchTarget,
            LocketSpacing.minTouchTarget,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        surfaceTintColor: colors.surfaceContainerHigh,
        showDragHandle: false,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(LocketRadii.extraLarge),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        surfaceTintColor: colors.surfaceContainerHigh,
        titleTextStyle: LocketTypography.titleLarge.copyWith(
          color: colors.onSurface,
        ),
        contentTextStyle: LocketTypography.bodyMedium.copyWith(
          color: colors.onSurface,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LocketRadii.extraLarge),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: colors.surfaceContainerHigh,
        surfaceTintColor: colors.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LocketRadii.medium),
          side: BorderSide(color: hairline),
        ),
        textStyle: LocketTypography.bodyMedium.copyWith(
          color: colors.onSurface,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: colors.inverseSurface,
          borderRadius: BorderRadius.circular(LocketRadii.small),
        ),
        textStyle: LocketTypography.labelMedium.copyWith(
          color: colors.onInverseSurface,
        ),
        waitDuration: const Duration(milliseconds: 400),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.inverseSurface,
        contentTextStyle: LocketTypography.bodyMedium.copyWith(
          color: colors.onInverseSurface,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LocketRadii.medium),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LocketRadii.small),
        ),
        labelStyle: LocketTypography.labelMedium.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: colors.primary,
        linearTrackColor: colors.surfaceContainerHighest,
        circularTrackColor: colors.surfaceContainerHighest,
      ),
      dividerTheme: DividerThemeData(
        color: hairline,
        space: 1,
        thickness: 1,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: LocketSpacing.lg,
        ),
        minVerticalPadding: LocketSpacing.sm,
        iconColor: colors.onSurfaceVariant,
        titleTextStyle: LocketTypography.bodyLarge.copyWith(
          color: colors.onSurface,
        ),
        subtitleTextStyle: LocketTypography.bodySmall.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      dropdownMenuTheme: DropdownMenuThemeData(
        textStyle: LocketTypography.bodyMedium.copyWith(
          color: colors.onSurface,
        ),
      ),
      // Round 3 (D-073): one transition everywhere — a fade with a
      // small rise — instead of a different builder per platform.
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: LocketPageTransitionsBuilder(),
          TargetPlatform.windows: LocketPageTransitionsBuilder(),
          TargetPlatform.linux: LocketPageTransitionsBuilder(),
        },
      ),
    );
  }
}
