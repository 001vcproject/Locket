import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart' show toPersianDigits;
import '../../core/secure_window.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import '../vault/password_tools.dart' show vaultClipboard;
import 'auth_service.dart';
import 'device_service.dart';
import 'devices_page.dart';
import 'sync_crypto.dart';
import 'sync_engine.dart';
import 'sync_key_service.dart';

/// Account page (steps 8.2-8.3, R-018, R-039, R-040): invite-only
/// registration with email verification, sign-in, password reset,
/// sign-out, and device-side sync encryption setup. On first
/// sign-in the data key is created and the one-time recovery key
/// is shown exactly once; on a new device the account password
/// (or, after a password reset, the recovery key) unlocks it.
/// Daily use needs no extra prompt: the key is cached inside the
/// PIN-protected local database.
class AuthPage extends StatefulWidget {
  const AuthPage({
    super.key,
    this.service,
    this.database,
    this.syncKeys,
    this.devices,
    this.onReady,
    this.gateMode = false,
  });

  /// Onboarding gate (R-072): fired once when a session exists,
  /// sync encryption is ready and any one-time recovery key was
  /// saved, so the gate can move to the SMS step.
  final VoidCallback? onReady;

  /// Gate mode hides the devices section and starts on register:
  /// the first account is the main admin (R-073).
  final bool gateMode;

  /// Injectable for tests; production uses the build-time config.
  final AuthService? service;

  /// Encrypted local DB holding the cached sync data key.
  final LocketDatabase? database;

  /// Injectable for tests.
  final SyncKeyService? syncKeys;

  /// Injectable for tests.
  final DeviceService? devices;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

enum _Mode { signIn, register, reset }

class _AuthPageState extends State<AuthPage> {
  late final AuthService _service = widget.service ?? AuthService();
  late final SyncKeyService _keys =
      widget.syncKeys ??
      SyncKeyService(auth: _service, database: widget.database);
  late final DeviceService _devices =
      widget.devices ??
      DeviceService(auth: _service, database: widget.database);
  final _email = TextEditingController();
  final _inviteCode = TextEditingController();
  final _password = TextEditingController();
  final _keyPassword = TextEditingController();
  final _recoveryText = TextEditingController();
  final _currentPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _newPasswordConfirm = TextEditingController();
  late _Mode _mode = widget.gateMode ? _Mode.register : _Mode.signIn;
  AuthSession? _session;
  SyncKeyStatus? _keyStatus;
  String? _recoveryKeyOnce;
  bool _recoverySaved = false;
  bool _secureHeld = false;
  bool _loading = true;
  bool _busy = false;
  bool _showPassword = false;
  bool _needsConfirmation = false;
  String? _message;
  bool _messageIsError = false;
  String? _role;
  bool _readyFired = false;
  final _inviteEmail = TextEditingController();
  String? _createdInviteCode;
  bool _inviteBusy = false;

  @override
  void initState() {
    super.initState();
    syncStatus.addListener(_onSyncStatus);
    _restore();
  }

  /// If this device is revoked elsewhere, the engine signs out
  /// locally; collapse the open page to the sign-in form instead
  /// of showing a stale signed-in state (phase-8 audit).
  void _onSyncStatus() {
    if (!mounted || _session == null) return;
    if (syncStatus.value.phase != SyncPhase.revoked) return;
    _clearSecrets();
    setState(() {
      _session = null;
      _keyStatus = null;
      _message =
          'این دستگاه از حساب حذف شده است و دیگر همگام نمی‌شود. '
          'داده‌های روی دستگاه سر جایشان هستند؛ برای ادامه دوباره '
          'با رمز حسابتان وارد شوید.';
      _messageIsError = true;
    });
  }

  void _clearSecrets() {
    _password.clear();
    _inviteCode.clear();
    _keyPassword.clear();
    _recoveryText.clear();
    _currentPassword.clear();
    _newPassword.clear();
    _newPasswordConfirm.clear();
    _showPassword = false;
  }

  @override
  void dispose() {
    if (_secureHeld) SecureWindow.release();
    _email.dispose();
    _inviteCode.dispose();
    _password.dispose();
    _keyPassword.dispose();
    _recoveryText.dispose();
    _currentPassword.dispose();
    _newPassword.dispose();
    _newPasswordConfirm.dispose();
    _inviteEmail.dispose();
    syncStatus.removeListener(_onSyncStatus);
    super.dispose();
  }

  void _holdSecureWindow(bool hold) {
    if (hold && !_secureHeld) {
      SecureWindow.acquire();
      _secureHeld = true;
    } else if (!hold && _secureHeld) {
      SecureWindow.release();
      _secureHeld = false;
    }
  }

  Future<void> _restore() async {
    AuthSession? session;
    try {
      session = await _service.restoreSession();
    } catch (_) {
      session = null;
    }
    if (!mounted) return;
    setState(() {
      _session = session;
      _loading = false;
    });
    if (session != null) await _loadKeyStatus(session);
  }

  void _maybeReady() {
    if (_readyFired || widget.onReady == null) return;
    if (_session == null ||
        _keyStatus != SyncKeyStatus.ready ||
        _recoveryKeyOnce != null) {
      return;
    }
    _readyFired = true;
    widget.onReady!();
  }

  Future<void> _loadRole(AuthSession session) async {
    final role = await _service.fetchRole(session);
    if (!mounted || _session?.userId != session.userId) return;
    setState(() => _role = role);
  }

  Future<void> _loadKeyStatus(AuthSession session) async {
    SyncKeyStatus status;
    try {
      status = await _keys.status(session);
    } on AuthException catch (e) {
      if (!mounted || _session?.userId != session.userId) return;
      if (e.failure == AuthFailure.deviceRevoked) {
        _clearSecrets();
        setState(() {
          _session = null;
          _keyStatus = null;
          _message = _failureText(e.failure);
          _messageIsError = true;
        });
        return;
      }
      status = SyncKeyStatus.unknownOffline;
      _setMessage(_failureText(e.failure), error: true);
    } on SyncCryptoException catch (e) {
      status = SyncKeyStatus.unknownOffline;
      _setMessage(_cryptoFailureText(e.failure), error: true);
    } catch (_) {
      status = SyncKeyStatus.unknownOffline;
    }
    if (!mounted || _session?.userId != session.userId) return;
    setState(() => _keyStatus = status);
    _loadRole(session);
    _maybeReady();
  }

  String _failureText(AuthFailure failure) => switch (failure) {
    AuthFailure.notConfigured => 'همگام‌سازی در این نسخه تنظیم نشده است.',
    AuthFailure.inviteRequired =>
      'برای ساختن حساب کد دعوت لازم است؛ ایمیل یا کد دعوت درست نیست.',
    AuthFailure.emailNotConfirmed =>
      'ایمیل هنوز تأیید نشده است؛ پیوند تأیید را از صندوق ایمیل باز کنید.',
    AuthFailure.invalidCredentials => 'ایمیل یا رمز عبور درست نیست.',
    AuthFailure.weakPassword =>
      'رمز عبور ضعیف است؛ دست‌کم ۱۰ نویسه با ترکیب حرف و عدد بگذارید.',
    AuthFailure.emailTaken =>
      'با این ایمیل قبلاً حساب ساخته شده است؛ وارد شوید.',
    AuthFailure.rateLimited =>
      'درخواست‌های زیادی فرستاده شد؛ کمی صبر کنید و دوباره تلاش کنید.',
    AuthFailure.deviceRevoked =>
      'این دستگاه از حساب حذف شده است و دیگر همگام نمی‌شود. '
          'داده‌های روی دستگاه سر جایشان هستند؛ برای ادامه دوباره '
          'با رمز حسابتان وارد شوید.',
    AuthFailure.offline =>
      'اتصال اینترنت نیست؛ برنامه آفلاین کار می‌کند و بعداً دوباره تلاش کنید.',
    AuthFailure.server => 'سرور موقتاً پاسخ نمی‌دهد؛ کمی بعد دوباره تلاش کنید.',
    AuthFailure.unknown => 'انجام نشد؛ دوباره تلاش کنید.',
  };

  String _cryptoFailureText(SyncCryptoFailure failure) => switch (failure) {
    SyncCryptoFailure.wrongSecret =>
      'این رمز یا کلید بازیابی، داده‌های همگام‌شده را باز نمی‌کند. '
          'اگر رمز حسابتان را با ایمیل عوض کرده‌اید، با کلید بازیابی بازش کنید.',
    SyncCryptoFailure.invalidRecoveryKey =>
      'کلید بازیابی درست وارد نشده است؛ نویسه‌ها را دوباره بررسی کنید.',
    SyncCryptoFailure.corrupted =>
      'داده رمزنگاری‌شده روی سرور خوانا نیست؛ دوباره تلاش کنید.',
    SyncCryptoFailure.unsupported =>
      'این داده با نسخه تازه‌تری از برنامه ساخته شده است.',
  };

  void _setMessage(String text, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = text;
      _messageIsError = error;
    });
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _setMessage('ایمیل درست وارد کنید.', error: true);
      return;
    }
    if (_mode == _Mode.signIn && _password.text.isEmpty) {
      _setMessage('رمز عبور را وارد کنید.', error: true);
      return;
    }
    if (_mode == _Mode.register && _password.text.length < 10) {
      _setMessage('رمز عبور دست‌کم ۱۰ نویسه باشد.', error: true);
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      switch (_mode) {
        case _Mode.register:
          final registered = await _service.register(
            email,
            _password.text,
            inviteToken: _inviteCode.text,
          );
          _clearSecrets();
          if (!mounted) return;
          if (registered != null) {
            // Email confirmation off server-side (R-073): the
            // account is live immediately, first one as admin.
            syncStatus.value = const SyncStatus();
            try {
              await _devices.ensureRegistered(registered);
            } catch (_) {
              // Retried on the next sync.
            }
            if (!mounted) return;
            setState(() {
              _session = registered;
              _message = 'حساب ساخته شد و وارد شدید.';
              _messageIsError = false;
            });
            await _loadKeyStatus(registered);
          } else {
            setState(() {
              _needsConfirmation = true;
              _mode = _Mode.signIn;
              _message =
                  'حساب ساخته شد؛ پیوند تأیید به ایمیل‌تان فرستاده شد. '
                  'بعد از تأیید، اینجا وارد شوید.';
              _messageIsError = false;
            });
          }
        case _Mode.signIn:
          final session = await _service.signIn(email, _password.text);
          _clearSecrets();
          syncStatus.value = const SyncStatus();
          // Register this device for the new session (step 8.5).
          try {
            await _devices.ensureRegistered(session);
          } on AuthException catch (e) {
            if (e.failure == AuthFailure.deviceRevoked) {
              await _keys.clearCachedKey(session.userId);
              await _service.signOut();
              _setMessage(_failureText(e.failure), error: true);
              return;
            }
            // Registration retries on the next sync; sign-in
            // itself already succeeded.
          }
          if (!mounted) return;
          setState(() {
            _session = session;
            _message = 'وارد حساب شدید.';
            _messageIsError = false;
          });
          await _loadKeyStatus(session);
        case _Mode.reset:
          await _service.requestPasswordReset(email);
          if (!mounted) return;
          setState(() {
            _mode = _Mode.signIn;
            _message =
                'اگر حسابی با این ایمیل باشد، پیوند بازیابی رمز فرستاده شد.';
            _messageIsError = false;
          });
      }
    } on AuthException catch (e) {
      if (e.failure == AuthFailure.emailNotConfirmed) {
        setState(() => _needsConfirmation = true);
      }
      _setMessage(_failureText(e.failure), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resendConfirmation() async {
    final email = _email.text.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _setMessage('ایمیل درست وارد کنید.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await _service.resendConfirmation(email);
      _setMessage(
        'ایمیل تأیید دوباره فرستاده شد؛ صندوق ورودی و هرزنامه را ببینید.',
      );
    } on AuthException catch (e) {
      _setMessage(_failureText(e.failure), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    if (_busy) return;
    final session = _session;
    setState(() => _busy = true);
    try {
      if (session != null) await _keys.clearCachedKey(session.userId);
      await _keys.clearOtherCachedKeys();
    } catch (_) {
      // Local sign-out below must still happen.
    }
    await _service.signOut();
    syncStatus.value = const SyncStatus();
    _clearSecrets();
    if (!mounted) return;
    setState(() {
      _session = null;
      _keyStatus = null;
      _busy = false;
      _message = 'از حساب خارج شدید؛ داده‌های روی دستگاه سر جایشان می‌مانند.';
      _messageIsError = false;
    });
  }

  /// Setup (first sign-in) or unlock with the account password the
  /// user re-enters here, so a restored session alone never
  /// creates or rotates wraps.
  Future<void> _setupOrUnlock() async {
    final session = _session;
    if (session == null) return;
    if (_keyPassword.text.isEmpty) {
      _setMessage('رمز عبور حسابتان را وارد کنید.', error: true);
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final result = await _keys.setupOrUnlock(session, _keyPassword.text);
      _keyPassword.clear();
      if (!mounted) return;
      if (result.recoveryKeyText != null) {
        _holdSecureWindow(true);
        setState(() {
          _recoveryKeyOnce = result.recoveryKeyText;
          _recoverySaved = false;
          _keyStatus = SyncKeyStatus.ready;
        });
      } else {
        setState(() => _keyStatus = SyncKeyStatus.ready);
        _setMessage('رمزنگاری همگام‌سازی آماده است.');
        _maybeReady();
        await _syncNow();
      }
    } on SyncCryptoException catch (e) {
      _setMessage(_cryptoFailureText(e.failure), error: true);
    } on AuthException catch (e) {
      _setMessage(_failureText(e.failure), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlockWithRecovery() async {
    final session = _session;
    if (session == null) return;
    if (_keyPassword.text.isEmpty) {
      _setMessage('رمز عبور فعلی حسابتان را هم وارد کنید.', error: true);
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _keys.unlockWithRecoveryKey(
        session,
        _recoveryText.text,
        _keyPassword.text,
      );
      _keyPassword.clear();
      _recoveryText.clear();
      if (!mounted) return;
      setState(() => _keyStatus = SyncKeyStatus.ready);
      _setMessage('داده‌های همگام‌شده با کلید بازیابی باز شدند.');
      _maybeReady();
      await _syncNow();
    } on SyncCryptoException catch (e) {
      _setMessage(_cryptoFailureText(e.failure), error: true);
    } on AuthException catch (e) {
      _setMessage(_failureText(e.failure), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changePassword() async {
    final session = _session;
    if (session == null) return;
    if (_currentPassword.text.isEmpty) {
      _setMessage('رمز عبور فعلی را وارد کنید.', error: true);
      return;
    }
    if (_newPassword.text.length < 10) {
      _setMessage(
        'رمز تازه دست‌کم ۱۰ نویسه با ترکیب حرف و عدد باشد.',
        error: true,
      );
      return;
    }
    if (_newPassword.text != _newPasswordConfirm.text) {
      _setMessage('رمز تازه و تکرارش یکی نیستند.', error: true);
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await _keys.changePassword(
        session,
        _currentPassword.text,
        _newPassword.text,
      );
      _currentPassword.clear();
      _newPassword.clear();
      _newPasswordConfirm.clear();
      _setMessage('رمز عبور عوض شد و رمزنگاری همگام‌سازی با رمز تازه قفل شد.');
    } on SyncCryptoException catch (e) {
      _setMessage(_cryptoFailureText(e.failure), error: true);
    } on AuthException catch (e) {
      _setMessage(_failureText(e.failure), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // The one-time recovery key must not be lost to a stray
      // back press (phase-8 audit).
      canPop: _recoveryKeyOnce == null,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _recoveryKeyOnce == null) return;
        final leave = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('بدون ذخیره کلید خارج می‌شوید؟'),
            content: const Text(
              'کلید بازیابی دیگر نشان داده نمی‌شود. اگر رمز حسابتان '
              'را فراموش کنید، داده‌های همگام‌شده برای همیشه خوانا '
              'نمی‌مانند.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('می‌مانم و ذخیره می‌کنم'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('خارج می‌شوم'),
              ),
            ],
          ),
        );
        if (leave == true && context.mounted) {
          _holdSecureWindow(false);
          Navigator.of(context).pop();
        }
      },
      child: LocketWideCap(
        child: Scaffold(
          appBar: AppBar(
            title: Text(widget.gateMode ? 'ساختن حساب' : 'حساب کاربری'),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
            children: [
              if (_message != null) ...[
                Semantics(
                  liveRegion: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        _messageIsError
                            ? Icons.error_outline
                            : Icons.check_circle_outline,
                        size: 20,
                        color: _messageIsError
                            ? LocketColors.danger
                            : LocketColors.textSecondary,
                      ),
                      const SizedBox(width: LocketSpace.x2),
                      Expanded(
                        child: Text(
                          _message!,
                          style: TextStyle(
                            color: _messageIsError
                                ? LocketColors.danger
                                : LocketColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: LocketSpace.x4),
              ],
              if (_loading)
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: Center(
                    child: Semantics(
                      label: 'در حال بارگذاری',
                      child: CircularProgressIndicator(),
                    ),
                  ),
                )
              else if (_recoveryKeyOnce != null)
                _recoveryKeyCard()
              else if (_session != null) ...[
                _signedInCard(),
                if (!widget.gateMode) ...[
                  const SizedBox(height: LocketSpace.x4),
                  DevicesSection(
                    service: _service,
                    database: widget.database,
                    devices: _devices,
                    onSignedOutEverywhere: () {
                      if (!mounted) return;
                      _clearSecrets();
                      syncStatus.value = const SyncStatus();
                      setState(() {
                        _session = null;
                        _keyStatus = null;
                        _message = 'از همه دستگاه‌ها خارج شدید.';
                        _messageIsError = false;
                      });
                    },
                  ),
                ],
              ] else
                _formCard(),
            ],
          ),
        ),
      ),
    );
  }

  /// Shown exactly once at setup. The key is never stored; leaving
  /// this card without saving it means a forgotten account
  /// password makes synced data unreadable forever.
  Widget _recoveryKeyCard() {
    final keyText = _recoveryKeyOnce!;
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              LocketIconChip(icon: Icons.key_outlined),
              SizedBox(width: LocketSpace.x3),
              Expanded(
                child: Text(
                  'کلید بازیابی',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: LocketSpace.x3),
          const Text(
            'این کلید فقط همین یک بار نشان داده می‌شود. آن را جایی امن '
            'بنویسید و نگه دارید؛ اگر رمز حسابتان را فراموش کنید، فقط '
            'با همین کلید داده‌های همگام‌شده باز می‌شوند و بدون آن '
            'برای همیشه خوانا نمی‌مانند.',
            style: TextStyle(color: LocketColors.textSecondary),
          ),
          const SizedBox(height: LocketSpace.x4),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              keyText,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
          ),
          const SizedBox(height: LocketSpace.x3),
          OutlinedButton.icon(
            onPressed: () async {
              try {
                final delay = await vaultClipboard.copy(keyText);
                _setMessage(
                  'کلید بازیابی کپی شد و '
                  '${toPersianDigits('${delay.inSeconds}')} ثانیه بعد '
                  'خودکار از حافظه موقت پاک می‌شود.',
                );
              } catch (_) {
                _setMessage(
                  'کپی انجام نشد؛ کلید را با دست بنویسید.',
                  error: true,
                );
              }
            },
            icon: const Icon(Icons.copy_outlined),
            label: const Text('کپی کردن کلید'),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _recoverySaved,
            onChanged: (value) =>
                setState(() => _recoverySaved = value ?? false),
            title: const Text('کلید بازیابی را ذخیره کردم'),
          ),
          FilledButton(
            onPressed: _recoverySaved
                ? () async {
                    _holdSecureWindow(false);
                    setState(() => _recoveryKeyOnce = null);
                    _setMessage('رمزنگاری همگام‌سازی آماده است.');
                    _maybeReady();
                    await _syncNow();
                  }
                : null,
            child: const Text('ذخیره کردم'),
          ),
        ],
      ),
    );
  }

  Future<void> _syncNow() async {
    final database = widget.database;
    if (database == null) {
      _setMessage('همگام‌سازی روی این صفحه در دسترس نیست.', error: true);
      return;
    }
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final engine = SyncEngine(db: database, auth: _service, keys: _keys);
      try {
        await engine.syncNow(manual: true);
      } finally {
        // Manual engines must not accumulate in the live set
        // (step 10.2).
        engine.stop();
      }
    } catch (_) {
      _setMessage('همگام‌سازی انجام نشد؛ دوباره تلاش کنید.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Sync status (step 8.4): last successful sync in Jalali,
  /// pending offline changes, and an honest error line.
  List<Widget> _syncSection() {
    return [
      const Text(
        'وضعیت همگام‌سازی',
        style: TextStyle(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: LocketSpace.x2),
      ValueListenableBuilder<SyncStatus>(
        valueListenable: syncStatus,
        builder: (context, status, _) {
          final lines = <String>[];
          switch (status.phase) {
            case SyncPhase.syncing:
              lines.add('در حال همگام‌سازی…');
            case SyncPhase.offline:
              lines.add(
                'آفلاین هستید؛ تغییرات روی همین دستگاه نگه داشته '
                'می‌شوند و با برگشت اینترنت خودکار فرستاده می‌شوند.',
              );
            case SyncPhase.waitingWifi:
              lines.add(
                'منتظر وای‌فای است؛ در تنظیمات گفته‌اید فقط با '
                'وای‌فای همگام شود.',
              );
            case SyncPhase.error:
              lines.add(
                status.errorKind == SyncErrorKind.corrupted
                    ? 'یک رکورد همگام‌شده خوانا نبود و رد شد؛ بقیه '
                          'داده‌ها سالم‌اند.'
                    : 'همگام‌سازی این بار انجام نشد؛ کمی بعد خودکار '
                          'دوباره تلاش می‌شود.',
              );
            case SyncPhase.revoked:
              lines.add(
                'این دستگاه از حساب حذف شده است و دیگر همگام '
                'نمی‌شود؛ دوباره با رمز حسابتان وارد شوید.',
              );
            case SyncPhase.accountSwitchBlocked:
              lines.add(
                'روی این دستگاه داده‌های حساب قبلی هست و حساب '
                'تازه‌ای وارد شده است. برای اینکه داده‌ها اشتباهی '
                'به حساب تازه نروند، همگام‌سازی متوقف است؛ پایین '
                'انتخاب کنید.',
              );
            case SyncPhase.idle:
            case SyncPhase.notSignedIn:
            case SyncPhase.locked:
              break;
          }
          if (status.unreadableCount > 0) {
            lines.add(
              '${toPersianDigits('${status.unreadableCount}')} رکورد '
              'خوانا نبود و رد شد؛ بقیه داده‌ها سالم‌اند.',
            );
          }
          if (status.pendingCount > 0) {
            lines.add(
              '${toPersianDigits('${status.pendingCount}')} تغییر '
              'در صف فرستادن است.',
            );
          } else if (status.phase == SyncPhase.idle &&
              status.lastSyncAt != null) {
            lines.add('همه تغییرات فرستاده شده‌اند.');
          }
          final last = status.lastSyncAt;
          if (last != null) {
            final tehran = last.toUtc().add(
              const Duration(hours: 3, minutes: 30),
            );
            final jalali = jalaliFromGregorian(tehran);
            final hh = tehran.hour.toString().padLeft(2, '0');
            final mm = tehran.minute.toString().padLeft(2, '0');
            lines.add(
              'آخرین همگام‌سازی موفق: '
              '${toPersianDigits('${jalali.year}/${jalali.month}/${jalali.day}')}'
              ' ساعت ${toPersianDigits('$hh:$mm')}',
            );
          }
          if (lines.isEmpty) {
            lines.add('هنوز همگام‌سازی‌ای انجام نشده است.');
          }
          return Text(
            lines.join('\n'),
            style: const TextStyle(color: LocketColors.textSecondary),
          );
        },
      ),
      const SizedBox(height: LocketSpace.x3),
      ValueListenableBuilder<SyncStatus>(
        valueListenable: syncStatus,
        builder: (context, status, _) {
          if (status.phase != SyncPhase.accountSwitchBlocked) {
            return OutlinedButton.icon(
              onPressed: _busy ? null : _syncNow,
              icon: const Icon(Icons.sync_outlined),
              label: const Text('همگام‌سازی همین حالا'),
            );
          }
          return _accountSwitchButtons();
        },
      ),
    ];
  }

  Widget _accountSwitchButtons() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton(
          onPressed: _busy ? null : () => _confirmAccountSwitch(merge: true),
          child: const Text('داده‌های این دستگاه به حساب تازه برود'),
        ),
        const SizedBox(height: LocketSpace.x2),
        OutlinedButton(
          onPressed: _busy ? null : () => _confirmAccountSwitch(merge: false),
          style: OutlinedButton.styleFrom(foregroundColor: LocketColors.danger),
          child: const Text('داده‌های این دستگاه پاک شود'),
        ),
      ],
    );
  }

  /// Merge uploads the previous account's data into the new
  /// account and wipe deletes it from this device; both are
  /// irreversible, so neither runs on a single tap (phase-8
  /// audit).
  Future<void> _confirmAccountSwitch({required bool merge}) async {
    final email = _session?.email ?? '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          merge ? 'داده‌ها به حساب تازه برود؟' : 'داده‌های این دستگاه پاک شود؟',
        ),
        content: Text(
          merge
              ? 'همه داده‌های روی این دستگاه (حساب‌ها، دفترچه و '
                    'گاوصندوق) به حساب $email فرستاده می‌شوند و '
                    'دیگر از آن حساب جدا نمی‌شوند.'
              : 'همه داده‌های روی این دستگاه (حساب‌ها، دفترچه و '
                    'گاوصندوق) برای همیشه پاک می‌شوند و فقط داده‌های '
                    'حساب $email می‌آیند. این کار برگشت ندارد.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(merge ? 'بله، برود' : 'بله، پاک شود'),
          ),
        ],
      ),
    );
    if (confirmed == true) await _resolveAccountSwitch(merge: merge);
  }

  Future<void> _resolveAccountSwitch({required bool merge}) async {
    final database = widget.database;
    if (database == null) {
      _setMessage('انجام نشد؛ دوباره تلاش کنید.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final engine = SyncEngine(db: database, auth: _service, keys: _keys);
      await engine.resolveAccountSwitch(merge: merge);
      if (syncStatus.value.phase == SyncPhase.accountSwitchBlocked) {
        _setMessage('انجام نشد؛ دوباره تلاش کنید.', error: true);
        return;
      }
      _setMessage(
        merge
            ? 'داده‌های این دستگاه با حساب تازه همگام می‌شوند.'
            : 'داده‌های قبلی این دستگاه پاک شد و حساب تازه همگام می‌شود.',
      );
    } catch (_) {
      _setMessage('انجام نشد؛ دوباره تلاش کنید.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _signedInCard() {
    final session = _session!;
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              LocketIconChip(icon: Icons.cloud_done_outlined),
              SizedBox(width: LocketSpace.x3),
              Expanded(
                child: Text(
                  'وارد حساب هستید',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: LocketSpace.x3),
          Directionality(
            textDirection: TextDirection.ltr,
            child: SelectableText(
              session.email,
              style: const TextStyle(color: LocketColors.textSecondary),
            ),
          ),
          const SizedBox(height: LocketSpace.x4),
          ..._encryptionSection(),
          if (_role == 'admin') ...[
            const SizedBox(height: LocketSpace.x4),
            ..._adminInviteSection(),
          ],
          const SizedBox(height: LocketSpace.x4),
          OutlinedButton.icon(
            onPressed: _busy ? null : _signOut,
            icon: const Icon(Icons.logout_outlined),
            label: const Text('خروج از حساب'),
          ),
        ],
      ),
    );
  }

  /// Main-admin invite creation (R-073). Only the first
  /// account ever is admin; the server rejects invite creation
  /// from anyone else, this section is just the door.
  List<Widget> _adminInviteSection() {
    return [
      const Row(
        children: [
          LocketIconChip(icon: Icons.admin_panel_settings_outlined),
          SizedBox(width: LocketSpace.x3),
          Expanded(
            child: Text(
              'ادمین اصلی',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      const SizedBox(height: LocketSpace.x2),
      const Text(
        'شما ادمین اصلی لاکت هستید. برای اینکه کس دیگری بتواند '
        'حساب بسازد، ایمیلش را اینجا وارد کنید و کد دعوت را '
        'به او بدهید؛ کد ۳۰ روز اعتبار دارد و فقط یک بار کار می‌کند.',
        style: TextStyle(color: LocketColors.textSecondary),
      ),
      const SizedBox(height: LocketSpace.x3),
      Directionality(
        textDirection: TextDirection.ltr,
        child: TextField(
          controller: _inviteEmail,
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
            labelText: 'ایمیل دعوت‌شونده',
            border: OutlineInputBorder(),
          ),
        ),
      ),
      const SizedBox(height: LocketSpace.x3),
      FilledButton.icon(
        onPressed: _inviteBusy ? null : _createInvite,
        icon: const Icon(Icons.mail_outline),
        label: Text(_inviteBusy ? 'در حال ساختن…' : 'ساختن کد دعوت'),
      ),
      if (_createdInviteCode != null) ...[
        const SizedBox(height: LocketSpace.x3),
        const Text(
          'کد دعوت (فقط همین یک بار نشان داده می‌شود):',
          style: TextStyle(color: LocketColors.textSecondary),
        ),
        const SizedBox(height: LocketSpace.x2),
        Directionality(
          textDirection: TextDirection.ltr,
          child: SelectableText(
            _createdInviteCode!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
            ),
          ),
        ),
        const SizedBox(height: LocketSpace.x2),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              await vaultClipboard.copy(_createdInviteCode!);
              _setMessage('کد دعوت کپی شد.');
            } catch (_) {
              _setMessage('کپی انجام نشد؛ کد را با دست بنویسید.', error: true);
            }
          },
          icon: const Icon(Icons.copy_outlined),
          label: const Text('کپی کردن کد دعوت'),
        ),
      ],
    ];
  }

  Future<void> _createInvite() async {
    final session = _session;
    final email = _inviteEmail.text.trim();
    if (session == null) return;
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      _setMessage('ایمیل دعوت‌شونده را درست وارد کنید.', error: true);
      return;
    }
    setState(() {
      _inviteBusy = true;
      _createdInviteCode = null;
    });
    try {
      final code = await _service.createInvite(session, email);
      if (!mounted) return;
      setState(() => _createdInviteCode = code);
      _setMessage('کد دعوت ساخته شد؛ آن را به صاحب ایمیل بدهید.');
    } on AuthException catch (e) {
      _setMessage(_failureText(e.failure), error: true);
    } finally {
      if (mounted) setState(() => _inviteBusy = false);
    }
  }

  List<Widget> _encryptionSection() {
    final blocked =
        syncStatus.value.phase == SyncPhase.accountSwitchBlocked &&
        _keyStatus != SyncKeyStatus.ready;
    return [
      if (blocked) ...[
        const Text(
          'روی این دستگاه داده‌های حساب قبلی هست و حساب تازه‌ای '
          'وارد شده است. همگام‌سازی تا انتخاب شما متوقف است:',
          style: TextStyle(color: LocketColors.danger),
        ),
        const SizedBox(height: LocketSpace.x3),
        _accountSwitchButtons(),
        const SizedBox(height: LocketSpace.x4),
      ],
      ..._encryptionSectionBody(),
    ];
  }

  List<Widget> _encryptionSectionBody() {
    switch (_keyStatus) {
      case null:
        return [
          Center(
            child: Semantics(
              label: 'در حال بارگذاری',
              child: CircularProgressIndicator(),
            ),
          ),
        ];
      case SyncKeyStatus.ready:
        return [
          const Text(
            'رمزنگاری همگام‌سازی آماده است؛ داده‌ها پیش از فرستادن روی '
            'همین دستگاه رمزنگاری می‌شوند و سرور فقط متن رمزنگاری‌شده '
            'را نگه می‌دارد.',
            style: TextStyle(color: LocketColors.textSecondary),
          ),
          const SizedBox(height: LocketSpace.x4),
          ..._syncSection(),
          const SizedBox(height: LocketSpace.x4),
          const Text(
            'تغییر رمز عبور حساب',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: LocketSpace.x2),
          _passwordField(_currentPassword, 'رمز عبور فعلی'),
          const SizedBox(height: LocketSpace.x2),
          _passwordField(_newPassword, 'رمز عبور تازه'),
          const SizedBox(height: LocketSpace.x2),
          _passwordField(_newPasswordConfirm, 'تکرار رمز عبور تازه'),
          const SizedBox(height: LocketSpace.x2),
          OutlinedButton(
            onPressed: _busy ? null : _changePassword,
            child: const Text('تغییر رمز عبور'),
          ),
        ];
      case SyncKeyStatus.needsSetup:
        return [
          const Text(
            'برای همگام‌سازی، داده‌ها روی همین دستگاه رمزنگاری می‌شوند '
            'تا سرور نتواند آن‌ها را بخواند. در پایان یک کلید بازیابی '
            'می‌گیرید که فقط یک بار نشان داده می‌شود. رمز عبور حسابتان '
            'را برای ساختن قفل رمزنگاری وارد کنید.',
            style: TextStyle(color: LocketColors.textSecondary),
          ),
          const SizedBox(height: LocketSpace.x3),
          _passwordField(_keyPassword, 'رمز عبور حساب'),
          const SizedBox(height: LocketSpace.x3),
          FilledButton(
            onPressed: _busy ? null : _setupOrUnlock,
            child: const Text('راه‌اندازی رمزنگاری همگام‌سازی'),
          ),
        ];
      case SyncKeyStatus.locked:
        return [
          const Text(
            'داده‌های همگام‌شده روی این دستگاه هنوز قفل‌اند. با رمز '
            'عبور حساب بازشان کنید؛ اگر رمز را با ایمیل عوض کرده‌اید، '
            'کلید بازیابی و رمز فعلی را وارد کنید.',
            style: TextStyle(color: LocketColors.textSecondary),
          ),
          const SizedBox(height: LocketSpace.x3),
          const Text(
            'با رمز عبور حساب',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: LocketSpace.x2),
          _passwordField(_keyPassword, 'رمز عبور حساب'),
          const SizedBox(height: LocketSpace.x3),
          FilledButton(
            onPressed: _busy ? null : _setupOrUnlock,
            child: const Text('باز کردن با رمز عبور حساب'),
          ),
          const SizedBox(height: LocketSpace.x4),
          const Text(
            'با کلید بازیابی',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: LocketSpace.x2),
          const Text(
            'اگر رمز را با ایمیل عوض کرده‌اید، رمز فعلی بالا و '
            'کلید بازیابی را اینجا وارد کنید.',
            style: TextStyle(color: LocketColors.textSecondary),
          ),
          const SizedBox(height: LocketSpace.x2),
          Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              controller: _recoveryText,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'کلید بازیابی',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: LocketSpace.x2),
          OutlinedButton(
            onPressed: _busy ? null : _unlockWithRecovery,
            child: const Text('باز کردن با کلید بازیابی'),
          ),
        ];
      case SyncKeyStatus.unknownOffline:
        return [
          const Text(
            'وضعیت رمزنگاری همگام‌سازی معلوم نشد؛ اینترنت را بررسی '
            'کنید و دوباره تلاش کنید. داده‌های روی دستگاه سر '
            'جایشان هستند.',
            style: TextStyle(color: LocketColors.textSecondary),
          ),
          const SizedBox(height: LocketSpace.x3),
          OutlinedButton.icon(
            onPressed: _busy || _session == null
                ? null
                : () => _loadKeyStatus(_session!),
            icon: const Icon(Icons.refresh_outlined),
            label: const Text('تلاش دوباره'),
          ),
        ];
    }
  }

  Widget _passwordField(TextEditingController controller, String label) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: TextField(
        controller: controller,
        obscureText: true,
        autocorrect: false,
        enableSuggestions: false,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _formCard() {
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<_Mode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: _Mode.signIn, label: Text('ورود')),
              ButtonSegment(value: _Mode.register, label: Text('ثبت‌نام')),
              ButtonSegment(value: _Mode.reset, label: Text('بازیابی رمز')),
            ],
            selected: {_mode},
            onSelectionChanged: _busy
                ? null
                : (selection) => setState(() {
                    _mode = selection.first;
                    _message = null;
                    _clearSecrets();
                  }),
          ),
          const SizedBox(height: LocketSpace.x3),
          Text(switch (_mode) {
            _Mode.signIn => 'با ایمیل و رمز حسابتان وارد شوید.',
            _Mode.register =>
              'اولین حساب، ادمین اصلی لاکت می‌شود و کد دعوت '
                  'نمی‌خواهد. حساب‌های بعدی فقط با کد دعوتی که '
                  'ادمین می‌سازد ساخته می‌شوند.',
            _Mode.reset => 'پیوند بازیابی رمز به ایمیل‌تان فرستاده می‌شود.',
          }, style: const TextStyle(color: LocketColors.textSecondary)),
          const SizedBox(height: LocketSpace.x4),
          Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              controller: _email,
              autofocus: MediaQuery.sizeOf(context).width >= 600,
              textInputAction: TextInputAction.next,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'ایمیل',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          if (_mode != _Mode.reset) ...[
            const SizedBox(height: LocketSpace.x3),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                controller: _password,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) {
                  if (!_busy && _service.isConfigured) _submit();
                },
                obscureText: !_showPassword,
                autofillHints: [
                  _mode == _Mode.register
                      ? AutofillHints.newPassword
                      : AutofillHints.password,
                ],
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'رمز عبور',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: _showPassword
                        ? 'پنهان کردن رمز عبور'
                        : 'نمایش رمز عبور',
                    icon: Icon(
                      _showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _showPassword = !_showPassword),
                  ),
                ),
              ),
            ),
          ],
          if (_mode == _Mode.register) ...[
            const SizedBox(height: LocketSpace.x3),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                controller: _inviteCode,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) {
                  if (!_busy && _service.isConfigured) _submit();
                },
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'کد دعوت (اگر دارید)',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
          if (_mode == _Mode.register) ...[
            const SizedBox(height: LocketSpace.x2),
            const Text(
              'رمز عبور دست‌کم ۱۰ نویسه با ترکیب حرف و عدد باشد.',
              style: TextStyle(color: LocketColors.textSecondary),
            ),
          ],
          if (!_service.isConfigured) ...[
            const SizedBox(height: LocketSpace.x3),
            const Text(
              'همگام‌سازی در این نسخه تنظیم نشده است.',
              style: TextStyle(color: LocketColors.danger),
            ),
          ],
          const SizedBox(height: LocketSpace.x4),
          FilledButton(
            onPressed: _busy || !_service.isConfigured ? null : _submit,
            child: Text(
              _busy
                  ? 'در حال انجام…'
                  : switch (_mode) {
                      _Mode.signIn => 'ورود',
                      _Mode.register => 'ساختن حساب',
                      _Mode.reset => 'فرستادن پیوند بازیابی',
                    },
            ),
          ),
          if (_mode == _Mode.signIn && _needsConfirmation) ...[
            const SizedBox(height: LocketSpace.x3),
            OutlinedButton(
              onPressed: _busy ? null : _resendConfirmation,
              child: const Text('فرستادن دوباره ایمیل تأیید'),
            ),
          ],
        ],
      ),
    );
  }
}
