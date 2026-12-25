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
  });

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
  _Mode _mode = _Mode.signIn;
  AuthSession? _session;
  SyncKeyStatus? _keyStatus;
  String? _recoveryKeyOnce;
  bool _recoverySaved = false;
  bool _secureHeld = false;
  bool _loading = true;
  bool _busy = false;
  bool _showPassword = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _restore();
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

  Future<void> _loadKeyStatus(AuthSession session) async {
    SyncKeyStatus status;
    try {
      status = await _keys.status(session);
    } catch (_) {
      status = SyncKeyStatus.unknownOffline;
    }
    if (!mounted) return;
    setState(() => _keyStatus = status);
  }

  String _failureText(AuthFailure failure) => switch (failure) {
    AuthFailure.notConfigured => 'همگام‌سازی در این نسخه تنظیم نشده است؛ برنامه بدون حساب هم کامل کار می‌کند.',
    AuthFailure.inviteRequired =>
      'ثبت‌نام فقط با دعوت ممکن است؛ ایمیل یا کد دعوت درست نیست.',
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
    if (!email.contains('@') || email.length < 5) {
      _setMessage('ایمیل درست وارد کنید.', error: true);
      return;
    }
    if (_mode == _Mode.register && _password.text.length < 10) {
      _setMessage('رمز عبور دست‌کم ۱۰ نویسه باشد.', error: true);
      return;
    }
    if (_mode == _Mode.register && _inviteCode.text.trim().isEmpty) {
      _setMessage('کد دعوت را وارد کنید.', error: true);
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      switch (_mode) {
        case _Mode.register:
          await _service.register(
            email,
            _password.text,
            inviteToken: _inviteCode.text,
          );
          _password.clear();
          _inviteCode.clear();
          if (!mounted) return;
          setState(() {
            _mode = _Mode.signIn;
            _message =
                'حساب ساخته شد؛ پیوند تأیید به ایمیل‌تان فرستاده شد. '
                'بعد از تأیید، اینجا وارد شوید.';
            _messageIsError = false;
          });
        case _Mode.signIn:
          final session = await _service.signIn(email, _password.text);
          _password.clear();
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
      _setMessage(_failureText(e.failure), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    final session = _session;
    setState(() => _busy = true);
    if (session != null) await _keys.clearCachedKey(session.userId);
    await _keys.clearOtherCachedKeys();
    await _service.signOut();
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
    if (_currentPassword.text.isEmpty || _newPassword.text.length < 10) {
      _setMessage('رمز تازه دست‌کم ۱۰ نویسه باشد.', error: true);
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
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(title: const Text('حساب کاربری')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_recoveryKeyOnce != null)
              _recoveryKeyCard()
            else if (_session != null) ...[
              _signedInCard(),
              const SizedBox(height: LocketSpace.x4),
              DevicesSection(
                service: _service,
                database: widget.database,
                devices: _devices,
                onSignedOutEverywhere: () {
                  if (!mounted) return;
                  setState(() {
                    _session = null;
                    _keyStatus = null;
                    _message = 'از همه دستگاه‌ها خارج شدید.';
                    _messageIsError = false;
                  });
                },
              ),
            ] else
              _formCard(),
            if (_message != null) ...[
              const SizedBox(height: LocketSpace.x4),
              Text(
                _message!,
                style: TextStyle(
                  color: _messageIsError
                      ? LocketColors.danger
                      : LocketColors.textSecondary,
                ),
              ),
            ],
          ],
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
              await vaultClipboard.copy(keyText);
              _setMessage('کلید بازیابی کپی شد و کمی بعد خودکار پاک می‌شود.');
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
    if (database == null) return;
    final engine = SyncEngine(db: database, auth: _service, keys: _keys);
    await engine.syncNow(manual: true);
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
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _resolveAccountSwitch(merge: true),
                child: const Text('داده‌های این دستگاه به حساب تازه برود'),
              ),
              const SizedBox(height: LocketSpace.x2),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _resolveAccountSwitch(merge: false),
                child: const Text('داده‌های این دستگاه پاک شود'),
              ),
            ],
          );
        },
      ),
    ];
  }

  Future<void> _resolveAccountSwitch({required bool merge}) async {
    final database = widget.database;
    if (database == null) return;
    setState(() => _busy = true);
    try {
      final engine = SyncEngine(db: database, auth: _service, keys: _keys);
      await engine.resolveAccountSwitch(merge: merge);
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
        crossAxisAlignment: CrossAxisAlignment.start,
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
            child: Text(
              session.email,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: LocketColors.textSecondary),
            ),
          ),
          const SizedBox(height: LocketSpace.x4),
          ..._encryptionSection(),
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

  List<Widget> _encryptionSection() {
    switch (_keyStatus) {
      case null:
        return const [Center(child: CircularProgressIndicator())];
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
          _passwordField(_keyPassword, 'رمز عبور حساب'),
          const SizedBox(height: LocketSpace.x3),
          FilledButton(
            onPressed: _busy ? null : _setupOrUnlock,
            child: const Text('ادامه'),
          ),
          const SizedBox(height: LocketSpace.x4),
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
            'وضعیت رمزنگاری همگام‌سازی معلوم نیست؛ اینترنت که وصل شد '
            'دوباره این صفحه را باز کنید. داده‌های روی دستگاه سر '
            'جایشان هستند.',
            style: TextStyle(color: LocketColors.textSecondary),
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
                  }),
          ),
          const SizedBox(height: LocketSpace.x3),
          Text(switch (_mode) {
            _Mode.signIn => 'با ایمیل و رمز حسابتان وارد شوید.',
            _Mode.register =>
              'ثبت‌نام فقط با دعوت ممکن است؛ ایمیل دعوت‌شده و کد '
                  'دعوت را وارد کنید. بعد از ثبت‌نام پیوند تأیید '
                  'به ایمیل‌تان می‌آید.',
            _Mode.reset => 'پیوند بازیابی رمز به ایمیل‌تان فرستاده می‌شود.',
          }, style: const TextStyle(color: LocketColors.textSecondary)),
          const SizedBox(height: LocketSpace.x4),
          Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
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
                obscureText: !_showPassword,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'رمز عبور',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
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
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'کد دعوت',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ],
          const SizedBox(height: LocketSpace.x4),
          FilledButton(
            onPressed: _busy ? null : _submit,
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
          if (!_service.isConfigured) ...[
            const SizedBox(height: LocketSpace.x3),
            const Text(
              'همگام‌سازی در این نسخه تنظیم نشده است؛ '
              'برنامه بدون حساب هم کامل کار می‌کند.',
              style: TextStyle(color: LocketColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}
