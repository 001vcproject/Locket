// Reconciler tests for the Rial/Toman total-balance fix (R-144,
// owner report 2026-12-09): the Dashboard Total Balance showed
// 23,223,814,512 Toman while the real total was about 2,322,381,451
// Toman — the stored bank balances were 10x too large. The R-133
// parser is correct for new SMS, but a balance stored wrong before
// R-133 (a Rial value stored undivided as Toman) never self-corrects
// until a new balance SMS arrives. A re-scan (Check SMS) must
// reconcile each account's stored balance from its newest
// balance-stating SMS, re-parsed with the current parser, so the
// bank's latest statement wins. No blind divide-by-10 migration:
// the bank's latest statement is the source of truth.
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/sms/sms_parser.dart';

import 'memory_backend.dart';

/// The owner's Rial balance SMS, in the shape a bank states it.
/// The Rial value is 23,223,814,512; the correct Toman value is
/// 2,322,381,451 (integer division by 10).
const String rialBalanceSms = 'مانده: ۲۳٬۲۲۳٬۸۱۴٬۵۱۲ ریال';

void main() {
  group('R-144: reconcile a stale 10x balance from the newest SMS', () {
    test('the current parser divides the Rial balance by 10', () {
      expect(parseBalance(rialBalanceSms), 2322381451);
    });

    test('a stored 10x balance is corrected to the stated balance',
        () async {
      final store = LedgerStore(backend: MemoryBackend());
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 0,
        smsDateMillis: 1000,
      );
      // Simulate the pre-R-133 state: the old parser stored the Rial
      // value undivided, so the ledger holds 23,223,814,512 Toman.
      final wrong = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: rialBalanceSms,
        smsDateMillis: 2000,
        statedBalance: 23223814512,
      );
      expect(wrong.balanceToman, 23223814512);

      // The re-scan re-parses the same SMS with the current parser
      // and reconciles the stored balance to the bank's statement.
      final corrected = await store.reconcileBalanceToStated(
        account: wrong,
        sender: 'Mellat',
        body: rialBalanceSms,
        smsDateMillis: 2000,
        statedBalance: parseBalance(rialBalanceSms)!,
      );
      expect(corrected.balanceToman, 2322381451);
      final docs = await store.documentsForAccount(account.id);
      // The stale 10x adjustment is replaced, not doubled: one
      // adjustment document with the deterministic id.
      final adjustments =
          docs.where((d) => d.kind == 'adjustment').toList();
      expect(adjustments, hasLength(1));
      expect(adjustments.first.statedBalanceToman, 2322381451);
      expect(await store.accountBalance(account.id), 2322381451);
    });

    test('reconciliation is a no-op when the balance already matches',
        () async {
      final store = LedgerStore(backend: MemoryBackend());
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 2322381451,
        smsDateMillis: 1000,
      );
      final unchanged = await store.reconcileBalanceToStated(
        account: account,
        sender: 'Mellat',
        body: rialBalanceSms,
        smsDateMillis: 2000,
        statedBalance: 2322381451,
      );
      expect(unchanged.balanceToman, 2322381451);
      final docs = await store.documentsForAccount(account.id);
      expect(docs.where((d) => d.kind == 'adjustment'), isEmpty);
    });

    test('re-running the reconciliation does not add a second adjustment',
        () async {
      final store = LedgerStore(backend: MemoryBackend());
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 0,
        smsDateMillis: 1000,
      );
      final wrong = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: rialBalanceSms,
        smsDateMillis: 2000,
        statedBalance: 23223814512,
      );
      expect(wrong.balanceToman, 23223814512);
      final first = await store.reconcileBalanceToStated(
        account: wrong,
        sender: 'Mellat',
        body: rialBalanceSms,
        smsDateMillis: 2000,
        statedBalance: 2322381451,
      );
      expect(first.balanceToman, 2322381451);
      final second = await store.reconcileBalanceToStated(
        account: first,
        sender: 'Mellat',
        body: rialBalanceSms,
        smsDateMillis: 2000,
        statedBalance: 2322381451,
      );
      expect(second.balanceToman, 2322381451);
      final docs = await store.documentsForAccount(account.id);
      expect(docs.where((d) => d.kind == 'adjustment'), hasLength(1));
    });

    test('a suspicious balance is held, not applied', () async {
      final store = LedgerStore(backend: MemoryBackend());
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 2322381451,
        smsDateMillis: 1000,
      );
      // A tiny stated balance is suspicious (R-116): it must wait on
      // the Dashboard banner, never overwrite the stored balance.
      final held = await store.reconcileBalanceToStated(
        account: account,
        sender: 'Mellat',
        body: 'مانده: ۱۰۰ تومان',
        smsDateMillis: 2000,
        statedBalance: 100,
      );
      expect(held.balanceToman, 2322381451);
      final checks = await store.loadPendingBalanceChecks();
      expect(checks, hasLength(1));
      expect(checks.first.statedBalanceToman, 100);
    });
  });
}
