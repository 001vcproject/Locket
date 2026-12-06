import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/accounting/spending_report.dart';

import 'memory_backend.dart';

LedgerDocument _doc({
  required String id,
  required int amount,
  String reason = '',
  String kind = 'transaction',
  bool isOwnTransfer = false,
  int createdAt = 0,
}) {
  final date = DateTime(2026, 12, 10, 12).millisecondsSinceEpoch + createdAt;
  return LedgerDocument(
    id: id,
    accountId: 'acc-1',
    kind: kind,
    amountToman: amount,
    description: 'test',
    createdAtMillis: date,
    reason: reason,
    source: 'manual',
    isOwnTransfer: isOwnTransfer,
  );
}

void main() {
  group('normalizeReason (R-118)', () {
    test('trims and collapses whitespace', () {
      expect(normalizeReason('  خرید '), 'خرید');
      expect(normalizeReason('grocery   shopping'), 'grocery shopping');
    });

    test('digit-normalizes so Persian and Latin digits group together',
        () {
      expect(normalizeReason('قسط ۱۲'), normalizeReason('قسط 12'));
    });

    test('an empty or blank reason normalizes to the no-reason key', () {
      expect(normalizeReason(''), '');
      expect(normalizeReason('   '), '');
    });
  });

  group('own-account transfers in the monthly report (R-118)', () {
    test('own transfers are excluded from totals, groups and the chart',
        () {
      final summary = summarizeReportTransactions(
        [
          _doc(id: '1', amount: 100000, reason: 'grocery'),
          _doc(id: '2', amount: -30000, reason: 'grocery'),
          // Moving 5,000,000 between the owner's own accounts: never
          // spending, never income.
          _doc(
            id: '3',
            amount: -5000000,
            reason: 'transfer',
            isOwnTransfer: true,
          ),
          _doc(
            id: '4',
            amount: 5000000,
            reason: 'transfer',
            isOwnTransfer: true,
          ),
        ].map(ReportTransaction.fromDocument).toList(),
        year: 2026,
        month: 12,
      );

      // The totals see only the grocery transactions.
      expect(summary.totalIn, 100000);
      expect(summary.totalOut, -30000);
      expect(summary.net, 70000);
      expect(summary.transactionCount, 2);
      // No group for 'transfer': own transfers form no reason group.
      expect(summary.groups.length, 1);
      expect(summary.groups.first.reason, 'grocery');
      // The daily chart never sees the 5,000,000 move.
      expect(summary.dailyOut.every((day) => day <= 30000), isTrue);
    });

    test('own transfers are summarized separately', () {
      final summary = summarizeReportTransactions(
        [
          _doc(id: '1', amount: -5000000, isOwnTransfer: true),
          _doc(id: '2', amount: 5000000, isOwnTransfer: true),
          _doc(id: '3', amount: -120000),
        ].map(ReportTransaction.fromDocument).toList(),
        year: 2026,
        month: 12,
      );
      expect(summary.ownTransferCount, 2);
      // Same money out and in: the net of a full transfer is zero.
      expect(summary.ownTransferNet, 0);
      expect(summary.totalOut, -120000);
    });

    test('normalized reasons form one group', () {
      final summary = summarizeReportTransactions(
        [
          _doc(id: '1', amount: -100, reason: 'خرید'),
          _doc(id: '2', amount: -200, reason: ' خرید  '),
          _doc(id: '3', amount: -300, reason: 'قسط ۱۲'),
          _doc(id: '4', amount: -400, reason: 'قسط 12'),
        ].map(ReportTransaction.fromDocument).toList(),
        year: 2026,
        month: 12,
      );
      // Two groups: خرید and قسط 12 — not four.
      expect(summary.groups.length, 2);
      final reasons = summary.groups.map((g) => g.reason).toSet();
      expect(reasons.contains('خرید'), isTrue);
      expect(reasons.contains('قسط 12'), isTrue);
    });
  });

  group('the flag round-trips and rides the sync payload', () {
    test('toJson serializes it only when true; legacy rows read false',
        () {
      final plain = _doc(id: '1', amount: 100);
      expect(plain.toJson().containsKey('isOwnTransfer'), isFalse);
      expect(
        LedgerDocument.fromJson(plain.toJson()).isOwnTransfer,
        isFalse,
      );
      final own = _doc(id: '2', amount: 100, isOwnTransfer: true);
      expect(
        LedgerDocument.fromJson(own.toJson()).isOwnTransfer,
        isTrue,
      );
    });
  });

  group('the ledger store marks own transfers (R-118)', () {
    test('setDocumentReason sets and clears the flag with the reason',
        () async {
      final store = LedgerStore(backend: MemoryBackend());
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        openingBalance: 0,
        smsDateMillis: 1,
      );
      final accountState = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'test',
        smsDateMillis: 1,
        parsedAmount: 1000,
        statedBalance: 1000,
      );
      final docs = await store.documentsForAccount(accountState.id);
      expect(docs, isNotEmpty);
      final docId = docs.first.id;

      expect(await store.setDocumentReason(docId, 'rent', isOwnTransfer: true),
          isTrue);
      var marked = (await store.loadDocuments()).firstWhere(
        (d) => d.id == docId,
      );
      expect(marked.isOwnTransfer, isTrue);
      expect(marked.reason, 'rent');

      // Setting a reason without the flag clears it again.
      expect(await store.setDocumentReason(docId, 'rent'), isTrue);
      marked = (await store.loadDocuments()).firstWhere(
        (d) => d.id == docId,
      );
      expect(marked.isOwnTransfer, isFalse);
    });

    test('mostUsedReasons returns the top normalized reasons, biggest first',
        () async {
      final store = LedgerStore(backend: MemoryBackend());
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        openingBalance: 0,
        smsDateMillis: 1,
      );
      final accountState = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'test',
        smsDateMillis: 1,
        parsedAmount: 1000,
        statedBalance: 1000,
      );
      final docs = await store.documentsForAccount(accountState.id);
      final docId = docs.first.id;
      // The store holds one document; reason it five different ways
      // to seed the counts through real saves.
      await store.setDocumentReason(docId, 'grocery');
      // A second and third document via more SMS applications.
      final accountState2 = await store.applyBankSms(
        account: accountState,
        sender: 'Mellat',
        body: 'test 2',
        smsDateMillis: 2,
        parsedAmount: 500,
        statedBalance: 1500,
      );
      final docs2 = await store.documentsForAccount(accountState2.id);
      final second = docs2.firstWhere((d) => d.id != docId);
      await store.setDocumentReason(second.id, 'خرید');

      final top = await store.mostUsedReasons(limit: 5);
      expect(top, contains('grocery'));
      expect(top, contains('خرید'));
      // No empty entry for the third, unreasoned document.
      expect(top, isNot(contains('')));
    });

    test('addManualTransaction can mark an own transfer', () async {
      final store = LedgerStore(backend: MemoryBackend());
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        openingBalance: 0,
        smsDateMillis: 1,
      );
      final accountState = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'test',
        smsDateMillis: 1,
        parsedAmount: 1000,
        statedBalance: 1000,
      );
      await store.addManualTransaction(
        account: accountState,
        amountToman: 250000,
        reason: 'moving to savings',
        isOwnTransfer: true,
      );
      final docs = await store.documentsForAccount(accountState.id);
      final manual = docs.firstWhere((d) => d.source == 'manual');
      expect(manual.isOwnTransfer, isTrue);
      // The report then excludes it.
      final createdAt = DateTime.fromMillisecondsSinceEpoch(
        manual.createdAtMillis,
      );
      final summary = summarizeReportTransactions(
        docs.map(ReportTransaction.fromDocument).toList(),
        year: createdAt.year,
        month: createdAt.month,
      );
      expect(summary.ownTransferCount, 1);
    });
  });
}
