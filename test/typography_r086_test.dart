import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// R-086: the Design System text theme carries the Ledgerly
/// onSurface colour (F-01), so a bare DS-styled Text renders in
/// Ink instead of the Material default black87 / white70; the
/// snackbar action (F-02) and the QR dark-surface secondary button
/// (F-23) clear 4.5:1; list-row titles use cardTitle (F-04).
void main() {
  group('F-01 text theme colours', () {
    test('light text theme carries Ink, dark carries Dark Ink', () {
      expect(
        LocketTheme.lightTheme.textTheme.bodyMedium?.color,
        LocketColors.ink,
      );
      expect(
        LocketTheme.darkTheme.textTheme.bodyMedium?.color,
        LocketColors.nightInk,
      );
      for (final slot in [
        LocketTheme.lightTheme.textTheme.displaySmall,
        LocketTheme.lightTheme.textTheme.titleMedium,
        LocketTheme.lightTheme.textTheme.labelSmall,
      ]) {
        expect(slot?.color, LocketColors.ink);
      }
      for (final slot in [
        LocketTheme.darkTheme.textTheme.displaySmall,
        LocketTheme.darkTheme.textTheme.titleMedium,
        LocketTheme.darkTheme.textTheme.labelSmall,
      ]) {
        expect(slot?.color, LocketColors.nightInk);
      }
    });

    testWidgets('bare DS styles resolve to onSurface in both themes',
        (tester) async {
      const styles = <String, TextStyle>{
        'cardTitle': LocketTypography.cardTitle,
        'pageTitle': LocketTypography.pageTitle,
        'sectionTitle': LocketTypography.sectionTitle,
        'bodyMedium': LocketTypography.bodyMedium,
        'bodyLarge': LocketTypography.bodyLarge,
        'numberText': LocketTypography.numberText,
        'balanceSmall': LocketTypography.balanceSmall,
        'caption': LocketTypography.caption,
      };
      for (final brightness in [Brightness.light, Brightness.dark]) {
        final expected = brightness == Brightness.light
            ? LocketColors.ink
            : LocketColors.nightInk;
        await tester.pumpWidget(
          MaterialApp(
            theme: LocketTheme.lightTheme,
            darkTheme: LocketTheme.darkTheme,
            themeMode: brightness == Brightness.light
                ? ThemeMode.light
                : ThemeMode.dark,
            home: Scaffold(
              body: Column(
                children: styles.entries
                    .map(
                      (e) => Text(e.key, style: e.value),
                    )
                    .toList(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final entry in styles.entries) {
          final element = tester.element(find.text(entry.key));
          final widgetStyle =
              tester.widget<Text>(find.text(entry.key)).style;
          final effective =
              DefaultTextStyle.of(element).style.merge(widgetStyle);
          expect(
            effective.color,
            expected,
            reason:
                '${entry.key} in $brightness should render in onSurface',
          );
        }
      }
    });

    testWidgets('dialog body text is onSurface, not variant',
        (tester) async {
      expect(
        LocketTheme.lightTheme.dialogTheme.contentTextStyle?.color,
        LocketColors.ink,
      );
      expect(
        LocketTheme.darkTheme.dialogTheme.contentTextStyle?.color,
        LocketColors.nightInk,
      );
    });
  });

  group('F-02 snackbar action', () {
    // One test per brightness: a loop would reuse the same
    // ScaffoldMessenger across pumpWidget calls, so the first
    // snackbar would still be queued ahead of the second.
    Future<void> checkUndo(
      WidgetTester tester,
      Brightness brightness,
      Color expected,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          darkTheme: LocketTheme.darkTheme,
          themeMode: brightness == Brightness.light
              ? ThemeMode.light
              : ThemeMode.dark,
          home: Scaffold(
            body: Builder(
              builder: (context) => LocketPrimaryButton(
                label: 'Delete',
                onPressed: () => showLocketSnackBar(
                  context,
                  'Deleted',
                  actionLabel: 'Undo',
                  onAction: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      final action =
          tester.widget<SnackBarAction>(find.byType(SnackBarAction));
      expect(action.textColor, expected);
    }

    testWidgets('Undo action uses onInverseSurface in light',
        (tester) async {
      await checkUndo(
        tester,
        Brightness.light,
        LocketColorScheme.light.onInverseSurface,
      );
    });

    testWidgets('Undo action uses onInverseSurface in dark',
        (tester) async {
      await checkUndo(
        tester,
        Brightness.dark,
        LocketColorScheme.dark.onInverseSurface,
      );
    });
  });

  group('F-23 dark-surface secondary button', () {
    testWidgets('override colours reach the outlined button',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: const Scaffold(
            body: LocketSecondaryButton(
              label: 'Enter manually',
              foregroundColor: LocketColors.nightInk,
              borderColor: LocketColors.nightInk,
              onPressed: null,
            ),
          ),
        ),
      );
      final button =
          tester.widget<OutlinedButton>(find.byType(OutlinedButton));
      expect(
        button.style?.foregroundColor?.resolve({}),
        LocketColors.nightInk,
      );
      expect(
        button.style?.side?.resolve({})?.color,
        LocketColors.nightInk,
      );
    });
  });

  group('F-04 list-row title', () {
    testWidgets('row title is cardTitle metrics (16 px, w700)',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: const Scaffold(
            body: LocketListRow(
              icon: Icons.settings_outlined,
              title: 'Settings',
            ),
          ),
        ),
      );
      final style = tester.widget<Text>(find.text('Settings')).style!;
      expect(style.fontSize, LocketTypography.cardTitle.fontSize);
      // R-093: cardTitle is w700 in the bold direction (was w600).
      expect(style.fontWeight, FontWeight.w700);
      expect(style.color, LocketColors.ink);
    });
  });
}
