import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// Theme matrix for the Design System (R-072): every component is
/// rendered in light/dark x fa/en and must render without exceptions.
/// This is the Phase 1 equivalent of the old 6-screen render matrix
/// (theme_locale_matrix_test.dart), extended to the new components.
/// It does not assert layout beauty — only that the system holds
/// together in every theme and direction from the same tokens.
void main() {
  Widget showcase({
    required Brightness brightness,
    required String locale,
  }) {
    final direction = locale == 'fa'
        ? TextDirection.rtl
        : TextDirection.ltr;
    return MaterialApp(
      theme: LocketTheme.lightTheme,
      darkTheme: LocketTheme.darkTheme,
      themeMode: brightness == Brightness.light
          ? ThemeMode.light
          : ThemeMode.dark,
      locale: Locale(locale),
      home: Directionality(
        textDirection: direction,
        child: Scaffold(
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const LocketSectionHeader(
                  title: 'Dashboard',
                  subtitle: 'A quick overview',
                  module: LocketModule.dashboard,
                ),
                const SizedBox(height: 12),
                const LocketCard(
                  module: LocketModule.dashboard,
                  child: Text('Total balance card'),
                ),
                const SizedBox(height: 12),
                const LocketListRow(
                  icon: Icons.account_balance_outlined,
                  title: 'Bank Accounts',
                  subtitle: 'Two accounts',
                  trailing: Icon(Icons.chevron_right),
                  module: LocketModule.accounting,
                ),
                const SizedBox(height: 12),
                const Row(
                  children: [
                    LocketPrimaryButton(
                      label: 'Save',
                      onPressed: null,
                    ),
                    SizedBox(width: 8),
                    LocketSecondaryButton(
                      label: 'Cancel',
                      onPressed: null,
                    ),
                    SizedBox(width: 8),
                    LocketTextButton(
                      label: 'More',
                      onPressed: null,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const LocketTextField(
                  label: 'Name',
                  hint: 'Enter a name',
                ),
                const SizedBox(height: 12),
                const Row(
                  children: [
                    LocketChip(label: 'Cash', selected: true),
                    SizedBox(width: 8),
                    LocketChip(
                      label: 'Notebook',
                      selected: true,
                      module: LocketModule.notebook,
                    ),
                    SizedBox(width: 8),
                    LocketStatusPill(label: 'Active'),
                  ],
                ),
                const SizedBox(height: 12),
                const LocketBanner(
                  message: 'Sync is up to date.',
                  severity: LocketSeverity.success,
                ),
                const SizedBox(height: 12),
                const LocketBanner(
                  message: 'Something needs attention.',
                  severity: LocketSeverity.warning,
                ),
                const SizedBox(height: 12),
                const LocketEmptyState(
                  icon: Icons.mail_outline,
                  title: 'No email profiles yet.',
                  message: 'Add your first profile to get started.',
                  actionLabel: 'Add profile',
                ),
                const SizedBox(height: 12),
                LocketPinKeypad(
                  filledCount: 2,
                  pinLength: 4,
                  locale: locale,
                  onDigit: (_) {},
                  onBackspace: () {},
                ),
                const SizedBox(height: 12),
                const Row(
                  children: [
                    LocketCountdownRing(progress: 0.5, label: '15'),
                    SizedBox(width: 12),
                    LocketCountdownRing(
                      progress: 0.25,
                      label: '8',
                      module: LocketModule.dashboard,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  for (final brightness in [Brightness.light, Brightness.dark]) {
    for (final locale in ['en', 'fa']) {
      final themeName =
          brightness == Brightness.light ? 'light' : 'dark';
      testWidgets(
        'design system renders in $themeName x $locale',
        (tester) async {
          tester.view.physicalSize = const Size(400, 1400);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);

          await tester.pumpWidget(
            showcase(brightness: brightness, locale: locale),
          );
          await tester.pumpAndSettle();

          expect(find.text('Dashboard'), findsOneWidget);
          expect(find.text('Total balance card'), findsOneWidget);
          expect(find.text('Bank Accounts'), findsOneWidget);
          expect(find.text('Save'), findsOneWidget);
          expect(find.text('Active'), findsOneWidget);
          expect(find.text('No email profiles yet.'), findsOneWidget);
          expect(find.text('15'), findsOneWidget);
          // Persian mode shows Persian keypad digits; English mode
          // shows Latin digits (R-055, R-064).
          if (locale == 'fa') {
            expect(find.text('۳'), findsOneWidget);
          } else {
            expect(find.text('3'), findsOneWidget);
          }
          // The theme that is live matches the matrix cell.
          final theme = Theme.of(
            tester.element(find.text('Dashboard')),
          );
          expect(theme.brightness, brightness);
          expect(theme.colorScheme.primary,
              LocketColors.scheme(brightness).primary);
        },
      );
    }
  }

  testWidgets('bottom sheet renders in dark x fa', (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        darkTheme: LocketTheme.darkTheme,
        themeMode: ThemeMode.dark,
        locale: const Locale('fa'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (context) => LocketPrimaryButton(
                label: 'Open',
                onPressed: () => showLocketSheet<void>(
                  context: context,
                  title: 'Add asset',
                  saveLabel: 'Save',
                  cancelLabel: 'Cancel',
                  onSave: () {},
                  child: const LocketTextField(label: 'Amount'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Add asset'), findsOneWidget);
    expect(find.text('Amount'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
  });
}
