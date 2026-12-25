import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart'
    show
        HardwareKeyboard,
        KeyDownEvent,
        KeyEvent,
        PhysicalKeyboardKey,
        SystemNavigator;
import 'package:material_ui/material_ui.dart';

import '../core/app_lock.dart';
import '../core/db/database.dart';
import '../core/settings.dart';
import '../core/settings_store.dart';
import '../core/sample_state.dart';
import '../core/secure_window.dart';
import '../ui/components.dart';
import '../ui/motion.dart';
import 'account/auth_service.dart';
import 'account/sync_engine.dart';
import 'account/sync_key_service.dart';
import 'accounting/accounts_page.dart';
import 'accounting/sender_approval.dart';
import 'home.dart';
import 'lock.dart';
import 'more.dart';
import 'notebook/notebook_page.dart';
import 'onboarding/permissions.dart';
import 'notebook/notes.dart';
import 'sample_pages.dart' show SearchPage;
import 'notebook/obligations.dart';
import 'notebook/reminders.dart';
import 'notebook/transaction_linking.dart';
import 'vault/password_tools.dart';
import 'vault/vault_page.dart';

class LocketShell extends StatefulWidget {
  const LocketShell({super.key, this.database, this.lockService});

  /// Encrypted database opened by the PIN unlock (step 4.2); module
  /// screens read it from their phases onward. Null in sample tests.
  final LocketDatabase? database;
  final AppLockService? lockService;

  @override
  State<LocketShell> createState() => _LocketShellState();
}

class _LocketShellState extends State<LocketShell> with WidgetsBindingObserver {
  int _tab = 0;
  final Set<int> _visitedTabs = {0};
  DateTime? _lastExitBack;
  bool _vaultSecure = false;
  Stopwatch? _backgroundClock;
  Timer? _autoLockTimer;
  bool _locking = false;
  AutoLockOption _autoLock = AutoLockOption.fiveMinutes;
  SyncEngine? _syncEngine;
  Timer? _badgeTimer;
  int _appliedRevision = 0;
  bool _syncApplyDeferred = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Phase-9 audit: shortcuts must work on pushed routes too
    // (settings, editors, sheets are Navigator siblings of the
    // shell, so CallbackShortcuts never saw their keys) and on
    // the Persian keyboard layout (physical keys, not logical).
    HardwareKeyboard.instance.addHandler(_onKey);
    // Auto-lock choice persists in secure storage (step 4.3) and
    // mirrors the Settings choice page value.
    widget.lockService?.autoLockOption().then((option) {
      _autoLock = option;
      autoLockSetting.value = option.label;
      // Phase-9 audit: if the window already lost focus before
      // the saved option loaded, the 5-minute default timer must
      // not outlive an 'immediate' choice.
      final clock = _backgroundClock;
      if (clock != null && mounted) {
        if (clock.elapsed >= option.duration) {
          _lockNow();
        } else {
          _autoLockTimer?.cancel();
          _autoLockTimer = Timer(option.duration - clock.elapsed, _lockNow);
        }
      }
    });
    autoLockSetting.addListener(_autoLockChanged);
    if (smsTrackingSetting.value) {
      unawaited(MethodChannelPermissions().setPersistentNotification(true));
    }
    final database = widget.database;
    if (database != null) {
      _refreshBadges(database);
      // Step 9.3: Windows has no background reminder
      // notification, so while the app stays open the badges
      // (due reminders above all) refresh every minute instead
      // of only on entry. Cheap local queries; stops on lock
      // because the shell is replaced and disposed.
      _badgeTimer = Timer.periodic(
        const Duration(minutes: 1),
        (_) => _refreshBadges(database),
      );
      // Step 8.4: encrypted sync (offline queue, pull/push,
      // realtime). Only when this build carries the Supabase
      // config; otherwise the app stays fully offline (R-006)
      // and the account page says so honestly.
      final auth = AuthService();
      if (auth.isConfigured) {
        _syncEngine = SyncEngine(
          db: database,
          auth: auth,
          keys: SyncKeyService(auth: auth, database: database),
          onApplied: () async {
            _refreshBadges(database);
            await SettingsPersistence.reload();
          },
        )..start();
      }
    }
    // Remote applies rebuild tab pages (they load in initState).
    syncAppliedRevision.addListener(_syncApplied);
  }

  void _syncApplied() {
    if (!mounted) return;
    // Phase-9 audit: remounting tabs mid-typing (remote edit
    // landing while searching/writing on Windows) destroyed the
    // query, scroll and focus. Defer the remount until the owner
    // is back on a tab with no text field focused.
    if (_editableFocused() || Navigator.of(context).canPop()) {
      _syncApplyDeferred = true;
      return;
    }
    setState(() => _appliedRevision = syncAppliedRevision.value);
  }

  bool _editableFocused() {
    final focus = FocusManager.instance.primaryFocus;
    return focus?.context?.widget is EditableText;
  }

  void _flushDeferredSync() {
    if (!_syncApplyDeferred || _editableFocused()) return;
    _syncApplyDeferred = false;
    if (mounted) {
      setState(() => _appliedRevision = syncAppliedRevision.value);
    }
  }

  /// Real badges: pending SMS senders (5.3), reminder schedule
  /// mirror + due badge (6.2, covers reboot/restore), overdue
  /// obligations (6.3), link suggestions awaiting confirmation
  /// (6.4, never auto-linked R-035).
  void _refreshBadges(LocketDatabase database) {
    // Phase-9 audit: a refresh racing lock/DB-close must not
    // become an unhandled async error.
    unawaited(() async {
      try {
        await SenderApprovalService(database).refreshBadge();
        await RemindersService(database).resync();
        await ObligationsService(database).refreshBadge();
        await TransactionLinkingService(database).refreshBadge();
      } catch (_) {
        // Database closing during lock; next unlock refreshes.
      }
    }());
  }

  void _autoLockChanged() {
    _autoLock = AutoLockOption.fromLabel(autoLockSetting.value);
    widget.lockService?.setAutoLockOption(_autoLock);
  }

  /// Auto-lock (step 4.3, hardened 8.6): immediate locks as soon
  /// as the app leaves the foreground; timed options schedule a
  /// real timer, so the database closes and sync stops at the
  /// deadline even if the app stays backgrounded -- not only on
  /// resume. Elapsed time is monotonic (Stopwatch), so changing
  /// the wall clock cannot defeat it. On Windows, losing focus
  /// (inactive) also starts the clock; on Android inactive is
  /// transient (dialogs, biometric prompt) and does not.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        // R-078: no polling/realtime while backgrounded; SMS and
        // alarms are event-driven natively, sync resumes (and
        // catches up) on return.
        _badgeTimer?.cancel();
        _badgeTimer = null;
        _syncEngine?.pause();
        _backgrounded();
      case AppLifecycleState.inactive:
        if (defaultTargetPlatform == TargetPlatform.windows) {
          _backgrounded();
        }
      case AppLifecycleState.resumed:
        _autoLockTimer?.cancel();
        _autoLockTimer = null;
        final clock = _backgroundClock;
        _backgroundClock = null;
        if (clock != null && clock.elapsed >= _autoLock.duration) {
          _lockNow();
        } else {
          // Back in front (step 9.3): due items may have landed
          // while minimized, especially on Windows where there
          // is no background notification.
          final database = widget.database;
          if (database != null) {
            _refreshBadges(database);
            _badgeTimer ??= Timer.periodic(
              const Duration(minutes: 1),
              (_) => _refreshBadges(database),
            );
          }
          _syncEngine?.resume();
        }
      case AppLifecycleState.detached:
        // Window closing (step 9.3): best-effort stop sync and
        // clear any copied secret; data at rest is already
        // encrypted, and the next start begins at the PIN page.
        SyncEngine.stopAll();
        unawaited(vaultClipboard.clearNow());
    }
  }

  void _backgrounded() {
    // Phase-9 audit: the native backup file picker deactivates
    // the Windows window; that must not auto-lock mid-export.
    if (autoLockSuppressed.value) return;
    if (_backgroundClock != null) return;
    _backgroundClock = Stopwatch()..start();
    if (_autoLock.duration == Duration.zero) {
      _lockNow();
      return;
    }
    _autoLockTimer?.cancel();
    _autoLockTimer = Timer(_autoLock.duration, _lockNow);
  }

  Future<void> _lockNow() async {
    if (_locking || !mounted) return;
    _locking = true;
    _autoLockTimer?.cancel();
    // Stop every engine, including manual account-page runs (8.6),
    // and clear any copied secret still on the clipboard.
    SyncEngine.stopAll();
    unawaited(vaultClipboard.clearNow());
    // Navigate first (8.6): the unlocked UI must not stay visible
    // and interactive while settings flush and the DB closes.
    // Remove every route below the PIN page (phase-7 audit):
    // pushReplacement only replaced the top route, so with a
    // pushed page open (e.g. a revealed vault secret) the shell
    // stayed under the PIN page and system back returned to it
    // with its in-memory data, no PIN asked.
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute<void>(
        builder: (_) => PinLockPage(lockService: widget.lockService),
      ),
      (route) => false,
    );
    await SettingsPersistence.flush();
    SettingsPersistence.detach();
    await widget.database?.close();
  }

  void _selectTab(int i) {
    // Vault tab blocks screenshots / recents preview
    // (design system 12, audit).
    final secure = i == 3;
    if (secure && !_vaultSecure) SecureWindow.acquire();
    if (!secure && _vaultSecure) SecureWindow.release();
    _vaultSecure = secure;
    // Phase-9 audit: never leave keyboard focus in a hidden
    // tab. Step 10.2: but keep focus when the nav item itself
    // was activated by keyboard/screen reader, or the next Tab
    // restarts from the top of the page.
    final focusContext = FocusManager.instance.primaryFocus?.context;
    var focusInNav = false;
    focusContext?.visitAncestorElements((element) {
      if (element.widget is LocketTabBar || element.widget is LocketSideNav) {
        focusInNav = true;
        return false;
      }
      return true;
    });
    if (!focusInNav) FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _tab = i;
      _visitedTabs.add(i);
    });
    _flushDeferredSync();
  }

  @override
  void dispose() {
    _autoLockTimer?.cancel();
    _badgeTimer?.cancel();
    _syncEngine?.stop();
    syncAppliedRevision.removeListener(_syncApplied);
    autoLockSetting.removeListener(_autoLockChanged);
    HardwareKeyboard.instance.removeHandler(_onKey);
    WidgetsBinding.instance.removeObserver(this);
    if (_vaultSecure) SecureWindow.release();
    super.dispose();
  }

  List<Widget> get _pages => [
    HomePage(onGoToTab: _selectTab, database: widget.database),
    AccountsPage(database: widget.database),
    NotebookPage(database: widget.database, active: _tab == 2),
    VaultPage(database: widget.database),
    MorePage(
      lockService: widget.lockService,
      onLock: _lockNow,
      database: widget.database,
    ),
  ];

  static const _items = [
    LocketTabItem(Icons.home_outlined, Icons.home, 'خانه'),
    LocketTabItem(
      Icons.account_balance_wallet_outlined,
      Icons.account_balance_wallet,
      'حساب‌ها',
    ),
    LocketTabItem(Icons.note_alt_outlined, Icons.note_alt, 'دفترچه'),
    LocketTabItem(Icons.lock_outline, Icons.lock, 'گاوصندوق'),
    LocketTabItem(Icons.more_horiz, Icons.more_horiz, 'بیشتر'),
  ];

  bool _onKey(KeyEvent event) {
    if (event is! KeyDownEvent || _locking || !mounted) return false;
    final keys = HardwareKeyboard.instance;
    if (!keys.isControlPressed || keys.isAltPressed || keys.isMetaPressed) {
      return false;
    }
    final physical = event.physicalKey;
    // Ctrl+L always locks, even while typing (security first).
    if (physical == PhysicalKeyboardKey.keyL) {
      _lockNow();
      return true;
    }
    // Other shortcuts must not steal keys from a text field.
    if (_editableFocused()) return false;
    // Step 10.2: nor bypass a modal dialog/sheet -- Ctrl+1 used
    // to popUntil through a delete-confirm or passphrase sheet.
    final focusContext = FocusManager.instance.primaryFocus?.context;
    final focusRoute = focusContext == null
        ? null
        : ModalRoute.of(focusContext);
    if (focusRoute is PopupRoute) return false;
    const digits = [
      PhysicalKeyboardKey.digit1,
      PhysicalKeyboardKey.digit2,
      PhysicalKeyboardKey.digit3,
      PhysicalKeyboardKey.digit4,
      PhysicalKeyboardKey.digit5,
    ];
    const numpad = [
      PhysicalKeyboardKey.numpad1,
      PhysicalKeyboardKey.numpad2,
      PhysicalKeyboardKey.numpad3,
      PhysicalKeyboardKey.numpad4,
      PhysicalKeyboardKey.numpad5,
    ];
    for (var i = 0; i < 5; i++) {
      if (physical == digits[i] || physical == numpad[i]) {
        Navigator.of(context).popUntil((route) => route.isFirst);
        _selectTab(i);
        return true;
      }
    }
    if (physical == PhysicalKeyboardKey.keyF) {
      _openSearch();
      return true;
    }
    if (physical == PhysicalKeyboardKey.keyN) {
      _newNote();
      return true;
    }
    return false;
  }

  void _openSearch() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchPage(database: widget.database),
      ),
    );
  }

  Future<void> _newNote() async {
    final database = widget.database;
    if (database == null) {
      _selectTab(2);
      return;
    }
    final service = NotesService(database);
    final entry = await service.create();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NoteEditorPage(service: service, entry: entry),
      ),
    );
    // Notebook tab reloads on entry through its own state; a
    // rebuild here keeps badges honest after the editor closes.
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // System back from a non-home tab returns Home instead of
    // leaving the app (audit); on Home it exits as usual.
    // Desktop layout (step 9.2, design system section 10):
    // <600 floating tab bar, 600-1023 rail 80 at the start edge,
    // 1024+ sidebar 264; content column capped at 720 with at
    // least 24 side spacing beside the navigation. Keyboard:
    // Ctrl+1..5 tabs, Ctrl+F search, Ctrl+N new note, Ctrl+L
    // lock; Esc goes back (main.dart). Enter activates the
    // focused control through the framework default.
    // Shortcuts are a global HardwareKeyboard handler (see
    // _onKey): physical keys so the Persian layout works, live
    // on pushed routes, guarded while typing.
    return Focus(
      autofocus: true,
      child: PopScope(
        // R-076 double-back-to-exit: back never pops the shell
        // directly. Non-home tabs return Home; on Home the first
        // back shows a hint and only a second back within two
        // seconds exits.
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (_tab != 0) {
            _selectTab(0);
            return;
          }
          final now = DateTime.now();
          final last = _lastExitBack;
          if (last != null &&
              now.difference(last) < const Duration(seconds: 2)) {
            SystemNavigator.pop();
            return;
          }
          _lastExitBack = now;
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(
                content: Text('برای خروج دوباره برگشت را بزنید'),
                duration: Duration(seconds: 2),
                behavior: SnackBarBehavior.floating,
              ),
            );
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final wide = width >= 600;
            final content = SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: wide ? 24 : 0),
                    child: IndexedStack(
                      index: _tab,
                      children: [
                        for (var i = 0; i < _pages.length; i++)
                          AnimatedOpacity(
                            key: ValueKey('tab$i-$_appliedRevision'),
                            opacity: i == _tab ? 1 : 0,
                            duration: motionDuration(
                              context,
                              const Duration(milliseconds: 300),
                            ),
                            curve: LocketMotion.spring,
                            // Each tab owns its scroll position:
                            // the shared primary controller made
                            // the desktop Scrollbar see five
                            // positions at once (step 9.2).
                            // Hidden tabs are excluded from focus
                            // traversal and pointer input (phase-9
                            // audit: typing used to land in an
                            // invisible search field).
                            // Step 10.2: hidden tabs must also be
                            // excluded from semantics, or a screen
                            // reader traverses all five tabs --
                            // including live TOTP codes in the
                            // hidden Vault -- and can activate
                            // hidden controls.
                            // Step 10.2b: the incoming tab settles
                            // from 98.5% with a small rise, iOS-style.
                            child: AnimatedScale(
                              scale: i == _tab ? 1 : 0.985,
                              duration: motionDuration(
                                context,
                                const Duration(milliseconds: 380),
                              ),
                              curve: LocketMotion.spring,
                              child: AnimatedSlide(
                                offset: i == _tab
                                    ? Offset.zero
                                    : const Offset(0, 0.012),
                                duration: motionDuration(
                                  context,
                                  const Duration(milliseconds: 380),
                                ),
                                curve: LocketMotion.spring,
                                child: TickerMode(
                                  enabled: i == _tab,
                                  child: ExcludeSemantics(
                                    excluding: i != _tab,
                                    child: ExcludeFocus(
                                      excluding: i != _tab,
                                      child: IgnorePointer(
                                        ignoring: i != _tab,
                                        child: PrimaryScrollController.none(
                                          child: _visitedTabs.contains(i)
                                              ? _pages[i]
                                              : const SizedBox.shrink(),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
            // The Row shape never changes across the 600
            // breakpoint (nav collapses to zero width), so
            // resizing the window does not remount every tab
            // and lose scroll/search state (phase-9 audit).
            return Scaffold(
              body: Row(
                children: [
                  if (wide)
                    ValueListenableBuilder<int>(
                      valueListenable: pendingSmsSenders,
                      builder: (_, _, _) => ValueListenableBuilder<int>(
                        valueListenable: dueReminders,
                        builder: (_, _, _) => LocketSideNav(
                          items: _items,
                          selectedIndex: _tab,
                          onSelected: _selectTab,
                          expanded: width >= 1024,
                          badges: [
                            0,
                            pendingSmsSenders.value + openDiscrepancies.value,
                            dueReminders.value + dueObligations.value,
                            0,
                            accountingAlertCount,
                          ],
                        ),
                      ),
                    )
                  else
                    const SizedBox.shrink(),
                  Expanded(child: content),
                ],
              ),
              bottomNavigationBar: wide
                  ? null
                  : ValueListenableBuilder<int>(
                      valueListenable: pendingSmsSenders,
                      builder: (_, _, _) => ValueListenableBuilder<int>(
                        valueListenable: dueReminders,
                        builder: (_, _, _) => LocketTabBar(
                          selectedIndex: _tab,
                          onSelected: _selectTab,
                          items: _items,
                          badges: [
                            0,
                            pendingSmsSenders.value + openDiscrepancies.value,
                            dueReminders.value + dueObligations.value,
                            0,
                            accountingAlertCount,
                          ],
                        ),
                      ),
                    ),
            );
          },
        ),
      ),
    );
  }
}
