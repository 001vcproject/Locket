import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:locket/core/sync/sync_engine.dart';
import 'package:locket/core/sync/sync_models.dart';
import 'package:locket/core/sync/sync_repository.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:locket/features/authenticator/authenticator_models.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:locket/features/daftarche/notebook_models.dart';
import 'package:locket/features/daftarche/notebook_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_backend.dart';
import 'notebook_fakes.dart';
import 'sync_engine_test.dart';
import 'vault_mock.dart';

/// Round 3 fix tests for the R-096 deep audit (empty-id rejection and
/// unguarded sync casts). Every test pins one finding: the old code
/// fails it, the fixed code passes it. All secrets and values below
/// are synthetic test values, never real ones.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('R3-C01 local loads reject an empty id', () {
    setUp(() {
      // A persisting vault fake (see vault_mock.dart): the heal widget
      // test below saves through the real JsonStore, and on Windows
      // that save needs a vault — without one the bounded wait leaves
      // the save unfinished when pumpAndSettle stops (D-090), so the
      // healed id never lands and the test fails on the Windows
      // runner only.
      fakeVault.clear();
      installPersistingVaultMock();
    });

    test('loadAccounts rejects an account with an empty id', () async {
      final backend = MemoryBackend();
      await backend.saveList(LedgerStore.accountsKey, [
        BankAccount(
          bankName: 'Tejarat',
          cardNumber: '6037991122334455',
          accountNumber: '1234567890',
          iban: 'IR000000000000000000000001',
          balanceToman: 0,
          id: '',
        ).toJson(),
      ]);
      final store = LedgerStore(backend: backend);
      await expectLater(
        store.loadAccounts(),
        throwsA(isA<CorruptStoreException>()),
      );
    });

    test('loadProfiles rejects a profile with an empty id', () async {
      final backend = MemoryBackend();
      await backend.saveList(NotebookStore.profilesKey, [
        EmailProfile(id: '', email: 'meelad@example.com').toJson(),
      ]);
      final store = NotebookStore(
        backend: backend,
        vault: InMemorySecretVault(),
      );
      await expectLater(
        store.loadProfiles(),
        throwsA(isA<CorruptStoreException>()),
      );
    });

    test('loadCredentials rejects a credential with an empty id',
        () async {
      final backend = MemoryBackend();
      await backend.saveList(NotebookStore.credentialsKey, [
        NotebookCredential(
          id: '',
          profileId: 'p1',
          title: 'API Key',
        ).toJson(),
      ]);
      final store = NotebookStore(
        backend: backend,
        vault: InMemorySecretVault(),
      );
      await expectLater(
        store.loadCredentials(),
        throwsA(isA<CorruptStoreException>()),
      );
    });

    test('loadPresets rejects a preset with an empty id', () async {
      final backend = MemoryBackend();
      await backend.saveList(NotebookStore.presetsKey, [
        CredentialPreset(id: '', title: 'API Key').toJson(),
      ]);
      final store = NotebookStore(
        backend: backend,
        vault: InMemorySecretVault(),
      );
      await expectLater(
        store.loadPresets(),
        throwsA(isA<CorruptStoreException>()),
      );
    });

    test('AuthenticatorStore loadAccounts rejects an empty id',
        () async {
      final backend = MemoryBackend();
      await backend.saveList(AuthenticatorStore.accountsKey, [
        AuthenticatorAccount(
          id: '',
          issuer: 'GitHub',
          accountName: 'meelad@example.com',
        ).toJson(),
      ]);
      final store = AuthenticatorStore(backend: backend);
      await expectLater(
        store.loadAccounts(),
        throwsA(isA<CorruptStoreException>()),
      );
    });

    testWidgets('OtherAssetsPage heals a stored asset without an id',
        (WidgetTester tester) async {
      // A legacy asset saved before synchronization carries no id:
      // the page backfills one on load instead of rejecting the row,
      // so the next save cannot lose it (R3-C01).
      SharedPreferences.setMockInitialValues({
        'other_assets': jsonEncode([
          {
            'kind': 'cash',
            'name': 'Safe',
            'amount': 100,
            'id': '',
            'updatedAtMillis': 1000,
          },
        ]),
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: const Scaffold(
            body: OtherAssetsPage(locale: 'en'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Safe'), findsOneWidget);
      final stored = await JsonStore().loadList('other_assets');
      expect(stored, hasLength(1));
      expect(stored.single['id'] as String, isNotEmpty);
    });
  });

  group('R3-C01 sync collect rejects an empty id', () {
    test('a stored account without an id fails the run', () async {
      final backend = MemoryBackend();
      await backend.saveList(LedgerStore.accountsKey, [
        BankAccount(
          bankName: 'Tejarat',
          cardNumber: '6037991122334455',
          accountNumber: '1234567890',
          iban: 'IR000000000000000000000001',
          balanceToman: 0,
          id: '',
        ).toJson(),
      ]);
      final result = await runSync(backend, FakeTransport());
      expect(result.ok, isFalse);
      expect(result.errorKey, 'syncErrorLocalRead');
    });

    test('a stored legacy asset without an id is skipped, not failed',
        () async {
      // Assets are the exception to the collect guard (R3-C01): a
      // stored asset without an id is legitimate legacy data saved
      // before synchronization. The run still succeeds and nothing
      // is pushed — the engine skips the empty-id row, and the owning
      // page backfills the id on the next save. Same behaviour as
      // sync_engine_test.dart 'rows with an empty id are never
      // pushed'.
      final backend = MemoryBackend();
      await backend.saveList('other_assets', [
        OtherAsset(kind: 'cash', name: 'Safe', amount: 100, id: '')
            .toJson(),
      ]);
      final transport = FakeTransport();
      final result = await runSync(backend, transport);
      expect(result.ok, isTrue);
      expect(transport.rows, isEmpty);
    });

    test('a stored credential without an id fails the run', () async {
      final backend = MemoryBackend();
      await backend.saveList(NotebookStore.credentialsKey, [
        NotebookCredential(
          id: '',
          profileId: 'p1',
          title: 'API Key',
        ).toJson(),
      ]);
      final result = await runSync(backend, FakeTransport());
      expect(result.ok, isFalse);
      expect(result.errorKey, 'syncErrorLocalRead');
    });

    test('a stored profile without an id fails the run', () async {
      final backend = MemoryBackend();
      await backend.saveList(NotebookStore.profilesKey, [
        EmailProfile(id: '', email: 'meelad@example.com').toJson(),
      ]);
      final result = await runSync(backend, FakeTransport());
      expect(result.ok, isFalse);
      expect(result.errorKey, 'syncErrorLocalRead');
    });

    test('a stored preset without an id fails the run', () async {
      final backend = MemoryBackend();
      await backend.saveList(NotebookStore.presetsKey, [
        CredentialPreset(id: '', title: 'API Key').toJson(),
      ]);
      final result = await runSync(backend, FakeTransport());
      expect(result.ok, isFalse);
      expect(result.errorKey, 'syncErrorLocalRead');
    });

    test('a stored authenticator account without an id fails the run',
        () async {
      final backend = MemoryBackend();
      final vault = InMemorySecretVault();
      await backend.saveList(AuthenticatorStore.accountsKey, [
        AuthenticatorAccount(
          id: '',
          issuer: 'GitHub',
          accountName: 'meelad@example.com',
        ).toJson(),
      ]);
      final engine = SyncEngine(
        transport: FakeTransport(),
        backend: backend,
        repository: SyncRepository(backend: backend, vault: vault),
      );
      final result = await engine.synchronize();
      expect(result.ok, isFalse);
      expect(result.errorKey, 'syncErrorLocalRead');
    });
  });

  group('R3-C01 sync apply skips empty-id rows', () {
    test('empty-id rows never land, and a valid row still does',
        () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      SyncRow row(String entity, String id, Map<String, dynamic> p) {
        return SyncRow(
          entity: entity,
          id: id,
          payload: p,
          updatedAtMs: 1000,
        );
      }

      transport.rows['account|'] = row('account', '', {
        'bankName': 'Tejarat',
        'cardNumber': '6037991122334455',
        'accountNumber': '1234567890',
        'iban': 'IR000000000000000000000001',
        'sender': 'Tejarat',
        'accountClue': '',
        'ledgerAccountId': '',
        'createdAtMillis': 1000,
        'updatedAtMillis': 1000,
      });
      transport.rows['asset|'] = row('asset', '', {
        'kind': 'cash',
        'name': 'Bad',
        'amount': 1,
        'updatedAtMillis': 1000,
      });
      transport.rows['asset|asset-good'] = row('asset', 'asset-good', {
        'kind': 'cash',
        'name': 'Safe',
        'amount': 100,
        'updatedAtMillis': 1000,
      });
      transport.rows['credential|'] = row('credential', '', {
        'profileKey': 'profile-x',
        'title': 'Bad',
        'updatedAtMillis': 1000,
      });
      transport.rows['authenticator|'] = row('authenticator', '', {
        'issuer': 'Bad',
        'accountName': 'bad@example.com',
        'algorithm': 'SHA1',
        'digits': 6,
        'period': 30,
        'updatedAtMillis': 1000,
      });
      transport.rows['profile|'] = row('profile', '', {
        'email': 'bad@example.com',
        'description': '',
        'updatedAtMillis': 1000,
      });
      transport.rows['preset|'] = row('preset', '', {
        'title': 'Bad',
        'updatedAtMillis': 1000,
      });

      final result = await runSync(backend, transport);
      expect(result.ok, isTrue);
      expect(await readList(backend, LedgerStore.accountsKey), isEmpty);
      final assets = await readList(backend, 'other_assets');
      expect(assets.map((a) => a['id']).toList(), ['asset-good']);
      expect(
        await readList(backend, NotebookStore.credentialsKey),
        isEmpty,
      );
      expect(
        await readList(backend, AuthenticatorStore.accountsKey),
        isEmpty,
      );
      expect(await readList(backend, NotebookStore.profilesKey), isEmpty);
      expect(await readList(backend, NotebookStore.presetsKey), isEmpty);
      // The skipped rows are not recorded as synced: the next run
      // still succeeds instead of treating them as handled.
      expect((await runSync(backend, transport)).ok, isTrue);
    });
  });

  group('R3-S01 wrong-typed TOTP fields do not wedge sync', () {
    test('a digits string plus a valid row: the run succeeds',
        () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      SyncRow totpRow(String id, Object? digits) {
        return SyncRow(
          entity: 'authenticator',
          id: id,
          payload: {
            'issuer': 'GitHub',
            'accountName': 'meelad@example.com',
            'algorithm': 'SHA1',
            'digits': digits,
            'period': 30,
            'updatedAtMillis': 1000,
          },
          updatedAtMs: 1000,
        );
      }

      // The Round 3 repro: digits as the string '6', not the number.
      transport.rows['authenticator|bad-digits'] =
          totpRow('bad-digits', '6');
      transport.rows['authenticator|bad-algorithm'] = SyncRow(
        entity: 'authenticator',
        id: 'bad-algorithm',
        payload: {
          'issuer': 'GitHub',
          'accountName': 'meelad@example.com',
          'algorithm': 42,
          'digits': 6,
          'period': 30,
          'updatedAtMillis': 1000,
        },
        updatedAtMs: 1000,
      );
      transport.rows['authenticator|bad-period'] = SyncRow(
        entity: 'authenticator',
        id: 'bad-period',
        payload: {
          'issuer': 'GitHub',
          'accountName': 'meelad@example.com',
          'algorithm': 'SHA1',
          'digits': 6,
          'period': '30',
          'updatedAtMillis': 1000,
        },
        updatedAtMs: 1000,
      );
      transport.rows['authenticator|good'] = totpRow('good', 6);

      // A vault-backed engine, like production: without a vault the
      // collect step sees no authenticator rows, so the engine would
      // tombstone the just-applied account as "deleted locally" on
      // the next run. The valid account holds a secret, so its secret
      // is seeded first — collect reads it back for the secret row.
      final vault = InMemorySecretVault();
      await vault.write(
        '${AuthenticatorStore.accountSecretPrefix}good',
        'JBSWY3DPEHPK3PXP',
      );
      Future<SyncResult> syncWithVault() {
        return SyncEngine(
          transport: transport,
          backend: backend,
          repository: SyncRepository(backend: backend, vault: vault),
        ).synchronize();
      }

      final first = await syncWithVault();
      expect(first.ok, isTrue);
      final accounts =
          await AuthenticatorStore(backend: backend).loadAccounts();
      expect(accounts.map((a) => a.id).toList(), ['good']);
      // The same bad rows do not wedge the next run either.
      expect((await syncWithVault()).ok, isTrue);
      expect(
        (await AuthenticatorStore(backend: backend).loadAccounts())
            .map((a) => a.id)
            .toList(),
        ['good'],
      );
    });
  });

  group('R3-S02 wrong-typed values in other branches do not wedge sync',
      () {
    test('an asset row with a string amount plus a valid row',
        () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      transport.rows['asset|bad-amount'] = SyncRow(
        entity: 'asset',
        id: 'bad-amount',
        payload: {
          'kind': 'cash',
          'name': 'Bad',
          'amount': '100',
          'updatedAtMillis': 1000,
        },
        updatedAtMs: 1000,
      );
      transport.rows['asset|asset-good'] = SyncRow(
        entity: 'asset',
        id: 'asset-good',
        payload: {
          'kind': 'cash',
          'name': 'Safe',
          'amount': 100,
          'updatedAtMillis': 1000,
        },
        updatedAtMs: 1000,
      );
      // A missing optional field still applies with its default:
      // absent is not wrong-typed.
      transport.rows['asset|asset-no-kind'] = SyncRow(
        entity: 'asset',
        id: 'asset-no-kind',
        payload: {
          'name': 'No kind',
          'amount': 5,
          'updatedAtMillis': 1000,
        },
        updatedAtMs: 1000,
      );

      final first = await runSync(backend, transport);
      expect(first.ok, isTrue);
      final assets = await readList(backend, 'other_assets');
      expect(
        assets.map((a) => a['id']).toList(),
        ['asset-good', 'asset-no-kind'],
      );
      expect(
        assets
            .firstWhere((a) => a['id'] == 'asset-no-kind')['kind'],
        'cash',
      );
      expect((await runSync(backend, transport)).ok, isTrue);
    });

    test('a document row with a string amount plus a valid row',
        () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      transport.rows['document|doc-bad'] = SyncRow(
        entity: 'document',
        id: 'doc-bad',
        payload: {
          'accountId': 'acc-1',
          'kind': 'transaction',
          'amountToman': '5000',
          'description': '',
          'createdAtMillis': 1000,
          'updatedAtMillis': 1000,
        },
        updatedAtMs: 1000,
      );
      transport.rows['document|doc-good'] = SyncRow(
        entity: 'document',
        id: 'doc-good',
        payload: {
          'accountId': 'acc-1',
          'kind': 'transaction',
          'amountToman': 5000,
          'description': '',
          'createdAtMillis': 1000,
          'updatedAtMillis': 1000,
        },
        updatedAtMs: 1000,
      );

      final first = await runSync(backend, transport);
      expect(first.ok, isTrue);
      final documents = await readList(backend, LedgerStore.documentsKey);
      expect(documents.map((d) => d['id']).toList(), ['doc-good']);
      expect((await runSync(backend, transport)).ok, isTrue);
    });

    test('an account row with a numeric bank name plus a valid row',
        () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      transport.rows['account|acc-bad'] = SyncRow(
        entity: 'account',
        id: 'acc-bad',
        payload: {
          'bankName': 42,
          'cardNumber': '6037991122334455',
          'accountNumber': '1234567890',
          'iban': 'IR000000000000000000000001',
          'sender': 'Tejarat',
          'accountClue': '',
          'ledgerAccountId': '',
          'createdAtMillis': 1000,
          'updatedAtMillis': 1000,
        },
        updatedAtMs: 1000,
      );
      transport.rows['account|acc-good'] = SyncRow(
        entity: 'account',
        id: 'acc-good',
        payload: {
          'bankName': 'Tejarat',
          'cardNumber': '6037991122334455',
          'accountNumber': '1234567890',
          'iban': 'IR000000000000000000000001',
          'sender': 'Tejarat',
          'accountClue': '',
          'ledgerAccountId': '',
          'createdAtMillis': 1000,
          'updatedAtMillis': 1000,
        },
        updatedAtMs: 1000,
      );

      final first = await runSync(backend, transport);
      expect(first.ok, isTrue);
      final accounts = await readList(backend, LedgerStore.accountsKey);
      expect(accounts.map((a) => a['id']).toList(), ['acc-good']);
      expect((await runSync(backend, transport)).ok, isTrue);
    });
  });
}
