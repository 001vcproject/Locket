import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/widgets/edit_sheet.dart';
import 'package:locket/features/accounting/account_history_page.dart';
import 'package:locket/features/accounting/bank_account_card.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/authenticator/backup_password_sheet.dart';
import 'package:locket/features/dashboard/daily_rates_card.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_rates_service.dart';
import 'memory_backend.dart';

/// Pins the four R-096 Round 2 UI fixes (U-N02, U-N03, U-N04, U-N06).
///
/// The visual proof is the re-rendered screenshot set; these tests
/// pin the behaviour that is cheap to pin (the sheet icon parameter,
/// the subtitle line cap, the single trend icon, the narrow history
/// row fitting on one line) so a later change cannot silently undo
/// the fix.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // Real Vazirmatn metrics: the U-N02 assertions compare rendered
    // text widths, which are meaningless in the test placeholder
    // font (every glyph one em wide).
    const weights = [
      'Thin',
      'ExtraLight',
      'Light',
      'Regular',
      'Medium',
      'SemiBold',
      'Bold',
      'ExtraBold',
      'Black',
    ];
    final loader = FontLoader('Vazirmatn');
    for (final weight in weights) {
      loader.addFont(rootBundle.load('assets/fonts/Vazirmatn-$weight.ttf'));
    }
    await loader.load();
  });

  Widget wrap(Widget child) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: LocketTheme.lightTheme,
      home: Scaffold(body: child),
    );
  }

  group('U-N04 EditBottomSheet titleIcon', () {
    testWidgets('defaults to the edit pencil', (tester) async {
      await tester.pumpWidget(
        wrap(
          EditBottomSheet(
            title: 'Edit account',
            formKey: GlobalKey<FormState>(),
            fields: const [Text('field')],
            onSave: () {},
            locale: 'en',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
    });

    testWidgets('uses the passed icon instead of the pencil',
        (tester) async {
      await tester.pumpWidget(
        wrap(
          EditBottomSheet(
            title: 'Back up',
            formKey: GlobalKey<FormState>(),
            fields: const [Text('field')],
            onSave: () {},
            locale: 'en',
            titleIcon: Icons.backup_outlined,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.backup_outlined), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
    });

    testWidgets('backup sheet shows the backup icon, not a pencil',
        (tester) async {
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => FilledButton(
              onPressed: () => showBackupPasswordSheet(
                context: context,
                locale: 'en',
                isRestore: false,
              ),
              child: const Text('Open sheet'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open sheet'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.backup_outlined), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
    });

    testWidgets('restore sheet shows the restore icon, not a pencil',
        (tester) async {
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => FilledButton(
              onPressed: () => showBackupPasswordSheet(
                context: context,
                locale: 'en',
                isRestore: true,
                fileName: 'locket-auth-backup-2026-12-04.locketbak',
              ),
              child: const Text('Open sheet'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open sheet'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.restore_outlined), findsOneWidget);
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
    });
  });

  group('U-N03 LocketListRow subtitleMaxLines', () {
    const subtitle =
        'Save a copy of your accounts, transactions and Notebook '
        'structure as a file.';

    testWidgets('subtitle defaults to two lines', (tester) async {
      await tester.pumpWidget(
        wrap(
          const LocketListRow(
            icon: Icons.file_download_outlined,
            title: 'Export data',
            subtitle: subtitle,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final text = tester.widget<Text>(find.text(subtitle));
      expect(text.maxLines, 2);
    });

    testWidgets('a row may opt into three lines', (tester) async {
      await tester.pumpWidget(
        wrap(
          const LocketListRow(
            icon: Icons.file_download_outlined,
            title: 'Export data',
            subtitle: subtitle,
            subtitleMaxLines: 3,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final text = tester.widget<Text>(find.text(subtitle));
      expect(text.maxLines, 3);
    });
  });

  group('U-N02 history row at 320 px', () {
    testWidgets('title and date fit on one line each', (tester) async {
      tester.view.physicalSize = const Size(320 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final ledger = LedgerStore(backend: MemoryBackend());
      await ledger.saveDocuments([
        LedgerDocument(
          id: 't2',
          accountId: 'a1',
          kind: 'transaction',
          amountToman: 200000,
          description: 'Test',
          createdAtMillis: DateTime(2026, 10, 7, 12).millisecondsSinceEpoch,
        ),
      ]);
      await tester.pumpWidget(
        wrap(
          AccountHistoryPage(
            account: BankAccount(
              bankName: 'Mellat',
              cardNumber: '6037991123456789',
              accountNumber: '1234567890',
              iban: 'IR120570028180101607356101',
              balanceToman: 125000000,
              id: 'a1',
              ledgerAccountId: 'acc-1',
            ),
            locale: 'en',
            ledgerStore: ledger,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // M-2 (UI/UX audit 2026-12-07, D-157): the description ("Test")
      // is the row title now; the date keeps its one-line subtitle,
      // and the kind label — pushed out of the title — shows as the
      // detail line (this row has no stated balance or reason, so it
      // owns the slot). The row is still fully readable at 320 px.
      final titleSize = tester.getSize(find.text('Test'));
      expect(titleSize.width, greaterThan(10));
      // The date "2026/10/07 12:00" is one 16.8 px line when it
      // fits; wrapped to two lines it is twice as tall.
      final dateSize = tester.getSize(find.text('2026/10/07 12:00'));
      expect(dateSize.height, lessThan(20));
      // The kind label reads as text (not only as the row icon).
      expect(find.text('Transaction'), findsOneWidget);
      // The amount stays fully visible.
      expect(find.textContaining('200,000'), findsOneWidget);
    });
  });

  group('U-N06 daily rates empty state', () {
    testWidgets('shows the trend icon only once', (tester) async {
      await tester.pumpWidget(
        wrap(
          DailyRatesCard(locale: 'en', service: offlineRatesService()),
        ),
      );
      await tester.pumpAndSettle();
      // The card header tile keeps the icon; the empty state no
      // longer repeats it.
      expect(find.byIcon(Icons.trending_up_outlined), findsOneWidget);
      expect(find.textContaining('Try again'), findsOneWidget);
    });
  });
}
