import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/daftarche/daftarche_page.dart';
import 'package:locket/features/daftarche/notebook_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_backend.dart';
import 'notebook_fakes.dart';

/// Widget tests for the redesigned Notebook flows (R-053, R-054):
/// profile list and detail, the profile sheet with validation and
/// duplicate prevention, credentials with preset and custom titles,
/// the preset manager, preset independence, and copy-without-reveal.
void main() {
  late MemoryBackend backend;
  late InMemorySecretVault vault;
  late NotebookStore store;
  String? clipboard;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    backend = MemoryBackend();
    vault = InMemorySecretVault();
    store = NotebookStore(backend: backend, vault: vault);
    clipboard = null;
  });

  /// Mocks the clipboard channel so copy actions can be verified
  /// without platform plugins.
  void mockClipboard(WidgetTester tester) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map;
            clipboard = args['text'] as String?;
          }
          return null;
        });
  }

  Future<void> pumpList(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: DaftarchePage(locale: 'en', store: store),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('empty state offers adding the first profile', (
    WidgetTester tester,
  ) async {
    await pumpList(tester);

    expect(find.text('No email profiles yet.'), findsOneWidget);
    expect(find.text('Add profile'), findsOneWidget);
  });

  testWidgets('adding a profile requires a valid email', (
    WidgetTester tester,
  ) async {
    await pumpList(tester);

    await tester.tap(find.text('Add profile'));
    await tester.pumpAndSettle();
    expect(find.text('New profile'), findsOneWidget);

    // Empty email is rejected.
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('This field is required.'), findsOneWidget);

    // A malformed email is rejected.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'not-an-email',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address.'), findsOneWidget);

    // A valid email saves and shows the card.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'meelad@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Description'),
      'Main email',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('meelad@example.com'), findsOneWidget);
    expect(find.text('Main email'), findsOneWidget);
    final profiles = await store.loadProfiles();
    expect(profiles, hasLength(1));
    expect(profiles.first.email, 'meelad@example.com');
  });

  testWidgets('a duplicate normalized email is rejected with a message', (
    WidgetTester tester,
  ) async {
    await store.addProfile(email: 'meelad@example.com');
    await pumpList(tester);

    await tester.tap(find.text('Add profile'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'Meelad@Example.com',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      find.text('A profile for this email already exists.'),
      findsOneWidget,
    );
    // The sheet stays open; cancel it.
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await store.loadProfiles(), hasLength(1));
  });

  testWidgets('tapping a profile opens its detail page', (
    WidgetTester tester,
  ) async {
    final profile = await store.addProfile(
      email: 'meelad@example.com',
      password: 'pw',
      description: 'Main email',
    );
    await store.addCredential(
      profileId: profile.id,
      title: 'GitHub PAT',
      value: 'tok',
    );
    await pumpList(tester);

    await tester.tap(find.text('meelad@example.com'));
    await tester.pumpAndSettle();

    expect(find.text('Profile'), findsOneWidget);
    expect(find.text('meelad@example.com'), findsOneWidget);
    expect(find.text('Email password'), findsOneWidget);
    expect(find.text('GitHub PAT'), findsOneWidget);
  });

  testWidgets('a credential can be added with a preset title', (
    WidgetTester tester,
  ) async {
    final profile = await store.addProfile(email: 'meelad@example.com');
    await pumpList(tester);

    await tester.tap(find.text('meelad@example.com'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add credential'));
    await tester.pumpAndSettle();
    expect(find.text('New credential'), findsOneWidget);

    // Pick the preset title from the catalog.
    await tester.tap(find.byTooltip('Choose from presets'));
    await tester.pumpAndSettle();
    expect(find.text('Preset titles'), findsOneWidget);
    await tester.tap(find.text('GitHub PAT').last);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Value'),
      'ghp_example_token',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('GitHub PAT'), findsOneWidget);
    final credentials = await store.credentialsOf(profile.id);
    expect(credentials, hasLength(1));
    expect(credentials.first.title, 'GitHub PAT');
    expect(
      await store.readCredentialValue(credentials.first.id),
      'ghp_example_token',
    );
  });

  testWidgets('a credential can be added with a custom title', (
    WidgetTester tester,
  ) async {
    await store.addProfile(email: 'meelad@example.com');
    await pumpList(tester);

    await tester.tap(find.text('meelad@example.com'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add credential'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Title'),
      'DeepSeek API Key',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Value'),
      'sk-example',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('DeepSeek API Key'), findsOneWidget);
  });

  testWidgets('the credential sheet validates title and value', (
    WidgetTester tester,
  ) async {
    final profile = await store.addProfile(email: 'meelad@example.com');
    await pumpList(tester);

    await tester.tap(find.text('meelad@example.com'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add credential'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('This field is required.'), findsNWidgets(2));

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Title'),
      'Only title',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('This field is required.'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await store.credentialsOf(profile.id), isEmpty);
  });

  testWidgets('duplicate credential titles are allowed', (
    WidgetTester tester,
  ) async {
    final profile = await store.addProfile(email: 'meelad@example.com');
    await store.addCredential(
      profileId: profile.id,
      title: 'Access Token',
      value: 'one',
    );
    await pumpList(tester);

    await tester.tap(find.text('meelad@example.com'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add credential'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Title'),
      'Access Token',
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Value'), 'two');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Access Token'), findsNWidgets(2));
    final credentials = await store.credentialsOf(profile.id);
    expect(credentials, hasLength(2));
  });

  testWidgets('copying a secret does not reveal it on screen', (
    WidgetTester tester,
  ) async {
    mockClipboard(tester);
    final profile = await store.addProfile(
      email: 'meelad@example.com',
      password: 'email-secret',
    );
    await store.addCredential(
      profileId: profile.id,
      title: 'GitHub PAT',
      value: 'ghp_secret',
    );
    await pumpList(tester);

    await tester.tap(find.text('meelad@example.com'));
    await tester.pumpAndSettle();

    // Copy the credential value (the last copy action on the page).
    await tester.tap(find.byTooltip('Copy value').last);
    await tester.pumpAndSettle();

    // The clipboard holds the secret...
    expect(clipboard, 'ghp_secret');
    // ...but the screen still shows only the mask.
    expect(find.text('ghp_secret'), findsNothing);
    expect(find.text('•' * 10), findsNWidgets(2));
    // Let the clipboard auto-clear timer (S-S3) fire.
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('preset manager can add, rename and remove presets', (
    WidgetTester tester,
  ) async {
    await store.addProfile(email: 'meelad@example.com');
    await pumpList(tester);

    await tester.tap(find.text('meelad@example.com'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Manage presets'));
    await tester.pumpAndSettle();

    // Add a preset. The store is the source of truth here: the new
    // preset is appended at the end of the catalog and that row can
    // sit below the sheet's visible area.
    await tester.enterText(
      find.widgetWithText(TextField, 'Preset title'),
      'OpenAI API Key',
    );
    await tester.tap(find.byTooltip('Add preset'));
    await tester.pumpAndSettle();
    expect(
      (await store.loadPresets()).any((p) => p.title == 'OpenAI API Key'),
      isTrue,
    );

    // Rename the first preset (a fully visible row).
    await tester.tap(find.byTooltip('Rename preset').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'GitHub Main');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('GitHub Main'), findsOneWidget);
    expect(
      (await store.loadPresets()).any((p) => p.title == 'GitHub PAT'),
      isFalse,
    );

    // Remove the renamed preset; the confirm dialog explains that
    // saved credentials keep their titles.
    await tester.tap(find.byTooltip('Remove preset').first);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Credentials already saved with this title'),
      findsOneWidget,
    );
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('GitHub Main'), findsNothing);

    final presets = await store.loadPresets();
    expect(presets.any((p) => p.title == 'GitHub Main'), isFalse);
    // The added preset is untouched by the rename and removal.
    expect(presets.any((p) => p.title == 'OpenAI API Key'), isTrue);
  });

  testWidgets('renaming a preset never renames a saved credential', (
    WidgetTester tester,
  ) async {
    final profile = await store.addProfile(email: 'meelad@example.com');
    await store.addCredential(
      profileId: profile.id,
      title: 'GitHub PAT',
      value: 'tok',
    );
    await pumpList(tester);

    await tester.tap(find.text('meelad@example.com'));
    await tester.pumpAndSettle();
    expect(find.text('GitHub PAT'), findsOneWidget);

    await tester.tap(find.byTooltip('Manage presets'));
    await tester.pumpAndSettle();

    // Rename the GitHub PAT preset (the first row of the seeded
    // catalog order).
    await tester.tap(find.byTooltip('Rename preset').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'GitHub Token');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // The preset row in the manager changed...
    expect(find.text('GitHub Token'), findsOneWidget);
    // ...but the saved credential card still shows the old title.
    expect(find.text('GitHub PAT'), findsOneWidget);

    // Remove the preset entirely: the credential is still there.
    await tester.tap(find.byTooltip('Remove preset').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('GitHub Token'), findsNothing);
    expect(find.text('GitHub PAT'), findsOneWidget);

    // Close the manager sheet.
    await tester.tap(find.byTooltip('Cancel').first);
    await tester.pumpAndSettle();
    expect(find.text('GitHub PAT'), findsOneWidget);
    final credentials = await store.credentialsOf(profile.id);
    expect(credentials.first.title, 'GitHub PAT');
    expect(await store.readCredentialValue(credentials.first.id), 'tok');
  });

  testWidgets('deleting a profile confirms and removes it and its data', (
    WidgetTester tester,
  ) async {
    final profile = await store.addProfile(
      email: 'meelad@example.com',
      password: 'pw',
    );
    await store.addCredential(
      profileId: profile.id,
      title: 'GitHub PAT',
      value: 'tok',
    );
    await pumpList(tester);

    await tester.tap(find.text('meelad@example.com'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete profile'));
    await tester.pumpAndSettle();

    expect(find.text('Delete profile'), findsOneWidget);
    expect(
      find.textContaining('deletes the profile and all of its credentials'),
      findsOneWidget,
    );
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    // Back on the list, the profile is gone.
    expect(find.text('No email profiles yet.'), findsOneWidget);
    expect(await store.loadProfiles(), isEmpty);
    expect(await store.loadCredentials(), isEmpty);
    expect(vault.values, isEmpty);
  });

  testWidgets('deleting a credential offers undo and puts it back (U-N1)', (
    WidgetTester tester,
  ) async {
    final profile = await store.addProfile(
      email: 'meelad@example.com',
      password: 'pw',
    );
    await store.addCredential(
      profileId: profile.id,
      title: 'GitHub PAT',
      value: 'tok',
    );
    await pumpList(tester);

    await tester.tap(find.text('meelad@example.com'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Credential deleted.'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(await store.loadCredentials(), isEmpty);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text('GitHub PAT'), findsOneWidget);
    expect(await store.loadCredentials(), hasLength(1));
    // Drain the undo snackbar timer.
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('deleting a profile offers undo and puts it back (U-N1)', (
    WidgetTester tester,
  ) async {
    final profile = await store.addProfile(
      email: 'meelad@example.com',
      password: 'pw',
    );
    await store.addCredential(
      profileId: profile.id,
      title: 'GitHub PAT',
      value: 'tok',
    );
    await pumpList(tester);

    await tester.tap(find.text('meelad@example.com'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete profile'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    // Back on the list, with the undo offered there.
    expect(find.text('Profile deleted.'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(await store.loadProfiles(), isEmpty);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text('meelad@example.com'), findsOneWidget);
    expect(await store.loadProfiles(), hasLength(1));
    expect(await store.loadCredentials(), hasLength(1));
    // Drain the undo snackbar timer.
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('editing a profile can remove the saved password', (
    WidgetTester tester,
  ) async {
    final profile = await store.addProfile(
      email: 'meelad@example.com',
      password: 'pw',
    );
    await pumpList(tester);

    await tester.tap(find.text('meelad@example.com'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit profile'));
    await tester.pumpAndSettle();

    expect(find.text('Edit profile'), findsOneWidget);
    expect(
      find.text('Leave empty to keep the saved password.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Remove saved password'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(await store.readProfilePassword(profile.id), isNull);
    expect((await store.loadProfiles()).first.hasPassword, isFalse);
  });

  testWidgets('search filters profiles by email, description and title', (
    WidgetTester tester,
  ) async {
    final gmail = await store.addProfile(
      email: 'meelad@example.com',
      description: 'personal',
    );
    await store.addCredential(
      profileId: gmail.id,
      title: 'GitHub PAT',
      value: 'tok',
    );
    await store.addProfile(email: 'work@company.com');
    await pumpList(tester);

    expect(find.text('meelad@example.com'), findsOneWidget);
    expect(find.text('work@company.com'), findsOneWidget);

    // Each query runs on a freshly pumped page, matching how a user
    // types one query at a time.
    await tester.enterText(find.byType(TextField).first, 'github');
    await tester.pumpAndSettle();
    expect(find.text('meelad@example.com'), findsOneWidget);
    expect(find.text('work@company.com'), findsNothing);

    // Release the field focus before re-pumping, so the framework
    // tears the previous tree down cleanly.
    tester.binding.focusManager.primaryFocus?.unfocus();
    await pumpList(tester);
    await tester.enterText(find.byType(TextField).first, 'company');
    await tester.pumpAndSettle();
    expect(find.text('meelad@example.com'), findsNothing);
    expect(find.text('work@company.com'), findsOneWidget);

    tester.binding.focusManager.primaryFocus?.unfocus();
    await pumpList(tester);
    await tester.enterText(find.byType(TextField).first, 'personal');
    await tester.pumpAndSettle();
    expect(find.text('meelad@example.com'), findsOneWidget);
    expect(find.text('work@company.com'), findsNothing);
  });
}
