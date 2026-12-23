import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:locket/features/more.dart';

Widget wrap(Widget child) => MaterialApp(
  locale: const Locale('fa', 'IR'),
  home: Scaffold(body: child),
);

void main() {
  testWidgets('more tab rows open their screens', (tester) async {
    await tester.pumpWidget(wrap(const MorePage()));
    expect(find.text('میلاد'), findsOneWidget);
    expect(find.text('تنظیمات'), findsOneWidget);
    await tester.tap(find.text('تنظیمات'));
    await tester.pumpAndSettle();
    expect(find.text('امنیت و قفل'), findsOneWidget);
    expect(find.text('ورود با اثر انگشت'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('حسابداری'), 300);
    expect(find.text('حسابداری'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('درباره'), 300);
    expect(find.text('نسخه'), findsOneWidget);
  });

  testWidgets('settings toggles hold sample values', (tester) async {
    await tester.pumpWidget(wrap(const SettingsPage()));
    final before = tester
        .widgetList<Switch>(find.byType(Switch))
        .map((s) => s.value)
        .toList();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    final after = tester
        .widgetList<Switch>(find.byType(Switch))
        .map((s) => s.value)
        .toList();
    expect(after.first, isNot(before.first));
  });

  testWidgets('more placeholder rows navigate', (tester) async {
    await tester.pumpWidget(wrap(const MorePage()));
    await tester.tap(find.text('اعلان‌ها'));
    await tester.pumpAndSettle();
    expect(find.textContaining('داده نمونه'), findsWidgets);
  });
}
