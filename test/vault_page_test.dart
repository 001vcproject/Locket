import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/vault/vault_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The Vault tab (R-121): Notebook and Authenticator under one tab,
/// switched by a segmented control, both kept mounted so switching
/// never loses their state.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // flutter_secure_storage has no test implementation; answer its
    // method channel so the Authenticator store resolves.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (MethodCall call) async => null,
    );
  });

  Future<void> pumpVault(
    WidgetTester tester, {
    int initialSegment = 0,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          // isActive: false — the Authenticator's refresh ticker
          // runs only while the tab is active, and pumpAndSettle
          // never settles while a periodic timer is running.
          body: VaultPage(
            locale: 'en',
            initialSegment: initialSegment,
            isActive: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows the Notebook segment first', (WidgetTester tester) async {
    await pumpVault(tester);

    // The segmented control labels both children.
    expect(
      find.descendant(
        of: find.byType(SegmentedButton<int>),
        matching: find.text('Notebook'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(SegmentedButton<int>),
        matching: find.text('Authenticator'),
      ),
      findsOneWidget,
    );
    // The Notebook page header is visible; the Authenticator page
    // header is mounted but offstage.
    expect(find.text('Notebook').hitTestable(), findsNWidgets(2));
    expect(find.text('Authenticator').hitTestable(), findsOneWidget);
  });

  testWidgets('tapping Authenticator switches the visible child',
      (WidgetTester tester) async {
    await pumpVault(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(SegmentedButton<int>),
        matching: find.text('Authenticator'),
      ),
    );
    await tester.pumpAndSettle();

    // Now the Authenticator page header is visible and the Notebook
    // page header is offstage.
    expect(find.text('Authenticator').hitTestable(), findsNWidgets(2));
    expect(find.text('Notebook').hitTestable(), findsOneWidget);
  });

  testWidgets('initialSegment opens on the Authenticator',
      (WidgetTester tester) async {
    await pumpVault(tester, initialSegment: 1);

    expect(find.text('Authenticator').hitTestable(), findsNWidgets(2));
    expect(find.text('Notebook').hitTestable(), findsOneWidget);
  });
}
