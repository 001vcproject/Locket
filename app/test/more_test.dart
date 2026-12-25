import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/features/lock.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/features/more.dart';

import 'lock_test_support.dart';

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
    // Restore the shared sample value for other tests (audit).
    fingerprintFallbackSetting.value = before.first;
  });

  testWidgets('more placeholder rows navigate', (tester) async {
    await tester.pumpWidget(wrap(const MorePage()));
    await tester.tap(find.text('اعلان‌ها'));
    await tester.pumpAndSettle();
    // Real notifications center (phase-5 audit): honest empty
    // state, no sample notifications.
    expect(find.textContaining('اعلانی نیست'), findsOneWidget);
    expect(find.textContaining('داده نمونه'), findsNothing);
  });

  testWidgets('row dividers indent from the leading (right) edge in RTL', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(const MorePage()));
    final dividers = tester.widgetList<Divider>(find.byType(Divider));
    expect(dividers, isNotEmpty);
    for (final d in dividers) {
      // Divider.indent is the start edge, which is the icon (right)
      // side in RTL; endIndent put the gap on the chevron side and
      // ran the line under the icon to the card edge (audit,
      // prototype grouped lists inset from the leading edge).
      expect(d.indent, 56);
      expect(d.endIndent ?? 0, 0);
    }
  });

  testWidgets('large text: badge and PIN segmented stack below the title', (
    tester,
  ) async {
    // Real pending-sender badge (step 5.3); set it for layout.
    pendingSmsSenders.value = 2;
    addTearDown(() => pendingSmsSenders.value = 0);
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
    addTearDown(() => textScalePercentSetting.value = null);
    await tester.pumpWidget(wrap(const SettingsPage()));
    await tester.scrollUntilVisible(find.text('اندازه متن'), 300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('۲۰۰٪'));
    await tester.pumpAndSettle();
    final scaler = MediaQuery.of(tester.element(find.text('اندازه متن')))
        .textScaler;
    expect(scaler.scale(10), 20);
  });

  testWidgets('six-digit PIN lock needs all six digits (step 4.2)', (
    tester,
  ) async {
    final service = testLockService(MemorySecureStore());
    await service.setupPin('123456');
    await tester.pumpWidget(
      wrap(
        PinLockPage(
          onboardingGate: false,
          lockService: service,
          openDatabase: (_) async => LocketDatabase.memory(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('رمز ورود را وارد کنید'), findsOneWidget);
    for (final d in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(d));
      await tester.pump();
    }
    // Four digits do not unlock a six-digit PIN.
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
    // Real pending-sender badge (step 5.3); set it for layout.
    pendingSmsSenders.value = 2;
    addTearDown(() => pendingSmsSenders.value = 0);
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

  testWidgets('badges are soft pills, not grey chips (audit)', (tester) async {
    pendingSmsSenders.value = 2;
    addTearDown(() => pendingSmsSenders.value = 0);
    await tester.pumpWidget(wrap(const MorePage()));
    expect(find.byType(Chip), findsNothing);
    final badge = tester.widget<Text>(find.text('۲ مورد'));
    expect(badge.style?.color, LocketColors.danger);
    await tester.scrollUntilVisible(find.text('۲ در انتظار'), 300);
    final attention = tester.widget<Text>(find.text('۲ در انتظار'));
    expect(attention.style?.color, LocketColors.warning);
  });

  test('card theme has no default margin (audit)', () {
    expect(locketTheme().cardTheme.margin, EdgeInsets.zero);
  });

  testWidgets('audit: reduce transparency/motion toggles take effect', (
    tester,
  ) async {
    reduceTransparencySetting.value = false;
    reduceMotionSetting.value = false;
    addTearDown(() {
      reduceTransparencySetting.value = false;
      reduceMotionSetting.value = false;
    });
    await tester.pumpWidget(wrap(const SettingsPage()));
    await tester.scrollUntilVisible(find.text('کاهش شفافیت'), 300);
    await tester.ensureVisible(find.text('کاهش شفافیت'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('کاهش شفافیت'));
    await tester.pumpAndSettle();
    expect(reduceTransparencySetting.value, isTrue);
    await tester.ensureVisible(find.text('کاهش حرکت'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('کاهش حرکت'));
    await tester.pumpAndSettle();
    expect(reduceMotionSetting.value, isTrue);
  });

  testWidgets('audit: settings choices survive leaving Settings', (
    tester,
  ) async {
    addTearDown(() {
      fingerprintFallbackSetting.value = true;
      textScalePercentSetting.value = null;
    });
    await tester.pumpWidget(wrap(const MorePage()));
    await tester.tap(find.text('تنظیمات'));
    await tester.pumpAndSettle();
    // Fingerprint off, text size 160%.
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);
    await tester.scrollUntilVisible(find.text('اندازه متن'), 300);
    await tester.ensureVisible(find.text('۱۶۰٪'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('۱۶۰٪'));
    await tester.pumpAndSettle();
    // Leave and re-enter: neither choice may reset (audit).
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تنظیمات'));
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(find.byType(Switch).first).value, isFalse);
    await tester.scrollUntilVisible(find.text('اندازه متن'), 300);
    await tester.pumpAndSettle();
    final scaler = MediaQuery.of(tester.element(find.text('اندازه متن')))
        .textScaler;
    expect(scaler.scale(10), 16);
  });
}
