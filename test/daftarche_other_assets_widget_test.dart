import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:locket/features/daftarche/daftarche_page.dart';
import 'package:locket/features/daftarche/notebook_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_backend.dart';
import 'vault_mock.dart';
import 'notebook_fakes.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // A persisting vault fake (see vault_mock.dart): on Windows the
    // store encrypts, and without a vault the key read stalls the
    // save under fake async, so the write never lands.
    fakeVault.clear();
    installPersistingVaultMock();
  });

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(body: page),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('DaftarchePage (Notebook)', () {
    testWidgets('empty state offers adding the first profile', (
      WidgetTester tester,
    ) async {
      await pumpPage(
        tester,
        DaftarchePage(
          locale: 'en',
          store: NotebookStore(
            backend: MemoryBackend(),
            vault: InMemorySecretVault(),
          ),
        ),
      );

      expect(find.text('No email profiles yet.'), findsOneWidget);
      expect(find.text('Add profile'), findsOneWidget);
      // One add action only (owner request 2026-12-07): the header
      // button. The empty state must not offer it a second time, and
      // there is no floating button anymore.
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('the profile sheet validates the email, then saves', (
      WidgetTester tester,
    ) async {
      await pumpPage(
        tester,
        DaftarchePage(
          locale: 'en',
          store: NotebookStore(
            backend: MemoryBackend(),
            vault: InMemorySecretVault(),
          ),
        ),
      );

      await tester.tap(find.text('Add profile'));
      await tester.pumpAndSettle();
      expect(find.text('New profile'), findsOneWidget);

      // Saving with an empty email shows a validation message.
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('This field is required.'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'meelad@example.com',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email password'),
        'email-secret',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.text('meelad@example.com'), findsOneWidget);
      // The password is never rendered on the list page.
      expect(find.text('email-secret'), findsNothing);
    });

    testWidgets('search filters by email, description or credential title', (
      WidgetTester tester,
    ) async {
      final backend = MemoryBackend();
      final vault = InMemorySecretVault();
      final store = NotebookStore(backend: backend, vault: vault);
      final first = await store.addProfile(
        email: 'meelad@example.com',
        description: 'personal',
      );
      await store.addCredential(
        profileId: first.id,
        title: 'GitHub PAT',
        value: 'tok',
      );
      await store.addProfile(email: 'work@company.com');

      await pumpPage(tester, DaftarchePage(locale: 'en', store: store));

      expect(find.text('meelad@example.com'), findsOneWidget);
      expect(find.text('work@company.com'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, 'github');
      await tester.pumpAndSettle();

      expect(find.text('meelad@example.com'), findsOneWidget);
      expect(find.text('work@company.com'), findsNothing);
    });
  });

  group('OtherAssetsPage', () {
    testWidgets('empty state offers adding the first asset', (
      WidgetTester tester,
    ) async {
      await pumpPage(tester, const OtherAssetsPage(locale: 'en'));

      expect(find.text('No assets yet.'), findsOneWidget);
      expect(find.text('Add asset'), findsOneWidget);
      // One add action only (owner request 2026-12-07): the header
      // button. The empty state must not offer it a second time, and
      // there is no floating button anymore.
      expect(find.byType(FloatingActionButton), findsNothing);
    });

    testWidgets('add sheet validates the amount, then saves', (
      WidgetTester tester,
    ) async {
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
      expect(find.text('50,000 Toman'), findsWidgets);
      // Read through the store: on Windows the raw value is encrypted
      // (S-S7), so the JSON is only visible through JsonStore.
      final saved = await JsonStore().loadList('other_assets');
      expect(saved.first['name'], 'Wallet');
      expect(saved.first['amount'], 50000);
    });
  });
}
