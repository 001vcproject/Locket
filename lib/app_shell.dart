import 'dart:io';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'core/design_system/design_system.dart';

import 'core/l10n/app_strings.dart';
import 'core/security/biometric_service.dart';
import 'core/security/pin_lock.dart';
import 'core/security/lock_screen.dart';
import 'core/sync/sync_controller.dart';
import 'features/accounting/accounting_page.dart';
import 'features/dashboard/dashboard_page.dart';
import 'features/more/settings_page.dart';
import 'features/reminders/reminders_page.dart';
import 'features/vault/vault_page.dart';
import 'features/accounting/detected_senders_page.dart';

/// App shell: PIN lock first when a PIN is set, then the main
/// navigation. Five destinations: Dashboard, Accounting, Reminders,
/// Vault, More (R-056, R-059, R-121). Notebook and Authenticator
/// live inside the Vault tab behind a segmented control; the
/// Reminders tab is a placeholder until Phase 3 builds Dues
/// (R-115).
///
/// Lock behaviour: the shell observes the app lifecycle and re-locks
/// when the app leaves the foreground, so the lock screen can never be
/// bypassed by backgrounding the app (R-024). On Android the app
/// re-locks when paused or hidden; on desktop windows only when the
/// window is actually hidden (minimized) — a mere focus loss would lock
/// the app whenever the owner clicks another window.
///
/// Responsive navigation (R-052, section A): a bottom navigation bar on
/// compact phones (width < 600), a labelled NavigationRail on medium
/// widths, and an extended rail on desktop windows (>= 1024). Pages
/// stay mounted in an IndexedStack so switching tabs keeps each page's
/// state. The app bar carries only the brand; the settings controls
/// (language, lock, sync) live in the More section (R-056). Each page
/// shows its own title exactly once, so no titles are duplicated.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.locale,
    required this.onLocaleChanged,
    required this.themeMode,
    required this.onThemeModeChanged,
    this.syncController,
  });

  /// Static hook for notification tap routing (R-113): the shell
  /// registers its tab switcher here on mount so a notification tap
  /// can land on the right tab. Null until the shell mounts.
  static void Function(int index)? tabSwitchHook;

  final String locale;
  final ValueChanged<String> onLocaleChanged;

  /// The current theme choice; ThemeMode.system follows the device.
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  /// Present when the build has a sync configuration; null in tests
  /// and unconfigured builds, where the sync page explains itself.
  final SyncController? syncController;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _index = 0;
  late String _locale;
  late ThemeMode _themeMode;
  bool _checkingPin = true;
  bool _locked = false;
  bool _hasPin = false;
  bool _pinCheckError = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locale = widget.locale;
    _themeMode = widget.themeMode;
    // R-113: register the tab switcher for notification taps.
    AppShell.tabSwitchHook = _select;
    _checkPin();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (AppShell.tabSwitchHook == _select) {
      AppShell.tabSwitchHook = null;
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Backgrounding must never leave the shell unlocked when a PIN is
    // set. The platform-specific decision lives in
    // shouldRelockOnLifecycle (biometric_service.dart) so it is unit
    // testable on every host.
    if (shouldRelockOnLifecycle(state, Platform.isAndroid)) {
      _relockIfPinned();
    }
  }

  Future<void> _relockIfPinned() async {
    if (!_hasPin || _checkingPin || _locked) {
      return;
    }
    // Lock synchronously first (S-S12): the lock screen must be on
    // screen BEFORE the OS takes the recents-app snapshot, so the
    // async storage check below must not delay it. The check only
    // unlocks again in the (impossible in practice) case the PIN
    // was removed while backgrounded.
    setState(() {
      _locked = true;
    });
    try {
      if (!await PinLock().hasPin()) {
        if (mounted) {
          setState(() {
            _locked = false;
          });
        }
      }
    } on PinStorageException {
      // Fail closed: storage cannot confirm the PIN is gone, so lock
      // rather than risk leaving the app open.
      if (mounted) {
        setState(() {
          _locked = true;
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.locale != oldWidget.locale) {
      _locale = widget.locale;
    }
    if (widget.themeMode != oldWidget.themeMode) {
      _themeMode = widget.themeMode;
    }
  }

  Future<void> _checkPin() async {
    try {
      final hasPin = await PinLock().hasPin();
      if (mounted) {
        setState(() {
          _hasPin = hasPin;
          _locked = hasPin;
          _checkingPin = false;
          _pinCheckError = false;
        });
      }
    } on PinStorageException {
      // Fail closed: storage could not answer, so assume a PIN is set
      // and show the error state instead of opening the app unlocked.
      if (mounted) {
        setState(() {
          _hasPin = true;
          _locked = true;
          _checkingPin = false;
          _pinCheckError = true;
        });
      }
    }
  }

  void _retryPinCheck() {
    setState(() {
      _checkingPin = true;
      _pinCheckError = false;
    });
    _checkPin();
  }

  void _handleLocaleChanged(String next) {
    setState(() {
      _locale = next;
    });
    widget.onLocaleChanged(next);
  }

  void _handleThemeModeChanged(ThemeMode next) {
    setState(() {
      _themeMode = next;
    });
    widget.onThemeModeChanged(next);
  }

  /// Rebuild counters, one per destination (U-N12).
  final List<int> _nonces = [0, 0, 0, 0, 0];

  void _select(int index) {
    // U-N12: tapping the active destination again rebuilds that
    // page — its scroll position resets to the top and its data
    // reloads — instead of doing nothing. A plain tab switch only
    // changes the index; the IndexedStack keeps the other pages
    // mounted, so their state is untouched.
    setState(() {
      if (index == _index) {
        _nonces[index]++;
      }
      _index = index;
    });
  }

  List<Widget> get _pages {
    final syncController = widget.syncController;
    return [
      // R-102: every data page receives the sync controller so it
      // re-reads its data when synchronization applies changes; the
      // IndexedStack keeps the pages mounted, so without it a page
      // would show its initState snapshot for the whole session.
      DashboardPage(
        key: ValueKey('dashboard-${_nonces[0]}'),
        locale: _locale,
        onNavigate: _select,
        syncController: syncController,
        // U-S30: "Check SMS" opens the scan directly.
        onOpenDetectedSenders: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => DetectedSendersPage(locale: _locale),
            ),
          );
        },
      ),
      AccountingPage(
        key: ValueKey('accounting-${_nonces[1]}'),
        locale: _locale,
        syncController: syncController,
      ),
      RemindersPage(
        key: ValueKey('reminders-${_nonces[2]}'),
        locale: _locale,
      ),
      VaultPage(
        key: ValueKey('vault-${_nonces[3]}'),
        locale: _locale,
        isActive: _index == 3,
        syncController: syncController,
      ),
      // U-S12 (R-142 R-D15): More IS the settings page — the old
      // MorePage pass-through wrapper is deleted, SettingsPage is
      // constructed directly as the fifth destination.
      SettingsPage(
        key: ValueKey('more-${_nonces[4]}'),
        locale: _locale,
        onLocaleChanged: _handleLocaleChanged,
        themeMode: _themeMode,
        onThemeModeChanged: _handleThemeModeChanged,
        syncController: syncController,
      ),
    ];
  }

  String _label(String key) => AppStrings.t(key, _locale);

  /// The small brand mark in the app bar: the owner's L logo (U-N8)
  /// next to the word, present but secondary to the active page
  /// (R-052, section A). The logo file itself never changes (R-066,
  /// R-074); this only shows it in-app for the first time.
  Widget _brandMark(LocketColorScheme scheme) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(LocketRadii.small),
          child: SvgPicture.asset(
            'assets/brand/locket-logo.svg',
            width: 28,
            height: 28,
          ),
        ),
        const SizedBox(width: LocketSpacing.sm),
        Text(
          AppStrings.t('appTitle', _locale),
          style: LocketTypography.titleSmall.copyWith(color: scheme.onSurface),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingPin) {
      // U-S25: the first paint of the app on every cold start used
      // to be a bare spinner with no text and nothing for a screen
      // reader to announce.
      return Scaffold(
        body: Center(
          child: Semantics(
            label: AppStrings.t('checkingPin', _locale),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // U-N3: a skeleton bar in place of a bare spinner.
                const LocketSkeleton(width: 120, height: 12),
                const SizedBox(height: LocketSpacing.lg),
                Text(
                  AppStrings.t('checkingPin', _locale),
                  style: LocketTypography.bodyMedium,
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_pinCheckError) {
      // Secure storage could not answer whether a PIN is set. The
      // app stays locked behind this error screen; retry re-checks.
      final scheme = LocketTheme.colorsOf(context);
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(LocketSpacing.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.error_outline, size: 40, color: scheme.error.color),
                const SizedBox(height: LocketSpacing.lg),
                Text(
                  AppStrings.t('pinCheckFailed', _locale),
                  style: LocketTypography.bodyMedium.copyWith(
                    color: scheme.error.color,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: LocketSpacing.xxl),
                LocketPrimaryButton(
                  label: AppStrings.t('tryAgain', _locale),
                  onPressed: _retryPinCheck,
                ),
              ],
            ),
          ),
        ),
      );
    }
    if (_locked) {
      return LockScreen(
        locale: _locale,
        onUnlocked: () {
          setState(() {
            _locked = false;
          });
        },
        // R-082: the forgot-PIN proof needs the sync account; null
        // when the build has no sync configured, so no recovery link
        // is shown then.
        recoveryService: widget.syncController?.pinRecovery,
      );
    }
    final scheme = LocketTheme.colorsOf(context);
    final width = MediaQuery.of(context).size.width;
    final isCompact = width < LocketLayout.compact;
    final isExpanded = width >= LocketLayout.expanded;
    final destinations = [
      NavigationDestination(
        icon: const Icon(Icons.dashboard_outlined),
        selectedIcon: const Icon(Icons.dashboard),
        label: _label('dashboard'),
      ),
      NavigationDestination(
        icon: const Icon(Icons.account_balance_outlined),
        selectedIcon: const Icon(Icons.account_balance),
        label: _label('accounting'),
      ),
      NavigationDestination(
        icon: const Icon(Icons.notifications_outlined),
        selectedIcon: const Icon(Icons.notifications),
        label: _label('reminders'),
      ),
      NavigationDestination(
        icon: const Icon(Icons.shield_outlined),
        selectedIcon: const Icon(Icons.shield),
        label: _label('vault'),
      ),
      NavigationDestination(
        icon: const Icon(Icons.more_horiz_outlined),
        selectedIcon: const Icon(Icons.more_horiz),
        label: _label('more'),
      ),
    ];
    final appBar = AppBar(title: _brandMark(scheme));
    final body = IndexedStack(index: _index, children: _pages);
    if (isCompact) {
      return Scaffold(
        appBar: appBar,
        body: body,
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _select,
          destinations: destinations,
        ),
      );
    }
    return Scaffold(
      appBar: appBar,
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NavigationRail(
            selectedIndex: _index,
            onDestinationSelected: _select,
            extended: isExpanded,
            labelType: isExpanded ? null : NavigationRailLabelType.all,
            minExtendedWidth: 200,
            // U-S17: the rail avatar is the lock/settings shortcut,
            // not decoration — tapping it opens More, with a tooltip
            // that says so.
            leading: Padding(
              padding: const EdgeInsets.only(
                top: LocketSpacing.lg,
                bottom: LocketSpacing.lg,
              ),
              child: Tooltip(
                message: AppStrings.t('settings', _locale),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _select(4),
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: scheme.surfaceContainerHigh,
                    foregroundColor: scheme.onSurfaceVariant,
                    child: const Icon(Icons.lock, size: 20),
                  ),
                ),
              ),
            ),
            destinations: destinations
                .map(
                  (d) => NavigationRailDestination(
                    icon: d.icon,
                    selectedIcon: d.selectedIcon,
                    label: Text(d.label),
                  ),
                )
                .toList(),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: body),
        ],
      ),
    );
  }
}
