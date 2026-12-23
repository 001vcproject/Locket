import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/home.dart';
import 'package:locket/main.dart';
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
    expect(find.byTooltip('اعلان‌ها'), findsOneWidget);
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
    await tester.tap(find.text('رمز جدید'));
    expect(tab, 3);
    await tester.scrollUntilVisible(find.text('تراکنش‌های اخیر'), 200);
    expect(find.text('واریز حقوق'), findsOneWidget);
  });

  testWidgets('Home is first tab after unlock', (tester) async {
    await tester.pumpWidget(const LocketApp());
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('موجودی کل'), findsOneWidget);
  });
}
