import 'dart:async';

import 'package:supabase/supabase.dart';

import 'sync_models.dart';

/// Connection state of the realtime channel (R-057).
enum RealtimeState { disconnected, connecting, connected, offline }

/// A source of remote rows pushed by the server as they change
/// (R-057). The engine-facing side only sees rows and states; the
/// concrete source owns the channel lifecycle.
abstract class RealtimeSyncSource {
  /// Remote rows as they arrive (inserts, updates, tombstones).
  Stream<SyncRow> get rows;

  /// Connection state changes.
  Stream<RealtimeState> get states;

  /// Opens the channel for the signed-in user. Safe to call when no
  /// user is signed in: it reports disconnected and does nothing.
  Future<void> start();

  /// Closes the channel. Safe to call when it was never started.
  Future<void> stop();
}

/// [RealtimeSyncSource] over Supabase Realtime (R-057, D-033).
///
/// - One private channel, `locket-sync`: `private: true` makes the
///   server enforce Row Level Security with the user's JWT, so the
///   channel only ever carries this owner's rows.
/// - The channel is filtered to `user_id = <the signed-in user>`,
///   the same binding as the table's RLS policies.
/// - INSERT/UPDATE events carry the full new row; DELETE events carry
///   the full old row (the table uses REPLICA IDENTITY FULL), so a
///   deletion becomes a tombstone with its entity. When a DELETE
///   payload has no entity anyway, the row is emitted with an empty
///   entity: the engine treats that as "unknown, resync" and never
///   guesses which row was deleted.
/// - The realtime client reconnects and rejoins on its own when the
///   connection drops; the controller adds an explicit restart on
///   connectivity regain as a safety net.
class SupabaseRealtimeSource implements RealtimeSyncSource {
  SupabaseRealtimeSource(this._client);

  static const String _channelName = 'locket-sync';
  static const String _table = 'locket_sync_items';

  final SupabaseClient _client;
  RealtimeChannel? _channel;
  bool _started = false;

  /// Retry timer for a failed subscribe (C-N07), and how many
  /// subscribes in a row have failed. A transient failure retries
  /// on its own instead of leaving the source "started" with no
  /// channel until the next connectivity change; after five failures
  /// it stops retrying and waits for the controller to restart it.
  Timer? _retryTimer;
  int _subscribeFailures = 0;
  static const int _maxSubscribeRetries = 5;
  static const Duration _subscribeRetryDelay = Duration(seconds: 5);

  final StreamController<SyncRow> _rowsController =
      StreamController<SyncRow>.broadcast();
  final StreamController<RealtimeState> _statesController =
      StreamController<RealtimeState>.broadcast();

  @override
  Stream<SyncRow> get rows => _rowsController.stream;

  @override
  Stream<RealtimeState> get states => _statesController.stream;

  void _emitState(RealtimeState state) {
    if (!_statesController.isClosed) {
      _statesController.add(state);
    }
  }

  void _emitRow(SyncRow row) {
    if (!_rowsController.isClosed) {
      _rowsController.add(row);
    }
  }

  @override
  Future<void> start() async {
    if (_started) {
      return;
    }
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      _emitState(RealtimeState.disconnected);
      return;
    }
    _started = true;
    _emitState(RealtimeState.connecting);
    try {
      final channel = _client.channel(
        _channelName,
        opts: const RealtimeChannelConfig(private: true),
      );
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: _table,
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'user_id',
          value: userId,
        ),
        callback: _onPayload,
      );
      _channel = channel;
      channel.subscribe((status, error) {
        switch (status) {
          case RealtimeSubscribeStatus.subscribed:
            _subscribeFailures = 0;
            _emitState(RealtimeState.connected);
          case RealtimeSubscribeStatus.timedOut:
          case RealtimeSubscribeStatus.channelError:
            // The channel is gone: clear the started flag so the
            // next start (the retry below, or the controller's
            // restart on connectivity regain) can subscribe again
            // instead of no-opping on a dead channel (C-N07).
            _started = false;
            _channel = null;
            _emitState(RealtimeState.offline);
            _scheduleSubscribeRetry();
          case RealtimeSubscribeStatus.closed:
            _emitState(RealtimeState.disconnected);
        }
      });
    } catch (_) {
      _started = false;
      _channel = null;
      _emitState(RealtimeState.offline);
    }
  }

  /// Schedules one more subscribe attempt after a failure, bounded
  /// by [_maxSubscribeRetries]. The timer is cancelled by [stop],
  /// so a stopped source never restarts itself.
  void _scheduleSubscribeRetry() {
    _retryTimer?.cancel();
    _subscribeFailures++;
    if (_subscribeFailures > _maxSubscribeRetries) {
      return;
    }
    _retryTimer = Timer(_subscribeRetryDelay, () {
      if (!_started) {
        unawaited(start());
      }
    });
  }

  @override
  Future<void> stop() async {
    _retryTimer?.cancel();
    _retryTimer = null;
    _subscribeFailures = 0;
    final channel = _channel;
    _channel = null;
    _started = false;
    if (channel != null) {
      try {
        await _client.removeChannel(channel);
      } catch (_) {
        // Leaving is best effort: the channel is dropped locally
        // either way and a fresh one is created on the next start.
      }
    }
    _emitState(RealtimeState.disconnected);
  }

  void _onPayload(PostgresChangePayload payload) {
    switch (payload.eventType) {
      case PostgresChangeEvent.insert:
      case PostgresChangeEvent.update:
        final record = payload.newRecord;
        if (record.isEmpty) {
          return;
        }
        _emitRow(SyncRow.fromDbJson(record));
      case PostgresChangeEvent.delete:
        final oldRecord = payload.oldRecord;
        if (oldRecord.isEmpty) {
          return;
        }
        final id = oldRecord['id'] as String? ?? '';
        if (id.isEmpty) {
          return;
        }
        // The entity may be missing when the server did not send the
        // full old row. An empty entity is the "unknown, resync"
        // marker: the engine answers with a full synchronization
        // instead of deleting a row it cannot identify.
        _emitRow(SyncRow(
          entity: oldRecord['entity'] as String? ?? '',
          id: id,
          payload: const {},
          updatedAtMs: DateTime.tryParse(
                oldRecord['updated_at'] as String? ?? '',
              )?.millisecondsSinceEpoch ??
              0,
          deleted: true,
        ));
      case PostgresChangeEvent.all:
        // A concrete event is always reported; nothing to do.
        break;
    }
  }
}
