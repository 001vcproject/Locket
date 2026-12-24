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
  SampleAccount('بلو', '۶۲۱۹ ۸۶۱۹ ۰۰۰۰ ۰۰۰۱', 284500000, LocketColors.bankBlu),
  SampleAccount(
    'ملت',
    '۶۱۰۴ ۳۳۷۸ ۰۰۰۰ ۰۰۰۲',
    166500000,
    LocketColors.bankMellat,
  ),
  SampleAccount('ملی', '۶۰۳۷ ۹۹۱۹ ۰۰۰۰ ۰۰۰۳', 50150000, LocketColors.bankMelli),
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
    final largeText = MediaQuery.textScalerOf(context).scale(14) / 14 >= 1.3;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        // Prototype header: segmented cards/transactions, eye and
        // notifications glass circles at the end side.
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: LocketColors.onColor.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(LocketRadius.full),
                  border: Border.all(
                    color: LocketColors.onColor.withValues(alpha: 0.8),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        decoration: BoxDecoration(
                          color: LocketColors.onColor,
                          borderRadius: BorderRadius.circular(
                            LocketRadius.full,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: LocketColors.shadowInk.withValues(
                                alpha: 0.08,
                              ),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'کارت‌ها',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(LocketRadius.full),
                        onTap: () => openPlaceholder(context, 'تراکنش‌ها'),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(vertical: 9),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'تراکنش‌ها',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: LocketColors.textSecondary,
                                fontWeight: FontWeight.w600,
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
            const SizedBox(width: LocketSpace.x2),
            LocketFocusRing(
              radius: LocketRadius.full,
              child: IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: LocketColors.onColor.withValues(alpha: 0.72),
                  side: BorderSide(
                    color: LocketColors.onColor.withValues(alpha: 0.8),
                  ),
                ),
                tooltip: _hidden ? 'نمایش مبالغ' : 'پنهان کردن مبالغ',
                icon: Icon(_hidden ? Icons.visibility_off : Icons.visibility),
                onPressed: () =>
                    setState(() => sampleHideAmounts.value = !_hidden),
              ),
            ),
          ],
        ),
        const SizedBox(height: LocketSpace.x4),
        Row(
          children: [
            const Expanded(
              child: Text(
                'مجموع موجودی ۳ حساب',
                style: TextStyle(color: LocketColors.textSecondary),
              ),
            ),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  _hidden
                      ? '•••••• تومان'
                      : '${formatToman(sampleTotalRial)} تومان',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: LocketSpace.x3),
        for (var i = 0; i < sampleAccounts.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: LocketSpace.x3),
            child: _open == i
                ? _expandedCard(context, i)
                : _collapsedCard(context, i, largeText),
          ),
      ],
    );
  }

  Widget _bankLogo(SampleAccount a, {bool onColor = false}) => Container(
    width: 48,
    height: 48,
    decoration: BoxDecoration(
      color: onColor ? LocketColors.onColor.withValues(alpha: 0.22) : a.color,
      borderRadius: BorderRadius.circular(15),
      border: onColor
          ? Border.all(color: LocketColors.onColor.withValues(alpha: 0.35))
          : null,
    ),
    alignment: Alignment.center,
    child: Text(
      a.bank.characters.first,
      style: const TextStyle(
        color: LocketColors.onColor,
        fontSize: 19,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  /// Expanded card resembles a real bank card (R-051, prototype):
  /// bank-color gradient, decorative glow, glass logo, full number,
  /// balance and glass action circles.
  Widget _expandedCard(BuildContext context, int i) {
    final a = sampleAccounts[i];
    final dark = Color.lerp(a.color, LocketColors.cardShade, 0.45)!;
    return MergeSemantics(
      child: Semantics(
        button: true,
        expanded: true,
        child: LocketFocusRing(
          radius: LocketRadius.lg,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(LocketRadius.lg),
            child: InkWell(
              borderRadius: BorderRadius.circular(LocketRadius.lg),
              onTap: () => setState(() => _open = i),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(LocketRadius.lg),
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [a.color, dark],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: a.color.withValues(alpha: 0.38),
                      offset: const Offset(0, 14),
                      blurRadius: 28,
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(LocketRadius.lg),
                  child: Stack(
                    children: [
                      Positioned(
                        left: -70,
                        top: -90,
                        child: Container(
                          width: 220,
                          height: 220,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: LocketColors.onColor.withValues(alpha: 0.10),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 30,
                        bottom: -120,
                        child: Container(
                          width: 200,
                          height: 200,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: LocketColors.onColor.withValues(alpha: 0.07),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                _bankLogo(a, onColor: true),
                                const SizedBox(width: LocketSpace.x3),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'بانک ${a.bank}',
                                        style: const TextStyle(
                                          color: LocketColors.onColor,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        'سپرده کوتاه‌مدت',
                                        style: TextStyle(
                                          color: LocketColors.onColor
                                              .withValues(alpha: 0.75),
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  Icons.expand_less,
                                  color: LocketColors.onColor,
                                ),
                              ],
                            ),
                            const SizedBox(height: LocketSpace.x5),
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
                                              '${a.number.split(' ').last}'
                                        : a.number,
                                    maxLines: 1,
                                    style: const TextStyle(
                                      color: LocketColors.onColor,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: LocketSpace.x4),
                            Text(
                              'موجودی',
                              style: TextStyle(
                                color: LocketColors.onColor.withValues(
                                  alpha: 0.75,
                                ),
                                fontSize: 12.5,
                              ),
                            ),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                _hidden
                                    ? '•••••• تومان'
                                    : '${formatToman(a.balanceRial)} تومان',
                                maxLines: 1,
                                style: const TextStyle(
                                  color: LocketColors.onColor,
                                  fontSize: 27,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(height: LocketSpace.x4),
                            Row(
                              children: [
                                for (final (icon, tip) in [
                                  (Icons.visibility_outlined, 'نمایش موجودی'),
                                  (Icons.refresh, 'به‌روزرسانی'),
                                  (Icons.settings_outlined, 'تنظیمات کارت'),
                                ]) ...[
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: LocketColors.onColor.withValues(
                                        alpha: 0.18,
                                      ),
                                      border: Border.all(
                                        color: LocketColors.onColor.withValues(
                                          alpha: 0.35,
                                        ),
                                      ),
                                    ),
                                    child: Icon(
                                      icon,
                                      color: LocketColors.onColor,
                                      size: 21,
                                      semanticLabel: tip,
                                    ),
                                  ),
                                  const SizedBox(width: LocketSpace.x2),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _collapsedCard(BuildContext context, int i, bool largeText) {
    final a = sampleAccounts[i];
    return MergeSemantics(
      child: Semantics(
        button: true,
        expanded: false,
        child: LocketCard(
          onTap: () => setState(() => _open = i),
          child: Row(
            children: [
              _bankLogo(a),
              const SizedBox(width: LocketSpace.x3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'بانک ${a.bank}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'کارت •••• ${a.number.split(' ').last}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: LocketColors.textSecondary,
                      ),
                    ),
                    if (largeText)
                      Text(
                        _hidden
                            ? '•••••• تومان'
                            : '${formatToman(a.balanceRial)} تومان',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                  ],
                ),
              ),
              if (!largeText)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      _hidden ? '••••••' : formatToman(a.balanceRial),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Text(
                      'تومان',
                      style: TextStyle(
                        fontSize: 12,
                        color: LocketColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              const SizedBox(width: LocketSpace.x2),
              const Icon(Icons.expand_more, color: LocketColors.textSecondary),
            ],
          ),
        ),
      ),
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
            leading: const LocketIconChip(icon: Icons.push_pin_outlined),
            title: const Text('یادداشت نمونه'),
            subtitle: const Text('یادداشت‌ها و چک‌لیست‌ها اینجا می‌آیند'),
            trailing: const Icon(Icons.chevron_right),
          ),
        ),
        const SizedBox(height: LocketSpace.x3),
        Card(
          child: ListTile(
            onTap: () => openPlaceholder(context, 'یادآوری‌ها'),
            leading: const LocketIconChip(icon: Icons.alarm_outlined),
            title: const Text('یادآوری نمونه'),
            subtitle: const Text('سررسید قسط، تولد و بقیه یادآوری‌ها'),
            trailing: const Icon(Icons.chevron_right),
          ),
        ),
        const SizedBox(height: LocketSpace.x3),
        Card(
          child: ListTile(
            onTap: () => openPlaceholder(context, 'بدهی‌ها و چک‌ها'),
            leading: const LocketIconChip(icon: Icons.receipt_long_outlined),
            title: const Text('بدهی و چک'),
            subtitle: const Text('وضعیت و مانده هر مورد'),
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
            leading: const LocketIconChip(icon: Icons.key_outlined),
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
            leading: const LocketIconChip(icon: Icons.timer_outlined),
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
