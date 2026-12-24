import 'package:material_ui/material_ui.dart';

import '../core/money.dart';
import '../core/sample_settings.dart';
import '../core/secure_window.dart';
import '../core/theme.dart';
import '../ui/components.dart';
import 'home.dart';
import 'lock.dart';
import 'more.dart';

/// Sample data only. Real data arrives with the local database (D-012)
/// and Supabase sync phases; amounts are exact Rial.
class SampleAccount {
  const SampleAccount(this.bank, this.number, this.balanceRial, this.color);
  final String bank;
  final String number;
  final int balanceRial;
  final Color color;
}

const sampleAccounts = [
  SampleAccount('بلو', '۶۲۱۹ ۸۶۱۹ ۰۰۰۰ ۰۰۰۱', 284500000, Color(0xFF0E7C86)),
  SampleAccount('ملت', '۶۱۰۴ ۳۳۷۸ ۰۰۰۰ ۰۰۰۲', 166500000, Color(0xFFB3261E)),
  SampleAccount('ملی', '۶۰۳۷ ۹۹۱۹ ۰۰۰۰ ۰۰۰۳', 50150000, Color(0xFF1F5FD6)),
];

int get sampleTotalRial =>
    sampleAccounts.fold(0, (sum, a) => sum + a.balanceRial);

class LocketShell extends StatefulWidget {
  const LocketShell({super.key});

  @override
  State<LocketShell> createState() => _LocketShellState();
}

class _LocketShellState extends State<LocketShell> {
  int _tab = 0;
  bool _vaultSecure = false;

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
    if (_vaultSecure) SecureWindow.release();
    super.dispose();
  }

  List<Widget> get _pages => [
    HomePage(totalRial: sampleTotalRial, onGoToTab: _selectTab),
    const _AccountsPage(),
    const _NotebookPage(),
    const _VaultPage(),
    MorePage(
      onLock: () => Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const PinLockPage()),
      ),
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
                child: IndexedStack(index: _tab, children: _pages),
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

class _AccountsPage extends StatefulWidget {
  const _AccountsPage();
  @override
  State<_AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<_AccountsPage> {
  int _open = 0; // Accordion: exactly one card expanded (R-051).

  // Eye state is shared app-wide (sampleHideAmounts) so Home does
  // not leak the amounts Accounts just hid (audit).
  bool get _hidden => sampleHideAmounts.value;

  @override
  Widget build(BuildContext context) {
    // At large text scales the collapsed balance moves below the bank
    // name instead of overflowing the row (design system section 12).
    final largeText = MediaQuery.textScalerOf(context).scale(14) / 14 >= 1.3;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        // No large repeated section title on main tabs (R-051).
        Row(
          children: [
            const Spacer(),
            LocketFocusRing(
              radius: LocketRadius.full,
              child: IconButton(
                tooltip: _hidden ? 'نمایش مبالغ' : 'پنهان کردن مبالغ',
                icon: Icon(_hidden ? Icons.visibility_off : Icons.visibility),
                onPressed: () =>
                    setState(() => sampleHideAmounts.value = !_hidden),
              ),
            ),
          ],
        ),
        const SizedBox(height: LocketSpace.x3),
        for (var i = 0; i < sampleAccounts.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: LocketSpace.x3),
            child: Card(
              // Tappable card announces as a button (audit).
              child: MergeSemantics(
                child: Semantics(
                  button: true,
                  // Accordion state for screen readers; it was
                  // announced as a plain button either way (audit).
                  expanded: _open == i,
                  child: LocketFocusRing(
                    radius: LocketRadius.lg,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(LocketRadius.lg),
                      onTap: () => setState(() => _open = i),
                      child: Padding(
                        padding: const EdgeInsets.all(LocketSpace.x4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: sampleAccounts[i].color,
                                  child: Text(
                                    sampleAccounts[i].bank.characters.first,
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                ),
                                const SizedBox(width: LocketSpace.x3),
                                Expanded(
                                  child: Text(
                                    'بانک ${sampleAccounts[i].bank}',
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (_open != i && !largeText) ...[
                                  Text(
                                    _hidden
                                        ? '•••••• تومان'
                                        : '${formatToman(sampleAccounts[i].balanceRial)} تومان',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: LocketSpace.x2),
                                ],
                                Icon(
                                  _open == i
                                      ? Icons.expand_less
                                      : Icons.expand_more,
                                ),
                              ],
                            ),
                            if (_open != i && largeText) ...[
                              const SizedBox(height: LocketSpace.x2),
                              Text(
                                _hidden
                                    ? '•••••• تومان'
                                    : '${formatToman(sampleAccounts[i].balanceRial)} تومان',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                            if (_open == i) ...[
                              const SizedBox(height: LocketSpace.x4),
                              // Card numbers read left-to-right even in RTL.
                              // The eye masks the number too, keeping the
                              // last group (R-051, prototype); it stayed
                              // fully visible while amounts were hidden
                              // (audit). One scaled-down line at narrow
                              // width / large text instead of wrapping the
                              // last group alone (audit).
                              SizedBox(
                                width: double.infinity,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      _hidden
                                          ? '•••• •••• •••• '
                                                '${sampleAccounts[i].number.split(' ').last}'
                                          : sampleAccounts[i].number,
                                      maxLines: 1,
                                      style: const TextStyle(
                                        fontSize: 17,
                                        letterSpacing: 0,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: LocketSpace.x3),
                              SizedBox(
                                width: double.infinity,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    _hidden
                                        ? '•••••• تومان'
                                        : '${formatToman(sampleAccounts[i].balanceRial)} تومان',
                                    maxLines: 1,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _NotebookPage extends StatelessWidget {
  const _NotebookPage();
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        // No large repeated section title on main tabs (R-051).
        Card(
          child: ListTile(
            onTap: () => openPlaceholder(context, 'یادداشت‌ها'),
            leading: const Icon(Icons.push_pin_outlined),
            title: const Text('یادداشت نمونه'),
            subtitle: const Text('یادداشت‌ها و چک‌لیست‌ها اینجا می‌آیند.'),
            trailing: const Icon(Icons.chevron_right),
          ),
        ),
        const SizedBox(height: LocketSpace.x3),
        Card(
          child: ListTile(
            onTap: () => openPlaceholder(context, 'یادآوری‌ها'),
            leading: const Icon(Icons.alarm_outlined),
            title: const Text('یادآوری نمونه'),
            subtitle: const Text('سررسید قسط، تولد و بقیه یادآوری‌ها.'),
            trailing: const Icon(Icons.chevron_right),
          ),
        ),
        const SizedBox(height: LocketSpace.x3),
        Card(
          child: ListTile(
            onTap: () => openPlaceholder(context, 'بدهی‌ها و چک‌ها'),
            leading: const Icon(Icons.receipt_long_outlined),
            title: const Text('بدهی و چک'),
            subtitle: const Text('وضعیت و مانده هر مورد.'),
            trailing: const Icon(Icons.chevron_right),
          ),
        ),
      ],
    );
  }
}

class _VaultPage extends StatelessWidget {
  const _VaultPage();
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        // No large repeated section title on main tabs (R-051).
        Card(
          child: ListTile(
            onTap: () => openPlaceholder(context, 'رمزها'),
            leading: const Icon(Icons.key_outlined),
            title: const Text('رمز نمونه'),
            // Masked secret is announced as hidden, not as a
            // string of bullets (design system 12, audit).
            subtitle: Semantics(
              label: 'رمز پنهان است',
              child: ExcludeSemantics(child: Text('••••••••')),
            ),
            trailing: LocketFocusRing(
              radius: LocketRadius.full,
              child: IconButton(
                tooltip: 'کپی رمز',
                icon: const Icon(Icons.copy_outlined),
                onPressed: () => openPlaceholder(context, 'کپی رمز'),
              ),
            ),
          ),
        ),
        const SizedBox(height: LocketSpace.x3),
        Card(
          child: ListTile(
            onTap: () => openPlaceholder(context, 'کدهای یک‌بارمصرف'),
            leading: const Icon(Icons.timer_outlined),
            title: const Text('کد یک‌بارمصرف'),
            subtitle: Semantics(
              label: 'کد پنهان است',
              child: ExcludeSemantics(child: Text('••• •••')),
            ),
            trailing: LocketFocusRing(
              radius: LocketRadius.full,
              child: IconButton(
                tooltip: 'کپی کد یک‌بارمصرف',
                icon: const Icon(Icons.copy_outlined),
                onPressed: () => openPlaceholder(context, 'کپی کد یک‌بارمصرف'),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
