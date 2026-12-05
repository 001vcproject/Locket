import 'sync_controller.dart';

/// Page-side companion for data pages that load their list once in
/// [State.initState] while sitting inside an [IndexedStack] (the app
/// shell keeps every page mounted, so a page's state lives as long as
/// the session). Without this helper such a page shows the snapshot
/// it read at startup and never learns that synchronization applied
/// remote rows — the exact T3 failure where Windows had pulled the
/// new asset but the Accounting tab still said "No assets yet".
///
/// The watcher listens to the [SyncController] and fires [onChanged]
/// exactly when the page's data may have changed on the server side:
/// a full run completed ([SyncController.lastSyncMs] moved) or a
/// realtime batch was applied ([SyncController.remoteRevision]
/// moved). The notifications that carry no data change — a run
/// starting, a run failing, a realtime state flip — keep the tuple
/// unchanged and do not fire, so a page reloads at most once per
/// data event and never reloads itself into a loop (the page's own
/// setState does not notify the controller).
///
/// The first notification only PRIMES the watcher with the current
/// tuple: a page mounted mid-session reads fresh data in initState
/// anyway, and firing immediately would double-load it.
class SyncReloadWatcher {
  SyncReloadWatcher(this._controller, this._onChanged);

  final SyncController? _controller;
  final void Function() _onChanged;

  int? _lastSyncMs;
  int _lastRemoteRevision = -1;
  bool _primed = false;

  /// Starts listening. Safe to call twice; a null controller (an
  /// unconfigured build) is a no-op, so pages can wire the watcher
  /// unconditionally.
  void start() {
    _controller?.addListener(_onControllerChanged);
  }

  /// Stops listening. Safe to call even when [start] never ran.
  void stop() {
    _controller?.removeListener(_onControllerChanged);
  }

  void _onControllerChanged() {
    final controller = _controller;
    if (controller == null) {
      return;
    }
    final syncMs = controller.lastSyncMs;
    final revision = controller.remoteRevision;
    if (!_primed) {
      _lastSyncMs = syncMs;
      _lastRemoteRevision = revision;
      _primed = true;
      return;
    }
    if (syncMs != _lastSyncMs || revision != _lastRemoteRevision) {
      _lastSyncMs = syncMs;
      _lastRemoteRevision = revision;
      _onChanged();
    }
  }
}
