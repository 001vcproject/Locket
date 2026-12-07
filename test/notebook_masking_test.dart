import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/daftarche/daftarche_page.dart';
import 'package:locket/features/daftarche/notebook_store.dart';
import 'package:locket/features/daftarche/profile_detail_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_backend.dart';
import 'notebook_fakes.dart';

/// Verifies that Notebook secrets (email passwords and Credential
/// values) are masked by default and only revealed by the explicit eye
/// action, one value at a time (R-053, R-054). Masking is a display
/// behaviour on top of encrypted at-rest storage.
void main() {
  late MemoryBackend backend;
  late InMemorySecretVault vault;
  late NotebookStore store;
  String profileId = '';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    backend = MemoryBackend();
    vault = InMemorySecretVault();
    store = NotebookStore(backend: backend, vault: vault);
    final profile = await store.addProfile(
      email: 'meelad@example.com',
      password: 'secret-password',
      description: 'main account',
    );
    profileId = profile.id;
    await store.addCredential(
      profileId: profileId,
      title: 'GitHub PAT',
      value: 'tok_1234567890',
    );
  });

  Future<void> pumpDetail(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: ProfileDetailPage(
            locale: 'en',
            store: store,
            profileId: profileId,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('profile detail has one add-credential action, no FAB', (
    WidgetTester tester,
  ) async {
    // A profile with no credentials yet: the only "Add credential"
    // is the AppBar action; the empty state explains itself and the
    // floating button is gone (owner request 2026-12-07).
    final profile = await store.addProfile(
      email: 'empty@example.com',
      password: 'pw',
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: ProfileDetailPage(
            locale: 'en',
            store: store,
            profileId: profile.id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No credentials yet for this profile.'), findsOneWidget);
    expect(find.text('Add credential'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('profile detail at 320 px uses an icon-only add action', (
    WidgetTester tester,
  ) async {
    // Narrow screens (R-138): the labelled button plus the edit and
    // delete buttons overflowed the AppBar by 34 px at 320 px, so the
    // add action becomes an icon with the same label as its tooltip.
    // It is still the only add action on the page.
    final profile = await store.addProfile(
      email: 'empty@example.com',
      password: 'pw',
    );
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: ProfileDetailPage(
            locale: 'en',
            store: store,
            profileId: profile.id,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add credential'), findsNothing);
    expect(find.byTooltip('Add credential'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile list shows the email but no secret values', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: DaftarchePage(locale: 'en', store: store),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('meelad@example.com'), findsOneWidget);
    expect(find.text('secret-password'), findsNothing);
    expect(find.text('tok_1234567890'), findsNothing);
  });

  testWidgets('email password and credential value are masked by default', (
    WidgetTester tester,
  ) async {
    await pumpDetail(tester);

    // The identity and the credential title are visible...
    expect(find.text('meelad@example.com'), findsOneWidget);
    expect(find.text('GitHub PAT'), findsOneWidget);
    // ...but neither secret value is on screen.
    expect(find.text('secret-password'), findsNothing);
    expect(find.text('tok_1234567890'), findsNothing);
    // Masked values are bullets with a capped length, and both rows
    // offer a reveal action.
    expect(find.text('•' * 10), findsNWidgets(2));
    expect(find.byIcon(Icons.visibility_outlined), findsNWidgets(2));
  });

  testWidgets('the eye action reveals only the chosen secret', (
    WidgetTester tester,
  ) async {
    await pumpDetail(tester);

    // Reveal the email password (the first eye action).
    await tester.tap(find.byIcon(Icons.visibility_outlined).first);
    await tester.pumpAndSettle();

    expect(find.text('secret-password'), findsOneWidget);
    // The credential value stays masked.
    expect(find.text('tok_1234567890'), findsNothing);

    // Reveal the credential value as well.
    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pumpAndSettle();
    expect(find.text('tok_1234567890'), findsOneWidget);

    // Hide again: the secret disappears from the screen.
    await tester.tap(find.byIcon(Icons.visibility_off_outlined).first);
    await tester.pumpAndSettle();
    expect(find.text('secret-password'), findsNothing);
  });
}
