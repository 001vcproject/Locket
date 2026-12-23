import 'package:material_ui/material_ui.dart';

import '../core/money.dart';
import '../core/theme.dart';
import '../ui/components.dart';
import 'gallery.dart';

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

  static const _pages = [
    _HomePage(),
    _AccountsPage(),
    _NotebookPage(),
    _VaultPage(),
    _MorePage(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(child: _pages[_tab]),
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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: LocketSpace.x5, bottom: LocketSpace.x3),
    child: Text(
      text,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    ),
  );
}

class _HomePage extends StatelessWidget {
  const _HomePage();
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(LocketSpace.x4),
      children: [
        const Row(
          children: [
            CircleAvatar(
              backgroundColor: LocketColors.accentSoft,
              child: Text('م', style: TextStyle(color: LocketColors.accent)),
            ),
            SizedBox(width: LocketSpace.x3),
            Text(
              'سلام، میلاد',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Spacer(),
            Icon(Icons.search),
            SizedBox(width: LocketSpace.x4),
            Icon(Icons.notifications_outlined),
          ],
        ),
        const SizedBox(height: LocketSpace.x5),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(LocketSpace.x5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'موجودی کل',
                  style: TextStyle(color: LocketColors.textSecondary),
                ),
                const SizedBox(height: LocketSpace.x2),
                Text(
                  '${formatToman(sampleTotalRial)} تومان',
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: LocketSpace.x2),
                const Text(
                  'داده نمونه است؛ داده واقعی در مرحله بعد می‌آید.',
                  style: TextStyle(color: LocketColors.textSecondary),
                ),
              ],
            ),
          ),
        ),
        const _SectionTitle('نیازمند توجه'),
        const Card(
          child: ListTile(
            leading: Icon(Icons.mark_email_unread_outlined),
            title: Text('فرستنده پیامک جدید'),
            subtitle: Text('برای شروع ردیابی، تأیید شما لازم است.'),
          ),
        ),
        const _SectionTitle('خلاصه این ماه'),
        const Card(
          child: ListTile(
            leading: Icon(Icons.bar_chart_outlined),
            title: Text('گزارش ماهانه شمسی'),
            subtitle: Text('در مرحله حسابداری کامل می‌شود.'),
          ),
        ),
      ],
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
    return ListView(
      padding: const EdgeInsets.all(LocketSpace.x4),
      children: [
        Row(
          children: [
            const Spacer(),
            IconButton(
              tooltip: _hidden ? 'نمایش مبالغ' : 'پنهان کردن مبالغ',
              icon: Icon(_hidden ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _hidden = !_hidden),
            ),
          ],
        ),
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
                          Text(
                            'بانک ${sampleAccounts[i].bank}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const Spacer(),
                          Icon(
                            _open == i ? Icons.expand_less : Icons.expand_more,
                          ),
                        ],
                      ),
                      if (_open == i) ...[
                        const SizedBox(height: LocketSpace.x4),
                        Text(
                          sampleAccounts[i].number,
                          style: const TextStyle(
                            fontSize: 17,
                            letterSpacing: 0,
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

class _NotebookPage extends StatelessWidget {
  const _NotebookPage();
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(LocketSpace.x4),
      children: const [
        Card(
          child: ListTile(
            leading: Icon(Icons.push_pin_outlined),
            title: Text('یادداشت نمونه'),
            subtitle: Text('یادداشت‌ها و چک‌لیست‌ها اینجا می‌آیند.'),
          ),
        ),
        SizedBox(height: LocketSpace.x3),
        Card(
          child: ListTile(
            leading: Icon(Icons.alarm_outlined),
            title: Text('یادآوری نمونه'),
            subtitle: Text('سررسید قسط، تولد و بقیه یادآوری‌ها.'),
          ),
        ),
        SizedBox(height: LocketSpace.x3),
        Card(
          child: ListTile(
            leading: Icon(Icons.receipt_long_outlined),
            title: Text('بدهی و چک'),
            subtitle: Text('وضعیت و مانده هر مورد.'),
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
      padding: const EdgeInsets.all(LocketSpace.x4),
      children: const [
        Card(
          child: ListTile(
            leading: Icon(Icons.key_outlined),
            title: Text('رمز نمونه'),
            subtitle: Text('••••••••'),
            trailing: Icon(Icons.copy_outlined),
          ),
        ),
        SizedBox(height: LocketSpace.x3),
        Card(
          child: ListTile(
            leading: Icon(Icons.timer_outlined),
            title: Text('کد یک‌بارمصرف'),
            subtitle: Text('••• •••'),
            trailing: Icon(Icons.copy_outlined),
          ),
        ),
      ],
    );
  }
}

class _MorePage extends StatelessWidget {
  const _MorePage();
  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.person_outline, 'پروفایل'),
      (Icons.settings_outlined, 'تنظیمات'),
      (Icons.notifications_outlined, 'اعلان‌ها'),
      (Icons.bar_chart_outlined, 'گزارش ماهانه'),
      (Icons.sms_outlined, 'فرستنده‌های پیامک'),
      (Icons.backup_outlined, 'پشتیبان و خروجی'),
      (Icons.lock_outline, 'قفل کردن'),
      (Icons.widgets_outlined, 'گالری کامپوننت‌ها'),
    ];
    return ListView(
      padding: const EdgeInsets.all(LocketSpace.x4),
      children: [
        Card(
          child: Column(
            children: [
              for (final (icon, label) in items)
                ListTile(
                  leading: Icon(icon),
                  title: Text(label),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: label == 'گالری کامپوننت‌ها'
                      ? () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const ComponentGalleryPage(),
                          ),
                        )
                      : null,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
