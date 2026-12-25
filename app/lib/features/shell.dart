import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../core/app_lock.dart';
import '../core/db/database.dart';
import '../core/settings.dart';
import '../core/settings_store.dart';
import '../core/secure_window.dart';
import '../ui/components.dart';
import 'account/auth_service.dart';
import 'account/sync_engine.dart';
import 'account/sync_key_service.dart';
import 'accounting/accounts_page.dart';
import 'accounting/sender_approval.dart';
import 'home.dart';
import 'lock.dart';
import 'more.dart';
import 'notebook/notebook_page.dart';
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
  bool _vaultSecure = false;
  Stopwatch? _backgroundClock;
  Timer? _autoLockTimer;
  bool _locking = false;
  AutoLockOption _autoLock = AutoLockOption.fiveMinutes;
  SyncEngine? _syncEngine;
  Timer? _badgeTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Auto-lock choice persists in secure storage (step 4.3) and
    // mirrors the Settings choice page value.
    widget.lockService?.autoLockOption().then((option) {
      _autoLock = option;
      autoLockSetting.value = option.label;
    });
    autoLockSetting.addListener(_autoLockChanged);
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
    if (mounted) setState(() {});
  }

  /// Real badges: pending SMS senders (5.3), reminder schedule
  /// mirror + due badge (6.2, covers reboot/restore), overdue
  /// obligations (6.3), link suggestions awaiting confirmation
  /// (6.4, never auto-linked R-035).
  void _refreshBadges(LocketDatabase database) {
    SenderApprovalService(database).refreshBadge();
    RemindersService(database).resync();
    ObligationsService(database).refreshBadge();
    TransactionLinkingService(database).refreshBadge();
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
          if (database != null) _refreshBadges(database);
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
    setState(() => _tab = i);
  }

  @override
  void dispose() {
    _autoLockTimer?.cancel();
    _badgeTimer?.cancel();
    _syncEngine?.stop();
    syncAppliedRevision.removeListener(_syncApplied);
    autoLockSetting.removeListener(_autoLockChanged);
    WidgetsBinding.instance.removeObserver(this);
    if (_vaultSecure) SecureWindow.release();
    super.dispose();
  }

  List<Widget> get _pages => [
    HomePage(onGoToTab: _selectTab, database: widget.database),
    AccountsPage(database: widget.database),
    NotebookPage(database: widget.database),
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
    return CallbackShortcuts(
      bindings: {
        for (var i = 0; i < 5; i++)
          SingleActivator(
            [
              LogicalKeyboardKey.digit1,
              LogicalKeyboardKey.digit2,
              LogicalKeyboardKey.digit3,
              LogicalKeyboardKey.digit4,
              LogicalKeyboardKey.digit5,
            ][i],
            control: true,
          ): () =>
              _selectTab(i),
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _openSearch,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): _newNote,
        const SingleActivator(LogicalKeyboardKey.keyL, control: true): _lockNow,
      },
      child: Focus(
        autofocus: true,
        child: PopScope(
          canPop: _tab == 0,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _selectTab(0);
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
                              key: ValueKey(
                                'tab$i-${syncAppliedRevision.value}',
                              ),
                              opacity: i == _tab ? 1 : 0,
                              duration: MediaQuery.disableAnimationsOf(context)
                                  ? Duration.zero
                                  : const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              // Each tab owns its scroll position:
                              // the shared primary controller made
                              // the desktop Scrollbar see five
                              // positions at once (step 9.2).
                              child: PrimaryScrollController.none(
                                child: _pages[i],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
              return Scaffold(
                body: wide
                    ? Row(
                        children: [
                          LocketSideNav(
                            items: _items,
                            selectedIndex: _tab,
                            onSelected: _selectTab,
                            expanded: width >= 1024,
                          ),
                          Expanded(child: content),
                        ],
                      )
                    : content,
                bottomNavigationBar: wide
                    ? null
                    : LocketTabBar(
                        selectedIndex: _tab,
                        onSelected: _selectTab,
                        items: _items,
                      ),
              );
            },
          ),
        ),
      ),
    );
  }
}
