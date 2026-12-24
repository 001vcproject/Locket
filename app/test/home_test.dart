import 'lock_test_support.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/home.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Home shows profile, balance, quick actions, summary', (
    tester,
  ) async {
    var tab = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: HomePage(totalRial: 501500000, onGoToTab: (i) => tab = i),
          ),
        ),
      ),
    );
    expect(find.text('سلام، میلاد'), findsOneWidget);
    expect(find.byTooltip('جست‌وجو'), findsOneWidget);
    expect(find.byTooltip('اعلان‌ها، ۳ تازه'), findsOneWidget);
    expect(find.text('\u2066۵۰٬۱۵۰٬۰۰۰\u2069 تومان'), findsOneWidget);
    for (final label in [
      'یادداشت جدید',
      'یادآوری',
      'رمز جدید',
      'گزارش ماهانه',
      'نیازمند توجه',
      'خلاصه این ماه',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    // Creation actions open their creation placeholder, not just
    // the module list (audit).
    await tester.tap(find.text('رمز جدید'));
    await tester.pumpAndSettle();
    expect(tab, -1);
    expect(find.textContaining('داده نمونه'), findsWidgets);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('واریز حقوق'), 200);
    expect(find.text('واریز حقوق'), findsOneWidget);
  });

  testWidgets('large text: summary amount stacks below its label', (
    tester,
  ) async {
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
            body: HomePage(totalRial: 501500000, onGoToTab: (_) {}),
          ),
        ),
      ),
    );
    await tester.scrollUntilVisible(find.text('برداشت دی'), 300);
    await tester.pumpAndSettle();
    final amount = find.textContaining('۶٬۴۲۰٬۰۰۰');
    expect(amount, findsOneWidget);
    // Amount below the label instead of touching it (audit).
    expect(
      tester.getTopLeft(amount).dy,
      greaterThan(tester.getBottomLeft(find.text('برداشت دی')).dy - 1),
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
