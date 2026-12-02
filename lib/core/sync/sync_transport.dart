import 'realtime_source.dart';
import 'sync_models.dart';

/// The remote side of the synchronization (R-026). The engine talks
/// only to this interface, so all protocol behaviour is testable
/// against a fake and the real transport (Supabase) stays a thin
/// adapter over the REST client.
abstract class SyncTransport {
  /// Completes when the transport has finished restoring any
  /// persisted session. Sign-in state is reliable only after this:
  /// a transport that restores its session asynchronously (the real
  /// Supabase transport reads the stored session on construction)
  /// must not be asked "are we signed in?" before [ready]
  /// completes, or it answers "signed out" while the restore is
  /// still running. Transports without session restore complete
  /// immediately.
  Future<void> get ready => Future<void>.value();

  /// True when a user session exists (after sign-in or sign-up).
  Future<bool> isSignedIn();

  /// The signed-in account's email, or null.
  Future<String?> currentUserEmail();

  /// Signs in with the owner's email and password. Throws
  /// [SyncAuthException] with a safe, human-readable message when the
  /// credentials are wrong; never leaks tokens.
  Future<void> signIn(String email, String password);

  /// Creates the owner's account. The project is configured without
  /// e-mail confirmation (single-owner personal app), so the session
  /// starts immediately.
  Future<void> signUp(String email, String password);

  Future<void> signOut();

  /// All remote rows of this account. The data volume is the single
  /// owner's records (dozens of rows), so a full read per run is
  /// simple and robust; no incremental cursor to lose.
  Future<List<SyncRow>> fetchAll();

  /// Upserts rows. The remote primary key is (user, id), so a repeated
  /// push of the same rows is a no-op — retries after interrupted
  /// synchronizations are always safe.
  Future<void> upsert(List<SyncRow> rows);

  /// The realtime source for this transport, or null when the
  /// transport has none (fakes and offline-only builds). The engine
  /// and the controller never create a realtime source themselves:
  /// they use this one when it exists.
  RealtimeSyncSource? get realtimeSource => null;
}

/// Authentication or network failure with a safe message for the UI.
class SyncAuthException implements Exception {
  SyncAuthException(this.message);

  final String message;

  @override
  String toString() => 'SyncAuthException: $message';
}

/// Failure of a data operation with a safe message for the UI.
class SyncTransportException implements Exception {
  SyncTransportException(this.message);

  final String message;

  @override
  String toString() => 'SyncTransportException: $message';
}
