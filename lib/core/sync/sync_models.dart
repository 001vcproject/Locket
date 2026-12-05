import 'dart:convert';

import 'package:crypto/crypto.dart';

/// One synchronizable row (R-026, D-030). A row is one logical record
/// of the owner's data: its [id] is the shared identity across devices
/// (for most entities the local row id; for profiles and presets a
/// stable id derived from the normalized email or title, so data that
/// was created independently on two devices merges instead of
/// duplicating). [payload] holds the row's synced fields. Since R-070
/// the `*_secret` entities carry secret values in their payloads
/// (Authenticator secrets, profile passwords, credential values):
/// they travel through the same sync channel as the rest of the
/// owner's data, and they are never logged.
class SyncRow {
  const SyncRow({
    required this.entity,
    required this.id,
    required this.payload,
    required this.updatedAtMs,
    this.deleted = false,
  });

  final String entity;
  final String id;
  final Map<String, dynamic> payload;
  final int updatedAtMs;

  /// True for a tombstone: the row was deleted on some device and the
  /// deletion must propagate. Tombstones are kept on the server (and
  /// mirrored locally) so a deletion is never resurrected by an older
  /// copy from another device.
  final bool deleted;

  Map<String, dynamic> toTransportJson() {
    return {
      'id': id,
      'entity': entity,
      'payload': payload,
      'updated_at_ms': updatedAtMs,
      'deleted': deleted,
    };
  }

  static SyncRow fromTransportJson(Map<String, dynamic> json) {
    return SyncRow(
      entity: json['entity'] as String? ?? '',
      id: json['id'] as String? ?? '',
      payload: json['payload'] is Map
          ? Map<String, dynamic>.from(json['payload'] as Map)
          : <String, dynamic>{},
      updatedAtMs: (json['updated_at_ms'] as num?)?.toInt() ?? 0,
      deleted: json['deleted'] == true,
    );
  }

  /// One shared converter from a database row (the `locket_sync_items`
  /// table shape) to a [SyncRow]. Used both by the REST transport and
  /// by the realtime source, so the two paths can never drift apart:
  /// `updated_at` is an ISO string, `payload` is the JSONB map and
  /// `deleted` is the tombstone flag.
  static SyncRow fromDbJson(Map<String, dynamic> json) {
    final updatedAt = DateTime.tryParse(
          json['updated_at'] as String? ?? '',
        )?.millisecondsSinceEpoch ??
        0;
    return SyncRow(
      entity: json['entity'] as String? ?? '',
      id: json['id'] as String? ?? '',
      payload: json['payload'] is Map
          ? Map<String, dynamic>.from(json['payload'] as Map)
          : <String, dynamic>{},
      updatedAtMs: updatedAt,
      deleted: json['deleted'] == true,
    );
  }
}

/// Canonical JSON text of [value]: object keys sorted, no whitespace.
/// The hash of this text is the content fingerprint the sync engine
/// uses to decide whether a row changed since the last synchronization.
String canonicalJson(Object? value) {
  final Object? normalized = _normalize(value);
  return json.encode(normalized);
}

Object? _normalize(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((k) => k.toString()).toList()..sort();
    return {
      for (final key in keys) key: _normalize(value[key]),
    };
  }
  if (value is List) {
    return value.map(_normalize).toList();
  }
  // Numbers hash by value, not by their JSON spelling (R-102): a
  // payload that round-trips through PostgREST comes back with 17
  // where the local model holds 17.0, and without this the row
  // would look dirty — and re-push — on every run. The one-time
  // cost is a single full re-push: mirrors written before this
  // change hold the old spelling's hash.
  if (value is num) {
    return value.toDouble();
  }
  return value;
}

/// Stable content fingerprint of a row payload (or of any value used
/// for bookkeeping). Deterministic across devices.
String payloadHash(Object? value) {
  return sha256.convert(utf8.encode(canonicalJson(value))).toString();
}

/// What the sync engine was doing when a run ended.
enum SyncRunOutcome { success, notSignedIn, notConfigured, failed }

/// The result of one synchronize() run. Counts are for the status UI;
/// [error] is a short, human-readable message that never contains
/// tokens, row payloads or other sensitive material. [error] is the
/// raw detail for logs and debugging only and is never shown to the
/// user; [errorKey] is the AppStrings key of the localized message
/// the UI displays instead.
class SyncResult {
  const SyncResult({
    required this.outcome,
    this.pushed = 0,
    this.appliedRemote = 0,
    this.received = 0,
    this.error,
    this.errorKey,
  });

  final SyncRunOutcome outcome;
  final int pushed;
  final int appliedRemote;

  /// Rows the server sent that were NEW OR CHANGED for this device
  /// (R-102): a remote row the mirror already knew with the same
  /// timestamp and content hash is a repeat, not a reception. This is
  /// the number the Sync page's "N sent, M received" counter shows —
  /// [appliedRemote] is the raw fetch size and would read the same
  /// total on every run, which hides exactly the silent no-op the
  /// counter exists to expose.
  final int received;

  final String? error;
  final String? errorKey;

  bool get ok => outcome == SyncRunOutcome.success;
}

/// Snapshot for the UI: what state synchronization is in and when it
/// last completed successfully.
class SyncStatus {
  const SyncStatus({
    required this.state,
    this.lastSyncMs,
    this.error,
    this.errorKey,
    this.signedInEmail,
    this.realtimeState,
  });

  /// idle | syncing | error | signedOut | notConfigured
  final String state;
  final int? lastSyncMs;
  final String? error;

  /// AppStrings key of the localized message for [error]; null when
  /// there is no error. The raw [error] text is debug detail only and
  /// is never shown to the user.
  final String? errorKey;
  final String? signedInEmail;

  /// Realtime channel state name (R-057): disconnected | connecting |
  /// connected | offline. Null when the app has no realtime source.
  final String? realtimeState;
}
