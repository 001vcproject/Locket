import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/sync/sync_repository.dart';
import 'package:locket/features/authenticator/authenticator_models.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:locket/features/authenticator/totp.dart';
import 'package:locket/features/daftarche/notebook_store.dart';

import 'memory_backend.dart';
import 'notebook_fakes.dart';

/// Authenticator storage (R-059): accounts in the JSON structure
/// store, secrets only in the vault. Since R-070 the accounts and
/// their secrets ARE synchronized (D-044 supersedes D-037): the sync
/// repository reads both the structure key and the vault.
void main() {
  const secret = 'JBSWY3DPEHPK3PXP';

  group('AuthenticatorStore', () {
    late MemoryBackend backend;
    late InMemorySecretVault vault;
    late AuthenticatorStore store;

    setUp(() {
      backend = MemoryBackend();
      vault = InMemorySecretVault();
      store = AuthenticatorStore(backend: backend, vault: vault);
    });

    test('add stores structure without the secret, secret in the vault',
        () async {
      final account = await store.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: secret,
        algorithm: TotpAlgorithm.sha256,
        digits: 8,
        period: 60,
      );
      expect(account.issuer, 'GitHub');
      expect(account.accountName, 'meelad@example.com');
      expect(account.algorithm, TotpAlgorithm.sha256);
      expect(account.digits, 8);
      expect(account.period, 60);

      // The structure store holds the account metadata only.
      final stored = backend.lists[AuthenticatorStore.accountsKey]!;
      expect(stored, hasLength(1));
      expect(jsonEncode(stored), isNot(contains(secret)));
      final json = stored.first;
      expect(json['issuer'], 'GitHub');
      expect(json['accountName'], 'meelad@example.com');
      expect(json['algorithm'], 'SHA256');
      expect(json['digits'], 8);
      expect(json['period'], 60);
      expect(json.keys, isNot(contains('secret')));

      // The secret lives only in the vault, under the account id.
      expect(vault.values[store.accountSecretKey(account.id)], secret);
      expect(await store.readSecret(account.id), secret);
      expect(await store.loadAccounts(), hasLength(1));
    });

    test('add from a parsed otpauth:// URI keeps its parameters',
        () async {
      final parsed = parseOtpauthUri(
        'otpauth://totp/GitHub:meelad@example.com'
        '?secret=JBSWY3DPEHPK3PXP&issuer=GitHub'
        '&algorithm=SHA256&digits=8&period=60',
      );
      final account = await store.addFromOtpauth(parsed);
      expect(account.issuer, 'GitHub');
      expect(account.accountName, 'meelad@example.com');
      expect(account.algorithm, TotpAlgorithm.sha256);
      expect(account.digits, 8);
      expect(account.period, 60);
      expect(await store.readSecret(account.id), secret);
    });

    test('invalid secret is rejected and nothing is written', () async {
      await expectLater(
        () => store.addAccount(
          issuer: 'GitHub',
          accountName: 'meelad@example.com',
          secretText: 'NOT!BASE32',
        ),
        throwsA(isA<TotpException>()),
      );
      expect(backend.lists[AuthenticatorStore.accountsKey], isNull);
      expect(vault.values, isEmpty);
    });

    test('update keeps the secret when none is given, replaces it '
        'when one is', () async {
      final account = await store.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: secret,
      );
      await store.updateAccount(
        id: account.id,
        issuer: 'GitHub Inc.',
      );
      var updated = (await store.loadAccounts()).first;
      expect(updated.issuer, 'GitHub Inc.');
      expect(updated.accountName, 'meelad@example.com');
      expect(await store.readSecret(account.id), secret);

      const replacement = 'GEZDGNBVGY3TQOJQ';
      await store.updateAccount(
        id: account.id,
        secretText: replacement,
      );
      expect(await store.readSecret(account.id), replacement);
      updated = (await store.loadAccounts()).first;
      expect(updated.issuer, 'GitHub Inc.');
    });

    test('delete removes the account and its secret', () async {
      final account = await store.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: secret,
      );
      await store.deleteAccount(account.id);
      expect(await store.loadAccounts(), isEmpty);
      expect(vault.values, isEmpty);
    });

    test('a failed structure save deletes the orphaned secret',
        () async {
      backend.failAllSaves = true;
      await expectLater(
        () => store.addAccount(
          issuer: 'GitHub',
          accountName: 'meelad@example.com',
          secretText: secret,
        ),
        throwsA(isA<AuthenticatorStructureException>()),
      );
      expect(vault.values, isEmpty);
    });

    test('an account round-trips through JSON', () {
      final account = AuthenticatorAccount(
        id: 'a1',
        issuer: 'Google',
        accountName: 'user@example.com',
        algorithm: TotpAlgorithm.sha512,
        digits: 8,
        period: 60,
        updatedAtMillis: 123,
      );
      final restored =
          AuthenticatorAccount.fromJson(account.toJson());
      expect(restored.id, 'a1');
      expect(restored.issuer, 'Google');
      expect(restored.accountName, 'user@example.com');
      expect(restored.algorithm, TotpAlgorithm.sha512);
      expect(restored.digits, 8);
      expect(restored.period, 60);
      expect(restored.updatedAtMillis, 123);
      // Defaults survive a minimal JSON row.
      final minimal = AuthenticatorAccount.fromJson({'id': 'a2'});
      expect(minimal.algorithm, TotpAlgorithm.sha1);
      expect(minimal.digits, 6);
      expect(minimal.period, 30);
    });
  });

  group('Authenticator and sync', () {
    test('collectLocal includes authenticator rows and the secret row',
        () async {
      final backend = MemoryBackend();
      final vault = InMemorySecretVault();
      final store = AuthenticatorStore(backend: backend, vault: vault);
      final account = await store.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: secret,
        algorithm: TotpAlgorithm.sha256,
        digits: 8,
        period: 60,
      );
      // A Notebook profile with a password is present too, so the
      // test proves the sync collects the Notebook secrets as well.
      // The sync repository reads stored lists as JSON strings, so
      // the profile is seeded that way.
      backend.strings[NotebookStore.profilesKey] = jsonEncode([
        {
          'id': 'p1',
          'email': 'meelad@example.com',
          'description': '',
          'hasPassword': true,
          'updatedAtMillis': 1,
        },
      ]);
      vault.values['${NotebookStore.profileSecretPrefix}p1'] =
          'profile-pw';

      // R-070 supersedes D-037: Authenticator accounts and their
      // secrets ARE synchronized now, through the same engine as the
      // rest of the owner's data.
      final repository = SyncRepository(backend: backend, vault: vault);
      final collected = await repository.collectLocal();

      final structureRows = collected[SyncEntities.authenticator]!;
      expect(structureRows, hasLength(1));
      expect(structureRows.single.id, account.id);
      expect(structureRows.single.payload['issuer'], 'GitHub');
      expect(structureRows.single.payload['accountName'],
          'meelad@example.com');
      expect(structureRows.single.payload['algorithm'], 'SHA256');
      expect(structureRows.single.payload['digits'], 8);
      expect(structureRows.single.payload['period'], 60);
      // The secret never appears in the structure row.
      expect(
        structureRows.single.payload.keys,
        isNot(contains('secret')),
      );
      expect(jsonEncode(structureRows.single.payload),
          isNot(contains(secret)));

      // The secret rides in its own row, keyed by the account id.
      final secretRows = collected[SyncEntities.authenticatorSecret]!;
      expect(secretRows, hasLength(1));
      expect(secretRows.single.id, account.id);
      expect(secretRows.single.payload['secret'], secret);

      // The Notebook profile password rides in its own row too.
      final profileSecretRows = collected[SyncEntities.profileSecret]!;
      expect(profileSecretRows, hasLength(1));
      expect(profileSecretRows.single.payload['password'], 'profile-pw');

      // The vault key itself (a storage address) never appears in
      // any payload.
      final payloadJson = jsonEncode(
        collected.map(
          (entity, rows) => MapEntry(
            entity,
            rows
                .map((row) => {'id': row.id, 'payload': row.payload})
                .toList(),
          ),
        ),
      );
      expect(payloadJson, isNot(contains('locket_authenticator_')));
      // The Notebook profile still syncs.
      expect(collected[SyncEntities.profile], hasLength(1));
    });

    test('without a vault no secret row is collected', () async {
      final backend = MemoryBackend();
      final vault = InMemorySecretVault();
      final store = AuthenticatorStore(backend: backend, vault: vault);
      await store.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: secret,
      );

      // A repository built without vault access cannot sync secrets:
      // it collects nothing about the Authenticator at all.
      final repository = SyncRepository(backend: backend);
      final collected = await repository.collectLocal();

      // collectLocal always returns every entity key; without a
      // vault the Authenticator ones are empty.
      expect(collected[SyncEntities.authenticator], isEmpty);
      expect(collected[SyncEntities.authenticatorSecret], isEmpty);
    });
  });
}
