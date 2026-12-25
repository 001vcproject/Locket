import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Supabase Realtime subscription for `sync_records` (step 8.4,
/// R-020): while online, a change pushed from another device
/// nudges this device to pull, so edits appear without manual
/// refresh. The socket carries only the notification that a row
/// changed; the row itself is fetched over REST and decrypted
/// locally, and row-level security applies to the subscription
/// exactly like REST (D-018), so a device only ever hears about
/// its own account's rows.
///
/// Hand-rolled Phoenix-channel client over dart:io WebSocket,
/// consistent with the hand-rolled Auth REST client (D-019): no
/// extra dependency for one channel. Every failure is silent
/// here — the periodic/foreground pull in the sync engine is the
/// correctness path, realtime only makes it prompt.
typedef RealtimeSocketFactory = Future<WebSocket> Function(Uri uri);

class SyncRealtime {
  SyncRealtime({
    required this.projectUrl,
    required this.publishableKey,
    required this.userId,
    required this.accessToken,
    required this.onRemoteChange,
    RealtimeSocketFactory? socketFactory,
  }) : _socketFactory =
           socketFactory ?? ((uri) => WebSocket.connect(uri.toString()));

  final String projectUrl;
  final String publishableKey;
  final String userId;

  /// Supplies a fresh access token on (re)connect; may return the
  /// stored one offline. Null stops the subscription.
  final Future<String?> Function() accessToken;

  /// Called (debounced by the engine) when a sync_records row for
  /// this account changed on the server.
  final void Function() onRemoteChange;

  final RealtimeSocketFactory _socketFactory;

  WebSocket? _socket;
  StreamSubscription<dynamic>? _subscription;
  Timer? _heartbeat;
  Timer? _reconnect;
  bool _stopped = false;
  int _ref = 0;
  int _failures = 0;

  static const _topic = 'realtime:public:sync_records';

  void start() {
    _stopped = false;
    unawaited(_connect());
  }

  void stop() {
    _stopped = true;
    _heartbeat?.cancel();
    _reconnect?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_socket?.close());
    _socket = null;
  }

  Uri get _uri {
    final base = Uri.parse(projectUrl);
    return base.replace(
      scheme: base.scheme == 'http' ? 'ws' : 'wss',
      path: '/realtime/v1/websocket',
      queryParameters: {'apikey': publishableKey, 'vsn': '1.0.0'},
    );
  }

  Future<void> _connect() async {
    if (_stopped) return;
    try {
      final token = await accessToken();
      if (token == null || _stopped) return;
      final socket = await _socketFactory(_uri);
      if (_stopped) {
        await socket.close();
        return;
      }
      _socket = socket;
      _failures = 0;
      _send({
        'topic': _topic,
        'event': 'phx_join',
        'payload': {
          'config': {
            'broadcast': {'ack': false, 'self': false},
            'presence': {'key': ''},
            'postgres_changes': [
              {
                'event': '*',
                'schema': 'public',
                'table': 'sync_records',
                'filter': 'user_id=eq.$userId',
              },
            ],
          },
          'access_token': token,
        },
        'ref': '${++_ref}',
      });
      _heartbeat?.cancel();
      _heartbeat = Timer.periodic(const Duration(seconds: 25), (_) {
        _send({
          'topic': 'phoenix',
          'event': 'heartbeat',
          'payload': <String, Object?>{},
          'ref': '${++_ref}',
        });
      });
      _subscription = socket.listen(
        _onMessage,
        onError: (_) => _scheduleReconnect(),
        onDone: _scheduleReconnect,
        cancelOnError: true,
      );
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _onMessage(dynamic message) {
    if (message is! String) return;
    Object? decoded;
    try {
      decoded = jsonDecode(message);
    } on FormatException {
      return;
    }
    if (decoded is Map && decoded['event'] == 'postgres_changes') {
      onRemoteChange();
    }
  }

  void _send(Map<String, Object?> frame) {
    try {
      _socket?.add(jsonEncode(frame));
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _scheduleReconnect() {
    if (_stopped) return;
    _heartbeat?.cancel();
    unawaited(_subscription?.cancel());
    _subscription = null;
    _socket = null;
    _failures++;
    // 2s, 4s, 8s ... capped at a minute; the engine's periodic
    // pull covers the gap, so reconnecting slowly is fine.
    final seconds = _failures >= 6 ? 60 : 1 << _failures;
    _reconnect?.cancel();
    _reconnect = Timer(Duration(seconds: seconds), () {
      unawaited(_connect());
    });
  }
}
