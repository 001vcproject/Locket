import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../storage/local_store.dart';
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
class SyncController extends ChangeNotifier {
  SyncController({
    required SyncTransport transport,
    required LedgerBackend backend,
    bool? connectivityEnabled,
  })  : _engine = SyncEngine(transport: transport, backend: backend),
        _transport = transport {
    if (connectivityEnabled ?? true) {
      _connectivitySubscription = Connectivity()
          .onConnectivityChanged
          .listen(_onConnectivityChanged);
    }
  }

  final SyncEngine _engine;
  final SyncTransport _transport;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;

  bool _syncing = false;
  String? _error;
  int? _lastSyncMs;
  String? _email;
  bool _signedIn = false;
  bool _initialized = false;

  bool get syncing => _syncing;
  String? get error => _error;
  int? get lastSyncMs => _lastSyncMs;
  String? get email => _email;
  bool get signedIn => _signedIn;
  bool get initialized => _initialized;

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
      signedInEmail: _email,
    );
  }

  /// Loads the session state and the last-synced marker, then syncs
  /// once when a session already exists (the normal app start).
  Future<void> initialize() async {
    _signedIn = await _transport.isSignedIn();
    _email = _signedIn ? await _transport.currentUserEmail() : null;
    _lastSyncMs = await _engine.lastSyncMs();
    _initialized = true;
    notifyListeners();
    if (_signedIn) {
      await synchronize();
    }
  }

  Future<void> signIn(String emailText, String password) async {
    _error = null;
    await _transport.signIn(emailText, password);
    _signedIn = true;
    _email = await _transport.currentUserEmail();
    notifyListeners();
    await synchronize();
  }

  Future<void> signUp(String emailText, String password) async {
    _error = null;
    await _transport.signUp(emailText, password);
    _signedIn = true;
    _email = await _transport.currentUserEmail();
    notifyListeners();
    await synchronize();
  }

  Future<void> signOut() async {
    await _transport.signOut();
    _signedIn = false;
    _email = null;
    _error = null;
    notifyListeners();
  }

  /// Runs one synchronization unless one is already running.
  Future<void> synchronize() async {
    if (_syncing) {
      return;
    }
    if (!_signedIn) {
      return;
    }
    _syncing = true;
    _error = null;
    notifyListeners();
    final result = await _engine.synchronize();
    _syncing = false;
    if (result.ok) {
      _lastSyncMs = await _engine.lastSyncMs();
    } else if (result.outcome == SyncRunOutcome.failed) {
      _error = result.error;
    } else if (result.outcome == SyncRunOutcome.notSignedIn) {
      _signedIn = false;
      _email = null;
    }
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  /// When the network comes back, any deferred work retries once.
  /// A disappearing network is ignored (a running sync fails on its
  /// own and reports through [error]).
  void _onConnectivityChanged(List<ConnectivityResult> results) {
    final online = results.any((r) => r != ConnectivityResult.none);
    if (online && _signedIn && !_syncing && _error != null) {
      synchronize();
    }
  }

  @override
  void dispose() {
    _connectivitySubscription?.cancel();
    super.dispose();
  }
}
