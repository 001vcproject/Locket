import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'core/design_system/design_system.dart';

import 'core/l10n/app_strings.dart';
import 'core/security/biometric_service.dart';
import 'core/security/pin_lock.dart';
import 'core/sync/sync_controller.dart';
import 'features/accounting/accounting_page.dart';
import 'features/authenticator/authenticator_page.dart';
import 'features/daftarche/daftarche_page.dart';
import 'features/dashboard/dashboard_page.dart';
import 'features/more/more_page.dart';

/// App shell: PIN lock first when a PIN is set, then the main
/// navigation. Five destinations: Dashboard, Accounting, Notebook,
/// Authenticator, More (R-056, R-059).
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
    _checkPin();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
    try {
      if (await PinLock().hasPin()) {
        if (mounted) {
          setState(() {
            _locked = true;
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

  void _select(int index) {
    setState(() {
      _index = index;
    });
  }

  List<Widget> get _pages {
    return [
      DashboardPage(
        key: const ValueKey('dashboard'),
        locale: _locale,
        onNavigate: _select,
      ),
      AccountingPage(
        key: const ValueKey('accounting'),
        locale: _locale,
      ),
      DaftarchePage(
        key: const ValueKey('daftarche'),
        locale: _locale,
      ),
      AuthenticatorPage(
        key: const ValueKey('authenticator'),
        locale: _locale,
        isActive: _index == 3,
      ),
      MorePage(
        key: const ValueKey('more'),
        locale: _locale,
        onLocaleChanged: _handleLocaleChanged,
        themeMode: _themeMode,
        onThemeModeChanged: _handleThemeModeChanged,
        syncController: widget.syncController,
      ),
    ];
  }

  String _label(String key) => AppStrings.t(key, _locale);

  /// The small brand mark in the app bar: the Locket identity stays
  /// present but secondary to the active page (R-052, section A).
  Widget _brandMark(ColorScheme scheme) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: LocketSpacing.md,
        vertical: LocketSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(LocketRadii.full),
      ),
      child: Text(
        AppStrings.t('appTitle', _locale),
        style: LocketTypography.titleSmall.copyWith(
          color: scheme.onPrimaryContainer,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingPin) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (_pinCheckError) {
      // Secure storage could not answer whether a PIN is set. The
      // app stays locked behind this error screen; retry re-checks.
      final scheme = Theme.of(context).colorScheme;
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(LocketSpacing.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.error_outline,
                  size: 40,
                  color: scheme.error,
                ),
                const SizedBox(height: LocketSpacing.lg),
                Text(
                  AppStrings.t('pinCheckFailed', _locale),
                  style: LocketTypography.bodyLarge.copyWith(
                    color: scheme.error,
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
      );
    }
    final scheme = Theme.of(context).colorScheme;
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
        icon: const Icon(Icons.menu_book_outlined),
        selectedIcon: const Icon(Icons.menu_book),
        label: _label('daftarche'),
      ),
      NavigationDestination(
        icon: const Icon(Icons.verified_user_outlined),
        selectedIcon: const Icon(Icons.verified_user),
        label: _label('authenticator'),
      ),
      NavigationDestination(
        icon: const Icon(Icons.more_horiz_outlined),
        selectedIcon: const Icon(Icons.more_horiz),
        label: _label('more'),
      ),
    ];
    final appBar = AppBar(
      title: _brandMark(scheme),
    );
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
            leading: Padding(
              padding: const EdgeInsets.only(
                top: LocketSpacing.lg,
                bottom: LocketSpacing.lg,
              ),
              child: CircleAvatar(
                radius: 20,
                backgroundColor: scheme.primaryContainer,
                foregroundColor: scheme.onPrimaryContainer,
                child: const Icon(Icons.lock, size: 20),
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
