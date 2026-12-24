import 'package:material_ui/material_ui.dart';

import '../core/money.dart';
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

  List<Widget> get _pages => [
    HomePage(
      totalRial: sampleTotalRial,
      onGoToTab: (i) => setState(() => _tab = i),
    ),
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
    return Scaffold(
      // IndexedStack keeps each tab's state (scroll position, hidden
      // amounts, expanded account) across tab switches; swapping the
      // body widget reset all of it (audit).
      body: SafeArea(
        child: IndexedStack(index: _tab, children: _pages),
      ),
      bottomNavigationBar: LocketTabBar(
        selectedIndex: _tab,
        onSelected: (i) => setState(() => _tab = i),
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
  bool _hidden = false;

  @override
  Widget build(BuildContext context) {
    // At large text scales the collapsed balance moves below the bank
    // name instead of overflowing the row (design system section 12).
    final largeText = MediaQuery.textScalerOf(context).scale(14) / 14 >= 1.3;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        Row(
          children: [
            const _ScreenTitle('حساب‌ها'),
            const Spacer(),
            IconButton(
              tooltip: _hidden ? 'نمایش مبالغ' : 'پنهان کردن مبالغ',
              icon: Icon(_hidden ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _hidden = !_hidden),
            ),
          ],
        ),
        const SizedBox(height: LocketSpace.x3),
        for (var i = 0; i < sampleAccounts.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: LocketSpace.x3),
            child: Card(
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
                            _open == i ? Icons.expand_less : Icons.expand_more,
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
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              sampleAccounts[i].number,
                              style: const TextStyle(
                                fontSize: 17,
                                letterSpacing: 0,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: LocketSpace.x3),
                        Text(
                          _hidden
                              ? '•••••• تومان'
                              : '${formatToman(sampleAccounts[i].balanceRial)} تومان',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Screen title (design system titleLarge); the accounts, notebook,
/// and vault tabs had no heading at all (audit).
class _ScreenTitle extends StatelessWidget {
  const _ScreenTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
  );
}

class _NotebookPage extends StatelessWidget {
  const _NotebookPage();
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        const _ScreenTitle('دفترچه'),
        const SizedBox(height: LocketSpace.x4),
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
        const _ScreenTitle('گاوصندوق'),
        const SizedBox(height: LocketSpace.x4),
        Card(
          child: ListTile(
            onTap: () => openPlaceholder(context, 'رمزها'),
            leading: const Icon(Icons.key_outlined),
            title: const Text('رمز نمونه'),
            subtitle: const Text('••••••••'),
            trailing: IconButton(
              tooltip: 'کپی',
              icon: const Icon(Icons.copy_outlined),
              onPressed: () => openPlaceholder(context, 'کپی رمز'),
            ),
          ),
        ),
        const SizedBox(height: LocketSpace.x3),
        Card(
          child: ListTile(
            onTap: () => openPlaceholder(context, 'کدهای یک‌بارمصرف'),
            leading: const Icon(Icons.timer_outlined),
            title: const Text('کد یک‌بارمصرف'),
            subtitle: const Text('••• •••'),
            trailing: IconButton(
              tooltip: 'کپی',
              icon: const Icon(Icons.copy_outlined),
              onPressed: () => openPlaceholder(context, 'کپی کد یک‌بارمصرف'),
            ),
          ),
        ),
      ],
    );
  }
}
