import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/sync/sync_models.dart';
import 'package:locket/core/sync/sync_repository.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:locket/features/accounting/accounting_models.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/notifications/notification_settings.dart';
import 'package:locket/features/reminders/dues.dart';

import 'memory_backend.dart';

Due _due({
  String id = 'due-1',
  String kind = 'cheque',
  String direction = 'pay',
  String title = 'Car payment',
  int amount = 5000000,
  int dueDateMillis = 0,
  String linkedAccountId = '',
  bool remindThreeDaysBefore = false,
}) {
  return Due(
    id: id,
    kind: kind,
    direction: direction,
    title: title,
    amountToman: amount,
    dueDateMillis:
        dueDateMillis == 0 ? DateTime(2026, 12, 20).millisecondsSinceEpoch : dueDateMillis,
    linkedAccountId: linkedAccountId,
    remindThreeDaysBefore: remindThreeDaysBefore,
  );
}

void main() {
  group('Due model (R-115)', () {
    test('round-trips every field through JSON', () {
      final due = Due(
        id: 'd1',
        kind: 'installment',
        direction: 'receive',
        title: 'Loan from Ali',
        amountToman: 12000000,
        dueDateMillis: 1797000000000,
        counterparty: 'Ali',
        reference: 'SAYAD-123',
        note: 'monthly',
        status: 'pending',
        recurrence: 'none',
        seriesId: 's1',
        seriesIndex: 3,
        seriesCount: 12,
        partialPaidToman: 2000000,
        linkedAccountId: 'acc-1',
        createdAtMillis: 1,
        updatedAtMillis: 2,
      );
      final parsed = Due.fromJson(due.toJson());
      expect(parsed.kind, 'installment');
      expect(parsed.direction, 'receive');
      expect(parsed.seriesIndex, 3);
      expect(parsed.seriesCount, 12);
      expect(parsed.partialPaidToman, 2000000);
      expect(parsed.linkedAccountId, 'acc-1');
      // A legacy row (a JSON without the newer fields) reads with
      // defaults, never throws.
      final legacy = Due.fromJson({'id': 'x', 'title': 't'});
      expect(legacy.status, 'pending');
      expect(legacy.status, 'pending'); // defaults, never throws
    });

    test('remaining decreases with partial payments and clamps at zero',
        () {
      final due = _due(amount: 5000000);
      expect(due.remainingToman, 5000000);
      final half = due.copyWith(partialPaidToman: 3000000);
      expect(half.remainingToman, 2000000);
      final over = due.copyWith(partialPaidToman: 9999999);
      expect(over.remainingToman, 0);
    });
  });

  group('DuesStore (R-115 step A)', () {
    test('add/update/remove round-trip and undo restore', () async {
      final store = DuesStore(backend: MemoryBackend());
      final added = await store.add(_due());
      expect(added.id, isNotEmpty);
      expect(added.createdAtMillis, greaterThan(0));

      final updated = await store.update(
        added.copyWith(title: 'Car payment 2026'),
      );
      expect(updated.title, 'Car payment 2026');

      final removed = await store.remove(added.id);
      expect(removed, hasLength(1));
      expect(await store.load(), isEmpty);

      await store.restore(removed);
      expect((await store.load()).length, 1);
    });

    test('remove with wholeSeries removes every occurrence of the series',
        () async {
      final store = DuesStore(backend: MemoryBackend());
      final occurrences = generateInstallmentSeries(
        title: 'Loan',
        totalToman: 6000000,
        count: 3,
        first: DateTime(2026, 12, 1),
        direction: 'pay',
      );
      for (final due in occurrences) {
        await store.add(due);
      }
      expect((await store.load()).length, 3);
      final firstId = (await store.load()).first.id;
      final removed = await store.remove(firstId, wholeSeries: true);
      expect(removed, hasLength(3));
      expect(await store.load(), isEmpty);
    });

    test('pendingSorted puts overdue items first, then by date',
        () async {
      final store = DuesStore(backend: MemoryBackend());
      final now = DateTime(2026, 12, 10).millisecondsSinceEpoch;
      await store.add(_due(
        id: 'a',
        dueDateMillis: DateTime(2026, 12, 25).millisecondsSinceEpoch,
      ));
      await store.add(_due(
        id: 'b',
        dueDateMillis: DateTime(2026, 12, 5).millisecondsSinceEpoch,
      ));
      await store.add(_due(
        id: 'c',
        dueDateMillis: DateTime(2026, 12, 15).millisecondsSinceEpoch,
      ));
      final sorted = await store.pendingSorted(nowMillis: now);
      expect(sorted.map((d) => d.id).toList(), ['b', 'c', 'a']);
    });

    test('corrupt dues data throws, never reads as empty (C-01)',
        () async {
      final backend = MemoryBackend();
      await backend.saveString('dues', 'not-json');
      final store = DuesStore(backend: backend);
      await expectLater(
        store.load(),
        throwsA(isA<CorruptStoreException>()),
      );
    });
  });

  group('mark-as-paid and the double-count protection (R-126)', () {
    Future<BankAccount> seedAccount(LedgerStore ledger) async {
      final account = await ledger.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        openingBalance: 0,
        smsDateMillis: 1,
      );
      return ledger.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'test',
        smsDateMillis: 1,
        parsedAmount: 10000000,
        statedBalance: 10000000,
      );
    }

    test('SMS before mark-paid: the payment links, never posts twice',
        () async {
      final backend = MemoryBackend();
      final ledger = LedgerStore(backend: backend);
      final store = DuesStore(backend: backend, ledger: ledger);
      final account = await seedAccount(ledger);
      final balanceAfterSeed = account.balanceToman;

      // The bank SMS records the 1,000,000 payment first. The
      // times are now-relative: ledger documents stamp their
      // creation with the real clock, and the ±24 h match window
      // compares against it.
      final now = DateTime.now().millisecondsSinceEpoch;
      final smsTime = now - 3600000;
      final afterSms = await ledger.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'withdrawal 1000000',
        smsDateMillis: smsTime,
        parsedAmount: -1000000,
        statedBalance: balanceAfterSeed - 1000000,
      );
      expect(afterSms.balanceToman, balanceAfterSeed - 1000000);

      // Mark-as-paid now: it must LINK the SMS document, not post a
      // second one. The balance does not move again.
      final due = await store.add(_due(
        title: 'Rent',
        amount: 1000000,
        linkedAccountId: account.id,
      ));
      final marked = await store.markPaid(due.id, nowMillis: now);
      expect(marked.status, 'paid');
      expect(marked.postedDocumentId, isNotNull);

      final docs = await ledger.documentsForAccount(account.id);
      final paymentDocs = docs
          .where((d) => d.kind == 'transaction' && d.amountToman == -1000000)
          .toList();
      expect(paymentDocs, hasLength(1));
      expect(paymentDocs.first.dueId, due.id);
      expect(paymentDocs.first.source, 'sms');
      // The balance moved exactly once.
      final refreshed = (await ledger.loadAccounts()).first;
      expect(refreshed.balanceToman, balanceAfterSeed - 1000000);
    });

    test('mark-paid before SMS: the later SMS links into the posted doc',
        () async {
      final backend = MemoryBackend();
      final ledger = LedgerStore(backend: backend);
      final store = DuesStore(backend: backend, ledger: ledger);
      final account = await seedAccount(ledger);
      final balanceAfterSeed = account.balanceToman;

      final due = await store.add(_due(
        title: 'Rent',
        amount: 1000000,
        linkedAccountId: account.id,
      ));
      final now = DateTime.now().millisecondsSinceEpoch;
      final paidAt = now - 3600000;
      final marked = await store.markPaid(due.id, nowMillis: paidAt);
      expect(marked.postedDocumentId, isNotNull);
      final afterMark = (await ledger.loadAccounts()).first;
      expect(afterMark.balanceToman, balanceAfterSeed - 1000000);

      // The bank SMS for the same payment arrives 2 hours later. It
      // must LINK into the posted document (no second transaction,
      // no second balance move) and confirm the stated balance.
      final afterSms = await ledger.applyBankSms(
        account: afterMark,
        sender: 'Mellat',
        body: 'withdrawal 1000000',
        smsDateMillis: paidAt + 2 * 3600000,
        parsedAmount: -1000000,
        statedBalance: balanceAfterSeed - 1000000,
      );
      expect(afterSms.balanceToman, balanceAfterSeed - 1000000);
      final docs = await ledger.documentsForAccount(account.id);
      final paymentDocs = docs
          .where((d) => d.kind == 'transaction' && d.amountToman == -1000000)
          .toList();
      expect(paymentDocs, hasLength(1));
      expect(paymentDocs.first.source, 'due');
      expect(paymentDocs.first.dueId, due.id);
    });

    test('an unrelated SMS still books normally', () async {
      final backend = MemoryBackend();
      final ledger = LedgerStore(backend: backend);
      final store = DuesStore(backend: backend, ledger: ledger);
      final account = await seedAccount(ledger);
      final balanceAfterSeed = account.balanceToman;

      final due = await store.add(_due(
        title: 'Rent',
        amount: 1000000,
        linkedAccountId: account.id,
      ));
      final now = DateTime.now().millisecondsSinceEpoch;
      await store.markPaid(due.id, nowMillis: now);

      // A different amount an hour later: no link, books normally.
      final afterSms = await ledger.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'withdrawal 777000',
        smsDateMillis: now + 3600000,
        parsedAmount: -777000,
        statedBalance: balanceAfterSeed - 1000000 - 777000,
      );
      expect(afterSms.balanceToman, balanceAfterSeed - 1777000);
    });

    test('undo reverses the posted transaction; undo of a linked doc '
        'only unclaims', () async {
      final backend = MemoryBackend();
      final ledger = LedgerStore(backend: backend);
      final store = DuesStore(backend: backend, ledger: ledger);
      final account = await seedAccount(ledger);
      final balanceAfterSeed = account.balanceToman;

      // Posted path: undo removes the doc and restores the balance.
      final posted = await store.add(_due(
        id: 'due-post',
        title: 'Rent',
        amount: 1000000,
        linkedAccountId: account.id,
      ));
      await store.markPaid(posted.id);
      var balance = (await ledger.loadAccounts()).first.balanceToman;
      expect(balance, balanceAfterSeed - 1000000);
      await store.unmarkPaid(posted.id);
      balance = (await ledger.loadAccounts()).first.balanceToman;
      expect(balance, balanceAfterSeed);
      final afterUndo = await store.load();
      expect(
        afterUndo.firstWhere((d) => d.id == posted.id).status,
        'pending',
      );

      // Linked path: the SMS doc survives, only the claim clears.
      final smsTime = DateTime.now().millisecondsSinceEpoch;
      await ledger.applyBankSms(
        account: (await ledger.loadAccounts()).first,
        sender: 'Mellat',
        body: 'withdrawal 1000000',
        smsDateMillis: smsTime,
        parsedAmount: -1000000,
        statedBalance: balanceAfterSeed - 1000000,
      );
      final linked = await store.add(_due(
        id: 'due-link',
        title: 'Second rent',
        amount: 1000000,
        linkedAccountId: account.id,
      ));
      await store.markPaid(
        linked.id,
        nowMillis: smsTime + 3600000,
      );
      await store.unmarkPaid(linked.id);
      final docs = await ledger.documentsForAccount(account.id);
      final smsDoc = docs.firstWhere(
        (d) => d.amountToman == -1000000 && d.source == 'sms',
      );
      expect(smsDoc.dueId, '');
      // The money fact stays (the balance keeps the -1,000,000).
      final finalBalance = (await ledger.loadAccounts()).first.balanceToman;
      expect(finalBalance, balanceAfterSeed - 1000000);
    });

    test('a partial payment accumulates and stays pending (R-127)',
        () async {
      final store = DuesStore(backend: MemoryBackend());
      final due = await store.add(_due(amount: 5000000));
      final partial = await store.payPartial(due.id, 2000000);
      expect(partial.status, 'pending');
      expect(partial.partialPaidToman, 2000000);
      expect(partial.remainingToman, 3000000);
      // Another partial crossing the remainder pays it off in full.
      final full = await store.payPartial(due.id, 3000000);
      expect(full.status, 'paid');
    });
  });

  group('series and recurrence (R-115 step C, R-127)', () {
    test('installment series splits the total and caps the count', () {
      final dues = generateInstallmentSeries(
        title: 'Loan',
        totalToman: 12000000,
        count: 12,
        first: DateTime(2026, 12, 1),
        direction: 'pay',
      );
      expect(dues, hasLength(12));
      expect(dues.map((d) => d.amountToman).reduce((a, b) => a + b),
          12000000);
      expect(dues.first.seriesIndex, 1);
      expect(dues.last.seriesIndex, 12);
      expect(
        dues.map((d) => d.seriesId).toSet(),
        hasLength(1),
      );

      // A count over the cap is clamped to 60.
      final over = generateInstallmentSeries(
        title: 'Loan',
        totalToman: 60000000,
        count: 100,
        first: DateTime(2026, 12, 1),
        direction: 'pay',
      );
      expect(over, hasLength(60));
    });

    test('monthly stepping clamps the day (Jan 31 + 1 month = Feb 28)',
        () {
      final dues = generateInstallmentSeries(
        title: 'Loan',
        totalToman: 2,
        count: 2,
        first: DateTime(2026, 1, 31),
        direction: 'pay',
      );
      final second =
          DateTime.fromMillisecondsSinceEpoch(dues[1].dueDateMillis);
      expect(second.month, 2);
      expect(second.day, 28);
    });

    test('monthly task occurrences cap at 24 (R-127)', () {
      final dues = generateMonthlyTaskOccurrences(
        title: 'Rent',
        amountToman: 8000000,
        first: DateTime(2026, 12, 1),
        direction: 'pay',
      );
      expect(dues, hasLength(24));
      expect(dues.every((d) => d.recurrence == 'monthly'), isTrue);
    });
  });

  group('reminder fire times (R-128, R-142 R-D9/D-160)', () {
    test('two fires by default: 1 day and morning of the due date', () {
      final dueDate = DateTime(2026, 12, 20);
      final due = _due(dueDateMillis: dueDate.millisecondsSinceEpoch);
      final fires = reminderFireTimes(
        due,
        nowMillis: DateTime(2026, 12, 1).millisecondsSinceEpoch,
      );
      expect(fires, hasLength(2));
      final hour8 = 8 * 3600000;
      expect(
        fires[0],
        DateTime(2026, 12, 19).millisecondsSinceEpoch + hour8,
      );
      expect(
        fires[1],
        DateTime(2026, 12, 20).millisecondsSinceEpoch + hour8,
      );
    });

    test('the -3d opt-in adds the third fire time back', () {
      final dueDate = DateTime(2026, 12, 20);
      final due = _due(
        dueDateMillis: dueDate.millisecondsSinceEpoch,
        remindThreeDaysBefore: true,
      );
      final fires = reminderFireTimes(
        due,
        nowMillis: DateTime(2026, 12, 1).millisecondsSinceEpoch,
      );
      expect(fires, hasLength(3));
      final hour8 = 8 * 3600000;
      expect(
        fires[0],
        DateTime(2026, 12, 17).millisecondsSinceEpoch + hour8,
      );
    });

    test('past fire times are dropped, never scheduled in the past', () {
      final dueDate = DateTime(2026, 12, 20);
      final due = _due(dueDateMillis: dueDate.millisecondsSinceEpoch);
      final fires = reminderFireTimes(
        due,
        nowMillis: DateTime(2026, 12, 18, 12).millisecondsSinceEpoch,
      );
      // The 17th (3 days before) is past; the 19th and the 20th
      // remain.
      expect(fires, hasLength(2));
      expect(
        fires.first,
        DateTime(2026, 12, 19).millisecondsSinceEpoch + 8 * 3600000,
      );
    });
  });

  group('notification settings and quiet hours (R-128)', () {
    test('settings round-trip through the device-local store', () async {
      final store = NotificationSettingsStore(backend: MemoryBackend());
      final defaults = await store.load();
      expect(defaults.duesEnabled, isTrue);
      expect(defaults.quietStartHour, 22);

      await store.save(defaults.copyWith(
        duesEnabled: false,
        quietStartHour: 23,
        quietEndHour: 6,
      ));
      final loaded = await store.load();
      expect(loaded.duesEnabled, isFalse);
      expect(loaded.quietStartHour, 23);
      expect(loaded.quietEndHour, 6);
    });

    test('quiet hours handle the midnight-wrapping window', () {
      const settings = NotificationSettings(quietStartHour: 22, quietEndHour: 7);
      expect(isQuietHour(23, settings), isTrue);
      expect(isQuietHour(3, settings), isTrue);
      expect(isQuietHour(7, settings), isFalse);
      expect(isQuietHour(21, settings), isFalse);
      // A same-day window (13 -> 15).
      const day = NotificationSettings(quietStartHour: 13, quietEndHour: 15);
      expect(isQuietHour(14, day), isTrue);
      expect(isQuietHour(12, day), isFalse);
      // Equal hours mean no quiet window at all.
      const none = NotificationSettings(quietStartHour: 9, quietEndHour: 9);
      expect(isQuietHour(9, none), isFalse);
    });
  });

  group('low-balance fire-once re-arm (R-128)', () {
    test('fires once under the threshold and re-arms above it', () async {
      final arming = LowBalanceArming(backend: MemoryBackend());
      final account = BankAccount(
        id: 'acc-1',
        bankName: 'Tejarat',
        cardNumber: '',
        accountNumber: '',
        iban: '',
        balanceToman: 900000,
      );
      // Under the 1,000,000 default: fires.
      expect(await arming.shouldFire(account), isTrue);
      // Still under: stays silent (fire-once).
      expect(await arming.shouldFire(account), isFalse);
      // Back above: re-arms.
      final above = BankAccount(
        id: account.id,
        bankName: account.bankName,
        cardNumber: account.cardNumber,
        accountNumber: account.accountNumber,
        iban: account.iban,
        balanceToman: 2000000,
        lowBalanceThresholdToman: account.lowBalanceThresholdToman,
      );
      expect(await arming.shouldFire(above), isFalse);
      // Under again: fires a second time.
      expect(await arming.shouldFire(account), isTrue);
    });

    test('a per-card threshold overrides the default (D-143)', () async {
      final arming = LowBalanceArming(backend: MemoryBackend());
      final account = BankAccount(
        id: 'acc-2',
        bankName: 'Tejarat',
        cardNumber: '',
        accountNumber: '',
        iban: '',
        balanceToman: 900000,
        lowBalanceThresholdToman: 500000,
      );
      // 900,000 is above the card's own 500,000 threshold.
      expect(await arming.shouldFire(account), isFalse);
    });
  });

  group('the due sync entity (R-115)', () {
    test('collectLocal carries dues and applyRemote applies them by id',
        () async {
      final backend = MemoryBackend();
      final store = DuesStore(backend: backend);
      await store.add(_due(id: 'due-x', title: 'Synced rent'));

      // Collect: the entity list contains 'due' with the row's
      // payload.
      final repo = SyncRepository(backend: backend);
      final collected = await repo.collectLocal();
      expect(collected.keys, contains(SyncEntities.due));
      final rows = collected[SyncEntities.due]!;
      expect(rows, hasLength(1));
      expect(rows.first.id, 'due-x');
      expect(rows.first.payload['title'], 'Synced rent');

      // Apply: a remote row with a newer timestamp wins; an older
      // one loses.
      await store.update(
        (await store.load()).first.copyWith(title: 'Local edit'),
      );
      final remote = SyncRow(
        entity: SyncEntities.due,
        id: 'due-x',
        payload: {
          ...rows.first.payload,
          'title': 'Remote edit',
          'updatedAtMillis':
              (rows.first.payload['updatedAtMillis'] as int) + 5000,
        },
        updatedAtMs:
            (rows.first.payload['updatedAtMillis'] as int) + 5000,
      );
      await repo.applyRemote([remote]);
      final applied = await store.load();
      expect(applied.first.title, 'Remote edit');
    });
  });
}
