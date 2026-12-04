import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/security/pin_lock.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:locket/core/sync/supabase_transport.dart';
import 'package:locket/core/sync/sync_engine.dart';
import 'package:locket/core/sync/sync_models.dart';
import 'package:locket/core/sync/sync_repository.dart';
import 'package:locket/core/sync/sync_transport.dart';
import 'package:locket/features/accounting/accounting_models.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/authenticator/authenticator_backup.dart';
import 'package:locket/features/authenticator/authenticator_models.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:locket/features/authenticator/totp.dart';
import 'package:locket/features/daftarche/notebook_models.dart';
import 'package:locket/features/daftarche/notebook_store.dart';
import 'package:locket/features/daftarche/secret_vault.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase/supabase.dart';

import 'memory_backend.dart';
import 'notebook_fakes.dart';
import 'sync_engine_test.dart';
import 'vault_mock.dart' as vault_mock;

/// Round 2 fix tests for the R-096 deep audit (sync/data/
/// security-core group). Every test pins one finding: the old code
/// fails it, the fixed code passes it. All secrets and values below
/// are synthetic test values, never real ones.

/// A backend whose strict string-list read always fails, as if an
/// entry could not be decrypted (C-S08).
class StrictStringListFailingBackend extends MemoryBackend {
  @override
  Future<List<String>> loadStringListStrict(String key) async {
    throw CorruptStoreException(key);
  }
}

/// A backend whose strict string read fails for the accounts list
/// only, as if the stored accounts could not be decrypted (C-M01).
class StrictAccountsFailingBackend extends MemoryBackend {
  @override
  Future<String?> loadStringStrict(String key) async {
    if (key == LedgerStore.accountsKey) {
      throw CorruptStoreException(key);
    }
    return super.loadStringStrict(key);
  }
}

/// A vault whose deletes silently do nothing, while reads still work
/// (S-S04): the delete "succeeds" but the secret is still there.
class BrokenDeleteVault extends InMemorySecretVault {
  @override
  Future<void> delete(String key) async {
    // Silently does nothing: the entry survives.
  }
}

class VaultDevice {
  final MemoryBackend backend = MemoryBackend();
  final InMemorySecretVault vault = InMemorySecretVault();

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

const _storageChannel =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
final Map<String, String?> _pinVault = {};

void _installPinVaultMock() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_storageChannel, (MethodCall call) async {
    switch (call.method) {
      case 'read':
        return _pinVault[call.arguments['key'] as String];
      case 'write':
        final args = call.arguments as Map;
        _pinVault[args['key'] as String] = args['value'] as String?;
        return null;
      case 'delete':
        _pinVault.remove(call.arguments['key'] as String);
        return null;
      default:
        return null;
    }
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('S-M01 TOTP trust-boundary validation', () {
    final secret = decodeBase32('JBSWY3DPEHPK3PXP');
    final time = DateTime.fromMillisecondsSinceEpoch(59 * 1000);

    test('generateTotp fails closed for bad digits and periods', () {
      for (final digits in [0, -1, 7, 9]) {
        expect(
          () => generateTotp(
            TotpConfig(secret: secret, digits: digits),
            time,
          ),
          throwsA(isA<TotpException>()),
          reason: 'digits $digits',
        );
      }
      for (final period in [0, -1, 86401]) {
        expect(
          () => generateTotp(
            TotpConfig(secret: secret, period: period),
            time,
          ),
          throwsA(isA<TotpException>()),
          reason: 'period $period',
        );
      }
      // Valid settings still generate.
      expect(
        generateTotp(TotpConfig(secret: secret), time),
        isNotEmpty,
      );
    });

    test('counter and countdown throw instead of dividing by zero', () {
      expect(() => totpCounter(time, period: 0), throwsA(isA<TotpException>()));
      expect(
        () => totpRemainingSeconds(time, period: 0),
        throwsA(isA<TotpException>()),
      );
      expect(() => totpCounter(time, period: -30), throwsA(isA<TotpException>()));
    });

    test('tryParse returns null for an unknown algorithm', () {
      expect(TotpAlgorithm.tryParse('MD5'), isNull);
      expect(TotpAlgorithm.tryParse(null), TotpAlgorithm.sha1);
      expect(TotpAlgorithm.tryParse('SHA-256'), TotpAlgorithm.sha256);
      expect(() => TotpAlgorithm.parse('MD5'), throwsA(isA<TotpException>()));
    });

    test('AuthenticatorAccount.fromJson rejects bad TOTP settings', () {
      Map<String, dynamic> json({int digits = 6, int period = 30, String? algorithm}) {
        return {
          'id': 'a1',
          'issuer': 'GitHub',
          'accountName': 'meelad@example.com',
          'algorithm': algorithm ?? 'SHA1',
          'digits': digits,
          'period': period,
        };
      }

      expect(() => AuthenticatorAccount.fromJson(json(digits: 7)),
          throwsA(isA<TotpException>()));
      expect(() => AuthenticatorAccount.fromJson(json(digits: 0)),
          throwsA(isA<TotpException>()));
      expect(() => AuthenticatorAccount.fromJson(json(period: 0)),
          throwsA(isA<TotpException>()));
      expect(() => AuthenticatorAccount.fromJson(json(period: 86401)),
          throwsA(isA<TotpException>()));
      expect(
        () => AuthenticatorAccount.fromJson(json(algorithm: 'MD5')),
        throwsA(isA<TotpException>()),
      );
      expect(AuthenticatorAccount.fromJson(json()).digits, 6);
    });

    test('sync skips bad authenticator rows without wedging the run',
        () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      transport.rows['authenticator|bad-alg'] = SyncRow(
        entity: 'authenticator',
        id: 'bad-alg',
        payload: {
          'issuer': 'Bad',
          'accountName': 'bad@example.com',
          'algorithm': 'MD5',
          'digits': 6,
          'period': 30,
          'updatedAtMillis': 1000,
        },
        updatedAtMs: 1000,
      );
      transport.rows['authenticator|bad-digits'] = SyncRow(
        entity: 'authenticator',
        id: 'bad-digits',
        payload: {
          'issuer': 'Bad',
          'accountName': 'bad@example.com',
          'algorithm': 'SHA1',
          'digits': 7,
          'period': 30,
          'updatedAtMillis': 1000,
        },
        updatedAtMs: 1000,
      );
      transport.rows['authenticator|bad-period'] = SyncRow(
        entity: 'authenticator',
        id: 'bad-period',
        payload: {
          'issuer': 'Bad',
          'accountName': 'bad@example.com',
          'algorithm': 'SHA1',
          'digits': 6,
          'period': 0,
          'updatedAtMillis': 1000,
        },
        updatedAtMs: 1000,
      );
      transport.rows['authenticator|good'] = SyncRow(
        entity: 'authenticator',
        id: 'good',
        payload: {
          'issuer': 'GitHub',
          'accountName': 'meelad@example.com',
          'algorithm': 'SHA256',
          'digits': 8,
          'period': 60,
          'updatedAtMillis': 1000,
        },
        updatedAtMs: 1000,
      );

      final first = await runSync(backend, transport);
      expect(first.ok, isTrue);
      final accounts = await AuthenticatorStore(backend: backend)
          .loadAccounts();
      expect(accounts.map((a) => a.id).toList(), ['good']);
      expect(accounts.single.algorithm, TotpAlgorithm.sha256);
      expect(accounts.single.digits, 8);
      expect(accounts.single.period, 60);
      // The same bad rows do not wedge the next run either.
      expect((await runSync(backend, transport)).ok, isTrue);
    });

    test('backup decrypt refuses entries with bad TOTP settings', () {
      const service = AuthenticatorBackupService();
      AuthenticatorBackupAccount entry({int digits = 6, int period = 30}) {
        return AuthenticatorBackupAccount(
          account: AuthenticatorAccount(
            id: 'a1',
            issuer: 'GitHub',
            accountName: 'meelad@example.com',
            digits: digits,
            period: period,
          ),
          secret: 'JBSWY3DPEHPK3PXP',
        );
      }

      for (final bad in [entry(digits: 7), entry(period: 0)]) {
        final bytes = service.encryptBackup(
          accounts: [bad],
          password: 'backup-password-123',
        );
        expect(
          () => service.decryptBackup(
            bytes: bytes,
            password: 'backup-password-123',
          ),
          throwsA(isA<AuthenticatorBackupException>()),
        );
      }
    });

    test('backup import and add/update refuse bad TOTP settings', () async {
      final backend = MemoryBackend();
      final store = AuthenticatorStore(
        backend: backend,
        vault: InMemorySecretVault(),
      );
      AuthenticatorBackupAccount entry({int digits = 6, int period = 30}) {
        return AuthenticatorBackupAccount(
          account: AuthenticatorAccount(
            id: 'a1',
            issuer: 'GitHub',
            accountName: 'meelad@example.com',
            digits: digits,
            period: period,
          ),
          secret: 'JBSWY3DPEHPK3PXP',
        );
      }

      await expectLater(
        store.importAccounts([entry(digits: 7)]),
        throwsA(isA<TotpException>()),
      );
      await expectLater(
        store.importAccounts([entry(period: 0)]),
        throwsA(isA<TotpException>()),
      );
      expect(await store.loadAccounts(), isEmpty);

      await expectLater(
        store.addAccount(
          issuer: 'GitHub',
          accountName: 'meelad@example.com',
          secretText: 'JBSWY3DPEHPK3PXP',
          digits: 7,
        ),
        throwsA(isA<TotpException>()),
      );
      await expectLater(
        store.addAccount(
          issuer: 'GitHub',
          accountName: 'meelad@example.com',
          secretText: 'JBSWY3DPEHPK3PXP',
          period: 0,
        ),
        throwsA(isA<TotpException>()),
      );
      final account = await store.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: 'JBSWY3DPEHPK3PXP',
      );
      await expectLater(
        store.updateAccount(id: account.id, period: 0),
        throwsA(isA<TotpException>()),
      );
      expect((await store.loadAccounts()).single.period, 30);
    });

    test('export fails loudly when an account secret cannot be read',
        () async {
      final backend = MemoryBackend();
      final store = AuthenticatorStore(
        backend: backend,
        vault: InMemorySecretVault(),
      );
      // An account row with no secret in the vault: previously the
      // backup silently dropped it; now the export throws.
      await backend.saveList(AuthenticatorStore.accountsKey, [
        AuthenticatorAccount(
          id: 'a1',
          issuer: 'GitHub',
          accountName: 'meelad@example.com',
        ).toJson(),
      ]);
      await expectLater(
        store.exportAccounts(),
        throwsA(isA<SecretStorageException>()),
      );
    });
  });

  group('C-M01 strict entity-list reads', () {
    test('an unreadable accounts list fails the run without pushing',
        () async {
      final backend = StrictAccountsFailingBackend();
      final transport = FakeTransport();
      // The mirror still knows an account row: with a lenient read
      // the engine would read "absent locally" as deleted and push
      // a tombstone for it.
      await backend.saveString(
        SyncRepository.mirrorKey,
        jsonEncode({
          'account|acc-1': {'u': 1000, 'h': 'deadbeef'},
        }),
      );
      final result = await runSync(backend, transport);
      expect(result.ok, isFalse);
      expect(result.errorKey, 'syncErrorLocalRead');
      expect(transport.upsertCalls, 0);
      expect(transport.rows.containsKey('account|acc-1'), isFalse);
    });
  });

  group('C-M02 secret tombstone last-write-wins guard', () {
    Future<VaultDevice> seedCredentialDevice() async {
      final device = VaultDevice();
      await device.backend.saveList(NotebookStore.credentialsKey, [
        NotebookCredential(
          id: 'cred-1',
          profileId: 'p1',
          title: 'Test',
          hasValue: true,
          updatedAtMillis: 2000,
          secretUpdatedAtMillis: 2000,
        ).toJson(),
      ]);
      device.vault.values['locket_notebook_cred_cred-1'] =
          'tok-synthetic-abc123';
      return device;
    }

    SyncRow credentialSecretTombstone(int updatedAtMs) {
      return SyncRow(
        entity: 'credential_secret',
        id: 'cred-1',
        payload: const {},
        updatedAtMs: updatedAtMs,
        deleted: true,
      );
    }

    test('a stale credential tombstone does not wipe a newer secret',
        () async {
      final device = await seedCredentialDevice();
      final transport = FakeTransport();
      transport.rows['credential_secret|cred-1'] =
          credentialSecretTombstone(1000);
      final result = await device.sync(transport);
      expect(result.ok, isTrue);
      expect(
        device.vault.values['locket_notebook_cred_cred-1'],
        'tok-synthetic-abc123',
      );
      final credentials =
          await device.notebookStore.loadCredentials();
      expect(credentials.single.hasValue, isTrue);
    });

    test('a winning credential tombstone still deletes the secret',
        () async {
      final device = await seedCredentialDevice();
      final transport = FakeTransport();
      transport.rows['credential_secret|cred-1'] =
          credentialSecretTombstone(3000);
      final result = await device.sync(transport);
      expect(result.ok, isTrue);
      expect(
        device.vault.values.containsKey('locket_notebook_cred_cred-1'),
        isFalse,
      );
      final credentials =
          await device.notebookStore.loadCredentials();
      expect(credentials.single.hasValue, isFalse);
    });

    Future<VaultDevice> seedAuthenticatorDevice() async {
      final device = VaultDevice();
      await device.backend.saveList(AuthenticatorStore.accountsKey, [
        AuthenticatorAccount(
          id: 'auth-1',
          issuer: 'GitHub',
          accountName: 'meelad@example.com',
          updatedAtMillis: 2000,
          secretUpdatedAtMillis: 2000,
        ).toJson(),
      ]);
      device.vault.values['locket_authenticator_auth-1'] =
          'JBSWY3DPEHPK3PXP';
      return device;
    }

    SyncRow authenticatorSecretTombstone(int updatedAtMs) {
      return SyncRow(
        entity: 'authenticator_secret',
        id: 'auth-1',
        payload: const {},
        updatedAtMs: updatedAtMs,
        deleted: true,
      );
    }

    test('a stale authenticator tombstone does not wipe a newer secret',
        () async {
      final device = await seedAuthenticatorDevice();
      final transport = FakeTransport();
      transport.rows['authenticator_secret|auth-1'] =
          authenticatorSecretTombstone(1000);
      final result = await device.sync(transport);
      expect(result.ok, isTrue);
      expect(
        device.vault.values['locket_authenticator_auth-1'],
        'JBSWY3DPEHPK3PXP',
      );
    });

    test('a winning authenticator tombstone still deletes the secret',
        () async {
      final device = await seedAuthenticatorDevice();
      final transport = FakeTransport();
      transport.rows['authenticator_secret|auth-1'] =
          authenticatorSecretTombstone(3000);
      final result = await device.sync(transport);
      expect(result.ok, isTrue);
      expect(
        device.vault.values.containsKey('locket_authenticator_auth-1'),
        isFalse,
      );
      // The structure row goes with the secret: an account without
      // its secret cannot generate codes, and keeping the row would
      // make every later collect abort trying to read the missing
      // secret.
      expect(
        await AuthenticatorStore(backend: device.backend)
            .loadAccounts(),
        isEmpty,
      );
    });
  });

  group('S-S04 verified vault deletes', () {
    test('a delete that does not take fails the run without advancing',
        () async {
      final backend = MemoryBackend();
      final vault = BrokenDeleteVault();
      await backend.saveList(NotebookStore.credentialsKey, [
        NotebookCredential(
          id: 'cred-1',
          profileId: 'p1',
          title: 'Test',
          hasValue: true,
          updatedAtMillis: 2000,
          secretUpdatedAtMillis: 2000,
        ).toJson(),
      ]);
      vault.values['locket_notebook_cred_cred-1'] =
          'tok-synthetic-abc123';
      final transport = FakeTransport();
      transport.rows['credential_secret|cred-1'] = SyncRow(
        entity: 'credential_secret',
        id: 'cred-1',
        payload: const {},
        updatedAtMs: 3000,
        deleted: true,
      );
      final engine = SyncEngine(
        transport: transport,
        backend: backend,
        repository: SyncRepository(backend: backend, vault: vault),
      );
      final result = await engine.synchronize();
      expect(result.ok, isFalse);
      // The secret is still there, and the mirror never recorded
      // the tombstone as applied.
      expect(
        vault.values['locket_notebook_cred_cred-1'],
        'tok-synthetic-abc123',
      );
      final mirrorRaw = await backend.loadString(SyncRepository.mirrorKey);
      final mirror = mirrorRaw == null
          ? <String, dynamic>{}
          : jsonDecode(mirrorRaw) as Map<String, dynamic>;
      expect(mirror.containsKey('credential_secret|cred-1'), isFalse);
    });
  });

  group('S-S05 CVV2 deleted with its account', () {
    Future<VaultDevice> seedAccountDevice() async {
      final device = VaultDevice();
      await device.backend.saveList(LedgerStore.accountsKey, [
        BankAccount(
          bankName: 'Tejarat',
          cardNumber: '6037991123456789',
          accountNumber: '',
          iban: '',
          balanceToman: 0,
          id: 'acc-1',
          sender: 'Tejarat',
          accountClue: '',
          ledgerAccountId: 'ledger-acc-1',
          createdAtMillis: 1000,
          updatedAtMillis: 1000,
        ).toJson(),
      ]);
      device.vault.values['locket_cvv_acc-1'] = '123';
      return device;
    }

    SyncRow accountTombstone(int updatedAtMs) {
      return SyncRow(
        entity: 'account',
        id: 'acc-1',
        payload: const {},
        updatedAtMs: updatedAtMs,
        deleted: true,
      );
    }

    test('a winning account tombstone deletes the CVV2', () async {
      final device = await seedAccountDevice();
      final transport = FakeTransport();
      transport.rows['account|acc-1'] = accountTombstone(2000);
      expect((await device.sync(transport)).ok, isTrue);
      final accounts = await LedgerStore(backend: device.backend)
          .loadAccounts();
      expect(accounts, isEmpty);
      expect(device.vault.values.containsKey('locket_cvv_acc-1'), isFalse);
    });

    test('a losing account tombstone deletes neither row nor CVV2',
        () async {
      final device = await seedAccountDevice();
      final transport = FakeTransport();
      transport.rows['account|acc-1'] = accountTombstone(500);
      expect((await device.sync(transport)).ok, isTrue);
      final accounts = await LedgerStore(backend: device.backend)
          .loadAccounts();
      expect(accounts, hasLength(1));
      expect(device.vault.values['locket_cvv_acc-1'], '123');
    });
  });

  group('C-S01 transaction reasons survive re-apply and sync', () {
    Future<LedgerStore> seededStore(MemoryBackend backend) async {
      final store = LedgerStore(backend: backend);
      await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        openingBalance: 1000000,
        smsDateMillis: 1000,
      );
      return store;
    }

    test('a re-applied SMS keeps the reason the owner typed', () async {
      final backend = MemoryBackend();
      final store = await seededStore(backend);
      final account = (await store.loadAccounts()).first;
      await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'Test deposit 5000',
        smsDateMillis: 2000,
        parsedAmount: 5000,
      );
      final docId =
          (await store.loadDocuments())
              .firstWhere((d) => d.kind == 'transaction')
              .id;
      expect(await store.setDocumentReason(docId, 'Shopping'), isTrue);

      // A second store over the same data with a fresh processed
      // list, as if the dedup mark was lost: the same SMS applies
      // again and must not wipe the reason.
      final backend2 = MemoryBackend();
      backend2.lists[LedgerStore.accountsKey] =
          (await store.loadAccounts()).map((a) => a.toJson()).toList();
      backend2.lists[LedgerStore.documentsKey] =
          (await store.loadDocuments()).map((d) => d.toJson()).toList();
      final store2 = LedgerStore(backend: backend2);
      final account2 = (await store2.loadAccounts()).first;
      await store2.applyBankSms(
        account: account2,
        sender: 'Mellat',
        body: 'Test deposit 5000',
        smsDateMillis: 2000,
        parsedAmount: 5000,
      );
      final docs2 = await store2.loadDocuments();
      expect(
        docs2.where((d) => d.kind == 'transaction').length,
        1,
      );
      expect(
        docs2.firstWhere((d) => d.kind == 'transaction').reason,
        'Shopping',
      );
    });

    test('setting a reason bumps the last-modified time', () async {
      final backend = MemoryBackend();
      backend.lists[LedgerStore.documentsKey] = [
        LedgerDocument(
          id: 'doc-1',
          accountId: 'acc-1',
          kind: 'transaction',
          amountToman: -5000,
          description: 'Bank SMS',
          createdAtMillis: 1000,
        ).toJson(),
      ];
      final store = LedgerStore(backend: backend);
      expect(await store.setDocumentReason('doc-1', 'Shopping'), isTrue);
      final doc = (await store.loadDocuments()).single;
      expect(doc.reason, 'Shopping');
      expect(doc.updatedAtMillis, greaterThan(1000));
    });

    test('a winning reasonless remote copy keeps the local reason',
        () async {
      final backend = MemoryBackend();
      await backend.saveList(LedgerStore.documentsKey, [
        LedgerDocument(
          id: 'doc-1',
          accountId: 'acc-1',
          kind: 'transaction',
          amountToman: -5000,
          description: 'Bank SMS',
          createdAtMillis: 1000,
          updatedAtMillis: 2000,
          reason: 'Shopping',
        ).toJson(),
      ]);
      final transport = FakeTransport();
      transport.rows['document|doc-1'] = SyncRow(
        entity: 'document',
        id: 'doc-1',
        payload: {
          'id': 'doc-1',
          'accountId': 'acc-1',
          'kind': 'transaction',
          'amountToman': -5000,
          'description': 'Bank SMS',
          'createdAtMillis': 3000,
        },
        updatedAtMs: 3000,
      );
      expect((await runSync(backend, transport)).ok, isTrue);
      final doc = (await LedgerStore(backend: backend).loadDocuments())
          .single;
      expect(doc.reason, 'Shopping');
      expect(doc.updatedAtMillis, greaterThan(3000));
    });

    test('a newer remote reason wins over the local reason', () async {
      final backend = MemoryBackend();
      await backend.saveList(LedgerStore.documentsKey, [
        LedgerDocument(
          id: 'doc-1',
          accountId: 'acc-1',
          kind: 'transaction',
          amountToman: -5000,
          description: 'Bank SMS',
          createdAtMillis: 1000,
          updatedAtMillis: 2000,
          reason: 'Old',
        ).toJson(),
      ]);
      final transport = FakeTransport();
      transport.rows['document|doc-1'] = SyncRow(
        entity: 'document',
        id: 'doc-1',
        payload: {
          'id': 'doc-1',
          'accountId': 'acc-1',
          'kind': 'transaction',
          'amountToman': -5000,
          'description': 'Bank SMS',
          'createdAtMillis': 3000,
          'reason': 'New',
        },
        updatedAtMs: 3000,
      );
      expect((await runSync(backend, transport)).ok, isTrue);
      final doc = (await LedgerStore(backend: backend).loadDocuments())
          .single;
      expect(doc.reason, 'New');
    });
  });

  group('C-S02 manual transaction ids and C-N04 reason cap', () {
    test('two identical manual entries in a row never collide',
        () async {
      final backend = MemoryBackend();
      final store = LedgerStore(backend: backend);
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        openingBalance: 1000000,
        smsDateMillis: 1000,
      );
      await store.addManualTransaction(
        account: account,
        amountToman: 10000,
        reason: 'gift',
      );
      await store.addManualTransaction(
        account: account,
        amountToman: 10000,
        reason: 'gift',
      );
      final manuals = (await store.loadDocuments())
          .where((d) => d.source == 'manual')
          .toList();
      expect(manuals, hasLength(2));
      expect(manuals[0].id, isNot(manuals[1].id));
      for (final doc in manuals) {
        expect(doc.id, matches(RegExp(r'^doc-manual-[0-9a-f]{16}$')));
      }
    });

    test('a manual reason is capped at 200 characters', () async {
      final backend = MemoryBackend();
      final store = LedgerStore(backend: backend);
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        openingBalance: 1000000,
        smsDateMillis: 1000,
      );
      await store.addManualTransaction(
        account: account,
        amountToman: 10000,
        reason: 'x' * 300,
      );
      final manual = (await store.loadDocuments())
          .firstWhere((d) => d.source == 'manual');
      expect(manual.reason.length, 200);
    });
  });

  group('C-N05 processed-SMS dedup list is capped', () {
    test('the list is pruned to the newest 2000 hashes', () async {
      final backend = MemoryBackend();
      final store = LedgerStore(backend: backend);
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        openingBalance: 1000000,
        smsDateMillis: 1000,
      );
      backend.stringLists[LedgerStore.processedSmsKey] =
          List.generate(2005, (i) => 'old-hash-$i');
      await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'Test deposit 5000',
        smsDateMillis: 2000,
        parsedAmount: 5000,
      );
      final processed = await backend.loadStringList(
        LedgerStore.processedSmsKey,
      );
      expect(processed.length, LedgerStore.maxProcessedSms);
      expect(processed.contains('old-hash-0'), isFalse);
      // The new SMS hash was kept.
      expect(processed.last.length, 64);
    });
  });

  group('C-S05 corrupt-but-parseable entries fail closed', () {
    test('loadDocuments rejects a document with an empty id', () async {
      final backend = MemoryBackend();
      backend.lists[LedgerStore.documentsKey] = [
        {
          'id': '',
          'accountId': 'acc-1',
          'kind': 'transaction',
          'amountToman': 1,
          'description': '',
          'createdAtMillis': 1,
        },
      ];
      final store = LedgerStore(backend: backend);
      await expectLater(
        store.loadDocuments(),
        throwsA(isA<CorruptStoreException>()),
      );
    });

    test('sync rejects a stored list with a non-map element', () async {
      final backend = MemoryBackend();
      await backend.saveString(
        LedgerStore.accountsKey,
        '[{"id":"a1"}, 42]',
      );
      final transport = FakeTransport();
      final result = await runSync(backend, transport);
      expect(result.ok, isFalse);
      expect(result.errorKey, 'syncErrorLocalRead');
    });

    test('JsonStore loadList throws on a non-map element', () async {
      SharedPreferences.setMockInitialValues({
        'mixed_list': '[{"a":1}, 42]',
      });
      final store = JsonStore(encryptValues: false);
      await expectLater(
        store.loadList('mixed_list'),
        throwsA(isA<CorruptStoreException>()),
      );
    });

    test('JsonStore strict string-list read throws on bad entries',
        () async {
      vault_mock.fakeVault.clear();
      SharedPreferences.setMockInitialValues({});
      vault_mock.installPersistingVaultMock();
      final writer = JsonStore(encryptValues: true);
      await writer.saveStringList('senders', ['Mellat', 'Tejarat']);
      // Lose the encryption key: the stored entries can no longer
      // be decrypted.
      vault_mock.fakeVault.remove('locket_local_enc_key');
      final reader = JsonStore(encryptValues: true);
      await expectLater(
        reader.loadStringListStrict('senders'),
        throwsA(isA<CorruptStoreException>()),
      );
      // The lenient read still drops the unreadable entries.
      expect(await reader.loadStringList('senders'), isEmpty);
    });
  });

  group('C-S08 strict sender reads fail the run, never shrink', () {
    test('an unreadable sender list fails the sync run', () async {
      final backend = StrictStringListFailingBackend();
      backend.stringLists[LedgerStore.monitoredSendersKey] = ['Mellat'];
      final transport = FakeTransport();
      transport.rows['monitored_sender|monitored_sender-x'] = SyncRow(
        entity: 'monitored_sender',
        id: 'monitored_sender-x',
        payload: {'sender': 'Tejarat'},
        updatedAtMs: 0,
      );
      final result = await runSync(backend, transport);
      expect(result.ok, isFalse);
      // The local list was never re-saved shortened.
      expect(
        await backend.loadStringList(LedgerStore.monitoredSendersKey),
        ['Mellat'],
      );
    });
  });

  group('C-N08 mirror keys split on the first separator only', () {
    test('a tombstone for an id containing | is still pushed', () async {
      final backend = MemoryBackend();
      await backend.saveString(
        SyncRepository.mirrorKey,
        jsonEncode({
          'account|acc|x': {'u': 1000, 'h': 'deadbeef'},
        }),
      );
      final transport = FakeTransport();
      final result = await runSync(backend, transport);
      expect(result.ok, isTrue);
      final tombstone = transport.rows['account|acc|x'];
      expect(tombstone, isNotNull);
      expect(tombstone!.entity, 'account');
      expect(tombstone.id, 'acc|x');
      expect(tombstone.deleted, isTrue);
    });
  });

  group('C-N03 PIN hash iteration cap and constant-time v1', () {
    setUp(() {
      _pinVault.clear();
      _installPinVaultMock();
    });

    test('a stored hash claiming over 1,000,000 iterations never verifies',
        () async {
      final salt = base64Url.encode(List<int>.filled(16, 7));
      final derived = base64Url.encode(List<int>.filled(32, 0));
      _pinVault['locket_pin_hash'] = 'v3\$$salt\$1000001\$$derived';
      final pinLock = PinLock();
      // Returns false immediately instead of spinning a million
      // HMAC iterations.
      expect(await pinLock.verifyPin('1234'), isFalse);
    });

    test('a legacy v1 bare hash still verifies once', () async {
      const pin = '1234';
      _pinVault['locket_pin_hash'] =
          sha256.convert(utf8.encode(pin)).toString();
      final pinLock = PinLock();
      expect(await pinLock.verifyPin(pin), isTrue);
      expect(await pinLock.verifyPin('0000'), isFalse);
    });

    test('a normal v3 PIN still verifies', () async {
      final pinLock = PinLock();
      await pinLock.setPin('1234');
      expect(await pinLock.verifyPin('1234'), isTrue);
      expect(await pinLock.verifyPin('0000'), isFalse);
    });
  });

  group('S-S02 Supabase URLs must be https', () {
    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_storageChannel,
              (MethodCall call) async {
        return null;
      });
    });

    test('a real client is never built for an http URL', () {
      expect(
        () => SupabaseSyncTransport(
          config: const SyncConfig(
            url: 'http://example.com',
            anonKey: 'k',
          ),
        ),
        throwsArgumentError,
      );
    });

    test('an injected test client is still accepted as given', () async {
      final client = SupabaseClient('http://127.0.0.1:1', 'test-anon-key');
      final transport = SupabaseSyncTransport(
        config: const SyncConfig(
          url: 'http://127.0.0.1:1',
          anonKey: 'test-anon-key',
        ),
        client: client,
      );
      await transport.ready;
      expect(await transport.isSignedIn(), isFalse);
    });
  });

  group('S-S01/C-S07 transport bounds', () {
    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_storageChannel,
              (MethodCall call) async {
        return null;
      });
    });

    test('upsert bounds and chunking are configured', () {
      expect(SupabaseSyncTransport.upsertChunkSize, 100);
      expect(SupabaseSyncTransport.maxFetchedRows, 10000);
    });

    test('a chunked upsert reports failure instead of hanging', () async {
      final client = SupabaseClient('http://127.0.0.1:1', 'test-anon-key');
      final transport = SupabaseSyncTransport(
        config: const SyncConfig(
          url: 'http://127.0.0.1:1',
          anonKey: 'test-anon-key',
        ),
        client: client,
      );
      await transport.ready;
      // 250 rows: three chunks, each refused immediately, reported
      // once as a transport failure.
      final rows = List.generate(
        250,
        (i) => SyncRow(
          entity: 'asset',
          id: 'asset-$i',
          payload: {'kind': 'cash', 'name': 'Wallet $i', 'amount': 1.0},
          updatedAtMs: 1000,
        ),
      );
      await expectLater(
        transport.upsert(rows),
        throwsA(isA<SyncTransportException>()),
      );
    });
  });
}
