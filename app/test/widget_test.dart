import 'package:flutter_test/flutter_test.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart' show Icons;

void main() {
  testWidgets('PIN lock opens the five-tab shell', (tester) async {
    await tester.pumpWidget(const LocketApp());
    expect(find.text('رمز ورود را وارد کنید'), findsOneWidget);
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    for (final label in ['خانه', 'حساب‌ها', 'دفترچه', 'گاوصندوق', 'بیشتر']) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.textContaining('تومان'), findsWidgets);
  });

  testWidgets('PIN keypad keeps phone order in RTL', (tester) async {
    await tester.pumpWidget(const LocketApp());
    // 1 left of 3, backspace bottom-right of 0 (design system 7).
    expect(
      tester.getCenter(find.text('۱')).dx,
      lessThan(tester.getCenter(find.text('۳')).dx),
    );
    expect(
      tester.getCenter(find.byIcon(Icons.backspace_outlined)).dx,
      greaterThan(tester.getCenter(find.text('۰')).dx),
    );
  });

  testWidgets('notebook and vault rows are not dead controls', (tester) async {
    await tester.pumpWidget(const LocketApp());
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    await tester.tap(find.text('دفترچه').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('یادآوری نمونه'));
    await tester.pumpAndSettle();
    expect(find.textContaining('داده نمونه'), findsWidgets);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    await tester.tap(find.text('گاوصندوق').last);
    await tester.pumpAndSettle();
    // Tab screen titles exist besides the tab labels (audit).
    expect(find.text('گاوصندوق'), findsNWidgets(2));
    await tester.tap(find.text('کد یک‌بارمصرف'));
    await tester.pumpAndSettle();
    expect(find.textContaining('داده نمونه'), findsWidgets);
  });
}
