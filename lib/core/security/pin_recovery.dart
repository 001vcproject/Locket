import '../sync/sync_transport.dart';

/// The result of a PIN-recovery ownership check (R-082, D-081).
enum PinRecoveryOutcome {
  /// The owner proved who they are; the sheet may let them choose a
  /// new PIN.
  success,

  /// The email or password was wrong, or sign-in failed for another
  /// authentication reason. The app stays locked.
  wrongCredentials,

  /// The typed email is not the account this device is signed in to.
  /// Sign-in was never attempted, so the owner's session is untouched.
  wrongAccount,

  /// The account signed in fine but owns no synchronized rows, so it
  /// cannot prove it owns this device. The temporary session is
  /// signed out again.
  noSyncedData,

  /// The sync service could not be reached (offline). The app stays
  /// locked; there is no offline recovery by design (D-081).
  offline,
}

/// Proves the owner forgot their PIN by re-authenticating with the
/// owner's Supabase sync account (R-082, D-081).
///
/// The already-restored session alone is NEVER proof: the session
/// token lives in the same secure storage on the device, so anyone
/// merely holding the device would inherit it. Proof is a fresh
/// password sign-in, bound to this device:
///
/// - When a session already exists, the email must match it (the UI
///   prefills and locks the field; this service refuses any other
///   email before calling sign-in, so a successful sign-in can never
///   replace the owner's session with another account's).
/// - When no session exists, the account must own at least one
///   synchronized row: a freshly created account owns none, so an
///   attacker who creates an account on the project cannot "prove"
///   ownership of this device.
///
/// Nothing here reads, moves, or exposes any secret: a successful
/// check only lets the caller replace the PIN hash. Failed checks
/// never touch the PIN attempt counter.
class PinRecoveryService {
  PinRecoveryService(this._transport, {this.onVerified});

  final SyncTransport _transport;

  /// Called after a successful verification so the owner of the
  /// transport (SyncController) can refresh its sign-in state. The
  /// service itself never touches sync state.
  final Future<void> Function()? onVerified;

  /// The account this device is currently signed in to, or null.
  /// The sheet prefills and locks the email field with this value.
  Future<String?> ownerEmail() async {
    try {
      await _transport.ready;
      return await _transport.currentUserEmail();
    } catch (_) {
      return null;
    }
  }

  /// Verifies [email] + [password] as the owner of this device.
  Future<PinRecoveryOutcome> verifyOwner(
    String email,
    String password,
  ) async {
    await _transport.ready;
    final current = await _transport.currentUserEmail();
    final typed = email.trim();
    if (current != null &&
        current.toLowerCase() != typed.toLowerCase()) {
      return PinRecoveryOutcome.wrongAccount;
    }
    try {
      await _transport.signIn(typed, password);
    } on SyncAuthException catch (error) {
      // The real transport reports every non-auth failure (including
      // a missing network) as a "check the connection" message, while
      // wrong credentials get their own message; that split is what
      // the offline outcome is keyed on.
      if (error.message.toLowerCase().contains('connection')) {
        return PinRecoveryOutcome.offline;
      }
      return PinRecoveryOutcome.wrongCredentials;
    }
    if (current == null) {
      // No session existed: the account must own synchronized data,
      // or it cannot prove it owns this device.
      try {
        final rows = await _transport.fetchAll();
        if (rows.isEmpty) {
          await _transport.signOut();
          return PinRecoveryOutcome.noSyncedData;
        }
      } catch (_) {
        await _transport.signOut();
        return PinRecoveryOutcome.offline;
      }
    }
    await onVerified?.call();
    return PinRecoveryOutcome.success;
  }
}
