import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/daftarche/secret_vault.dart';
import '../security/pin_recovery.dart';
import '../storage/local_store.dart';
import 'realtime_source.dart';
import 'sync_engine.dart';
import 'sync_models.dart';
import 'sync_transport.dart';

/// App-level controller for the synchronization status UI (R-026).
///
/// The controller owns the engine and drives it at the right moments:
/// after sign-in/sign-up, when the network comes back (an interrupted
/// or deferred sync retries automatically), and on demand from the
/// sync page. It never runs two synchronizations at once, and it
/// exposes only safe, human-readable state for the UI — no payloads,
/// no tokens.
///
/// Real-time updates (R-057): while signed in, the controller also
/// runs the transport's realtime source. Rows pushed by the server
/// are buffered and applied in one debounced batch through the same
/// merge path a full run uses; a batch the engine cannot handle falls
/// back to a full synchronization, so local data is never lost on a
/// realtime failure.
class SyncController extends ChangeNotifier {
  SyncController({
    required SyncTransport transport,
    required LedgerBackend backend,
    bool? connectivityEnabled,
    RealtimeSyncSource? realtimeSource,
    Duration realtimeDebounce = const Duration(milliseconds: 800),
    // The secret vault (R-070): without it the engine cannot sync
    // Authenticator secrets or Notebook secret values, so the app
    // always passes its real vault here.
    SecretVault? vault,
  })  : _engine = SyncEngine(
          transport: transport,
          backend: backend,
          vault: vault,
        ),
        _transport = transport,
        _realtimeSource = realtimeSource ?? transport.realtimeSource,
        _realtimeDebounceDuration = realtimeDebounce {
    if (connectivityEnabled ?? true) {
      _connectivitySubscription = Connectivity()
          .onConnectivityChanged
          .listen(_onConnectivityChanged);
    }
    final source = _realtimeSource;
    if (source != null) {
      _rowsSubscription = source.rows.listen(_onRealtimeRows);
      _statesSubscription = source.states.listen(_onRealtimeState);
    }
  }

  final SyncEngine _engine;
  final SyncTransport _transport;
  final RealtimeSyncSource? _realtimeSource;
  final Duration _realtimeDebounceDuration;
  bool _disposed = false;

  /// PIN recovery (R-082, D-081): proves ownership by fresh password
  /// sign-in. A successful check refreshes this controller's sign-in
  /// state (a recovery from a lost session would otherwise leave the
  /// sync page showing "signed out" until the next start); it never
  /// runs a sync or starts realtime from the lock screen.
  late final PinRecoveryService pinRecovery = PinRecoveryService(
    _transport,
    onVerified: _refreshSignInState,
  );

  Future<void> _refreshSignInState() async {
    _signedIn = await _transport.isSignedIn();
    _email = _signedIn ? await _transport.currentUserEmail() : null;
    if (!_disposed) {
      notifyListeners();
    }
  }
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  StreamSubscription<SyncRow>? _rowsSubscription;
  StreamSubscription<RealtimeState>? _statesSubscription;

  bool _syncing = false;

  /// The raw failure detail from the last failed run, for logs and
  /// debugging only. It is never shown to the user: the UI displays
  /// the localized message for [_errorKey] instead.
  String? _error;

  /// AppStrings key of the localized message for [_error]; null when
  /// there is no error.
  String? _errorKey;

  /// Diagnostic detail for the last failed run (R-100): how long the
  /// run took and the raw failure text (status code, timeout, or
  /// exception type). Shown on the sync page under the error banner
  /// so the owner can report the real cause instead of the generic
  /// message. Never contains tokens or row data: the text comes from
  /// the transport's error mapping, which excludes them.
  String? _diagnosticDetail;
  int? _lastSyncMs;

  /// Last successful run's transport counts (R-102): [lastPushed] is
  /// the number of local rows the run sent to the server, and
  /// [lastReceived] the number of server rows that were new or
  /// changed for this device. Both stay at the last successful run's
  /// values after a failed run (the failed run learned nothing about
  /// the server), and reset when the owner signs out.
  int _lastPushed = 0;
  int _lastReceived = 0;
  String? _email;
  bool _signedIn = false;
  bool _initialized = false;

  RealtimeState _realtimeState = RealtimeState.disconnected;
  int _remoteRevision = 0;
  bool _realtimeStarted = false;
  bool _applyingRealtime = false;
  final List<SyncRow> _pendingRealtimeRows = [];
  Timer? _realtimeDebounce;

  bool get syncing => _syncing;
  String? get error => _error;

  /// AppStrings key for the localized error message the UI shows.
  /// Null when there is no error.
  String? get errorKey => _errorKey;

  /// Diagnostic detail for the last failed run, or null. See
  /// [_diagnosticDetail].
  String? get diagnosticDetail => _diagnosticDetail;
  int? get lastSyncMs => _lastSyncMs;

  /// Rows the last successful run SENT to the server (R-102).
  int get lastPushed => _lastPushed;

  /// Rows the last successful run RECEIVED that were new or changed
  /// for this device (R-102).
  int get lastReceived => _lastReceived;
  String? get email => _email;
  bool get signedIn => _signedIn;
  bool get initialized => _initialized;

  /// The realtime channel state (R-057).
  RealtimeState get realtimeState => _realtimeState;

  /// Counts successful realtime applies: the UI (or a test) can tell
  /// a remote change arrived without polling the last-sync marker.
  int get remoteRevision => _remoteRevision;

  SyncStatus status() {
    return SyncStatus(
      state: _syncing
          ? 'syncing'
          : _error != null
              ? 'error'
              : _signedIn
                  ? 'idle'
                  : 'signedOut',
      lastSyncMs: _lastSyncMs,
      error: _error,
      errorKey: _errorKey,
      signedInEmail: _email,
      realtimeState: _realtimeState.name,
    );
  }

  /// Loads the session state and the last-synced marker, then syncs
  /// once when a session already exists (the normal app start).
  Future<void> initialize() async {
    // Wait for the transport's session restore first: checking
    // isSignedIn() before it finishes reads "signed out" and skips
    // both the initial sync and the realtime start, with nothing
    // re-checking afterwards.
    await _transport.ready;
    _signedIn = await _transport.isSignedIn();
    _email = _signedIn ? await _transport.currentUserEmail() : null;
    _lastSyncMs = await _engine.lastSyncMs();
    _initialized = true;
    notifyListeners();
    if (_signedIn) {
      await synchronize();
      await _startRealtime();
    }
  }

  Future<void> signIn(String emailText, String password) async {
    _error = null;
    _errorKey = null;
    _diagnosticDetail = null;
    await _transport.signIn(emailText, password);
    _signedIn = true;
    _email = await _transport.currentUserEmail();
    notifyListeners();
    await synchronize();
    await _startRealtime();
  }

  Future<void> signUp(String emailText, String password) async {
    _error = null;
    _errorKey = null;
    _diagnosticDetail = null;
    await _transport.signUp(emailText, password);
    _signedIn = true;
    _email = await _transport.currentUserEmail();
    notifyListeners();
    await synchronize();
    await _startRealtime();
  }

  Future<void> signOut() async {
    await _stopRealtime();
    await _transport.signOut();
    _signedIn = false;
    _email = null;
    _error = null;
    _errorKey = null;
    _diagnosticDetail = null;
    // The last run's counts belong to the account just signed out;
    // they would only confuse the next session's status card.
    _lastPushed = 0;
    _lastReceived = 0;
    notifyListeners();
  }

  /// Runs one synchronization unless one is already running.
  Future<void> synchronize() async {
    if (_syncing || _applyingRealtime) {
      return;
    }
    if (!_signedIn) {
      return;
    }
    _syncing = true;
    _error = null;
    _errorKey = null;
    _diagnosticDetail = null;
    notifyListeners();
    final stopwatch = Stopwatch()..start();
    final result = await _engine.synchronize();
    stopwatch.stop();
    _syncing = false;
    if (result.ok) {
      _lastSyncMs = await _engine.lastSyncMs();
      _lastPushed = result.pushed;
      _lastReceived = result.received;
    } else if (result.outcome == SyncRunOutcome.failed) {
      _error = result.error;
      _errorKey = result.errorKey;
      // The elapsed time is part of the diagnosis: an instant
      // failure is a fast rejection (or a throw before the network),
      // a ~30 s failure is the call timeout firing.
      final seconds = (stopwatch.elapsedMilliseconds / 1000)
          .toStringAsFixed(1);
      _diagnosticDetail =
          'Diagnostic: failed after ${seconds}s: ${result.error ?? 'unknown error'}';
    } else if (result.outcome == SyncRunOutcome.notSignedIn) {
      _signedIn = false;
      _email = null;
    }
    notifyListeners();
  }

  void clearError() {
    _error = null;
    _errorKey = null;
    _diagnosticDetail = null;
    notifyListeners();
  }

  /// Starts the realtime source once; later calls are no-ops until
  /// the source is stopped (sign-out or restart).
  Future<void> _startRealtime() async {
    final source = _realtimeSource;
    if (_realtimeStarted || source == null || !_signedIn) {
      return;
    }
    _realtimeStarted = true;
    try {
      await source.start();
    } catch (_) {
      // A failed start leaves the offline-first sync untouched; the
      // next sign-in or connectivity regain tries again.
      _realtimeStarted = false;
    }
  }

  /// Stops the realtime source, drops any rows buffered for it and
  /// reports disconnected. Never throws.
  Future<void> _stopRealtime() async {
    _realtimeDebounce?.cancel();
    _realtimeDebounce = null;
    _pendingRealtimeRows.clear();
    final source = _realtimeSource;
    if (!_realtimeStarted || source == null) {
      _realtimeState = RealtimeState.disconnected;
      return;
    }
    _realtimeStarted = false;
    try {
      await source.stop();
    } catch (_) {
      // Stopping must never fail visibly.
    }
    _realtimeState = RealtimeState.disconnected;
    notifyListeners();
  }

  /// Restarts the source (stop, then start) and runs a full sync to
  /// catch up on anything that changed while the channel was down:
  /// realtime never replays missed events.
  Future<void> _restartRealtime() async {
    await _stopRealtime();
    await _startRealtime();
    await synchronize();
  }

  void _onRealtimeRows(SyncRow row) {
    _pendingRealtimeRows.add(row);
    _scheduleRealtimeFlush();
  }

  void _onRealtimeState(RealtimeState state) {
    if (_realtimeState == state) {
      return;
    }
    _realtimeState = state;
    notifyListeners();
  }

  void _scheduleRealtimeFlush() {
    _realtimeDebounce?.cancel();
    _realtimeDebounce =
        Timer(_realtimeDebounceDuration, _flushRealtimeRows);
  }

  /// Applies the buffered realtime rows through the engine. On
  /// success the last-sync marker refreshes and the remote revision
  /// counts up; when the engine reports it could not handle the batch
  /// (unknown deletion, storage failure) a full synchronization runs
  /// instead, so nothing is ever lost on a realtime failure.
  Future<void> _flushRealtimeRows() async {
    _realtimeDebounce = null;
    if (_pendingRealtimeRows.isEmpty) {
      return;
    }
    if (_syncing || _applyingRealtime || !_signedIn) {
      // A sync is running (or the user signed out mid-batch): try
      // again shortly instead of dropping rows or overlapping work.
      // Rows already buffered while signed out are cleared by
      // sign-out, so this re-arm only runs while signed in.
      if (_signedIn) {
        _scheduleRealtimeFlush();
      }
      return;
    }
    final rows = List<SyncRow>.of(_pendingRealtimeRows);
    _pendingRealtimeRows.clear();
    _applyingRealtime = true;
    bool handled;
    try {
      handled = await _engine.applyRealtimeRows(rows);
    } finally {
      // Clear the flag before any fallback: synchronize() refuses to
      // run while an apply is marked in progress.
      _applyingRealtime = false;
    }
    if (handled) {
      _lastSyncMs = await _engine.lastSyncMs();
      _remoteRevision++;
      notifyListeners();
    } else {
      await synchronize();
    }
  }

  /// When the network comes back, any deferred work retries once.
  /// A disappearing network is ignored (a running sync fails on its
  /// own and reports through [error]). When the realtime channel is
  /// down, the channel is restarted (and a full sync catches up on
  /// missed events); the realtime client's own rejoin covers most
  /// drops, this is the explicit safety net.
  void _onConnectivityChanged(List<ConnectivityResult> results) {
    final online = results.any((r) => r != ConnectivityResult.none);
    if (!online || !_signedIn) {
      return;
    }
    if (_realtimeState == RealtimeState.offline) {
      _restartRealtime();
      return;
    }
    if (!_syncing && _error != null) {
      synchronize();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _realtimeDebounce?.cancel();
    _rowsSubscription?.cancel();
    _statesSubscription?.cancel();
    _connectivitySubscription?.cancel();
    final source = _realtimeSource;
    if (_realtimeStarted && source != null) {
      _realtimeStarted = false;
      // Dispose cannot wait: the channel is dropped in the
      // background and the controller is gone either way.
      unawaited(source.stop());
    }
    super.dispose();
  }
}
