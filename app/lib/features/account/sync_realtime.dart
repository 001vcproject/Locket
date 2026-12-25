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
  Timer? _tokenRefresh;
  DateTime? _lastNudge;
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
    _tokenRefresh?.cancel();
    unawaited(_subscription?.cancel());
    unawaited(_socket?.close());
    _socket = null;
  }

  Uri get _uri {
    final base = Uri.parse(projectUrl);
    return base.replace(
      // Step 8.6: never downgrade to a cleartext socket.
      scheme: 'wss',
      path: '/realtime/v1/websocket',
      queryParameters: {'apikey': publishableKey, 'vsn': '1.0.0'},
    );
  }

  Future<void> _connect() async {
    if (_stopped) return;
    try {
      final token = await accessToken();
      if (_stopped) return;
      if (token == null) {
        // No session yet: retry later instead of dying silently
        // while the engine believes realtime exists (8.6).
        _scheduleReconnect();
        return;
      }
      final socket = await _socketFactory(_uri);
      if (_stopped) {
        await socket.close();
        return;
      }
      _socket = socket;
      // Step 10.2: backoff resets only after the join is
      // acknowledged, not on socket connect -- a server-side
      // join rejection otherwise reconnected every 2s forever.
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
      // Step 8.6: refresh the socket's access token before it
      // expires (1h), or realtime authorization decays silently.
      _tokenRefresh?.cancel();
      _tokenRefresh = Timer.periodic(const Duration(minutes: 50), (_) async {
        final fresh = await accessToken();
        if (fresh == null || _stopped) return;
        _send({
          'topic': _topic,
          'event': 'access_token',
          'payload': {'access_token': fresh},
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
    if (message is! String || message.length > 1048576) return;
    Object? decoded;
    try {
      decoded = jsonDecode(message);
    } on FormatException {
      return;
    }
    if (decoded is! Map) return;
    final event = decoded['event'];
    if (event == 'phx_error' || event == 'phx_close') {
      _scheduleReconnect();
      return;
    }
    if (event == 'phx_reply' || event == 'postgres_changes') {
      _failures = 0;
    }
    if (event == 'postgres_changes' && decoded['topic'] == _topic) {
      // Throttle: a frame flood must not starve the debounced
      // pull by resetting it forever (8.6).
      final now = DateTime.now();
      if (_lastNudge != null &&
          now.difference(_lastNudge!) < const Duration(seconds: 1)) {
        return;
      }
      _lastNudge = now;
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
    _tokenRefresh?.cancel();
    unawaited(_subscription?.cancel());
    _subscription = null;
    // Close, don't leak: stop() can no longer reach this socket
    // once the field is nulled (phase-8 audit).
    unawaited(_socket?.close().catchError((_) => null));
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
