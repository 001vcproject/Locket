import 'dart:async';
import 'dart:io' show Platform;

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
    // Real pending-sender badge (step 5.3).
    final database = widget.database;
    if (database != null) {
      SenderApprovalService(database).refreshBadge();
      // Step 6.2: re-mirror the reminder schedule and due badge
      // on every entry (covers reboot, restore and edits made
      // while notifications were denied).
      RemindersService(database).resync();
      // Step 6.3: overdue/due-soon obligations badge.
      ObligationsService(database).refreshBadge();
      // Step 6.4: near-amount link suggestions awaiting the
      // owner's confirmation (never auto-linked, R-035).
      TransactionLinkingService(database).refreshBadge();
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
            SenderApprovalService(database).refreshBadge();
            RemindersService(database).resync();
            ObligationsService(database).refreshBadge();
            TransactionLinkingService(database).refreshBadge();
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
        if (Platform.isWindows) _backgrounded();
      case AppLifecycleState.resumed:
        _autoLockTimer?.cancel();
        _autoLockTimer = null;
        final clock = _backgroundClock;
        _backgroundClock = null;
        if (clock != null && clock.elapsed >= _autoLock.duration) {
          _lockNow();
        }
      case AppLifecycleState.detached:
        break;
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

  @override
  Widget build(BuildContext context) {
    // System back from a non-home tab returns Home instead of
    // leaving the app (audit); on Home it exits as usual.
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _selectTab(0);
      },
      child: Scaffold(
        // IndexedStack keeps each tab's state (scroll position, hidden
        // amounts, expanded account) across tab switches; swapping the
        // body widget reset all of it (audit). Wide windows cap the
        // column at 720 centred (design system section 10); full-width
        // cards stretched edge to edge on Windows (audit).
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final inset = ((constraints.maxWidth - 720) / 2).clamp(
                0.0,
                double.infinity,
              );
              return Padding(
                padding: EdgeInsets.symmetric(horizontal: inset),
                child: IndexedStack(
                  index: _tab,
                  children: [
                    for (var i = 0; i < _pages.length; i++)
                      AnimatedOpacity(
                        key: ValueKey('tab$i-${syncAppliedRevision.value}'),
                        opacity: i == _tab ? 1 : 0,
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        child: _pages[i],
                      ),
                  ],
                ),
              );
            },
          ),
        ),
        bottomNavigationBar: LocketTabBar(
          selectedIndex: _tab,
          onSelected: _selectTab,
          items: const [
            LocketTabItem(Icons.home_outlined, Icons.home, 'خانه'),
            LocketTabItem(
              Icons.account_balance_wallet_outlined,
              Icons.account_balance_wallet,
              'حساب‌ها',
            ),
            LocketTabItem(Icons.note_alt_outlined, Icons.note_alt, 'دفترچه'),
            LocketTabItem(Icons.lock_outline, Icons.lock, 'گاوصندوق'),
            LocketTabItem(Icons.more_horiz, Icons.more_horiz, 'بیشتر'),
          ],
        ),
      ),
    );
  }
}
