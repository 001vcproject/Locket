import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/sync/sync_engine.dart';
import 'package:locket/core/sync/sync_models.dart';
import 'package:locket/core/sync/sync_repository.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:locket/features/authenticator/totp.dart';
import 'package:locket/features/daftarche/notebook_store.dart';

import 'memory_backend.dart';
import 'notebook_fakes.dart';
import 'sync_engine_test.dart';

/// Full sync of Authenticator accounts and Notebook secrets (R-070,
/// D-044): everything on one device appears on the other, including
/// the secret values, through the same offline-first engine. All
/// secrets below are synthetic test values, never real ones.
void main() {
  // RFC test-vector base32 secret, already used by the TOTP tests.
  const authSecret = 'JBSWY3DPEHPK3PXP';
  const authSecret2 = 'JBSWY3DPEHPK3PXQ';
  const profilePassword = 'pw-synthetic-123';
  const credentialValue = 'tok-synthetic-abc123';

  /// One simulated device: its own JSON store and vault, syncing
  /// against the shared fake server.
  TestDevice makeDevice() => TestDevice();

  group('authenticator sync', () {
    test('an account added on A appears on B with its secret', () async {
      final a = makeDevice();
      final b = makeDevice();
      final transport = FakeTransport();
      final account = await a.authStore.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: authSecret,
        algorithm: TotpAlgorithm.sha256,
        digits: 8,
        period: 60,
      );
      expect((await a.sync(transport)).ok, isTrue);
      expect((await b.sync(transport)).ok, isTrue);

      final accountsB = await b.authStore.loadAccounts();
      expect(accountsB, hasLength(1));
      expect(accountsB.single.id, account.id);
      expect(accountsB.single.issuer, 'GitHub');
      expect(accountsB.single.accountName, 'meelad@example.com');
      expect(accountsB.single.algorithm, TotpAlgorithm.sha256);
      expect(accountsB.single.digits, 8);
      expect(accountsB.single.period, 60);
      expect(
        await b.authStore.readSecret(accountsB.single.id),
        authSecret,
      );
      // The synced secret really generates the same codes on B.
      final bytes = decodeBase32(authSecret);
      final time = DateTime.fromMillisecondsSinceEpoch(59 * 1000);
      expect(
        generateTotp(accountsB.single.toConfig(bytes), time),
        generateTotp(account.toConfig(bytes), time),
      );
      // Converged: a further sync pushes nothing.
      expect((await b.sync(transport)).pushed, 0);
    });

    test('an authenticator edit on B reaches A', () async {
      final a = makeDevice();
      final b = makeDevice();
      final transport = FakeTransport();
      final account = await a.authStore.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: authSecret,
      );
      await a.sync(transport);
      await b.sync(transport);

      await b.authStore.updateAccount(
        id: account.id,
        secretText: authSecret2,
        digits: 6,
      );
      expect((await b.sync(transport)).ok, isTrue);
      expect((await a.sync(transport)).ok, isTrue);

      expect(await a.authStore.readSecret(account.id), authSecret2);
      expect(
        (await a.authStore.loadAccounts()).single.digits,
        6,
      );
    });

    test('an authenticator delete on A removes it from B', () async {
      final a = makeDevice();
      final b = makeDevice();
      final transport = FakeTransport();
      final account = await a.authStore.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: authSecret,
      );
      await a.sync(transport);
      await b.sync(transport);
      expect(await b.authStore.loadAccounts(), hasLength(1));

      await a.authStore.deleteAccount(account.id);
      expect((await a.sync(transport)).ok, isTrue);
      expect((await b.sync(transport)).ok, isTrue);

      expect(await b.authStore.loadAccounts(), isEmpty);
      expect(await b.authStore.readSecret(account.id), isNull);
      expect(b.vault.values, isEmpty);
    });

    test('realtime rows apply an account and its secret', () async {
      final b = makeDevice();
      final engine = SyncEngine(
        transport: FakeTransport(),
        backend: b.backend,
        repository: SyncRepository(backend: b.backend, vault: b.vault),
      );
      final handled = await engine.applyRealtimeRows([
        SyncRow(
          entity: 'authenticator',
          id: 'a1',
          payload: {
            'issuer': 'GitHub',
            'accountName': 'me@example.com',
            'algorithm': 'SHA256',
            'digits': 8,
            'period': 60,
            'updatedAtMillis': 100,
          },
          updatedAtMs: 100,
        ),
        SyncRow(
          entity: 'authenticator_secret',
          id: 'a1',
          payload: {'secret': authSecret},
          updatedAtMs: 100,
        ),
      ]);
      expect(handled, isTrue);
      final accounts = await b.authStore.loadAccounts();
      expect(accounts, hasLength(1));
      expect(accounts.single.issuer, 'GitHub');
      expect(await b.authStore.readSecret('a1'), authSecret);
    });
  });

  group('notebook secret sync', () {
    test('a profile password syncs to B', () async {
      final a = makeDevice();
      final b = makeDevice();
      final transport = FakeTransport();
      final profile = await a.notebookStore.addProfile(
        email: 'me@example.com',
        password: profilePassword,
        description: 'Mine',
      );
      expect((await a.sync(transport)).ok, isTrue);
      expect((await b.sync(transport)).ok, isTrue);

      final profilesB = await b.notebookStore.loadProfiles();
      expect(profilesB, hasLength(1));
      expect(profilesB.single.email, 'me@example.com');
      expect(profilesB.single.description, 'Mine');
      expect(profilesB.single.hasPassword, isTrue);
      expect(
        await b.notebookStore.readProfilePassword(profilesB.single.id),
        profilePassword,
      );
      expect((await b.sync(transport)).pushed, 0);
      expect(profile.id, isNotEmpty);
    });

    test('a credential value syncs to B', () async {
      final a = makeDevice();
      final b = makeDevice();
      final transport = FakeTransport();
      final profile = await a.notebookStore.addProfile(
        email: 'me@example.com',
      );
      await a.notebookStore.addCredential(
        profileId: profile.id,
        title: 'GitHub PAT',
        value: credentialValue,
      );
      expect((await a.sync(transport)).ok, isTrue);
      expect((await b.sync(transport)).ok, isTrue);

      final credentialsB = await b.notebookStore.loadCredentials();
      expect(credentialsB, hasLength(1));
      expect(credentialsB.single.title, 'GitHub PAT');
      expect(credentialsB.single.hasValue, isTrue);
      expect(
        await b.notebookStore.readCredentialValue(
          credentialsB.single.id,
        ),
        credentialValue,
      );
      expect((await b.sync(transport)).pushed, 0);
    });

    test('removing a profile password propagates to B', () async {
      final a = makeDevice();
      final b = makeDevice();
      final transport = FakeTransport();
      final profile = await a.notebookStore.addProfile(
        email: 'me@example.com',
        password: profilePassword,
      );
      await a.sync(transport);
      await b.sync(transport);
      expect(
        (await b.notebookStore.loadProfiles()).single.hasPassword,
        isTrue,
      );

      await a.notebookStore.updateProfile(id: profile.id, password: '');
      expect((await a.sync(transport)).ok, isTrue);
      expect((await b.sync(transport)).ok, isTrue);

      final profilesB = await b.notebookStore.loadProfiles();
      expect(profilesB.single.hasPassword, isFalse);
      expect(
        await b.notebookStore.readProfilePassword(profilesB.single.id),
        isNull,
      );
      expect(b.vault.values, isEmpty);
    });

    test('a removal on B is not resurrected by A', () async {
      final a = makeDevice();
      final b = makeDevice();
      final transport = FakeTransport();
      final profile = await a.notebookStore.addProfile(
        email: 'me@example.com',
        password: profilePassword,
      );
      await a.sync(transport);
      await b.sync(transport);

      final profileB = (await b.notebookStore.loadProfiles()).single;
      await b.notebookStore.updateProfile(id: profileB.id, password: '');
      expect((await b.sync(transport)).ok, isTrue);

      // The server now holds a tombstone for the secret row.
      final repository = SyncRepository(backend: MemoryBackend());
      final secretKey =
          'profile_secret|${repository.profileSyncId('me@example.com')}';
      expect(transport.rows[secretKey]?.deleted, isTrue);

      // A syncs: the tombstone deletes its password, and A does not
      // push the secret back.
      expect((await a.sync(transport)).ok, isTrue);
      expect(
        await a.notebookStore.readProfilePassword(profile.id),
        isNull,
      );
      expect(
        (await a.notebookStore.loadProfiles()).single.hasPassword,
        isFalse,
      );
      expect((await a.sync(transport)).pushed, 0);
      expect(transport.rows[secretKey]?.deleted, isTrue);
    });
  });

  group('first sync after the upgrade', () {
    test('a pre-existing local-only password is adopted, not tied',
        () async {
      final a = makeDevice();
      final b = makeDevice();
      final transport = FakeTransport();
      final repository = SyncRepository(backend: MemoryBackend());
      final profileKey = repository.profileSyncId('me@example.com');

      // The server holds the profile structure only, as a pre-R-070
      // sync left it: no secret row anywhere yet.
      transport.rows['profile|$profileKey'] = SyncRow(
        entity: 'profile',
        id: profileKey,
        payload: {
          'email': 'me@example.com',
          'description': '',
          'updatedAtMillis': 100,
        },
        updatedAtMs: 100,
      );
      // B already holds the structure (replicated before R-070) with
      // no password.
      await seedList(b.backend, NotebookStore.profilesKey, [
        {
          'id': 'pB',
          'email': 'me@example.com',
          'description': '',
          'hasPassword': false,
          'updatedAtMillis': 100,
        },
      ]);
      expect((await b.sync(transport)).ok, isTrue);
      expect(
        (await b.notebookStore.loadProfiles()).single.hasPassword,
        isFalse,
      );
      // B had nothing to upload for the secret.
      expect(
        transport.rows.keys.where((k) => k.startsWith('profile_secret|')),
        isEmpty,
      );

      // A holds the same profile WITH its password, at the same
      // timestamp: a plain last-write-wins tie on the structure row
      // would never transfer the password. The separate secret row
      // must carry it as a fresh row.
      await seedList(a.backend, NotebookStore.profilesKey, [
        {
          'id': 'pA',
          'email': 'me@example.com',
          'description': '',
          'hasPassword': true,
          'updatedAtMillis': 100,
          'secretUpdatedAtMillis': 100,
        },
      ]);
      a.vault.values['${NotebookStore.profileSecretPrefix}pA'] =
          profilePassword;
      expect((await a.sync(transport)).ok, isTrue);
      expect(
        transport.rows['profile_secret|$profileKey']?.payload['password'],
        profilePassword,
      );

      // B adopts the password on its next sync and pushes nothing.
      final second = await b.sync(transport);
      expect(second.ok, isTrue);
      expect(second.pushed, 0);
      final profilesB = await b.notebookStore.loadProfiles();
      expect(profilesB.single.hasPassword, isTrue);
      expect(
        await b.notebookStore.readProfilePassword('pB'),
        profilePassword,
      );
    });

    test('a pre-existing local-only credential value is adopted',
        () async {
      final a = makeDevice();
      final b = makeDevice();
      final transport = FakeTransport();
      final repository = SyncRepository(backend: MemoryBackend());
      final profileKey = repository.profileSyncId('me@example.com');

      // Server and B hold the structure only (pre-R-070 state).
      transport.rows['profile|$profileKey'] = SyncRow(
        entity: 'profile',
        id: profileKey,
        payload: {
          'email': 'me@example.com',
          'description': '',
          'updatedAtMillis': 100,
        },
        updatedAtMs: 100,
      );
      transport.rows['credential|c1'] = SyncRow(
        entity: 'credential',
        id: 'c1',
        payload: {
          'profileKey': profileKey,
          'title': 'GitHub PAT',
          'updatedAtMillis': 100,
        },
        updatedAtMs: 100,
      );
      for (final device in [a, b]) {
        await seedList(device.backend, NotebookStore.profilesKey, [
          {
            'id': 'p1',
            'email': 'me@example.com',
            'description': '',
            'hasPassword': false,
            'updatedAtMillis': 100,
          },
        ]);
      }
      await seedList(b.backend, NotebookStore.credentialsKey, [
        {
          'id': 'c1',
          'profileId': 'p1',
          'title': 'GitHub PAT',
          'hasValue': false,
          'updatedAtMillis': 100,
        },
      ]);
      expect((await b.sync(transport)).ok, isTrue);
      expect(
        (await b.notebookStore.loadCredentials()).single.hasValue,
        isFalse,
      );
      expect(
        transport.rows.keys
            .where((k) => k.startsWith('credential_secret|')),
        isEmpty,
      );

      // A holds the same credential WITH its value, same timestamp.
      await seedList(a.backend, NotebookStore.credentialsKey, [
        {
          'id': 'c1',
          'profileId': 'p1',
          'title': 'GitHub PAT',
          'hasValue': true,
          'updatedAtMillis': 100,
          'secretUpdatedAtMillis': 100,
        },
      ]);
      a.vault.values['${NotebookStore.credentialSecretPrefix}c1'] =
          credentialValue;
      expect((await a.sync(transport)).ok, isTrue);
      expect(
        transport.rows['credential_secret|c1']?.payload['value'],
        credentialValue,
      );

      final second = await b.sync(transport);
      expect(second.ok, isTrue);
      expect(second.pushed, 0);
      final credentialsB = await b.notebookStore.loadCredentials();
      expect(credentialsB.single.hasValue, isTrue);
      expect(
        await b.notebookStore.readCredentialValue('c1'),
        credentialValue,
      );
    });
  });

  group('secret merge rules', () {
    test('the newer secret wins when both devices edit it', () async {
      final a = makeDevice();
      final b = makeDevice();
      final transport = FakeTransport();
      for (final device in [a, b]) {
        await seedList(device.backend, NotebookStore.profilesKey, [
          {
            'id': 'p1',
            'email': 'me@example.com',
            'description': '',
            'hasPassword': false,
            'updatedAtMillis': 100,
          },
        ]);
        await seedList(device.backend, NotebookStore.credentialsKey, [
          {
            'id': 'c1',
            'profileId': 'p1',
            'title': 'GitHub PAT',
            'hasValue': true,
            'updatedAtMillis': 100,
            'secretUpdatedAtMillis': 100,
          },
        ]);
        device.vault.values[
            '${NotebookStore.credentialSecretPrefix}c1'] = 'tok-v1';
      }
      await a.sync(transport);
      await b.sync(transport);

      // B edits the value (newer).
      await seedList(b.backend, NotebookStore.credentialsKey, [
        {
          'id': 'c1',
          'profileId': 'p1',
          'title': 'GitHub PAT',
          'hasValue': true,
          'updatedAtMillis': 200,
          'secretUpdatedAtMillis': 200,
        },
      ]);
      b.vault.values['${NotebookStore.credentialSecretPrefix}c1'] =
          'tok-v2';
      // A edits the value later still (newest).
      await seedList(a.backend, NotebookStore.credentialsKey, [
        {
          'id': 'c1',
          'profileId': 'p1',
          'title': 'GitHub PAT',
          'hasValue': true,
          'updatedAtMillis': 300,
          'secretUpdatedAtMillis': 300,
        },
      ]);
      a.vault.values['${NotebookStore.credentialSecretPrefix}c1'] =
          'tok-v3';

      await a.sync(transport);
      await b.sync(transport);
      expect(
        await b.notebookStore.readCredentialValue('c1'),
        'tok-v3',
      );
      // And A still holds its newest value.
      expect(
        await a.notebookStore.readCredentialValue('c1'),
        'tok-v3',
      );
    });

    test('a title edit does not make an old value look newer', () async {
      final a = makeDevice();
      final b = makeDevice();
      final transport = FakeTransport();
      for (final device in [a, b]) {
        await seedList(device.backend, NotebookStore.profilesKey, [
          {
            'id': 'p1',
            'email': 'me@example.com',
            'description': '',
            'hasPassword': false,
            'updatedAtMillis': 100,
          },
        ]);
        await seedList(device.backend, NotebookStore.credentialsKey, [
          {
            'id': 'c1',
            'profileId': 'p1',
            'title': 'GitHub PAT',
            'hasValue': true,
            'updatedAtMillis': 100,
            'secretUpdatedAtMillis': 100,
          },
        ]);
        device.vault.values[
            '${NotebookStore.credentialSecretPrefix}c1'] = 'tok-v1';
      }
      await a.sync(transport);
      await b.sync(transport);

      // B edits only the title: the structure time moves to 200,
      // the secret time stays at 100.
      await seedList(b.backend, NotebookStore.credentialsKey, [
        {
          'id': 'c1',
          'profileId': 'p1',
          'title': 'Renamed',
          'hasValue': true,
          'updatedAtMillis': 200,
          'secretUpdatedAtMillis': 100,
        },
      ]);
      // A edits the value at 150: newer than the secret's 100, older
      // than the title's 200. The value must still win over the old
      // one, because the secret is ordered on its own time.
      await seedList(a.backend, NotebookStore.credentialsKey, [
        {
          'id': 'c1',
          'profileId': 'p1',
          'title': 'GitHub PAT',
          'hasValue': true,
          'updatedAtMillis': 150,
          'secretUpdatedAtMillis': 150,
        },
      ]);
      a.vault.values['${NotebookStore.credentialSecretPrefix}c1'] =
          'tok-v2';

      await a.sync(transport);
      await b.sync(transport);
      expect(
        await b.notebookStore.readCredentialValue('c1'),
        'tok-v2',
      );
      // The title edit survived too: the two fields merge apart.
      expect(
        (await b.notebookStore.loadCredentials()).single.title,
        'Renamed',
      );
      // And the rename reaches A, with the newer value intact.
      await a.sync(transport);
      expect(
        (await a.notebookStore.loadCredentials()).single.title,
        'Renamed',
      );
      expect(
        await a.notebookStore.readCredentialValue('c1'),
        'tok-v2',
      );
    });
  });

  group('fail closed', () {
    test('an unreadable claimed secret fails the run without pushing',
        () async {
      final backend = MemoryBackend();
      await seedList(backend, NotebookStore.profilesKey, [
        {
          'id': 'p1',
          'email': 'me@example.com',
          'description': '',
          'hasPassword': true,
          'updatedAtMillis': 100,
        },
      ]);
      // No vault entry for p1: the password is claimed but unreadable.
      final transport = FakeTransport();
      final engine = SyncEngine(
        transport: transport,
        backend: backend,
        repository: SyncRepository(
          backend: backend,
          vault: InMemorySecretVault(),
        ),
      );
      final result = await engine.synchronize();
      expect(result.ok, isFalse);
      expect(result.outcome, SyncRunOutcome.failed);
      // Nothing was pushed: in particular no tombstone for a secret
      // another device may still hold.
      expect(transport.rows, isEmpty);
    });
  });
}

/// One simulated device: its own JSON store and vault, syncing
/// against the shared fake server.
class TestDevice {
  final MemoryBackend backend = MemoryBackend();
  final InMemorySecretVault vault = InMemorySecretVault();

  AuthenticatorStore get authStore =>
      AuthenticatorStore(backend: backend, vault: vault);

  NotebookStore get notebookStore =>
      NotebookStore(backend: backend, vault: vault);

  Future<SyncResult> sync(FakeTransport transport) {
    final engine = SyncEngine(
      transport: transport,
      backend: backend,
      repository: SyncRepository(backend: backend, vault: vault),
    );
    return engine.synchronize();
  }
}
