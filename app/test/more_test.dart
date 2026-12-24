import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:locket/core/sample_settings.dart';
import 'package:locket/features/lock.dart';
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

  testWidgets('row dividers indent from the leading (right) edge in RTL', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const MorePage()));
    final dividers = tester.widgetList<Divider>(find.byType(Divider));
    expect(dividers, isNotEmpty);
    for (final d in dividers) {
      // Divider.indent is physical-left; in RTL the icon side is the
      // right, so the inset belongs in endIndent (audit).
      expect(d.endIndent, 56);
      expect(d.indent ?? 0, 0);
    }
  });

  testWidgets('large text: badge and PIN segmented stack below the title', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(wrap(const MorePage()));
    await tester.scrollUntilVisible(find.text('فرستنده‌های پیامک'), 300);
    await tester.pumpAndSettle();
    // Badge chip sits under the row title, not squeezing it sideways.
    expect(
      tester.getCenter(find.text('۲ در انتظار')).dy,
      greaterThan(tester.getCenter(find.text('فرستنده‌های پیامک')).dy),
    );

    await tester.pumpWidget(wrap(const SettingsPage()));
    await tester.scrollUntilVisible(find.text('طول رمز قفل'), 300);
    await tester.pumpAndSettle();
    expect(
      tester.getTopLeft(find.byType(SegmentedButton<int>).first).dy,
      greaterThan(tester.getBottomLeft(find.text('طول رمز قفل')).dy - 1),
    );
  });

  testWidgets('text-size choice applies in settings (audit)', (tester) async {
    await tester.pumpWidget(wrap(const SettingsPage()));
    await tester.scrollUntilVisible(find.text('اندازه متن'), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('۲۰۰٪'));
    await tester.pumpAndSettle();
    final scaler = MediaQuery.of(tester.element(find.text('اندازه متن')))
        .textScaler;
    expect(scaler.scale(10), 20);
  });

  testWidgets('PIN length choice reaches the lock page (audit)', (
    tester,
  ) async {
    addTearDown(() => samplePinLength.value = 4);
    await tester.pumpWidget(wrap(const SettingsPage()));
    await tester.scrollUntilVisible(find.text('طول رمز قفل'), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('۶ رقم'));
    await tester.pumpAndSettle();
    expect(samplePinLength.value, 6);

    await tester.pumpWidget(wrap(const PinLockPage()));
    for (final d in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    // Four digits no longer unlock when 6 was chosen.
    expect(find.text('رمز ورود را وارد کنید'), findsOneWidget);
    for (final d in ['۵', '۶']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('رمز ورود را وارد کنید'), findsNothing);
  });

  testWidgets('settings app bar fits title and subtitle at 200% (audit)', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(wrap(const SettingsPage()));
    await tester.pumpAndSettle();
    final bar = tester.widget<AppBar>(find.byType(AppBar));
    expect(bar.toolbarHeight, greaterThan(56));
    expect(
      tester.getBottomLeft(find.text('همه تنظیمات برنامه')).dy,
      lessThanOrEqualTo(tester.getBottomLeft(find.byType(AppBar)).dy),
    );
  });
}
