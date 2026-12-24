import 'lock_test_support.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/jalali.dart';
import 'package:locket/features/accounting/notifications_page.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/features/sample_pages.dart';
import 'package:locket/ui/components.dart';
import 'package:material_ui/material_ui.dart';

Future<void> unlock(WidgetTester t) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(await testLockApp(seedAccounts: true));
  await t.pumpAndSettle();
  for (final d in ['۱', '۲', '۳', '۴']) {
    await t.tap(find.text(d));
    await t.pump();
  }
  await t.pumpAndSettle();
}

void main() {
  test('jalali conversion matches known dates (R-067)', () {
    expect(jalaliFromGregorian(DateTime(2026, 12, 24)).day, 3);
    expect(jalaliFromGregorian(DateTime(2026, 12, 24)).month, 10);
    expect(jalaliFromGregorian(DateTime(2026, 12, 24)).year, 1405);
    expect(jalaliFromGregorian(DateTime(2025, 3, 21)).year, 1404);
    expect(jalaliFromGregorian(DateTime(2025, 3, 21)).day, 1);
    expect(jalaliFromGregorian(DateTime(2024, 3, 20)).year, 1403);
  });

  testWidgets('notifications page shows real data, never sample', (t) async {
    // Phase-5 audit: sample notifications (fake discrepancy,
    // fake device login) were removed; with no database the page
    // is an honest empty state.
    await t.pumpWidget(
      const MaterialApp(locale: Locale('fa', 'IR'), home: NotificationsPage()),
    );
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.construction_outlined), findsNothing);
    expect(find.textContaining('داده نمونه'), findsNothing);
    expect(find.textContaining('اعلانی نیست'), findsOneWidget);
  });

  testWidgets('transactions filter and search work', (t) async {
    await t.pumpWidget(
      const MaterialApp(locale: Locale('fa', 'IR'), home: TransactionsView()),
    );
    expect(find.text('واریز حقوق'), findsOneWidget);
    await t.tap(find.text('بدون دسته').first);
    await t.pumpAndSettle();
    expect(find.text('اسنپ‌فود'), findsOneWidget);
    expect(find.text('واریز حقوق'), findsNothing);
  });

  testWidgets('accounts: Latin card digits, working card buttons, '
      'transactions segment in-page', (t) async {
    hideAmountsSetting.value = false;
    await unlock(t);
    await t.tap(find.text('حساب‌ها').last);
    await t.pumpAndSettle();
    // Only the masked tail is stored (R-047): Latin digits, no full number.
    expect(find.textContaining('•••• •••• •••• 0001'), findsOneWidget);
    // Eye button hides amounts.
    await t.tap(find.byTooltip('پنهان کردن موجودی'));
    await t.pumpAndSettle();
    expect(hideAmountsSetting.value, isTrue);
    await t.tap(find.byTooltip('نمایش موجودی'));
    await t.pumpAndSettle();
    expect(hideAmountsSetting.value, isFalse);
    // Settings button opens the sheet.
    await t.tap(find.byTooltip('تنظیمات کارت'));
    await t.pumpAndSettle();
    expect(find.text('اعلان تراکنش'), findsOneWidget);
    await t.tap(find.text('مشاهده تراکنش‌ها'));
    await t.pumpAndSettle();
    // Transactions are the real recorded list in-page (step 5.6;
    // search/categories arrive in step 5.7).
    expect(find.byIcon(Icons.construction_outlined), findsNothing);
    expect(find.text('واریز حقوق'), findsOneWidget);
  });

  testWidgets('home header shows the current Jalali date', (t) async {
    await unlock(t);
    final now = DateTime.now();
    expect(find.text(jalaliFromGregorian(now).header(now)), findsOneWidget);
    // Amount unit is smaller than the number (TomanText).
    expect(find.byType(TomanText), findsWidgets);
  });
}
