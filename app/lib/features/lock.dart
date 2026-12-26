import 'dart:async';
import 'dart:math' show sin;

import 'package:flutter/services.dart'
    show
        HapticFeedback,
        HardwareKeyboard,
        KeyDownEvent,
        KeyRepeatEvent,
        LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../core/app_lock.dart';
import '../core/biometric.dart';
import '../core/db/database.dart';
import '../core/money.dart';
import '../core/settings.dart';
import '../core/settings_store.dart';
import '../core/secure_window.dart';
import '../core/theme.dart';
import '../ui/components.dart' show LocketFocusRing;
import '../ui/motion.dart';
import 'accounting/reconciliation.dart';
import 'accounting/sms_import.dart';
import 'account/auth_service.dart';
import 'account/sync_key_service.dart';
import 'accounting/sms_inbox.dart';
import 'onboarding/onboarding_page.dart';
import 'onboarding/permissions.dart';
import 'shell.dart';

/// Real PIN setup and unlock (R-019, step 4.2). First run chooses a
/// 4- or 6-digit PIN and confirms it; the random device key is
/// wrapped by that PIN and kept in platform secure storage
/// (see core/app_lock.dart). Later runs unlock by unwrapping the
/// device key and opening the encrypted database with it. Wrong PINs
/// shake the dots and lock the pad with a persisted backoff.
/// Fingerprint (step 4.3) appears in the empty keypad slot beside 0
/// only when enabled and enrolled; tapping it (or first showing the
/// page) reads the biometric-bound slot, which shows the system
/// prompt. PIN always remains available.
/// Maps a physical-keyboard key label to a PIN digit. Persian and
/// Arabic-Indic digits count too: on a Persian Windows keyboard the
/// digit row reports «۱»..«۹», and only Latin labels were accepted,
/// so keyboard entry silently did nothing (audit).
String? pinDigitForKeyLabel(String label) {
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  if (label.length != 1) return null;
  if ('0123456789'.contains(label)) return label;
  final p = persian.indexOf(label);
  if (p >= 0) return '$p';
  final a = arabic.indexOf(label);
  if (a >= 0) return '$a';
  return null;
}

final _numpadDigits = {
  LogicalKeyboardKey.numpad0: '0',
  LogicalKeyboardKey.numpad1: '1',
  LogicalKeyboardKey.numpad2: '2',
  LogicalKeyboardKey.numpad3: '3',
  LogicalKeyboardKey.numpad4: '4',
  LogicalKeyboardKey.numpad5: '5',
  LogicalKeyboardKey.numpad6: '6',
  LogicalKeyboardKey.numpad7: '7',
  LogicalKeyboardKey.numpad8: '8',
  LogicalKeyboardKey.numpad9: '9',
};

/// Visible keyboard focus / hover on PIN keys (design system 7);
/// the default overlay was near-invisible (audit).
final _keyOverlay = WidgetStateProperty.resolveWith<Color?>(
  (states) => states.contains(WidgetState.focused)
      ? LocketColors.accent.withValues(alpha: 0.18)
      : states.contains(WidgetState.hovered)
      ? LocketColors.accent.withValues(alpha: 0.08)
      : null,
);

typedef DatabaseOpener = Future<LocketDatabase> Function(String passphrase);

enum _LockMode { loading, setup, confirm, unlock, failed }

class PinLockPage extends StatefulWidget {
  const PinLockPage({
    super.key,
    this.lockService,
    this.openDatabase,
    this.onboardingGate = true,
    this.permissions,
    this.authService,
  });

  /// Injectable for tests; production uses platform secure storage.
  final AppLockService? lockService;

  /// Injectable for tests; production opens the encrypted file DB.
  final DatabaseOpener? openDatabase;

  /// Mandatory onboarding gate after unlock (R-072).
  final bool onboardingGate;

  /// Injectable for onboarding tests.
  final PermissionsPlatform? permissions;
  final AuthService? authService;

  @override
  State<PinLockPage> createState() => _PinLockPageState();
}

class _PinLockPageState extends State<PinLockPage>
    with SingleTickerProviderStateMixin {
  late final AppLockService _lock =
      widget.lockService ?? AppLockService.platform();
  late final DatabaseOpener _openDatabase =
      widget.openDatabase ?? openLocketDatabase;

  _LockMode _mode = _LockMode.loading;
  int _pinLength = 4;
  String _pin = '';
  String _firstPin = '';
  String? _error;
  bool _pinError = false;
  bool _busy = false;
  bool _biometricReady = false;
  bool _biometricTried = false;
  DateTime? _lockedUntil;
  Timer? _countdown;
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
  );

  bool get _lockedOut =>
      _lockedUntil != null && _lockedUntil!.isAfter(DateTime.now());
  bool get _padEnabled => !_busy && !_lockedOut && _mode != _LockMode.loading;

  @override
  void initState() {
    super.initState();
    // No screenshots / recents preview of the PIN page
    // (design system 12, audit).
    SecureWindow.acquire();
    _load();
  }

  @override
  void dispose() {
    _countdown?.cancel();
    _shake.dispose();
    SecureWindow.release();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final state = await _lock.state();
      if (!mounted) return;
      setState(() {
        switch (state) {
          case AppLockNotSetup():
            _mode = _LockMode.setup;
          case AppLockLocked(:final pinLength, :final lockedUntil):
            _mode = _LockMode.unlock;
            _pinLength = pinLength;
            _lockedUntil = lockedUntil;
        }
      });
      _armCountdown();
      await _checkBiometric();
    } catch (_) {
      // Fail closed: without secure storage there is no safe way in,
      // and no plaintext fallback is offered.
      if (mounted) setState(() => _mode = _LockMode.failed);
    }
  }

  Future<void> _checkBiometric() async {
    if (_mode != _LockMode.unlock) return;
    try {
      final enabled = await _lock.biometricEnabled();
      final availability = await _lock.biometricAvailability();
      if (!mounted) return;
      setState(
        () => _biometricReady =
            enabled && availability == BiometricAvailability.available,
      );
      // iOS-like: offer the finger immediately, once. Cancelling
      // leaves the PIN pad; the button retries.
      if (_biometricReady && !_biometricTried) {
        _biometricTried = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _biometricUnlock();
        });
      }
    } catch (_) {
      if (mounted) setState(() => _biometricReady = false);
    }
  }

  Future<void> _biometricUnlock() async {
    if (_busy || _mode != _LockMode.unlock) return;
    await _finish(() => _lock.unlockWithBiometric());
  }

  void _armCountdown() {
    _countdown?.cancel();
    if (!_lockedOut) return;
    _countdown = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      setState(() {});
      if (!_lockedOut) _countdown?.cancel();
    });
  }

  void _press(String digit) {
    if (!_padEnabled || _pin.length >= _pinLength) return;
    setState(() {
      _pin += digit;
      _error = null;
      _pinError = false;
    });
    if (_pin.length == _pinLength) _submit();
  }

  void _backspace() {
    if (!_padEnabled || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _submit() async {
    final entered = _pin;
    switch (_mode) {
      case _LockMode.setup:
        setState(() {
          _firstPin = entered;
          _pin = '';
          _mode = _LockMode.confirm;
        });
      case _LockMode.confirm:
        if (entered != _firstPin) {
          _reject('دو رمز یکسان نیستند، از اول تلاش کنید');
          setState(() {
            _firstPin = '';
            _mode = _LockMode.setup;
          });
          return;
        }
        await _finish(() => _lock.setupPin(entered));
      case _LockMode.unlock:
        await _finish(() => _lock.unlock(entered));
      case _LockMode.loading:
      case _LockMode.failed:
        break;
    }
  }

  /// Runs setup/unlock, opens the encrypted database with the device
  /// key (proving the key works), then enters the shell.
  Future<void> _finish(Future<String> Function() action) async {
    setState(() => _busy = true);
    try {
      final passphrase = await action();
      final database = await _openDatabase(passphrase);
      await database.schemaVersionQuery();
      // Persisted settings load before the shell shows (step 4.5).
      await SettingsPersistence.attach(database);
      // Step 5.2: drain the encrypted background SMS inbox now that
      // the database is open; items queue for sender review (5.3).
      // Best effort: SMS plumbing must never block unlocking.
      // Not awaited: unlocking must never wait on SMS plumbing.
      unawaited(() async {
        try {
          final platform = SmsPlatform();
          await syncReceiverPrefs(database, platform: platform);
          final drained = await platform.drainInbox();
          if (drained.isNotEmpty) {
            await SmsInboxProcessor(database).process(drained);
          }
          // Catch-up scan (R-043): anything the background
          // receiver missed while the app was killed is picked up
          // from the inbox; fingerprint dedupe keeps it once-only.
          if (smsTrackingSetting.value && await platform.hasPermission()) {
            await catchUpSms(database, PlatformSmsInboxProvider(platform));
            // R-084 one-time repair on update: re-scan the window
            // with the smarter parser so previously unknown-bank
            // (Blu) messages merge/relabel with no duplicates,
            // then recompute every balance from the latest
            // bank-reported figure. Fingerprint dedupe makes the
            // scan itself a no-op for already-known messages.
            const repairKey = 'repair_v113_unknown_bank';
            final repaired = await (database.select(
              database.appMeta,
            )..where((t) => t.key.equals(repairKey))).getSingleOrNull();
            if (repaired == null) {
              await SmsImportService(
                database,
                PlatformSmsInboxProvider(platform),
              ).run();
              await ReconciliationService(database)
                  .reconcileAll(fullHistory: true);
              final now = DateTime.now().toUtc();
              await database
                  .into(database.appMeta)
                  .insertOnConflictUpdate(
                    AppMetaCompanion.insert(
                      key: repairKey,
                      value: 'done',
                      updatedAt: now,
                    ),
                  );
            }
            await syncReceiverPrefs(database, platform: platform);
          }
        } catch (_) {
          // Retried on the next unlock; inbox files stay encrypted.
        }
      }());
      if (!mounted) return;
      // Onboarding gate (R-072): permissions, account and SMS
      // discovery come before the tabs. Existing installs with
      // a PIN but no account go through it too; local data is
      // never wiped. Once finished (flag in the encrypted DB)
      // and signed in with encryption ready, unlock goes
      // straight to the shell.
      final startStep = await _onboardingStartStep(database);
      if (!mounted) return;
      void enterShell() {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(
            builder: (_) => LocketShell(database: database, lockService: _lock),
          ),
          (route) => false,
        );
      }

      // Nothing may stay under the shell either (phase-7 audit):
      // a stale route below would resurface on system back.
      if (startStep == null) {
        enterShell();
      } else {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute<void>(
            builder: (_) => OnboardingPage(
              database: database,
              startStep: startStep,
              permissions: widget.permissions,
              authService: widget.authService,
              onDone: enterShell,
            ),
          ),
          (route) => false,
        );
      }
    } on BiometricCancelledException {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'اثر انگشت لغو شد، رمز را وارد کنید';
      });
    } on BiometricFailedException {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      setState(() {
        _busy = false;
        _error = 'اثر انگشت شناخته نشد، دوباره تلاش کنید';
      });
    } on BiometricUnavailableException {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _biometricReady = false;
        _error = 'اثر انگشت در دسترس نیست، رمز را وارد کنید';
      });
    } on WrongPinException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _lockedUntil = DateTime.now().add(e.lockout);
      });
      _reject('رمز نادرست است');
      _armCountdown();
    } on PinLockoutException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _lockedUntil = DateTime.now().add(e.remaining);
        _pin = '';
      });
      _armCountdown();
      await _checkBiometric();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _pin = '';
        _error = 'باز کردن قفل انجام نشد، دوباره تلاش کنید';
      });
      // If setup already wrote the PIN record but opening the
      // database failed, staying in setup mode would loop forever
      // (setup refuses to overwrite); reload so the page switches
      // to unlock (phase-4 audit).
      if (_mode == _LockMode.confirm) await _load();
    }
  }

  /// Null when onboarding is complete; otherwise the step to
  /// start from. Any doubt (offline key check, unreadable flag)
  /// keeps the owner in the gate flow only when there is no
  /// session at all; a signed-in owner with a cached key is
  /// never trapped by a network hiccup.
  Future<int?> _onboardingStartStep(LocketDatabase database) async {
    if (!widget.onboardingGate) return null;
    try {
      final auth = widget.authService ?? AuthService();
      final session = await auth.restoreSession();
      final done = await onboardingDone(database);
      if (session == null) {
        final status = await (widget.permissions ?? MethodChannelPermissions())
            .status();
        return status.requiredGranted && status.exactAlarm ? 1 : 0;
      }
      final keys = SyncKeyService(auth: auth, database: database);
      final cached = await keys.cachedKey(session.userId);
      if (cached != null && done) return null;
      if (cached != null && !done) {
        // Account + encryption ready but SMS discovery never
        // ran (upgraded install): permissions, then discovery.
        final status = await (widget.permissions ?? MethodChannelPermissions())
            .status();
        return status.supported && !status.sms ? 0 : 2;
      }
      // Signed in but encryption not ready on this device.
      return 1;
    } catch (_) {
      // Never trap the owner behind a broken check when a
      // session may exist; the account page remains reachable
      // from More and the gate retries next unlock if the
      // flag is still unset and no session is stored.
      return null;
    }
  }

  void _reject(String message) {
    HapticFeedback.heavyImpact();
    if (!MediaQuery.disableAnimationsOf(context)) {
      _shake.forward(from: 0);
    }
    setState(() {
      _pin = '';
      _error = message;
      _pinError = true;
    });
  }

  String get _title => switch (_mode) {
    _LockMode.setup => 'رمز ورود بسازید',
    _LockMode.confirm => 'رمز را دوباره وارد کنید',
    _LockMode.unlock => 'رمز ورود را وارد کنید',
    _LockMode.loading => 'لاکت',
    _LockMode.failed => 'ذخیره‌سازی امن در دسترس نیست',
  };

  String get _subtitle => switch (_mode) {
    _LockMode.setup => 'برای ورود به لاکت روی این دستگاه',
    _LockMode.confirm => 'برای اطمینان از درست بودن رمز',
    _LockMode.unlock => 'برای ورود به لاکت',
    _LockMode.loading => 'در حال آماده‌سازی',
    _LockMode.failed => 'برنامه را ببندید و دوباره باز کنید',
  };

  @override
  Widget build(BuildContext context) {
    // Physical keyboard entry (Windows; design system section 12):
    // digits and Backspace work without touching the pad. The pad
    // alone left keyboard users with no way in (audit).
    // System back never leaves the PIN page (phase-7 audit): if
    // anything ever sits below it in the stack, back must not
    // become a way around the lock.
    return PopScope(
      canPop: false,
      child: Focus(
        autofocus: true,
        onKeyEvent: (node, event) {
          // Phase-9 audit: Ctrl/Alt+digit is a shortcut, not PIN
          // entry; held Backspace repeats.
          final keys = HardwareKeyboard.instance;
          if (keys.isControlPressed ||
              keys.isAltPressed ||
              keys.isMetaPressed) {
            return KeyEventResult.ignored;
          }
          if (event is KeyRepeatEvent &&
              (event.logicalKey == LogicalKeyboardKey.backspace ||
                  event.logicalKey == LogicalKeyboardKey.delete)) {
            _backspace();
            return KeyEventResult.handled;
          }
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          final digit =
              _numpadDigits[event.logicalKey] ??
              pinDigitForKeyLabel(event.logicalKey.keyLabel);
          if (digit != null) {
            _press(digit);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.backspace ||
              event.logicalKey == LogicalKeyboardKey.delete) {
            _backspace();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Scaffold(
          body: SafeArea(
            // Centered when it fits, scrollable when it does not: in
            // landscape height the fixed column overflowed by 94dp
            // (audit).
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Compact on short screens (320x568 at 200% text):
                // the taller prototype header pushed the keypad
                // below the fold (R-064).
                final compact = constraints.maxHeight < 680;
                final iconSize = compact ? 44.0 : 78.0;
                final keyCell = compact ? 60.0 : 84.0;
                final keySize = compact ? 52.0 : 72.0;
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        // R-088 prototype emblem: gradient squircle
                        // inside two soft aura rings (static, so
                        // reduce-motion and battery stay respected).
                        SizedBox(
                          width: iconSize + (compact ? 0 : 52),
                          height: iconSize + (compact ? 0 : 52),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Container(
                                width: iconSize + (compact ? 0 : 52),
                                height: iconSize + (compact ? 0 : 52),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: LocketColors.accent.withValues(
                                      alpha: 0.08,
                                    ),
                                  ),
                                ),
                              ),
                              Container(
                                width: iconSize + (compact ? 0 : 26),
                                height: iconSize + (compact ? 0 : 26),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: LocketColors.accent.withValues(
                                      alpha: 0.16,
                                    ),
                                    width: 1.5,
                                  ),
                                ),
                              ),
                              Container(
                                width: iconSize,
                                height: iconSize,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(
                                    iconSize * 0.34,
                                  ),
                                  gradient: const LinearGradient(
                                    begin: Alignment.topRight,
                                    end: Alignment.bottomLeft,
                                    colors: [
                                      Color(0xFF3B6DF5),
                                      Color(0xFF1F47D1),
                                      Color(0xFF1534A4),
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: LocketColors.accent.withValues(
                                        alpha: 0.46,
                                      ),
                                      offset: const Offset(0, 18),
                                      blurRadius: 34,
                                      spreadRadius: -10,
                                    ),
                                  ],
                                ),
                                child: Icon(
                                  Icons.lock_outline,
                                  size: iconSize * 0.46,
                                  color: LocketColors.onColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(height: compact ? 12 : LocketSpace.x5),
                        Text(
                          _title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: LocketSpace.x2),
                        Text(
                          _subtitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: LocketColors.textSecondary,
                          ),
                        ),
                        if (_mode == _LockMode.setup) ...[
                          const SizedBox(height: LocketSpace.x4),
                          SegmentedButton<int>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(value: 4, label: Text('۴ رقم')),
                              ButtonSegment(value: 6, label: Text('۶ رقم')),
                            ],
                            selected: {_pinLength},
                            onSelectionChanged: _busy
                                ? null
                                : (s) => setState(() {
                                    _pinLength = s.first;
                                    _pin = '';
                                  }),
                          ),
                        ],
                        const SizedBox(height: LocketSpace.x5),
                        // Dots fill left to right and the keypad keeps phone order
                        // (1-2-3 top row, backspace bottom-right, fingerprint slot
                        // bottom-left) even in RTL: design system section 7 and the
                        // prototype. The audit found backspace bottom-left and
                        // dots filling right to left.
                        // PIN digits cap at 1.3x text scale (design system 12).
                        MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.3,
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Column(
                              children: [
                                // Screen readers hear how many digits are
                                // in, never which ones (design system 12).
                                AnimatedBuilder(
                                  animation: _shake,
                                  builder: (context, child) =>
                                      Transform.translate(
                                        // Reduce motion (10.2): no shake.
                                        offset:
                                            MediaQuery.disableAnimationsOf(
                                              context,
                                            )
                                            ? Offset.zero
                                            : Offset(
                                                sin(
                                                      _shake.value *
                                                          4 *
                                                          3.14159,
                                                    ) *
                                                    8 *
                                                    (1 - _shake.value),
                                                0,
                                              ),
                                        child: child,
                                      ),
                                  child: Semantics(
                                    liveRegion: true,
                                    label:
                                        '${toPersianDigits('${_pin.length}')} رقم '
                                        'از ${toPersianDigits('$_pinLength')} '
                                        'رقم وارد شده',
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        for (var i = 0; i < _pinLength; i++)
                                          AnimatedScale(
                                            scale: i < _pin.length ? 1.25 : 1,
                                            duration: motionDuration(
                                              context,
                                              const Duration(milliseconds: 260),
                                            ),
                                            curve: LocketMotion.pop,
                                            child: Container(
                                              width: 14,
                                              height: 14,
                                              margin:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                  ),
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: _pinError
                                                    ? LocketColors.danger
                                                    : i < _pin.length
                                                    ? LocketColors.accent
                                                    : LocketColors.sunken,
                                                border: Border.all(
                                                  color: LocketColors
                                                      .textSecondary,
                                                  width: 1.2,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                SizedBox(height: compact ? 12 : LocketSpace.x4),
                                // Status line: error, lockout countdown or
                                // verifying; fixed height so the pad never
                                // jumps when a message appears.
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minHeight: 24,
                                  ),
                                  child: Semantics(
                                    liveRegion: true,
                                    child: _statusLine(),
                                  ),
                                ),
                                SizedBox(height: compact ? 4 : LocketSpace.x2),
                                for (final row in [
                                  ['1', '2', '3'],
                                  ['4', '5', '6'],
                                  ['7', '8', '9'],
                                  ['', '0', 'back'],
                                ])
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      for (final key in row)
                                        SizedBox(
                                          width: keyCell,
                                          height: keyCell,
                                          child: key.isEmpty
                                              ? (_biometricReady &&
                                                        _mode ==
                                                            _LockMode.unlock
                                                    ? Center(
                                                        child: LocketFocusRing(
                                                          radius:
                                                              LocketRadius.full,
                                                          child: IconButton(
                                                            tooltip: 'ورود با اثر انگشت',
                                                            onPressed: _busy
                                                                ? null
                                                                : _biometricUnlock,
                                                            icon: const Icon(
                                                              Icons.fingerprint,
                                                              size: 34,
                                                            ),
                                                            style:
                                                                IconButton.styleFrom(
                                                                  fixedSize:
                                                                      Size(
                                                                        keySize,
                                                                        keySize,
                                                                      ),
                                                                  backgroundColor:
                                                                      LocketColors
                                                                          .accentSoft,
                                                                  foregroundColor:
                                                                      LocketColors
                                                                          .accent,
                                                                ).copyWith(
                                                                  overlayColor:
                                                                      _keyOverlay,
                                                                ),
                                                          ),
                                                        ),
                                                      )
                                                    : const SizedBox.shrink())
                                              : Center(
                                                  // Step 10.2b: keypad keys
                                                  // dip under the finger.
                                                  child: LocketPressScale(
                                                    scale: 0.92,
                                                    child: LocketFocusRing(
                                                      radius: LocketRadius.full,
                                                      child: key == 'back'
                                                          ? IconButton(
                                                              tooltip:
                                                                  'پاک کردن',
                                                              // Disabled (dimmed) until a
                                                              // digit exists (audit).
                                                              onPressed:
                                                                  _pin.isEmpty ||
                                                                      !_padEnabled
                                                                  ? null
                                                                  : _backspace,
                                                              icon: const Icon(
                                                                Icons
                                                                    .backspace_outlined,
                                                              ),
                                                              style: IconButton.styleFrom(
                                                                fixedSize: Size(
                                                                  keySize,
                                                                  keySize,
                                                                ),
                                                                backgroundColor:
                                                                    LocketColors
                                                                        .onColor
                                                                        .withValues(
                                                                          alpha:
                                                                              0.8,
                                                                        ),
                                                                foregroundColor:
                                                                    LocketColors
                                                                        .textPrimary,
                                                                disabledBackgroundColor:
                                                                    LocketColors
                                                                        .surface,
                                                                // textDisabled, not the
                                                                // separator colour: the
                                                                // disabled backspace was
                                                                // almost invisible (audit).
                                                                disabledForegroundColor:
                                                                    LocketColors
                                                                        .textDisabled,
                                                              ).copyWith(overlayColor: _keyOverlay),
                                                            )
                                                          : TextButton(
                                                              onPressed:
                                                                  _padEnabled
                                                                  ? () =>
                                                                        _press(
                                                                          key,
                                                                        )
                                                                  : null,
                                                              style: TextButton.styleFrom(
                                                                fixedSize: Size(
                                                                  keySize,
                                                                  keySize,
                                                                ),
                                                                backgroundColor:
                                                                    LocketColors
                                                                        .onColor
                                                                        .withValues(
                                                                          alpha:
                                                                              0.8,
                                                                        ),
                                                                foregroundColor:
                                                                    LocketColors
                                                                        .textPrimary,
                                                                shape:
                                                                    const CircleBorder(),
                                                              ).copyWith(overlayColor: _keyOverlay),
                                                              child: Text(
                                                                toPersianDigits(
                                                                  key,
                                                                ),
                                                                style:
                                                                    const TextStyle(
                                                                      fontSize:
                                                                          28,
                                                                    ),
                                                              ),
                                                            ),
                                                    ),
                                                  ),
                                                ),
                                        ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusLine() {
    if (_busy) {
      return const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          SizedBox(width: 8),
          Text('در حال بررسی'),
        ],
      );
    }
    if (_lockedOut) {
      final seconds = _lockedUntil!
          .difference(DateTime.now())
          .inSeconds
          .clamp(1, 3600);
      return Text(
        _error == null
            ? '${toPersianDigits('$seconds')} ثانیه صبر کنید'
            : '$_error، ${toPersianDigits('$seconds')} ثانیه صبر کنید',
        style: const TextStyle(color: LocketColors.danger),
      );
    }
    if (_error != null) {
      return Text(_error!, style: const TextStyle(color: LocketColors.danger));
    }
    return const SizedBox.shrink();
  }
}
