import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:locket/main.dart';

/// The 320 px navigation bar (docs/audits/AUDIT_R077.md bottom-navigation
/// assessment; Round 4 re-audit): the longest labels ("Accounting",
/// 10 chars, and Persian "حسابداری") sit in the 64 px slot a
/// five-destination bar gives each label at 320 px wide, and the
/// bar had no overflow protection verified from code alone. These
/// tests pump the real shell at 320x640 in both locales and fail on
/// any overflow exception. R-121: the destinations are Dashboard /
/// Accounting / Reminders / Vault / More — only the bar labels are
/// checked here; Notebook and Authenticator live inside the Vault
/// tab (vault_page_test covers their segment).
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (MethodCall call) async => null,
    );
  });

  for (final entry in [
    (
      'en',
      ['Dashboard', 'Accounting', 'Reminders', 'Vault', 'More'],
    ),
    (
      'fa',
      ['داشبورد', 'حسابداری', 'یادآورها', 'گاوصندوق', 'بیشتر'],
    ),
  ]) {
    testWidgets(
        'navigation bar at 320x640 (${entry.$1}) renders without overflow',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MyApp(initialLocale: entry.$1));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final label in entry.$2) {
        expect(find.text(label), findsWidgets);
      }
    });
  }
}
