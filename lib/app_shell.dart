import 'package:material_ui/material_ui.dart';

import 'core/l10n/app_strings.dart';
import 'core/security/pin_lock.dart';
import 'features/accounting/accounting_page.dart';
import 'features/daftarche/daftarche_page.dart';
import 'features/dashboard/dashboard_page.dart';

/// App shell: PIN lock first when a PIN is set, then the main navigation.
/// Bottom NavigationBar on narrow screens (width < 600), NavigationRail
/// on wide screens. Three destinations: Dashboard, Accounting, Daftarche.
/// Locale defaults to English with a language toggle in the AppBar.
/// Pages stay mounted in an IndexedStack so switching tabs keeps each
/// page's state; pushed pages use the fade transitions from AppTheme.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.locale,
    required this.onLocaleChanged,
  });

  final String locale;
  final ValueChanged<String> onLocaleChanged;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;
  late String _locale;
  bool _checkingPin = true;
  bool _locked = false;

  @override
  void initState() {
    super.initState();
    _locale = widget.locale;
    _checkPin();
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

  void _openLockSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PinSetupScreen(locale: _locale),
      ),
    );
  }

  List<Widget> get _pages {
    return [
      DashboardPage(
        key: const ValueKey('dashboard'),
        locale: _locale,
        onNavigate: (index) {
          setState(() {
            _index = index;
          });
        },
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
    final destinations = [
      NavigationDestination(
        icon: const Icon(Icons.dashboard_outlined),
        selectedIcon: const Icon(Icons.dashboard),
        label: AppStrings.t('dashboard', _locale),
      ),
      NavigationDestination(
        icon: const Icon(Icons.account_balance_outlined),
        selectedIcon: const Icon(Icons.account_balance),
        label: AppStrings.t('accounting', _locale),
      ),
      NavigationDestination(
        icon: const Icon(Icons.book_outlined),
        selectedIcon: const Icon(Icons.book),
        label: AppStrings.t('daftarche', _locale),
      ),
    ];
    final appBar = AppBar(
      title: Text(AppStrings.t('appTitle', _locale)),
      actions: [
        TextButton(
          onPressed: _toggleLocale,
          child: Text(_locale == 'en' ? 'FA' : 'EN'),
        ),
        IconButton(
          icon: const Icon(Icons.lock),
          tooltip: AppStrings.t('lockSettings', _locale),
          onPressed: _openLockSettings,
        ),
      ],
    );
    final body = IndexedStack(index: _index, children: _pages);
    final isWide = MediaQuery.of(context).size.width >= 600;
    if (isWide) {
      return Scaffold(
        appBar: appBar,
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: (index) {
                setState(() {
                  _index = index;
                });
              },
              labelType: NavigationRailLabelType.all,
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
    return Scaffold(
      appBar: appBar,
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) {
          setState(() {
            _index = index;
          });
        },
        destinations: destinations,
      ),
    );
  }
}
