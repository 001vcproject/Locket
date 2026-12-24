import 'package:material_ui/material_ui.dart';

import '../core/app_lock.dart';
import '../core/db/database.dart';
import '../core/settings.dart';
import '../core/settings_store.dart';
import '../core/secure_window.dart';
import '../core/theme.dart';
import '../ui/components.dart';
import 'accounting/accounts_page.dart';
import 'accounting/sender_approval.dart';
import 'home.dart';
import 'lock.dart';
import 'more.dart';
import 'sample_pages.dart';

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
    HomePage(onGoToTab: _selectTab, database: widget.database),
    AccountsPage(database: widget.database),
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
