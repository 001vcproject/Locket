import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/daftarche/daftarche_page.dart';
import 'package:locket/features/daftarche/notebook_store.dart';
import 'package:material_ui/material_ui.dart';

import 'memory_backend.dart';
import 'notebook_fakes.dart';

/// R-096 (U-S04): the Notebook credential count is plural-aware in
/// English ("1 credential" / "2 credentials"); Persian uses the same
/// word either way, so it stays as-is.
void main() {
  Future<NotebookStore> seededStore({required int credentials}) async {
    final store = NotebookStore(
      backend: MemoryBackend(),
      vault: InMemorySecretVault(),
    );
    final profile = await store.addProfile(
      email: 'meelad@example.com',
      description: '',
    );
    for (var i = 0; i < credentials; i++) {
      await store.addCredential(
        profileId: profile.id,
        title: 'Credential ${i + 1}',
        value: 'secret',
      );
    }
    return store;
  }

  Future<void> pumpPage(
    WidgetTester tester,
    NotebookStore store,
    String locale,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        locale: Locale(locale),
        home: Scaffold(
          body: DaftarchePage(locale: locale, store: store),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('one credential reads "1 credential" in English',
      (tester) async {
    await pumpPage(tester, await seededStore(credentials: 1), 'en');
    expect(find.text('1 credential'), findsOneWidget);
    expect(find.text('1 credentials'), findsNothing);
  });

  testWidgets('two credentials read "2 credentials" in English',
      (tester) async {
    await pumpPage(tester, await seededStore(credentials: 2), 'en');
    expect(find.text('2 credentials'), findsOneWidget);
  });

  testWidgets('Persian keeps one word for one credential',
      (tester) async {
    await pumpPage(tester, await seededStore(credentials: 1), 'fa');
    expect(find.text('۱ اعتبارنامه'), findsOneWidget);
  });
}
