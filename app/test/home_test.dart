import 'lock_test_support.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/features/home.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Home shows profile, balance, quick actions, summary', (
    tester,
  ) async {
    var tab = -1;
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await seedSyntheticAccounts(db);
    pendingSmsSenders.value = 0;
    openDiscrepancies.value = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: HomePage(database: db, onGoToTab: (i) => tab = i),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('سلام، میلاد'), findsOneWidget);
    expect(find.byTooltip('جست‌وجو'), findsOneWidget);
    expect(find.byTooltip('اعلان‌ها، ۰ مورد نیازمند توجه'), findsOneWidget);
    expect(find.textContaining('۵۰٬۱۱۵٬۰۰۰'), findsOneWidget);
    for (final label in [
      'یادداشت جدید',
      'یادآوری',
      'رمز جدید',
      'گزارش ماهانه',
      'خلاصه این ماه',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // Creation actions open their editor, not just the module
    // list (audit). The vault editor is real since step 7.1.
    await tester.tap(find.text('رمز جدید'));
    await tester.pumpAndSettle();
    expect(tab, -1);
    expect(find.widgetWithText(TextField, 'نام سرویس'), findsOneWidget);
    expect(find.textContaining('داده نمونه'), findsNothing);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('واریز حقوق'), 200);
    expect(find.text('واریز حقوق'), findsOneWidget);
  });

  testWidgets('large text: summary amount stacks below its label', (
    tester,
  ) async {
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await seedSyntheticAccounts(db);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: HomePage(database: db, onGoToTab: (_) {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.textContaining('برداشت '), 300);
    await tester.pumpAndSettle();
    final amount = find.textContaining('۶٬۴۲۰٬۰۰۰').first;
    // Amount below the label instead of touching it (audit).
    expect(
      tester.getTopLeft(amount).dy,
      greaterThan(tester.getBottomLeft(find.textContaining('برداشت ')).dy - 1),
    );
  });

  testWidgets('Home is first tab after unlock', (tester) async {
    await tester.pumpWidget(await testLockApp());
    await tester.pumpAndSettle();
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('موجودی کل'), findsOneWidget);
  });
}
