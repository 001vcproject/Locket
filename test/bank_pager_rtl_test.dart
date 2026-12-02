import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/theme/app_theme.dart';
import 'package:locket/features/accounting/bank_accounts_page.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:locket/core/theme/app_spacing.dart' show AppLayout;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notebook_fakes.dart';

/// Verifies that the bank account swipe pager is preserved and stays
/// RTL-aware (R-030, R-052 section D), and that its pager indicator
/// reads correctly in both languages.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'bank_accounts':
          '[{"bankName":"Mellat","cardNumber":"6037991123456789","accountNumber":"","iban":"","balanceToman":1200000,"id":"a1"},'
          '{"bankName":"Tejarat","cardNumber":"6037999999999999","accountNumber":"","iban":"","balanceToman":500000,"id":"a2"}]',
    });
  });

  Future<void> pumpPager(
    WidgetTester tester,
    Size size,
    String locale,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: BankAccountsPage(
            locale: locale,
            cvvStore: CvvStore(vault: InMemorySecretVault()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the pager keeps its reverse (RTL) page direction',
      (WidgetTester tester) async {
    await pumpPager(tester, const Size(400, 900), 'en');

    final pageView = tester.widget<PageView>(find.byType(PageView));
    // R-030: the pager direction matches the right-to-left page
    // direction, so the pager is always reversed.
    expect(pageView.reverse, isTrue);
    expect(find.text('Mellat'), findsWidgets);
    // The pager indicator shows the first page of two.
    expect(find.text('1 / 2'), findsOneWidget);
  });

  testWidgets('Persian pager indicator uses Persian digits',
      (WidgetTester tester) async {
    await pumpPager(tester, const Size(400, 900), 'fa');

    expect(find.text('۱ / ۲'), findsOneWidget);
    expect(find.text('1 / 2'), findsNothing);
  });

  testWidgets('a right drag advances to the second account',
      (WidgetTester tester) async {
    await pumpPager(tester, const Size(400, 900), 'en');

    // The reversed (RTL-aware) pager moves forward on a right drag:
    // the next card waits on the left side, as R-030 requires.
    await tester.drag(find.byType(PageView), const Offset(300, 0));
    await tester.pumpAndSettle();

    expect(find.text('Tejarat'), findsWidgets);
    expect(find.text('2 / 2'), findsOneWidget);
  });

  testWidgets('on a wide window the pager card stays within its'
      ' maximum width', (WidgetTester tester) async {
    await pumpPager(tester, const Size(1280, 800), 'en');

    final pageView = tester.widget<PageView>(find.byType(PageView));
    expect(pageView.reverse, isTrue);
    // The pager never stretches across the whole desktop window; it is
    // capped by AppLayout.maxPagerCardWidth.
    final box = tester.renderObject<RenderBox>(
      find.ancestor(
        of: find.byType(PageView),
        matching: find.byType(ConstrainedBox),
      ).first,
    );
    expect(
      box.size.width,
      lessThanOrEqualTo(AppLayout.maxPagerCardWidth),
    );
  });
}
