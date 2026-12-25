/// Initial import of the last 3 months of bank SMS (step 5.4,
/// R-026, refined by R-042).
///
/// The scan reads the Android SMS inbox (READ_SMS, requested only
/// from the explanation page in step 5.2) in pages, oldest first,
/// and feeds every message through the same routing as live
/// capture (step 5.3): approved senders become transactions,
/// unknown senders are discovered into the pending-approval queue
/// and never create a transaction (R-010), rejected senders are
/// skipped silently into their separate section (R-021), and
/// unparsed messages wait in review. Raw SMS text lives only in
/// memory during the scan; only parsed fields, the masked tail
/// and the one-way fingerprint persist (R-047, R-030).
///
/// The import is idempotent and resumable: the fingerprint dedupe
/// (R-043) merges messages already captured live or by an earlier
/// import run, so cancelling and re-running is always safe.
/// After the scan, the full imported history reconciles per
/// account (step 5.5, R-042); discrepancies queue for owner
/// review and are never fixed silently.
library;

import 'package:drift/drift.dart' show OrderingTerm;

import '../../core/db/database.dart';
import '../../core/settings.dart';
import '../notebook/transaction_linking.dart';
import 'reconciliation.dart';
import 'sms_inbox.dart';
import 'sms_parser.dart';
import 'transactions.dart';

/// One page of inbox messages, oldest first. [offset] counts
/// messages already returned for the same [since] window.
abstract interface class SmsInboxProvider {
  Future<List<RawSms>> fetchPage({
    required DateTime since,
    required int offset,
    required int limit,
  });

  /// Total messages in the window, for honest progress
  /// (scanned/total). Null when the platform cannot count.
  Future<int?> count({required DateTime since});
}

/// Real provider: Android SMS content provider via the platform
/// channel. On Windows / without permission it returns empty pages
/// (the page explains SMS import is phone-only).
class PlatformSmsInboxProvider implements SmsInboxProvider {
  PlatformSmsInboxProvider([SmsPlatform? platform])
    : _platform = platform ?? SmsPlatform();

  final SmsPlatform _platform;

  @override
  Future<List<RawSms>> fetchPage({
    required DateTime since,
    required int offset,
    required int limit,
  }) => _platform.fetchInboxPage(since: since, offset: offset, limit: limit);

  @override
  Future<int?> count({required DateTime since}) =>
      _platform.countInbox(since: since);
}

/// Cooperative cancellation for a running import. Already-imported
/// messages stay imported; re-running merges by fingerprint.
class SmsImportCancel {
  bool _cancelled = false;
  bool get cancelled => _cancelled;
  void cancel() => _cancelled = true;
}

/// Outcome counts of one import run, shown to the owner.
class SmsImportResult {
  const SmsImportResult({
    this.scanned = 0,
    this.imported = 0,
    this.duplicates = 0,
    this.newPendingSenders = 0,
    this.pendingItems = 0,
    this.unparsed = 0,
    this.rejectedSkipped = 0,
    this.ignored = 0,
    this.cancelled = false,
    this.total,
  });

  /// Messages inside the 3-month window that were examined.
  final int scanned;

  /// Transactions recorded from approved senders.
  final int imported;

  /// Already known from live capture or an earlier import.
  final int duplicates;

  /// Unknown senders discovered into the approval queue.
  final int newPendingSenders;

  /// Items waiting for sender approval (no transaction yet).
  final int pendingItems;

  /// Messages the parser could not read; held in review.
  final int unparsed;

  /// Messages from rejected senders, skipped silently.
  final int rejectedSkipped;

  /// OTP / non-transaction messages (code never stored).
  final int ignored;

  final bool cancelled;

  /// Messages in the 3-month window per the platform count, when
  /// known. Progress is scanned/total; scanned never exceeds it
  /// by recounting the same message (R-083).
  final int? total;

  /// 0..1 progress when [total] is known and positive.
  double? get fraction =>
      (total == null || total == 0) ? null : (scanned / total!).clamp(0.0, 1.0);

  SmsImportResult copyWith({bool? cancelled}) => SmsImportResult(
    scanned: scanned,
    imported: imported,
    duplicates: duplicates,
    newPendingSenders: newPendingSenders,
    pendingItems: pendingItems,
    unparsed: unparsed,
    rejectedSkipped: rejectedSkipped,
    ignored: ignored,
    cancelled: cancelled ?? this.cancelled,
    total: total,
  );
}

class SmsImportService {
  SmsImportService(this._db, this._provider);

  final LocketDatabase _db;
  final SmsInboxProvider _provider;

  /// Messages per provider page / processing chunk. Small enough
  /// that the UI keeps breathing between chunks.
  static const pageSize = 100;

  /// Start of the import window: the same calendar day 3 months
  /// before [now] (clamped to the month's last day).
  static DateTime windowStart(DateTime now) {
    var year = now.year;
    var month = now.month - 3;
    while (month <= 0) {
      month += 12;
      year--;
    }
    final lastDay = DateTime(year, month + 1, 0).day;
    final day = now.day > lastDay ? lastDay : now.day;
    return DateTime(year, month, day, now.hour, now.minute, now.second);
  }

  /// Runs the import. [onProgress] fires after every chunk with
  /// the counts so far. [now] is injectable for tests.
  Future<SmsImportResult> run({
    DateTime? now,
    SmsImportCancel? cancel,
    void Function(SmsImportResult progress)? onProgress,
  }) async {
    final since = windowStart(now ?? DateTime.now());
    final total = await _provider.count(since: since);
    final processor = SmsInboxProcessor(_db);
    var scanned = 0;
    var imported = 0;
    var duplicates = 0;
    var newPendingSenders = 0;
    var pendingItems = 0;
    var unparsed = 0;
    var rejectedSkipped = 0;
    var ignored = 0;

    SmsImportResult snapshot({bool cancelled = false}) => SmsImportResult(
      scanned: scanned,
      imported: imported,
      duplicates: duplicates,
      newPendingSenders: newPendingSenders,
      pendingItems: pendingItems,
      unparsed: unparsed,
      rejectedSkipped: rejectedSkipped,
      ignored: ignored,
      cancelled: cancelled,
      total: total,
    );

    var offset = 0;
    // R-083: the Android SMS provider on the owner's Xiaomi
    // ignored the Bundle QUERY_ARG_LIMIT/OFFSET paging args and
    // returned the whole window on every page, so the same
    // messages were recounted until the count reached 99,528.
    // Native paging now uses the classic sort-order LIMIT clause,
    // and this loop additionally counts each message once and
    // stops if a provider ever repeats a page or ignores limit.
    final seen = <String>{};
    while (true) {
      if (cancel?.cancelled ?? false) {
        await _reconcileImported(imported);
        return snapshot(cancelled: true);
      }
      final page = await _provider.fetchPage(
        since: since,
        offset: offset,
        limit: pageSize,
      );
      if (page.isEmpty) break;
      offset += page.length;
      // Defensive window check: a provider must never widen the
      // 3-month window, whatever the platform returns.
      final inWindow = [
        for (final sms in page)
          if (!sms.receivedAt.isBefore(since) &&
              seen.add(
                '${sms.sender}|${sms.receivedAt.millisecondsSinceEpoch}'
                '|${sms.body}',
              ))
            sms,
      ];
      if (inWindow.isEmpty) break; // Provider repeated a page.
      scanned += inWindow.length;
      // The inbox holds every SMS, not just bank ones. A message
      // is an import candidate only when it looks bank-shaped
      // (known bank, or a generic transaction parse) or its sender
      // is already in the registry; personal/advertising SMS are
      // skipped untouched and never register a pending sender.
      final registered = {
        for (final row in await _db.select(_db.smsSenders).get()) row.senderId,
      };
      final candidates = <RawSms>[];
      for (final sms in inWindow) {
        if (registered.contains(sms.sender)) {
          candidates.add(sms);
          continue;
        }
        if (!sms.body.contains(RegExp(r'[0-9۰-۹٠-٩]'))) {
          ignored++;
          continue;
        }
        final parsed = parseBankSms(sms.body, sender: sms.sender);
        if (parsed.bank != BankId.unknown ||
            parsed.kind == SmsKind.transaction ||
            parsed.isBankLike) {
          candidates.add(sms);
        } else {
          ignored++;
        }
      }
      if (candidates.isNotEmpty) {
        final drained = await processor.process(candidates, reconcile: false);
        imported += drained.recorded;
        duplicates += drained.duplicates;
        newPendingSenders += drained.newPendingSenders;
        unparsed += drained.unparsed;
        // Pending-review items minus the unparsed ones are waiting
        // on sender approval.
        pendingItems += drained.pendingReview - drained.unparsed;
        rejectedSkipped += drained.rejected;
        ignored += drained.ignored;
      }
      onProgress?.call(snapshot());
      // A page larger than requested means the provider ignored
      // limit and returned the whole window: that was the last
      // (only) page. A short page is likewise the end.
      if (page.length != pageSize) break;
      // Yield so progress paints and cancel taps land.
      await Future<void>.delayed(Duration.zero);
    }
    await _reconcileImported(imported);
    return snapshot(cancelled: cancel?.cancelled ?? false);
  }

  /// Full-history reconciliation after import (R-042).
  Future<void> _reconcileImported(int imported) async {
    if (imported > 0) {
      await ReconciliationService(_db).reconcileAll(fullHistory: true);
      await TransactionsService(_db)
          .detectInternalTransfers(enabled: transferDetectSetting.value);
      // Imported history may match open Notebook items (step
      // 6.4, R-035); suggestions wait for owner confirmation.
      await TransactionLinkingService(_db).refreshBadge();
    }
  }
}

/// Mandatory catch-up scan on app open (R-043, phase-5 audit):
/// the background receiver is best-effort (battery savers, revoked
/// permission, killed process), so after unlock the inbox is
/// re-scanned from shortly before the newest processed message
/// and anything missed is routed exactly like live capture.
/// Fingerprint dedupe makes re-scanning already-known messages a
/// no-op. The window is capped at 30 days / 500 messages; the
/// explicit 3-month import covers first setup.
Future<SmsDrainResult> catchUpSms(
  LocketDatabase db,
  SmsInboxProvider provider, {
  DateTime? now,
}) async {
  final at = (now ?? DateTime.now()).toUtc();
  final latest =
      await (db.select(db.smsInboxItems)
            ..orderBy([(t) => OrderingTerm.desc(t.receivedAt)])
            ..limit(1))
          .getSingleOrNull();
  var since = latest == null
      ? at.subtract(const Duration(days: 7))
      : latest.receivedAt.toUtc().subtract(const Duration(days: 2));
  final floor = at.subtract(const Duration(days: 30));
  if (since.isBefore(floor)) since = floor;

  final processor = SmsInboxProcessor(db);
  var pending = 0, ignored = 0, duplicates = 0, recorded = 0;
  var rejected = 0, unparsed = 0, newSenders = 0;
  var offset = 0;
  var examined = 0;
  final seen = <String>{};
  while (examined < 500) {
    final page = await provider.fetchPage(
      since: since,
      offset: offset,
      limit: SmsImportService.pageSize,
    );
    if (page.isEmpty) break;
    offset += page.length;
    // Same R-083 repeat guard as the import: count each message
    // once and stop on a repeated/oversized page.
    final inWindow = [
      for (final sms in page)
        if (!sms.receivedAt.isBefore(since) &&
            seen.add(
              '${sms.sender}|${sms.receivedAt.millisecondsSinceEpoch}'
              '|${sms.body}',
            ))
          sms,
    ].take(500 - examined).toList();
    if (inWindow.isEmpty) break;
    examined += inWindow.length;
    if (inWindow.isNotEmpty) {
      final drained = await processor.process(inWindow);
      pending += drained.pendingReview;
      ignored += drained.ignored;
      duplicates += drained.duplicates;
      recorded += drained.recorded;
      rejected += drained.rejected;
      unparsed += drained.unparsed;
      newSenders += drained.newPendingSenders;
    }
    if (page.length != SmsImportService.pageSize) break;
  }
  return SmsDrainResult(
    pendingReview: pending,
    ignored: ignored,
    duplicates: duplicates,
    recorded: recorded,
    rejected: rejected,
    unparsed: unparsed,
    newPendingSenders: newSenders,
  );
}
