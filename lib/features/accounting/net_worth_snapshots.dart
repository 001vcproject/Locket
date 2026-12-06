/// Net-worth history snapshots (R-132, D-146).
///
/// One entry per local day: the portfolio total (banks + valued
/// assets) written nightly (the Phase 3 background job) and, as the
/// fallback, once on app open when the last entry is older than a
/// day. Snapshots are derived values, so they are local-only and
/// never synchronized (the R-112 rule) and never exported as entity
/// rows. The history chart (Phase 4/5) reads them.
library;

import 'dart:convert';

import '../../core/storage/local_store.dart';

class NetWorthSnapshot {
  const NetWorthSnapshot({
    required this.dayMillis,
    required this.totalToman,
    required this.banksToman,
    required this.assetsToman,
  });

  /// Local midnight of the snapshot day, epoch millis. The identity
  /// of the entry: one per day.
  final int dayMillis;

  /// Banks + valued assets.
  final int totalToman;
  final int banksToman;
  final int assetsToman;

  Map<String, dynamic> toJson() => {
        'dayMillis': dayMillis,
        'totalToman': totalToman,
        'banksToman': banksToman,
        'assetsToman': assetsToman,
      };

  factory NetWorthSnapshot.fromJson(Map<String, dynamic> json) {
    return NetWorthSnapshot(
      dayMillis: (json['dayMillis'] as num?)?.toInt() ?? 0,
      totalToman: (json['totalToman'] as num?)?.toInt() ?? 0,
      banksToman: (json['banksToman'] as num?)?.toInt() ?? 0,
      assetsToman: (json['assetsToman'] as num?)?.toInt() ?? 0,
    );
  }
}

/// The store: a JSON list under `net_worth_snapshots` through the
/// same [LedgerBackend] as every other list. Corrupt data throws
/// (C-01) instead of reading as empty, so a broken file can never be
/// overwritten by an empty history.
class NetWorthSnapshotStore {
  NetWorthSnapshotStore({LedgerBackend? backend})
      : _backend = backend ?? JsonStore();

  final LedgerBackend _backend;

  static const String storageKey = 'net_worth_snapshots';

  /// The history is bounded: one entry per day, kept for a year.
  static const int maxEntries = 365;

  Future<List<NetWorthSnapshot>> load() async {
    final raw = await _backend.loadString(storageKey);
    if (raw == null || raw.isEmpty) {
      return [];
    }
    // A stored value that cannot be parsed is corruption, not an
    // empty history (C-01): throwing keeps a broken file from being
    // silently replaced by a fresh one-entry history.
    late final Object decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw CorruptStoreException(storageKey);
    }
    if (decoded is! List) {
      throw CorruptStoreException(storageKey);
    }
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(NetWorthSnapshot.fromJson)
        .toList();
  }

  /// Records today's snapshot. An entry for the same local day is
  /// replaced (the day's newest total wins); everything else is kept
  /// in day order; the list is trimmed to the newest 365 entries.
  /// Returns true when the write reached the storage.
  Future<bool> record({
    required int totalToman,
    required int banksToman,
    required int assetsToman,
    int? nowMillis,
  }) async {
    final now = nowMillis ?? DateTime.now().millisecondsSinceEpoch;
    final day = localDayKey(now);
    final entries = await load();
    entries.removeWhere((entry) => entry.dayMillis == day);
    entries.add(NetWorthSnapshot(
      dayMillis: day,
      totalToman: totalToman,
      banksToman: banksToman,
      assetsToman: assetsToman,
    ));
    entries.sort((a, b) => a.dayMillis.compareTo(b.dayMillis));
    final trimmed = entries.length > maxEntries
        ? entries.sublist(entries.length - maxEntries)
        : entries;
    return _backend.saveString(
      storageKey,
      jsonEncode([for (final e in trimmed) e.toJson()]),
    );
  }

  /// True when the stored history has no entry for the local day of
  /// [nowMillis] — the app-open fallback writes one (R-132).
  Future<bool> needsSnapshotFor(int nowMillis) async {
    final entries = await load();
    final day = localDayKey(nowMillis);
    return !entries.any((entry) => entry.dayMillis == day);
  }
}

/// Local midnight of the day containing [millis], epoch millis.
/// Deterministic and testable: no real clock reads here.
int localDayKey(int millis) {
  final date = DateTime.fromMillisecondsSinceEpoch(millis).toLocal();
  return DateTime(date.year, date.month, date.day)
      .millisecondsSinceEpoch;
}
