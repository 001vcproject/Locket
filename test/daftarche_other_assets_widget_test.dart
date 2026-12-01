import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/theme/app_theme.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:locket/features/daftarche/daftarche_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(body: page),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('DaftarchePage', () {
    testWidgets('empty state offers adding the first entry',
        (WidgetTester tester) async {
      await pumpPage(tester, const DaftarchePage(locale: 'en'));

      expect(find.text('No entries yet.'), findsOneWidget);
      expect(find.text('Add entry'), findsOneWidget);
    });

    testWidgets('add sheet validates the service field, then saves',
        (WidgetTester tester) async {
      await pumpPage(tester, const DaftarchePage(locale: 'en'));

      await tester.tap(find.text('Add entry'));
      await tester.pumpAndSettle();
      expect(find.text('New entry'), findsOneWidget);

      // Saving with an empty service shows a validation message.
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('This field is required.'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Service'),
        'Gmail',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email / Username'),
        'meelad@example.com',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Gmail'), findsOneWidget);
      expect(find.text('meelad@example.com'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(prefs.getString('daftarche_entries')!);
      expect(saved.first['service'], 'Gmail');
    });

    testWidgets('search filters by service or username',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'daftarche_entries': jsonEncode([
          {
            'service': 'Gmail',
            'username': 'meelad@example.com',
            'password': 'secret1',
            'token': '',
            'notes': '',
          },
          {
            'service': 'GitHub',
            'username': 'octocat',
            'password': 'secret2',
            'token': '',
            'notes': '',
          },
        ]),
      });
      await pumpPage(tester, const DaftarchePage(locale: 'en'));

      expect(find.text('Gmail'), findsOneWidget);
      expect(find.text('GitHub'), findsOneWidget);

      await tester.enterText(
        find.byType(TextField).first,
        'github',
      );
      await tester.pumpAndSettle();

      expect(find.text('Gmail'), findsNothing);
      expect(find.text('GitHub'), findsOneWidget);
    });
  });

  group('OtherAssetsPage', () {
    testWidgets('empty state offers adding the first asset',
        (WidgetTester tester) async {
      await pumpPage(tester, const OtherAssetsPage(locale: 'en'));

      expect(find.text('No assets yet.'), findsOneWidget);
      expect(find.text('Add asset'), findsOneWidget);
    });

    testWidgets('add sheet validates the amount, then saves',
        (WidgetTester tester) async {
      await pumpPage(tester, const OtherAssetsPage(locale: 'en'));

      await tester.tap(find.text('Add asset'));
      await tester.pumpAndSettle();
      expect(find.text('New asset'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount (Toman)'),
        'not-a-number',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid amount.'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'),
        'Wallet',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount (Toman)'),
        '50000',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('Wallet'), findsOneWidget);
      expect(find.text('۵۰٬۰۰۰ تومان'), findsWidgets);
      final prefs = await SharedPreferences.getInstance();
      final saved = jsonDecode(prefs.getString('other_assets')!);
      expect(saved.first['name'], 'Wallet');
      expect(saved.first['amount'], 50000);
    });
  });
}
