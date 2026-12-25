/// Sender approval flow (step 5.3, R-010/R-021).
///
/// Trust rule (Accounting PRD section 7): an amount is trusted only
/// when the sender ID is known AND the owner approved that sender.
/// A bank-shaped SMS from an unknown sender queues for review and
/// never creates a transaction; a rejected sender's messages are
/// held in the separate rejected section, silently, until the
/// owner reconsiders. Approving converts the sender's held
/// transaction items into recorded transactions (minimal
/// accounts/transactions schema; accounts screen is step 5.6,
/// reconciliation step 5.5, categories step 5.7).
///
/// Privacy: only parsed fields and the masked tail ever persist
/// (R-047); raw SMS and OTP codes have nowhere to live (R-030).
library;

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/sample_state.dart';
import '../../core/settings.dart';
import 'banks.dart';
import 'otp_merchant.dart';
import 'reconciliation.dart';
import 'sms_parser.dart';
import 'transactions.dart';

enum SenderStatus { pending, approved, rejected }

SenderStatus senderStatusOf(String value) => switch (value) {
  'approved' => SenderStatus.approved,
  'rejected' => SenderStatus.rejected,
  _ => SenderStatus.pending,
};

/// Persian bank display names for the parser's bank guess; the
/// registry (step 5.6, R-052) is the single source.
String bankDisplayName(String bank) => bankInfoOf(bank).name;

/// One sender row plus its held-item preview for the review screen.
/// The preview is parsed fields only: signed amount in exact Rial
/// and the masked tail, never raw SMS text.
class SenderReview {
  const SenderReview({
    required this.sender,
    required this.heldCount,
    this.previewAmountRial,
    this.previewTail,
    this.lastBalanceRial,
    this.lastBalanceAt,
    this.latestAt,
    this.transactionCount = 0,
  });

  final SmsSender sender;
  final int heldCount;

  /// Signed latest transaction amount, exact Rial.
  final int? previewAmountRial;
  final String? previewTail;

  /// Latest known balance (R-082) so the owner can tell which
  /// bank/account a detected sender is before approving it.
  final int? lastBalanceRial;
  final DateTime? lastBalanceAt;
  final DateTime? latestAt;
  final int transactionCount;
}

class SenderApprovalService {
  SenderApprovalService(this._db);

  final LocketDatabase _db;

  /// Registers (or refreshes) a sender seen in a drained SMS and
  /// returns its current status plus whether it was newly
  /// discovered (step 5.4 import counts). New senders start
  /// pending; the bank guess only improves while still pending, so
  /// an owner's approved/rejected decision is never relabelled
  /// silently.
  Future<({SenderStatus status, bool isNew})> noteSeen({
    required String senderId,
    required BankId bankGuess,
    required DateTime seenAt,
  }) async {
    final existing = await _senderRow(senderId);
    final now = DateTime.now().toUtc();
    if (existing == null) {
      await _db
          .into(_db.smsSenders)
          .insert(
            SmsSendersCompanion.insert(
              id: 'sender:$senderId',
              createdAt: now,
              updatedAt: now,
              senderId: senderId,
              bank: bankGuess.name,
              status: SenderStatus.pending.name,
              firstSeenAt: seenAt.toUtc(),
              lastSeenAt: seenAt.toUtc(),
              messageCount: const Value(1),
            ),
          );
      await refreshBadge();
      return (status: SenderStatus.pending, isNew: true);
    }
    final status = senderStatusOf(existing.status);
    await (_db.update(
      _db.smsSenders,
    )..where((t) => t.id.equals(existing.id))).write(
      SmsSendersCompanion(
        bank:
            status == SenderStatus.pending &&
                existing.bank == BankId.unknown.name &&
                bankGuess != BankId.unknown
            ? Value(bankGuess.name)
            : const Value.absent(),
        lastSeenAt: Value(
          seenAt.toUtc().isAfter(existing.lastSeenAt)
              ? seenAt.toUtc()
              : existing.lastSeenAt,
        ),
        messageCount: Value(existing.messageCount + 1),
        updatedAt: Value(now),
      ),
    );
    return (status: status, isNew: false);
  }

  /// Approves a sender (from pending or from the rejected section,
  /// R-021) and converts its held transaction items into recorded
  /// transactions. Unparsed items stay in review. Returns how many
  /// transactions were recorded.
  Future<int> approve(String senderId) async {
    await _setStatus(senderId, SenderStatus.approved);
    final held =
        await (_db.select(_db.smsInboxItems)..where(
              (t) =>
                  t.sender.equals(senderId) &
                  t.status.isIn(['pendingReview', 'rejected']),
            ))
            .get();
    var converted = 0;
    for (final item in held) {
      if (await _convert(item)) converted++;
    }
    await refreshBadge();
    if (converted > 0) {
      // Held OTP hints may name the just-converted purchases
      // (step 5.9, R-030).
      await OtpMerchantService(_db).enrich();
      // Approving converts held history: reconcile it in full
      // (R-042), queueing any discrepancy for owner review, then
      // mark internal-transfer pairs across own accounts (R-025).
      await ReconciliationService(_db).reconcileAll(fullHistory: true);
      await TransactionsService(_db)
          .detectInternalTransfers(enabled: transferDetectSetting.value);
    }
    return converted;
  }

  /// Rejects a sender: held items move to the rejected section and
  /// future messages are held there silently. Already-recorded
  /// transactions are history and stay untouched.
  Future<void> reject(String senderId) async {
    await _setStatus(senderId, SenderStatus.rejected);
    await (_db.update(_db.smsInboxItems)..where(
          (t) => t.sender.equals(senderId) & t.status.equals('pendingReview'),
        ))
        .write(
          SmsInboxItemsCompanion(
            status: const Value('rejected'),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
    await refreshBadge();
  }

  /// Revokes an approval: tracking stops and the sender lands in
  /// the rejected section, where it can be approved again later
  /// (it is not re-proposed in the main flow, PRD 5.1).
  Future<void> revoke(String senderId) => reject(senderId);

  /// Restores a rejected sender to pending so it is proposed again
  /// for a fresh decision; its held items return to pending review.
  Future<void> restore(String senderId) async {
    await _setStatus(senderId, SenderStatus.pending);
    await (_db.update(_db.smsInboxItems)..where(
          (t) => t.sender.equals(senderId) & t.status.equals('rejected'),
        ))
        .write(
          SmsInboxItemsCompanion(
            status: const Value('pendingReview'),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
    await refreshBadge();
  }

  /// Records one parsed transaction item from an approved sender.
  /// Returns false when the item is not a convertible transaction
  /// (unparsed / OTP / missing amount), leaving it in review.
  /// Idempotent on the SMS fingerprint (R-043).
  Future<bool> recordTransaction(SmsInboxItem item) => _convert(item);

  Future<bool> _convert(SmsInboxItem item) async {
    if (item.kind != SmsKind.transaction.name ||
        item.direction == null ||
        item.amountRial == null) {
      return false;
    }
    final now = DateTime.now().toUtc();
    final accountId = await _accountFor(item, now);
    await _db
        .into(_db.bankTransactions)
        .insert(
          BankTransactionsCompanion.insert(
            id: 'tx:${item.fingerprint}',
            createdAt: now,
            updatedAt: now,
            accountId: accountId,
            senderId: item.sender,
            fingerprint: item.fingerprint,
            direction: item.direction!,
            amountRial: item.amountRial!,
            balanceRial: Value(item.balanceRial),
            feeRial: Value(item.feeRial),
            typeHint: Value(item.typeHint),
            merchant: Value(item.merchant),
            description: Value(item.description),
            // Arrival time; the in-text stamp rides along for
            // balance-chain ordering (step 5.5, R-042).
            occurredAt: item.receivedAt,
            inTextAt: Value(item.inTextAt),
            channel: Value(item.channel),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    if (item.balanceRial != null) {
      final account = await (_db.select(
        _db.bankAccounts,
      )..where((t) => t.id.equals(accountId))).getSingle();
      if (account.lastBalanceAt == null ||
          !item.receivedAt.isBefore(account.lastBalanceAt!)) {
        await (_db.update(
          _db.bankAccounts,
        )..where((t) => t.id.equals(accountId))).write(
          BankAccountsCompanion(
            balanceRial: Value(item.balanceRial),
            lastBalanceAt: Value(item.receivedAt),
            updatedAt: Value(now),
          ),
        );
      }
    }
    await (_db.update(
      _db.smsInboxItems,
    )..where((t) => t.id.equals(item.id))).write(
      SmsInboxItemsCompanion(
        status: const Value('converted'),
        updatedAt: Value(now),
      ),
    );
    return true;
  }

  Future<String> _accountFor(SmsInboxItem item, DateTime now) => accountIdFor(
    bank: item.bank,
    tail: item.accountTail,
    sender: item.sender,
    now: now,
  );

  /// Deterministic account identity: bank + masked tail, or bank +
  /// sender when messages carry no tail (Blu, PRD Appendix A.1).
  Future<String> accountIdFor({
    required String bank,
    required String? tail,
    required String sender,
    required DateTime now,
  }) async {
    final id = tail != null
        ? 'account:$bank:$tail'
        : 'account:$bank:sender:$sender';
    await _db
        .into(_db.bankAccounts)
        .insert(
          BankAccountsCompanion.insert(
            id: id,
            createdAt: now,
            updatedAt: now,
            bank: bank,
            accountTail: Value(tail),
            senderId: Value(sender),
          ),
          mode: InsertMode.insertOrIgnore,
        );
    // Backfill the sender link on accounts created before schema
    // v6 (step 5.6); never overwrite an existing link.
    await (_db.update(_db.bankAccounts)
          ..where((t) => t.id.equals(id) & t.senderId.isNull()))
        .write(BankAccountsCompanion(senderId: Value(sender)));
    return id;
  }

  /// R-084 repair: a message first parsed as unknown-bank (Blu's
  /// standalone brand word was not recognized) is now identified.
  /// Relabel its inbox item and sender, move its transaction to
  /// the correct bank account (creating it, preserving the old
  /// account's owner settings), and remove the emptied unknown
  /// account. No duplicates: the transaction row itself moves.
  Future<void> relabelIdentified(
    SmsInboxItem item, {
    required BankId bank,
    required String? tail,
  }) async {
    if (bank == BankId.unknown || item.bank != BankId.unknown.name) return;
    final now = DateTime.now().toUtc();
    await (_db.update(
      _db.smsInboxItems,
    )..where((t) => t.id.equals(item.id))).write(
      SmsInboxItemsCompanion(
        bank: Value(bank.name),
        accountTail: Value(tail ?? item.accountTail),
        updatedAt: Value(now),
      ),
    );
    await (_db.update(_db.smsSenders)..where(
          (t) =>
              t.senderId.equals(item.sender) &
              t.bank.equals(BankId.unknown.name),
        ))
        .write(
          SmsSendersCompanion(bank: Value(bank.name), updatedAt: Value(now)),
        );
    final tx = await (_db.select(
      _db.bankTransactions,
    )..where((t) => t.fingerprint.equals(item.fingerprint))).getSingleOrNull();
    if (tx == null) return;
    final oldAccount = await (_db.select(
      _db.bankAccounts,
    )..where((t) => t.id.equals(tx.accountId))).getSingleOrNull();
    if (oldAccount == null || oldAccount.bank != BankId.unknown.name) return;
    final newId = await accountIdFor(
      bank: bank.name,
      tail: tail ?? item.accountTail ?? oldAccount.accountTail,
      sender: item.sender,
      now: now,
    );
    if (newId == oldAccount.id) return;
    // Preserve owner card settings on the merged account.
    await (_db.update(
      _db.bankAccounts,
    )..where((t) => t.id.equals(newId))).write(
      BankAccountsCompanion(
        displayName: Value(oldAccount.displayName),
        hidden: Value(oldAccount.hidden),
        countedInTotal: Value(oldAccount.countedInTotal),
        notifyTransactions: Value(oldAccount.notifyTransactions),
        updatedAt: Value(now),
      ),
    );
    await (_db.update(
      _db.bankTransactions,
    )..where((t) => t.accountId.equals(oldAccount.id))).write(
      BankTransactionsCompanion(accountId: Value(newId), updatedAt: Value(now)),
    );
    await (_db.delete(
      _db.bankAccounts,
    )..where((t) => t.id.equals(oldAccount.id))).go();
    await ReconciliationService(_db).reconcileAccount(newId, fullHistory: true);
  }

  /// Senders grouped for the review screen, newest activity first,
  /// each with held-item count and a parsed preview of the latest
  /// held transaction.
  Future<Map<SenderStatus, List<SenderReview>>> review() async {
    final senders = await (_db.select(
      _db.smsSenders,
    )..orderBy([(t) => OrderingTerm.desc(t.lastSeenAt)])).get();
    final result = <SenderStatus, List<SenderReview>>{
      for (final status in SenderStatus.values) status: [],
    };
    for (final sender in senders) {
      final all =
          await (_db.select(_db.smsInboxItems)
                ..where((t) => t.sender.equals(sender.senderId))
                ..orderBy([(t) => OrderingTerm.desc(t.receivedAt)]))
              .get();
      final held = [
        for (final item in all)
          if (item.status == 'pendingReview' || item.status == 'rejected') item,
      ];
      SmsInboxItem? preview;
      for (final item in all) {
        if (item.kind == SmsKind.transaction.name &&
            item.amountRial != null &&
            item.direction != null) {
          preview = item;
          break;
        }
      }
      result[senderStatusOf(sender.status)]!.add(
        SenderReview(
          sender: sender,
          heldCount: held.length,
          previewAmountRial: preview == null
              ? null
              : (preview.direction == TxDirection.credit.name
                    ? preview.amountRial
                    : -preview.amountRial!),
          previewTail:
              preview?.accountTail ??
              all.where((i) => i.accountTail != null).firstOrNull?.accountTail,
          lastBalanceRial: all
              .where((i) => i.balanceRial != null)
              .firstOrNull
              ?.balanceRial,
          lastBalanceAt: all
              .where((i) => i.balanceRial != null)
              .firstOrNull
              ?.receivedAt,
          latestAt: all.firstOrNull?.receivedAt ?? sender.lastSeenAt,
          transactionCount: all
              .where((i) => i.kind == SmsKind.transaction.name)
              .length,
        ),
      );
    }
    return result;
  }

  Future<int> pendingCount() async {
    final rows = await (_db.select(
      _db.smsSenders,
    )..where((t) => t.status.equals(SenderStatus.pending.name))).get();
    return rows.length;
  }

  /// Keeps the shared badge notifier honest (Home/More/Settings).
  Future<void> refreshBadge() async {
    pendingSmsSenders.value = await pendingCount();
  }

  Future<SmsSender?> _senderRow(String senderId) => (_db.select(
    _db.smsSenders,
  )..where((t) => t.senderId.equals(senderId))).getSingleOrNull();

  Future<void> _setStatus(String senderId, SenderStatus status) async {
    await (_db.update(
      _db.smsSenders,
    )..where((t) => t.senderId.equals(senderId))).write(
      SmsSendersCompanion(
        status: Value(status.name),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }
}
