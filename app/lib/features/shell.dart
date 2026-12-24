import 'package:material_ui/material_ui.dart';

import '../core/app_lock.dart';
import '../core/db/database.dart';
import '../core/money.dart';
import '../core/sample_state.dart';
import '../core/settings.dart';
import '../core/settings_store.dart';
import '../core/secure_window.dart';
import '../core/theme.dart';
import '../ui/components.dart';
import 'accounting/sender_approval.dart';
import 'accounting/senders_page.dart';
import 'home.dart';
import 'lock.dart';
import 'more.dart';
import 'sample_pages.dart';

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
  SampleAccount('بلو', '6219 8619 0000 0001', 284500000, LocketColors.bankBlu),
  SampleAccount(
    'ملت',
    '6104 3378 0000 0002',
    166500000,
    LocketColors.bankMellat,
  ),
  SampleAccount('ملی', '6037 9919 0000 0003', 50150000, LocketColors.bankMelli),
];

int get sampleTotalRial =>
    sampleAccounts.fold(0, (sum, a) => sum + a.balanceRial);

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
  DateTime? _backgroundedAt;
  bool _locking = false;
  AutoLockOption _autoLock = AutoLockOption.fiveMinutes;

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
    }
  }

  void _autoLockChanged() {
    _autoLock = AutoLockOption.fromLabel(autoLockSetting.value);
    widget.lockService?.setAutoLockOption(_autoLock);
  }

  /// Auto-lock (step 4.3): immediate locks as soon as the app leaves
  /// the foreground; timed options lock on resume once the elapsed
  /// background time reaches the chosen duration. Locking closes
  /// the encrypted database.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _backgroundedAt ??= DateTime.now();
        if (_autoLock.duration == Duration.zero) _lockNow();
      case AppLifecycleState.resumed:
        final since = _backgroundedAt;
        _backgroundedAt = null;
        if (since != null &&
            DateTime.now().difference(since) >= _autoLock.duration) {
          _lockNow();
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        break;
    }
  }

  Future<void> _lockNow() async {
    if (_locking || !mounted) return;
    _locking = true;
    await SettingsPersistence.flush();
    SettingsPersistence.detach();
    await widget.database?.close();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => PinLockPage(lockService: widget.lockService),
      ),
    );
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
    autoLockSetting.removeListener(_autoLockChanged);
    WidgetsBinding.instance.removeObserver(this);
    if (_vaultSecure) SecureWindow.release();
    super.dispose();
  }

  List<Widget> get _pages => [
    HomePage(
      totalRial: sampleTotalRial,
      onGoToTab: _selectTab,
      database: widget.database,
    ),
    _AccountsPage(database: widget.database),
    const _NotebookPage(),
    const _VaultPage(),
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

class _AccountsPage extends StatefulWidget {
  const _AccountsPage({this.database});

  final LocketDatabase? database;
  @override
  State<_AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<_AccountsPage> {
  int _open = 0; // Accordion: exactly one card expanded (R-051).
  bool _showTransactions = false;
  bool _refreshing = false;
  String _lastUpdate = 'آخرین به‌روزرسانی: امروز ۰۹:۴۱';

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    setState(() {
      _refreshing = false;
      _lastUpdate = 'آخرین به‌روزرسانی: همین حالا (نمونه)';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('موجودی‌ها به‌روز شدند (داده نمونه)')),
    );
  }

  // Card settings persist per bank within the session; local sheet
  // variables reset every open (R-068 audit).
  final _cardNotify = <String, bool>{};
  final _cardCounted = <String, bool>{};

  void _cardSettings(SampleAccount a) {
    var notify = _cardNotify[a.bank] ?? true;
    var counted = _cardCounted[a.bank] ?? true;
    showLocketSheet<void>(
      context,
      child: StatefulBuilder(
        builder: (context, setSheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'تنظیمات بانک ${a.bank}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: LocketSpace.x3),
            SwitchListTile(
              secondary: const LocketIconChip(
                icon: Icons.notifications_outlined,
              ),
              title: const Text('اعلان تراکنش'),
              subtitle: const Text('برای هر پیامک تازه'),
              value: notify,
              onChanged: (v) =>
                  setSheet(() => notify = _cardNotify[a.bank] = v),
            ),
            SwitchListTile(
              secondary: const LocketIconChip(icon: Icons.bar_chart_outlined),
              title: const Text('شمارش در موجودی کل'),
              value: counted,
              onChanged: (v) =>
                  setSheet(() => counted = _cardCounted[a.bank] = v),
            ),
            ListTile(
              leading: const LocketIconChip(icon: Icons.receipt_long_outlined),
              title: const Text('مشاهده تراکنش‌ها'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).pop();
                setState(() => _showTransactions = true);
              },
            ),
            ListTile(
              leading: const LocketIconChip(icon: Icons.sms_outlined),
              title: const Text('فرستنده پیامک'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(this.context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SmsSendersPage(database: widget.database),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  // Eye state is shared app-wide (hideAmountsSetting) so Home does
  // not leak the amounts Accounts just hid (audit).
  bool get _hidden => hideAmountsSetting.value;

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
                      child: InkWell(
                        borderRadius: BorderRadius.circular(LocketRadius.full),
                        onTap: () => setState(() => _showTransactions = false),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: _showTransactions
                                ? Colors.transparent
                                : LocketColors.onColor,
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
                    ),
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(LocketRadius.full),
                        onTap: () => setState(() => _showTransactions = true),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOutCubic,
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: _showTransactions
                                ? LocketColors.onColor
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(
                              LocketRadius.full,
                            ),
                          ),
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
                    setState(() => hideAmountsSetting.value = !_hidden),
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
                tooltip: 'اعلان‌ها',
                icon: Badge(
                  isLabelVisible: sampleUnreadNotifications.value > 0,
                  label: Text(
                    toPersianDigits('${sampleUnreadNotifications.value}'),
                  ),
                  child: const Icon(Icons.notifications_outlined),
                ),
                onPressed: () => openSamplePage(context, 'اعلان‌ها'),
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
                child: TomanText(
                  sampleTotalRial,
                  hidden: _hidden,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: LocketSpace.x3),
        if (_showTransactions)
          const TransactionsView(embedded: true)
        else ...[
          for (var i = 0; i < sampleAccounts.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: LocketSpace.x3),
              // Accordion glides open/closed instead of snapping
              // (R-068 animation audit).
              child: AnimatedSize(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 300),
                curve: Curves.easeInOutCubic,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  child: _open == i
                      ? KeyedSubtree(
                          key: const ValueKey('open'),
                          child: _expandedCard(context, i),
                        )
                      : KeyedSubtree(
                          key: const ValueKey('closed'),
                          child: _collapsedCard(context, i, largeText),
                        ),
                ),
              ),
            ),
          // Recent transactions fill the dead empty half-screen the
          // owner video showed under the cards (R-067).
          Padding(
            padding: const EdgeInsets.only(
              top: LocketSpace.x2,
              bottom: LocketSpace.x3,
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'تراکنش‌های اخیر',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _showTransactions = true),
                  child: const Text('همه'),
                ),
              ],
            ),
          ),
          LocketCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < 3; i++) ...[
                  ListTile(
                    leading: LocketIconChip(
                      icon: sampleTransactions[i].rial > 0
                          ? Icons.arrow_downward
                          : Icons.arrow_upward,
                      color: sampleTransactions[i].rial > 0
                          ? LocketColors.positive
                          : LocketColors.textSecondary,
                    ),
                    title: Text(sampleTransactions[i].title),
                    subtitle: Text(
                      '${sampleTransactions[i].bank}، ${sampleTransactions[i].when}',
                    ),
                    trailing: TomanText(
                      sampleTransactions[i].rial,
                      hidden: _hidden,
                      showPlus: sampleTransactions[i].rial > 0,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: sampleTransactions[i].rial > 0
                            ? LocketColors.positive
                            : LocketColors.textPrimary,
                      ),
                    ),
                    onTap: () => setState(() => _showTransactions = true),
                  ),
                  if (i < 2) const Divider(height: 1, indent: 56),
                ],
              ],
            ),
          ),
        ],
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
                              child: TomanText(
                                a.balanceRial,
                                hidden: _hidden,
                                style: const TextStyle(
                                  color: LocketColors.onColor,
                                  fontSize: 27,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _lastUpdate,
                              style: TextStyle(
                                color: LocketColors.onColor.withValues(
                                  alpha: 0.75,
                                ),
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: LocketSpace.x4),
                            Row(
                              children: [
                                _cardButton(
                                  _hidden
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  _hidden
                                      ? 'نمایش موجودی'
                                      : 'پنهان کردن موجودی',
                                  () => setState(
                                    () => hideAmountsSetting.value = !_hidden,
                                  ),
                                ),
                                const SizedBox(width: LocketSpace.x2),
                                _cardButton(
                                  Icons.refresh,
                                  'به‌روزرسانی',
                                  _refresh,
                                  spinning: _refreshing,
                                ),
                                const SizedBox(width: LocketSpace.x2),
                                _cardButton(
                                  Icons.settings_outlined,
                                  'تنظیمات کارت',
                                  () => _cardSettings(a),
                                ),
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

  Widget _cardButton(
    IconData icon,
    String tip,
    VoidCallback onPressed, {
    bool spinning = false,
  }) => Container(
    width: 48,
    height: 48,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: LocketColors.onColor.withValues(alpha: 0.18),
      border: Border.all(color: LocketColors.onColor.withValues(alpha: 0.35)),
    ),
    child: IconButton(
      tooltip: tip,
      onPressed: onPressed,
      icon: spinning
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: LocketColors.onColor,
              ),
            )
          : Icon(icon, color: LocketColors.onColor, size: 21),
    ),
  );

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
                      TomanText(
                        a.balanceRial,
                        hidden: _hidden,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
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
    // No large repeated section title on main tabs (R-051).
    // Sample lists instead of wrench placeholders (R-067).
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        // Notebook rows open their own note, not reminders/snack
        // (R-068 audit: «یادداشت نمونه» landed on reminders).
        sampleRowsCard(context, [
          SampleRow(
            Icons.push_pin_outlined,
            'یادداشت نمونه',
            'یادداشت‌ها و چک‌لیست‌ها اینجا می‌آیند',
            onTap: () => openSamplePage(context, 'یادداشت نمونه'),
          ),
          SampleRow(
            Icons.checklist_outlined,
            'خرید هفتگی',
            'چک‌لیست نمونه، ۳ از ۵ انجام شده',
            onTap: () => openSamplePage(context, 'خرید هفتگی'),
          ),
          SampleRow(
            Icons.note_alt_outlined,
            'ایده‌های سفر',
            'یادداشت متنی نمونه',
            onTap: () => openSamplePage(context, 'ایده‌های سفر'),
          ),
        ]),
        const SizedBox(height: LocketSpace.x4),
        sampleRowsCard(context, [
          SampleRow(
            Icons.alarm_outlined,
            'یادآوری نمونه',
            'سررسید قسط، تولد و بقیه یادآوری‌ها',
            onTap: () => openSamplePage(context, 'یادآوری‌ها'),
          ),
          SampleRow(
            Icons.cake_outlined,
            'تولد نمونه',
            'با نمایش سن هنگام یادآوری',
            onTap: () => openSamplePage(context, 'تولد نمونه'),
          ),
        ]),
        const SizedBox(height: LocketSpace.x4),
        sampleRowsCard(context, [
          SampleRow(
            Icons.receipt_long_outlined,
            'بدهی و چک',
            'وضعیت و مانده هر مورد',
            onTap: () => openSamplePage(context, 'بدهی‌ها و چک‌ها'),
          ),
          SampleRow(
            Icons.description_outlined,
            'چک نمونه',
            'در انتظار سررسید',
            onTap: () => openSamplePage(context, 'چک نمونه'),
          ),
        ]),
        const SizedBox(height: LocketSpace.x4),
        LocketButton(
          label: 'یادداشت جدید',
          kind: LocketButtonKind.secondary,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const CreationPage(
                title: 'یادداشت جدید',
                hint: 'عنوان یادداشت',
                secondHint: 'متن یادداشت',
              ),
            ),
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
        Card(
          child: ListTile(
            onTap: () => _vaultDetail(context, 'رمز نمونه', 'sample-pass'),
            leading: const LocketIconChip(icon: Icons.key_outlined),
            title: const Text('رمز نمونه'),
            // Masked secret is announced as hidden, not as a
            // string of bullets (design system 12, audit).
            subtitle: Semantics(
              label: 'رمز پنهان است',
              child: const ExcludeSemantics(child: Text('••••••••')),
            ),
            trailing: LocketFocusRing(
              radius: LocketRadius.full,
              child: IconButton(
                tooltip: 'کپی رمز',
                icon: const Icon(Icons.copy_outlined),
                onPressed: () => copySample(context, 'sample-pass', 'رمز'),
              ),
            ),
          ),
        ),
        const SizedBox(height: LocketSpace.x3),
        Card(
          child: ListTile(
            onTap: () => _vaultDetail(context, 'کد یک‌بارمصرف', '123 456'),
            leading: const LocketIconChip(icon: Icons.timer_outlined),
            title: const Text('کد یک‌بارمصرف'),
            subtitle: Semantics(
              label: 'کد پنهان است',
              child: const ExcludeSemantics(child: Text('••• •••')),
            ),
            trailing: LocketFocusRing(
              radius: LocketRadius.full,
              child: IconButton(
                tooltip: 'کپی کد یک‌بارمصرف',
                icon: const Icon(Icons.copy_outlined),
                onPressed: () => copySample(context, '123456', 'کد'),
              ),
            ),
          ),
        ),
        const SizedBox(height: LocketSpace.x3),
        Card(
          child: ListTile(
            onTap: () => _vaultDetail(context, 'توکن نمونه', 'sample-token'),
            leading: const LocketIconChip(icon: Icons.token_outlined),
            title: const Text('توکن نمونه'),
            subtitle: Semantics(
              label: 'توکن پنهان است',
              child: const ExcludeSemantics(child: Text('••••••••••••')),
            ),
            trailing: LocketFocusRing(
              radius: LocketRadius.full,
              child: IconButton(
                tooltip: 'کپی توکن',
                icon: const Icon(Icons.copy_outlined),
                onPressed: () => copySample(context, 'sample-token', 'توکن'),
              ),
            ),
          ),
        ),
        const SizedBox(height: LocketSpace.x3),
        Card(
          child: ListTile(
            onTap: () =>
                _vaultDetail(context, 'ایمیل کاری', 'sample-mail-pass'),
            leading: const LocketIconChip(icon: Icons.mail_outline),
            title: const Text('ایمیل کاری'),
            subtitle: Semantics(
              label: 'رمز پنهان است',
              child: const ExcludeSemantics(child: Text('••••••••••')),
            ),
            trailing: LocketFocusRing(
              radius: LocketRadius.full,
              child: IconButton(
                tooltip: 'کپی رمز ایمیل کاری',
                icon: const Icon(Icons.copy_outlined),
                onPressed: () =>
                    copySample(context, 'sample-mail-pass', 'رمز ایمیل کاری'),
              ),
            ),
          ),
        ),
        const SizedBox(height: LocketSpace.x4),
        // Vault/notebook were half-empty with no way to add from the
        // tab itself (R-068 audit).
        LocketButton(
          label: 'افزودن رمز جدید',
          kind: LocketButtonKind.secondary,
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const CreationPage(
                title: 'رمز جدید',
                hint: 'نام سرویس',
                secondHint: 'رمز عبور',
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _vaultDetail(BuildContext context, String title, String secret) {
    var revealed = false;
    showLocketSheet<void>(
      context,
      child: StatefulBuilder(
        builder: (context, setSheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: LocketSpace.x4),
            Row(
              children: [
                Expanded(
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      revealed ? secret : '••••••••',
                      style: const TextStyle(fontSize: 18),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: revealed ? 'پنهان کردن' : 'نمایش',
                  icon: Icon(
                    revealed
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                  onPressed: () => setSheet(() => revealed = !revealed),
                ),
                IconButton(
                  tooltip: 'کپی',
                  icon: const Icon(Icons.copy_outlined),
                  onPressed: () => copySample(context, secret, title),
                ),
              ],
            ),
            const SizedBox(height: LocketSpace.x3),
            const Text(
              'داده نمونه است؛ مقدار واقعی در فاز گاوصندوق ذخیره می‌شود.',
              style: TextStyle(color: LocketColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
