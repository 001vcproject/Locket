import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/daftarche/notebook_models.dart';
import 'package:locket/features/daftarche/notebook_store.dart';
import 'package:locket/features/daftarche/secret_vault.dart';

import 'memory_backend.dart';
import 'notebook_fakes.dart';

/// Unit tests for the redesigned Notebook store (R-053, R-054):
/// profiles, credentials, the preset catalog, secret handling and the
/// legacy migration. Every test runs against in-memory fakes, so no
/// platform storage is involved.
void main() {
  late MemoryBackend backend;
  late InMemorySecretVault vault;
  late NotebookStore store;

  setUp(() {
    backend = MemoryBackend();
    vault = InMemorySecretVault();
    store = NotebookStore(backend: backend, vault: vault);
  });

  group('preset catalog', () {
    test('seeds the exact approved initial titles on first use', () async {
      await store.ensurePresetsSeeded();
      final presets = await store.loadPresets();
      expect(
        presets.map((p) => p.title).toList(),
        initialPresetTitles,
      );
    });

    test('seeded catalog covers every approved group title', () async {
      await store.ensurePresetsSeeded();
      final presets = await store.loadPresets();
      final titles = presets.map((p) => p.title).toSet();
      const approved = [
        'GitHub PAT',
        'SSH Private Key',
        'Publishable / Anon Key',
        'Secret / Service Role Key',
        'Database Password',
        'Access Token',
        'Project URL',
        'Project ID',
        'Team ID',
        'Personal Access Token',
        'Site ID',
        'API Key',
        'AI Provider API Key',
      ];
      for (final title in approved) {
        expect(titles.contains(title), isTrue,
            reason: 'missing preset: $title');
      }
    });

    test('does not reseed after the user removed all presets', () async {
      await store.ensurePresetsSeeded();
      final presets = await store.loadPresets();
      for (final preset in presets) {
        await store.removePreset(preset.id);
      }
      // Simulate a later start.
      await store.ensurePresetsSeeded();
      expect(await store.loadPresets(), isEmpty);
    });

    test('add, rename and remove presets work', () async {
      await store.ensurePresetsSeeded();
      await store.addPreset('OpenAI API Key');
      var presets = await store.loadPresets();
      expect(presets.last.title, 'OpenAI API Key');

      await store.renamePreset(presets.last.id, 'Gemini API Key');
      presets = await store.loadPresets();
      expect(presets.last.title, 'Gemini API Key');
      expect(presets.any((p) => p.title == 'OpenAI API Key'), isFalse);

      await store.removePreset(presets.last.id);
      presets = await store.loadPresets();
      expect(presets.any((p) => p.title == 'Gemini API Key'), isFalse);
    });

    test('rejects duplicate preset titles case-insensitively', () async {
      await store.ensurePresetsSeeded();
      await expectLater(store.addPreset('github pat'),
          throwsA(isA<DuplicatePresetException>()));
      await expectLater(store.addPreset('GitHub PAT'),
          throwsA(isA<DuplicatePresetException>()));
    });
  });

  group('profiles', () {
    test('create, read, update and delete a profile', () async {
      final profile = await store.addProfile(
        email: 'Meelad@Example.com',
        description: 'Main email',
      );
      var profiles = await store.loadProfiles();
      expect(profiles, hasLength(1));
      expect(profiles.first.email, 'Meelad@Example.com');
      expect(profiles.first.description, 'Main email');
      expect(profiles.first.hasPassword, isFalse);

      await store.updateProfile(
        id: profile.id,
        email: 'meelad2@example.com',
        description: 'Updated',
      );
      profiles = await store.loadProfiles();
      expect(profiles.first.email, 'meelad2@example.com');
      expect(profiles.first.description, 'Updated');

      await store.deleteProfile(profile.id);
      expect(await store.loadProfiles(), isEmpty);
    });

    test('prevents duplicate profiles for the same normalized email',
        () async {
      await store.addProfile(email: 'meelad@example.com');
      await expectLater(
        store.addProfile(email: '  Meelad@Example.com  '),
        throwsA(isA<DuplicateProfileException>()),
      );
      expect(await store.loadProfiles(), hasLength(1));
    });

    test('updateProfile cannot collide with another profile email',
        () async {
      final first = await store.addProfile(email: 'a@example.com');
      await store.addProfile(email: 'b@example.com');
      await expectLater(
        store.updateProfile(id: first.id, email: 'B@Example.com'),
        throwsA(isA<DuplicateProfileException>()),
      );
    });

    test('optional email password is stored only in the secret vault',
        () async {
      final profile = await store.addProfile(
        email: 'meelad@example.com',
        password: 'email-secret',
      );
      expect(profile.hasPassword, isTrue);
      // The JSON structure never contains the password.
      final rawLists = backend.lists[NotebookStore.profilesKey]!;
      expect(
        rawLists.map((e) => e.values).expand((v) => v),
        isNot(contains('email-secret')),
      );
      // The vault holds it, readable only on request.
      final stored = await store.readProfilePassword(profile.id);
      expect(stored, 'email-secret');
      expect(
        vault.values[store.profileSecretKey(profile.id)],
        'email-secret',
      );
    });

    test('password can be replaced and removed', () async {
      final profile = await store.addProfile(
        email: 'meelad@example.com',
        password: 'old-secret',
      );
      await store.updateProfile(id: profile.id, password: 'new-secret');
      expect(await store.readProfilePassword(profile.id), 'new-secret');

      await store.updateProfile(id: profile.id, password: '');
      expect(await store.readProfilePassword(profile.id), isNull);
      final profiles = await store.loadProfiles();
      expect(profiles.first.hasPassword, isFalse);
    });

    test('updateProfile keeps the password when password is null',
        () async {
      final profile = await store.addProfile(
        email: 'meelad@example.com',
        password: 'keep-me',
      );
      await store.updateProfile(id: profile.id, description: 'note');
      expect(await store.readProfilePassword(profile.id), 'keep-me');
      expect((await store.loadProfiles()).first.hasPassword, isTrue);
    });

    test('deleting a profile deletes its secrets too', () async {
      final profile = await store.addProfile(
        email: 'meelad@example.com',
        password: 'email-secret',
      );
      await store.addCredential(
        profileId: profile.id,
        title: 'GitHub PAT',
        value: 'cred-secret',
      );
      await store.deleteProfile(profile.id);
      expect(vault.values, isEmpty);
    });
  });

  group('credentials', () {
    late String profileId;

    setUp(() async {
      final profile = await store.addProfile(email: 'meelad@example.com');
      profileId = profile.id;
    });

    test('add, read, update and delete a credential', () async {
      final credential = await store.addCredential(
        profileId: profileId,
        title: 'GitHub PAT',
        value: 'ghp_secret',
      );
      var credentials = await store.credentialsOf(profileId);
      expect(credentials, hasLength(1));
      expect(credentials.first.title, 'GitHub PAT');
      expect(
        await store.readCredentialValue(credential.id),
        'ghp_secret',
      );

      await store.updateCredential(id: credential.id, title: 'GitHub PAT 2');
      credentials = await store.credentialsOf(profileId);
      expect(credentials.first.title, 'GitHub PAT 2');
      expect(
        await store.readCredentialValue(credential.id),
        'ghp_secret',
      );

      await store.updateCredential(id: credential.id, value: 'rotated');
      expect(
        await store.readCredentialValue(credential.id),
        'rotated',
      );

      await store.deleteCredential(credential.id);
      expect(await store.credentialsOf(profileId), isEmpty);
      expect(vault.values, isEmpty);
    });

    test('duplicate credential titles are allowed', () async {
      await store.addCredential(
        profileId: profileId,
        title: 'Access Token',
        value: 'one',
      );
      await store.addCredential(
        profileId: profileId,
        title: 'Access Token',
        value: 'two',
      );
      final credentials = await store.credentialsOf(profileId);
      expect(credentials, hasLength(2));
      expect(credentials.map((c) => c.title).toSet(), {'Access Token'});
    });

    test('custom titles work without any preset', () async {
      final credential = await store.addCredential(
        profileId: profileId,
        title: 'My totally custom title',
        value: 'x',
      );
      expect(credential.title, 'My totally custom title');
    });

    test('credential values never reach the JSON structure', () async {
      await store.addCredential(
        profileId: profileId,
        title: 'Database Password',
        value: 'super-secret-value',
      );
      final rawLists = backend.lists[NotebookStore.credentialsKey]!;
      expect(
        rawLists.map((e) => e.values).expand((v) => v),
        isNot(contains('super-secret-value')),
      );
    });

    test('credential is independent of preset renames and removals',
        () async {
      await store.ensurePresetsSeeded();
      final credential = await store.addCredential(
        profileId: profileId,
        title: 'Secret / Service Role Key',
        value: 'sbp_secret',
      );

      // Rename the preset: the saved credential keeps its title.
      final presets = await store.loadPresets();
      final preset = presets
          .firstWhere((p) => p.title == 'Secret / Service Role Key');
      await store.renamePreset(preset.id, 'Supabase Service Key');
      var credentials = await store.credentialsOf(profileId);
      expect(credentials.first.title, 'Secret / Service Role Key');

      // Remove the preset: still untouched.
      await store.removePreset(preset.id);
      credentials = await store.credentialsOf(profileId);
      expect(credentials.first.title, 'Secret / Service Role Key');
      expect(
        await store.readCredentialValue(credential.id),
        'sbp_secret',
      );
      expect(
        (await store.loadPresets())
            .any((p) => p.title == 'Supabase Service Key'),
        isFalse,
      );
    });
  });

  group('structure save failures', () {
    test('a failed profile save throws and leaves nothing behind',
        () async {
      backend.failAllSaves = true;
      await expectLater(
        store.addProfile(
          email: 'meelad@example.com',
          password: 'email-secret',
        ),
        throwsA(isA<NotebookStructureException>()),
      );
      expect(await store.loadProfiles(), isEmpty);
      // The secret written before the failed save is cleaned up, so
      // no orphaned secret stays in the vault.
      expect(vault.values, isEmpty);
    });

    test('a failed profile save without a password throws too', () async {
      backend.failAllSaves = true;
      await expectLater(
        store.addProfile(email: 'meelad@example.com'),
        throwsA(isA<NotebookStructureException>()),
      );
      expect(await store.loadProfiles(), isEmpty);
    });

    test('a failed credential save throws and leaves nothing behind',
        () async {
      final profile = await store.addProfile(email: 'meelad@example.com');
      backend.failAllSaves = true;
      await expectLater(
        store.addCredential(
          profileId: profile.id,
          title: 'GitHub PAT',
          value: 'cred-secret',
        ),
        throwsA(isA<NotebookStructureException>()),
      );
      expect(await store.credentialsOf(profile.id), isEmpty);
      expect(vault.values, isEmpty);
    });

    test('a failed profile update throws instead of looking saved',
        () async {
      final profile = await store.addProfile(email: 'meelad@example.com');
      backend.failAllSaves = true;
      await expectLater(
        store.updateProfile(id: profile.id, description: 'new note'),
        throwsA(isA<NotebookStructureException>()),
      );
      expect(
        (await store.loadProfiles()).first.description,
        isNot('new note'),
      );
    });

    test('a failed credential update throws instead of looking saved',
        () async {
      final profile = await store.addProfile(email: 'meelad@example.com');
      final credential = await store.addCredential(
        profileId: profile.id,
        title: 'GitHub PAT',
        value: 'one',
      );
      backend.failAllSaves = true;
      await expectLater(
        store.updateCredential(id: credential.id, title: 'Renamed'),
        throwsA(isA<NotebookStructureException>()),
      );
      expect(
        (await store.credentialsOf(profile.id)).first.title,
        'GitHub PAT',
      );
    });

    test('a failed preset save throws', () async {
      backend.failingKeys.add(NotebookStore.presetsKey);
      await expectLater(
        store.addPreset('OpenAI API Key'),
        throwsA(isA<NotebookStructureException>()),
      );
      expect(await store.loadPresets(), isEmpty);
    });

    test('a failed preset seed flag write throws', () async {
      backend.failingKeys.add(NotebookStore.presetsSeededKey);
      await expectLater(
        store.ensurePresetsSeeded(),
        throwsA(isA<NotebookStructureException>()),
      );
      // The flag was not recorded, so a later start retries seeding.
      expect(backend.strings[NotebookStore.presetsSeededKey], isNull);
    });

    test('a failed migration flag write aborts and keeps legacy data',
        () async {
      final legacy = [
        {
          'service': 'Gmail',
          'username': 'meelad@example.com',
          'password': 'email-pass-1',
          'token': 'tok_1234567890',
          'notes': 'keep me',
        },
      ];
      backend.lists[NotebookStore.legacyKey] = legacy;
      backend.failingKeys.add(NotebookStore.modelFlagKey);

      await expectLater(
        store.migrateLegacyIfNeeded(),
        throwsA(isA<NotebookMigrationException>()),
      );

      expect(backend.lists[NotebookStore.legacyKey], legacy);
      expect(backend.strings[NotebookStore.modelFlagKey], isNull);
    });

    test('a failed migration seed flag write aborts and keeps legacy data',
        () async {
      final legacy = [
        {
          'service': 'Gmail',
          'username': 'meelad@example.com',
          'password': 'email-pass-1',
          'token': '',
          'notes': '',
        },
      ];
      backend.lists[NotebookStore.legacyKey] = legacy;
      backend.failingKeys.add(NotebookStore.presetsSeededKey);

      await expectLater(
        store.migrateLegacyIfNeeded(),
        throwsA(isA<NotebookMigrationException>()),
      );

      expect(backend.lists[NotebookStore.legacyKey], legacy);
      expect(backend.strings[NotebookStore.modelFlagKey], isNull);
    });
  });

  group('secret storage boundaries', () {
    test('a failed secret write aborts the profile save', () async {
      vault.failWrites = true;
      await expectLater(
        store.addProfile(
          email: 'meelad@example.com',
          password: 'x',
        ),
        throwsA(isA<SecretStorageException>()),
      );
      // Nothing was saved.
      expect(await store.loadProfiles(), isEmpty);
    });

    test('a failed secret write aborts the credential save', () async {
      final profile = await store.addProfile(email: 'meelad@example.com');
      vault.failWrites = true;
      await expectLater(
        store.addCredential(
          profileId: profile.id,
          title: 'GitHub PAT',
          value: 'x',
        ),
        throwsA(isA<SecretStorageException>()),
      );
      expect(await store.credentialsOf(profile.id), isEmpty);
    });
  });

  group('legacy migration', () {
    void seedLegacy(List<Map<String, dynamic>> entries) {
      backend.lists[NotebookStore.legacyKey] = entries;
    }

    test('a fresh install seeds presets and sets the model flag',
        () async {
      final migrated = await store.migrateLegacyIfNeeded();
      expect(migrated, isFalse);
      expect(backend.strings[NotebookStore.modelFlagKey], '1');
      expect((await store.loadPresets()), isNotEmpty);
    });

    test('legacy entries become email profiles with credentials',
        () async {
      seedLegacy([
        {
          'service': 'Gmail',
          'username': 'meelad@example.com',
          'password': 'email-pass-1',
          'token': 'tok_1234567890',
          'notes': 'main account',
        },
      ]);
      final migrated = await store.migrateLegacyIfNeeded();
      expect(migrated, isTrue);

      final profiles = await store.loadProfiles();
      expect(profiles, hasLength(1));
      expect(profiles.first.email, 'meelad@example.com');
      expect(profiles.first.hasPassword, isTrue);
      // The service name becomes part of the description next to the
      // notes; no legacy text is dropped.
      expect(profiles.first.description, contains('Gmail'));
      expect(profiles.first.description, contains('main account'));

      final credentials = await store.credentialsOf(profiles.first.id);
      expect(credentials, hasLength(1));
      expect(credentials.first.title, 'Token');
      expect(
        await store.readCredentialValue(credentials.first.id),
        'tok_1234567890',
      );
      expect(
        await store.readProfilePassword(profiles.first.id),
        'email-pass-1',
      );

      // The legacy key and backup are removed only after success.
      expect(backend.lists.containsKey(NotebookStore.legacyKey), isFalse);
      expect(
        backend.strings.containsKey(NotebookStore.legacyBackupKey),
        isFalse,
      );
      expect(backend.strings[NotebookStore.modelFlagKey], '1');
      expect((await store.loadPresets()), isNotEmpty);
    });

    test('no plaintext secrets remain after migration', () async {
      seedLegacy([
        {
          'service': 'Gmail',
          'username': 'meelad@example.com',
          'password': 'email-pass-1',
          'token': 'tok_1234567890',
          'notes': '',
        },
      ]);
      await store.migrateLegacyIfNeeded();
      // Nothing in the structure store contains the legacy secrets.
      for (final list in backend.lists.values) {
        for (final map in list) {
          for (final value in map.values) {
            expect(value, isNot(equals('email-pass-1')));
            expect(value, isNot(equals('tok_1234567890')));
          }
        }
      }
      for (final value in backend.strings.values) {
        expect(value, isNot(contains('email-pass-1')));
        expect(value, isNot(contains('tok_1234567890')));
      }
    });

    test('entries without a username keep their data', () async {
      seedLegacy([
        {
          'service': 'GitHub',
          'username': '',
          'password': '',
          'token': 'ghp_tok',
          'notes': 'work',
        },
      ]);
      await store.migrateLegacyIfNeeded();
      final profiles = await store.loadProfiles();
      expect(profiles, hasLength(1));
      expect(profiles.first.email, 'GitHub');
      final credentials = await store.credentialsOf(profiles.first.id);
      expect(credentials, hasLength(1));
      expect(
        await store.readCredentialValue(credentials.first.id),
        'ghp_tok',
      );
      expect(profiles.first.description, contains('work'));
    });

    test('entries with the same normalized email merge into one profile',
        () async {
      seedLegacy([
        {
          'service': 'Gmail',
          'username': 'meelad@example.com',
          'password': 'pass-a',
          'token': 'tok-a',
          'notes': 'first',
        },
        {
          'service': 'Gmail',
          'username': 'Meelad@Example.com',
          'password': 'pass-b',
          'token': 'tok-b',
          'notes': 'second',
        },
      ]);
      await store.migrateLegacyIfNeeded();
      final profiles = await store.loadProfiles();
      expect(profiles, hasLength(1));
      final credentials = await store.credentialsOf(profiles.first.id);
      expect(credentials, hasLength(2));
      expect(profiles.first.hasPassword, isTrue);
      final values = <String>[];
      for (final credential in credentials) {
        values.add((await store.readCredentialValue(credential.id))!);
      }
      expect(values.toSet(), {'tok-a', 'tok-b'});
      // The first password wins; the second entry's password would
      // overwrite an already-stored profile password only when the
      // profile had none. The merged profile keeps one password.
      expect(await store.readProfilePassword(profiles.first.id), 'pass-a');
      expect(profiles.first.description, contains('first'));
      expect(profiles.first.description, contains('second'));
    });

    test('migration is idempotent', () async {
      seedLegacy([
        {
          'service': 'Gmail',
          'username': 'meelad@example.com',
          'password': 'p',
          'token': 't',
          'notes': '',
        },
      ]);
      expect(await store.migrateLegacyIfNeeded(), isTrue);
      expect(await store.migrateLegacyIfNeeded(), isFalse);
      expect((await store.loadProfiles()), hasLength(1));
      expect(
        await store.credentialsOf((await store.loadProfiles()).first.id),
        hasLength(1),
      );
    });

    test('a vault failure aborts migration and keeps all legacy data',
        () async {
      final legacy = [
        {
          'service': 'Gmail',
          'username': 'meelad@example.com',
          'password': 'email-pass-1',
          'token': 'tok_1234567890',
          'notes': 'keep me',
        },
      ];
      seedLegacy(legacy);
      vault.failWrites = true;

      await expectLater(
        store.migrateLegacyIfNeeded(),
        throwsA(isA<Exception>()),
      );

      // The legacy data is exactly as before: nothing was deleted,
      // overwritten or partially migrated.
      expect(backend.lists[NotebookStore.legacyKey], legacy);
      expect(backend.strings[NotebookStore.modelFlagKey], isNull);
      expect(await store.loadProfiles(), isEmpty);
      expect(await store.loadCredentials(), isEmpty);
    });

    test('migration verifies written secrets by reading them back',
        () async {
      seedLegacy([
        {
          'service': 'Gmail',
          'username': 'meelad@example.com',
          'password': 'p1',
          'token': 't1',
          'notes': '',
        },
      ]);
      await store.migrateLegacyIfNeeded();
      expect(vault.writeCount, greaterThanOrEqualTo(2));
      final profiles = await store.loadProfiles();
      expect(
        await store.readProfilePassword(profiles.first.id),
        'p1',
      );
    });

    test('migration cleans up orphaned secrets from earlier attempts',
        () async {
      // An orphan from an earlier aborted attempt.
      vault.values['${NotebookStore.credentialSecretPrefix}orphan'] =
          'leftover';
      seedLegacy([
        {
          'service': 'Gmail',
          'username': 'meelad@example.com',
          'password': '',
          'token': 't1',
          'notes': '',
        },
      ]);
      await store.migrateLegacyIfNeeded();
      expect(
        vault.values.containsKey(
          '${NotebookStore.credentialSecretPrefix}orphan',
        ),
        isFalse,
      );
    });
  });

  group('models', () {
    test('normalizeEmail is trim and lowercase', () {
      expect(normalizeEmail('  Me@Example.COM '), 'me@example.com');
    });

    test('isValidEmail accepts normal addresses and rejects typos',
        () {
      expect(isValidEmail('meelad@example.com'), isTrue);
      expect(isValidEmail('meelad.taghavi@mail.example.co.uk'), isTrue);
      expect(isValidEmail(''), isFalse);
      expect(isValidEmail('meelad'), isFalse);
      expect(isValidEmail('meelad@'), isFalse);
      expect(isValidEmail('@example.com'), isFalse);
      expect(isValidEmail('meelad@example'), isFalse);
      expect(isValidEmail('me elad@example.com'), isFalse);
    });

    test('models round-trip through JSON', () {
      final profile = EmailProfile(
        id: 'p1',
        email: 'me@example.com',
        description: 'd',
        hasPassword: true,
      );
      final profile2 = EmailProfile.fromJson(profile.toJson());
      expect(profile2.id, 'p1');
      expect(profile2.email, 'me@example.com');
      expect(profile2.description, 'd');
      expect(profile2.hasPassword, isTrue);

      final credential = NotebookCredential(
        id: 'c1',
        profileId: 'p1',
        title: 'GitHub PAT',
      );
      final credential2 = NotebookCredential.fromJson(credential.toJson());
      expect(credential2.id, 'c1');
      expect(credential2.profileId, 'p1');
      expect(credential2.title, 'GitHub PAT');
      expect(credential2.hasValue, isTrue);

      final preset = CredentialPreset(id: 's1', title: 'Site ID');
      final preset2 = CredentialPreset.fromJson(preset.toJson());
      expect(preset2.id, 's1');
      expect(preset2.title, 'Site ID');
    });

    test('newNotebookId produces unique identifiers', () {
      final ids = {for (var i = 0; i < 200; i++) newNotebookId()};
      expect(ids.length, 200);
    });
  });
}
