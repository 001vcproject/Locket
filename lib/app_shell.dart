import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'core/l10n/app_strings.dart';
import 'core/security/biometric_service.dart';
import 'core/security/pin_lock.dart';
import 'core/sync/sync_controller.dart';
import 'core/theme/app_spacing.dart';
import 'core/theme/app_typography.dart';
import 'features/accounting/accounting_page.dart';
import 'features/daftarche/daftarche_page.dart';
import 'features/dashboard/dashboard_page.dart';
import 'features/sync/sync_page.dart';

/// App shell: PIN lock first when a PIN is set, then the main
/// navigation. Three destinations: Dashboard, Accounting, Notebook.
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
/// state. The app bar carries only the brand and the global actions
/// (language, lock); each page shows its own title exactly once, so no
/// titles are duplicated.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.locale,
    required this.onLocaleChanged,
    this.syncController,
  });

  final String locale;
  final ValueChanged<String> onLocaleChanged;

  /// Present when the build has a sync configuration; null in tests
  /// and unconfigured builds, where the sync page explains itself.
  final SyncController? syncController;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _index = 0;
  late String _locale;
  bool _checkingPin = true;
  bool _locked = false;
  bool _hasPin = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _locale = widget.locale;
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
    if (await PinLock().hasPin()) {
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
  }

  Future<void> _checkPin() async {
    final hasPin = await PinLock().hasPin();
    if (mounted) {
      setState(() {
        _hasPin = hasPin;
        _locked = hasPin;
        _checkingPin = false;
      });
    }
  }

  void _toggleLocale() {
    final next = _locale == 'en' ? 'fa' : 'en';
    setState(() {
      _locale = next;
    });
    widget.onLocaleChanged(next);
  }

  void _openSyncPage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SyncPage(
          controller: widget.syncController,
          locale: _locale,
        ),
      ),
    );
  }

  void _openLockSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PinSetupScreen(locale: _locale),
      ),
    );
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
    ];
  }

  String _label(String key) => AppStrings.t(key, _locale);

  /// The small brand mark in the app bar: the Locket identity stays
  /// present but secondary to the active page (R-052, section A).
  Widget _brandMark(ColorScheme scheme) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadii.full),
      ),
      child: Text(
        AppStrings.t('appTitle', _locale),
        style: AppTypography.titleSmall.copyWith(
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
    final isCompact = width < AppLayout.compact;
    final isExpanded = width >= AppLayout.expanded;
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
    ];
    final appBar = AppBar(
      title: _brandMark(scheme),
      actions: [
        IconButton(
          icon: Text(
            _locale == 'en' ? 'FA' : 'EN',
            style: AppTypography.labelLarge.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          tooltip: AppStrings.t('language', _locale),
          onPressed: _toggleLocale,
        ),
        IconButton(
          icon: Icon(
            widget.syncController?.error != null
                ? Icons.cloud_off_outlined
                : Icons.cloud_sync_outlined,
          ),
          tooltip: AppStrings.t('sync', _locale),
          onPressed: _openSyncPage,
        ),
        IconButton(
          icon: const Icon(Icons.lock_outline),
          tooltip: AppStrings.t('lockSettings', _locale),
          onPressed: _openLockSettings,
        ),
        const SizedBox(width: AppSpacing.sm),
      ],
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
                top: AppSpacing.lg,
                bottom: AppSpacing.lg,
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
