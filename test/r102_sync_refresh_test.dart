import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:locket/core/sync/sync_controller.dart';
import 'package:locket/core/sync/sync_engine.dart';
import 'package:locket/core/sync/sync_models.dart';
import 'package:locket/core/sync/sync_reload_watcher.dart';
import 'package:locket/core/sync/sync_repository.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_backend.dart';
import 'sync_engine_test.dart' show FakeTransport;
import 'vault_mock.dart';

/// R-102: sync visibility and the stale-list guard.
///
/// 1. The engine counts only NEW OR CHANGED remote rows as received,
///    so the Sync page's "N sent, M received" counter exposes a
///    silent no-op sync instead of echoing the table size.
/// 2. The controller keeps the last successful run's counts.
/// 3. A data page re-reads its data when a sync run applies changes,
///    although the IndexedStack keeps the page mounted (finding 1:
///    Windows pulled the dollar asset at 02:48 but the pages kept
///    their startup snapshot).
/// 4. A page save never wipes a row that synchronization applied
///    behind the page's back (finding 2: the stale in-memory list
///    used to overwrite the stored list, and the next sync turned the
///    wiped row into a tombstone — real data loss).
void main() {
  // The widget tests save through the real JsonStore; on Windows that
  // store encrypts, so the persisting fake vault (the D-090
  // precedent) keeps the save from stalling on the test host.
  setUp(() {
    fakeVault.clear();
    installPersistingVaultMock();
  });

  group('engine: received counts only new or changed rows', () {
    test('a repeat row is not counted, a new or changed row is',
        () async {
      final backend = MemoryBackend();
      await backend.saveList('other_assets', [
        {
          'kind': 'cash',
          'name': 'Wallet',
          'amount': 100.0,
          'id': 'x1',
          'updatedAtMillis': 1000,
        },
      ]);
      final transport = FakeTransport();
      final engine = SyncEngine(
        transport: transport,
        backend: backend,
        repository: SyncRepository(backend: backend),
      );

      // Run 1: the local row is pushed; the server sent nothing.
      final first = await engine.synchronize();
      expect(first.outcome, SyncRunOutcome.success);
      expect(first.pushed, 1);
      expect(first.received, 0);

      // Run 2: the server echoes the same row back — nothing new.
      final second = await engine.synchronize();
      expect(second.pushed, 0);
      expect(second.received, 0);

      // Run 3: another device added an asset — exactly one reception.
      transport.rows['asset|y1'] = const SyncRow(
        entity: 'asset',
        id: 'y1',
        payload: {
          'kind': 'dollar',
          'name': '',
          'amount': 17.0,
          'updatedAtMillis': 2000,
        },
        updatedAtMs: 2000,
      );
      final third = await engine.synchronize();
      expect(third.received, 1);
      expect(third.pushed, 0);

      // Run 4: the same row arrives again — no reception.
      final fourth = await engine.synchronize();
      expect(fourth.received, 0);

      // Run 5: the remote row is edited — a reception again.
      transport.rows['asset|y1'] = const SyncRow(
        entity: 'asset',
        id: 'y1',
        payload: {
          'kind': 'dollar',
          'name': 'Trip cash',
          'amount': 25.0,
          'updatedAtMillis': 3000,
        },
        updatedAtMs: 3000,
      );
      final fifth = await engine.synchronize();
      expect(fifth.received, 1);
    });

    test('a fresh device counts the whole table as received', () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      transport.rows['asset|y1'] = const SyncRow(
        entity: 'asset',
        id: 'y1',
        payload: {'kind': 'cash', 'name': '', 'amount': 1.0},
        updatedAtMs: 1,
      );
      transport.rows['account|a1'] = const SyncRow(
        entity: 'account',
        id: 'a1',
        payload: {'bankName': 'Test Bank', 'updatedAtMillis': 1},
        updatedAtMs: 1,
      );
      final engine = SyncEngine(
        transport: transport,
        backend: backend,
        repository: SyncRepository(backend: backend),
      );
      final result = await engine.synchronize();
      expect(result.outcome, SyncRunOutcome.success);
      expect(result.received, 2);
    });
  });

  group('controller: last-run counter', () {
    test('exposes the last successful run, resets on sign-out',
        () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final controller = SyncController(
        transport: transport,
        backend: backend,
        connectivityEnabled: false,
      );
      addTearDown(controller.dispose);

      expect(controller.lastPushed, 0);
      expect(controller.lastReceived, 0);

      await backend.saveList('other_assets', [
        {
          'kind': 'cash',
          'name': 'Wallet',
          'amount': 100.0,
          'id': 'x1',
          'updatedAtMillis': 1000,
        },
      ]);
      await controller.initialize();
      expect(controller.lastPushed, 1);
      expect(controller.lastReceived, 0);

      transport.rows['asset|y1'] = const SyncRow(
        entity: 'asset',
        id: 'y1',
        payload: {
          'kind': 'dollar',
          'name': '',
          'amount': 17.0,
          'updatedAtMillis': 2000,
        },
        updatedAtMs: 2000,
      );
      await controller.synchronize();
      expect(controller.lastReceived, 1);

      // The counts belong to the account just signed out.
      await controller.signOut();
      expect(controller.lastPushed, 0);
      expect(controller.lastReceived, 0);
    });
  });

  group('SyncReloadWatcher', () {
    test('fires once per data change, never on a plain notification',
        () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final controller = SyncController(
        transport: transport,
        backend: backend,
        connectivityEnabled: false,
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      var calls = 0;
      final watcher = SyncReloadWatcher(controller, () => calls++);
      watcher.start();
      addTearDown(watcher.stop);

      // The first notification only primes the watcher.
      controller.notifyListeners();
      expect(calls, 0);

      // A data change (the last-sync marker moved) fires exactly once.
      transport.rows['asset|y1'] = const SyncRow(
        entity: 'asset',
        id: 'y1',
        payload: {'kind': 'cash', 'name': '', 'amount': 3.0},
        updatedAtMs: 5,
      );
      await controller.synchronize();
      expect(calls, 1);

      // A failed run (server unreachable) moves no data.
      transport.failUpserts = true;
      transport.signedIn = false;
      await controller.synchronize();
      expect(calls, 1);
    });
  });

  group('page re-read after sync (finding 1)', () {
    testWidgets('OtherAssetsPage shows an asset the next run applied',
        (WidgetTester tester) async {
      // The page and the sync engine share the same storage: both use
      // the real JsonStore over the mocked SharedPreferences, exactly
      // like production where the engine's backend IS the JsonStore.
      SharedPreferences.setMockInitialValues({});
      final backend = JsonStore();
      final transport = FakeTransport();
      final controller = SyncController(
        transport: transport,
        backend: backend,
        connectivityEnabled: false,
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: OtherAssetsPage(locale: 'en', syncController: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No assets yet.'), findsOneWidget);

      // Another device created the dollar asset; the next run pulls
      // it. The page is NOT rebuilt — the same State must pick the
      // change up through the sync controller alone.
      transport.rows['asset|sync-asset-1'] = const SyncRow(
        entity: 'asset',
        id: 'sync-asset-1',
        payload: {
          'kind': 'dollar',
          'name': '',
          'amount': 17.0,
          'updatedAtMillis': 2000,
        },
        updatedAtMs: 2000,
      );
      await controller.synchronize();
      await tester.pumpAndSettle();

      expect(find.text('No assets yet.'), findsNothing);
      // R-132: the row shows its quantity line "Quantity: 17 USD"
      // (the Toman value needs a rate, which this test has none of —
      // the value slot shows the no-rate dash instead).
      expect(find.textContaining('17 USD'), findsWidgets);
    });
  });

  group('stale-list guard (finding 2)', () {
    testWidgets('an asset edit never wipes a row sync applied behind '
        'the page\'s back', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'other_assets': jsonEncode([
          {
            'kind': 'cash',
            'name': 'Wallet',
            'amount': 100.0,
            'id': 'x1',
            'updatedAtMillis': 1000,
          },
        ]),
      });
      final backend = JsonStore();
      final transport = FakeTransport();
      final controller = SyncController(
        transport: transport,
        backend: backend,
        connectivityEnabled: false,
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: OtherAssetsPage(locale: 'en', syncController: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Synchronization applies a remote asset mid-session; the page
      // reloads it through the watcher.
      transport.rows['asset|y1'] = const SyncRow(
        entity: 'asset',
        id: 'y1',
        payload: {
          'kind': 'dollar',
          'name': '',
          'amount': 17.0,
          'updatedAtMillis': 2000,
        },
        updatedAtMs: 2000,
      );
      await controller.synchronize();
      await tester.pumpAndSettle();
      // The synced row is on the page (quantity line present).
      expect(find.textContaining('17 USD'), findsWidgets);

      // The owner then edits an asset through the sheet: the save must
      // land as a single-row upsert on a freshly read list, so the
      // synced row survives (the old whole-list save wiped it, and the
      // next sync pushed a tombstone for it — real data loss).
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      final nameField = find.widgetWithText(TextFormField, 'Name');
      expect(nameField, findsOneWidget);
      await tester.enterText(nameField, 'Emergency cash');
      final amountField = find.widgetWithText(TextFormField, 'Amount (Toman)');
      expect(amountField, findsOneWidget);
      await tester.enterText(amountField, '5');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final stored = await backend.loadList('other_assets');
      final ids = stored.map((row) => row['id'] as String).toSet();
      expect(stored, hasLength(3));
      expect(ids, containsAll(<String>['x1', 'y1']));
      expect(
        stored.where((row) => row['id'] == 'y1').single['amount'],
        17.0,
      );
    });

    test('LedgerStore.updateAccount merges into the stored list',
        () async {
      final backend = MemoryBackend();
      final ledger = LedgerStore(backend: backend);
      final accountA = BankAccount(
        id: 'a1',
        bankName: 'Test Bank',
        cardNumber: '1111222233334444',
        accountNumber: '111',
        iban: '',
        sender: 'TESTBANK',
        accountClue: '111',
        ledgerAccountId: 'ledger-a1',
        balanceToman: 0,
        createdAtMillis: 1000,
        updatedAtMillis: 1000,
      );
      await ledger.saveAccounts([accountA]);

      // Synchronization applies a new account behind the page's back
      // (the exact T3 shape: Windows pulled the two bank accounts).
      final accountB = BankAccount(
        id: 'b1',
        bankName: 'Second Bank',
        cardNumber: '5555666677778888',
        accountNumber: '222',
        iban: '',
        sender: 'SECONDBANK',
        accountClue: '222',
        ledgerAccountId: 'ledger-b1',
        balanceToman: 0,
        createdAtMillis: 2000,
        updatedAtMillis: 2000,
      );
      await backend.saveList(LedgerStore.accountsKey, [
        accountA.toJson(),
        accountB.toJson(),
      ]);

      // The page — holding its stale in-memory copy — edits A's IBAN
      // through the guarded single-row update.
      final edited = accountA.copyWith(
        iban: 'IR000000000000000000000001',
        updatedAtMillis: 3000,
      );
      expect(await ledger.updateAccount(edited), isTrue);

      final accounts = await ledger.loadAccounts();
      expect(accounts, hasLength(2));
      expect(
        accounts.map((a) => a.id).toSet(),
        equals(<String>{'a1', 'b1'}),
      );
      expect(
        accounts.firstWhere((a) => a.id == 'a1').iban,
        'IR000000000000000000000001',
      );
    });

    test('updateAccount adds a row the store does not know yet',
        () async {
      final backend = MemoryBackend();
      final ledger = LedgerStore(backend: backend);
      final account = BankAccount(
        id: 'new-1',
        bankName: 'Late Bank',
        cardNumber: '9999',
        accountNumber: '333',
        iban: '',
        sender: 'LATEBANK',
        accountClue: '333',
        ledgerAccountId: 'ledger-new-1',
        balanceToman: 0,
        createdAtMillis: 500,
        updatedAtMillis: 500,
      );
      expect(await ledger.updateAccount(account), isTrue);
      expect((await ledger.loadAccounts()).single.id, 'new-1');
    });
  });

  group('canonical payload hash (R-102)', () {
    test('7 and 7.0 hash the same: a PostgREST round-trip is not a change',
        () {
      expect(
        payloadHash({'amount': 7}),
        payloadHash({'amount': 7.0}),
      );
      expect(
        payloadHash({'a': 1, 'b': 2}),
        payloadHash({'b': 2.0, 'a': 1.0}),
      );
    });
  });
}
