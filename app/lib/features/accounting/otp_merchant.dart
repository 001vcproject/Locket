/// OTP merchant-name enrichment (step 5.9, R-030/R-047).
///
/// A dynamic-password purchase SMS carries the merchant name and
/// amount next to the code. The parser (step 5.1) extracts only
/// merchant + amount; the code is discarded immediately and has
/// no field anywhere in storage, backup or logs. The hint waits
/// briefly on its ignored inbox row; when the matching purchase
/// transaction is recorded (live drain, 3-month import, or sender
/// approval converting held history), the merchant name attaches
/// to it and feeds the category suggestion (Appendix B: OTP
/// merchant suggests online purchase or the learned category).
///
/// Matching is conservative: same exact-Rial amount, debit only,
/// transaction effective time (in-text stamp, else arrival)
/// within [windowBefore]..[windowAfter] of the OTP arrival, and
/// a unique candidate on both sides. Ambiguous matches attach
/// nothing. A merchant already on the transaction is never
/// overwritten. Unmatched hints expire after [hintLifetime] and
/// their merchant/amount are wiped (used briefly, locally).
library;

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import 'sms_parser.dart';

class OtpMerchantService {
  OtpMerchantService(this._db);

  final LocketDatabase _db;

  /// The purchase may stamp slightly before the OTP arrival
  /// (clock/order differences) or complete minutes after it.
  static const windowBefore = Duration(minutes: 10);
  static const windowAfter = Duration(minutes: 30);

  /// How long an unmatched hint keeps merchant + amount.
  static const hintLifetime = Duration(days: 7);

  /// Attaches merchant names from pending OTP hints to their
  /// unique matching purchase transactions. Returns how many
  /// transactions were enriched. Safe to call after every drain,
  /// import chunk and sender approval; already-enriched hints
  /// and named transactions are skipped.
  Future<int> enrich({DateTime? now}) async {
    final hints =
        await (_db.select(_db.smsInboxItems)..where(
              (t) =>
                  t.kind.equals(SmsKind.otp.name) &
                  t.status.equals('ignored') &
                  t.merchant.isNotNull() &
                  t.amountRial.isNotNull() &
                  t.deletedAt.isNull(),
            ))
            .get();
    if (hints.isEmpty) return 0;
    final candidates =
        await (_db.select(_db.bankTransactions)..where(
              (t) =>
                  t.direction.equals(TxDirection.debit.name) &
                  t.source.equals('sms') &
                  t.deletedAt.isNull(),
            ))
            .get();
    final unnamed = [
      for (final tx in candidates)
        if ((tx.merchant ?? '').trim().isEmpty) tx,
    ];

    bool matches(SmsInboxItem hint, BankTransaction tx) {
      if (tx.amountRial != hint.amountRial) return false;
      final effective = (tx.inTextAt ?? tx.occurredAt).toUtc();
      final at = hint.receivedAt.toUtc();
      return !effective.isBefore(at.subtract(windowBefore)) &&
          !effective.isAfter(at.add(windowAfter));
    }

    // Unique on both sides: one candidate transaction for the
    // hint, and no other hint naming a different merchant for
    // that transaction.
    final plan = <String, SmsInboxItem>{}; // tx id -> hint
    for (final hint in hints) {
      final found = unnamed.where((tx) => matches(hint, tx)).toList();
      if (found.length != 1) continue;
      final tx = found.single;
      final rivals = hints.where(
        (other) =>
            other.id != hint.id &&
            other.merchant != hint.merchant &&
            matches(other, tx),
      );
      if (rivals.isNotEmpty) continue;
      plan.putIfAbsent(tx.id, () => hint);
    }

    final stamp = (now ?? DateTime.now()).toUtc();
    var enriched = 0;
    for (final entry in plan.entries) {
      final hint = entry.value;
      await (_db.update(
        _db.bankTransactions,
      )..where((t) => t.id.equals(entry.key))).write(
        BankTransactionsCompanion(
          merchant: Value(hint.merchant),
          merchantSource: const Value('otp'),
          updatedAt: Value(stamp),
        ),
      );
      // Every duplicate hint for the same purchase is consumed.
      for (final other in hints.where(
        (h) =>
            h.merchant == hint.merchant &&
            h.amountRial == hint.amountRial &&
            matches(h, unnamed.firstWhere((tx) => tx.id == entry.key)),
      )) {
        await (_db.update(
          _db.smsInboxItems,
        )..where((t) => t.id.equals(other.id))).write(
          SmsInboxItemsCompanion(
            status: const Value('enriched'),
            linkedTransactionId: Value(entry.key),
            updatedAt: Value(stamp),
          ),
        );
      }
      enriched++;
    }
    return enriched;
  }

  /// Wipes merchant + amount from OTP hints older than
  /// [hintLifetime] that never matched. Returns how many expired.
  Future<int> expireStaleHints({DateTime? now}) async {
    final cutoff = (now ?? DateTime.now()).toUtc().subtract(hintLifetime);
    final stale =
        await (_db.select(_db.smsInboxItems)..where(
              (t) =>
                  t.kind.equals(SmsKind.otp.name) &
                  t.status.equals('ignored') &
                  t.receivedAt.isSmallerThanValue(cutoff),
            ))
            .get();
    final stamp = (now ?? DateTime.now()).toUtc();
    for (final hint in stale) {
      await (_db.update(
        _db.smsInboxItems,
      )..where((t) => t.id.equals(hint.id))).write(
        SmsInboxItemsCompanion(
          status: const Value('expired'),
          merchant: const Value(null),
          amountRial: const Value(null),
          updatedAt: Value(stamp),
        ),
      );
    }
    return stale.length;
  }
}
