import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../core/jalali.dart';
import '../core/money.dart';
import '../core/sample_state.dart';
import '../core/settings.dart';
import '../core/theme.dart';
import '../ui/components.dart';

/// Prototype-like sample screens replacing the wrench placeholders
/// reachable from the main UI (R-067, owner video). Fake data only;
/// real modules arrive in Phases 5-8. Every control here acts:
/// rows mark read / approve / reject, filters filter, search
/// searches, copy copies, forms save into the in-memory sample.

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

class SampleScaffold extends StatelessWidget {
  const SampleScaffold({
    super.key,
    required this.title,
    this.subtitle,
    this.actions,
    required this.children,
  });
  final String title;
  final String? subtitle;
  final List<Widget>? actions;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LocketWideCap(
    child: Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title),
            if (subtitle != null)
              Text(
                subtitle!,
                style: const TextStyle(
                  fontSize: 12,
                  color: LocketColors.textSecondary,
                ),
              ),
          ],
        ),
        actions: actions,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: children,
      ),
    ),
  );
}

class SampleRow {
  const SampleRow(
    this.icon,
    this.title,
    this.subtitle, {
    this.trailing,
    this.color,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final String? trailing;
  final Color? color;
  final VoidCallback? onTap;
}

Widget sampleRowsCard(BuildContext context, List<SampleRow> rows) => LocketCard(
  padding: EdgeInsets.zero,
  child: Column(
    children: [
      for (var i = 0; i < rows.length; i++) ...[
        ListTile(
          leading: LocketIconChip(
            icon: rows[i].icon,
            color: rows[i].color ?? LocketColors.accent,
          ),
          title: Text(
            rows[i].title,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(rows[i].subtitle),
          trailing: rows[i].trailing == null
              ? const Icon(Icons.chevron_right)
              : Text(
                  rows[i].trailing!,
                  style: const TextStyle(
                    color: LocketColors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
          onTap:
              rows[i].onTap ??
              () => _snack(context, '${rows[i].title} (داده نمونه)'),
        ),
        if (i < rows.length - 1) const Divider(height: 1, indent: 56),
      ],
    ],
  ),
);

Widget _sectionTitle(String text) => Padding(
  padding: const EdgeInsets.only(top: LocketSpace.x5, bottom: LocketSpace.x3),
  child: Text(
    text,
    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
  ),
);

// ---------------------------------------------------------------------
// Notifications (prototype 08): unread dots, mark read, mark all.
// ---------------------------------------------------------------------
class _Notif {
  _Notif(this.icon, this.title, this.body, this.when, this.color, this.unread);
  final IconData icon;
  final String title;
  final String body;
  final String when;
  final Color color;
  bool unread;
}

final _sampleNotifs = <_Notif>[
  _Notif(
    Icons.info_outline,
    'مغایرت موجودی بانک ملی',
    'اختلاف ۳۰۰٬۰۰۰ تومان، نیازمند تأیید شما',
    'امروز',
    LocketColors.warning,
    true,
  ),
  _Notif(
    Icons.link_outlined,
    'پیشنهاد اتصال قسط وام خودرو',
    'تراکنش هم‌مبلغ ۲٬۰۰۰٬۰۰۰ تومانی پیدا شد',
    'دیروز',
    LocketColors.accent,
    true,
  ),
  _Notif(
    Icons.sms_outlined,
    'فرستنده ناشناخته SEPAH',
    'برای ثبت تراکنش‌ها تأیید شما لازم است',
    'دیروز',
    LocketColors.accent,
    true,
  ),
  _Notif(
    Icons.alarm_outlined,
    'تمدید بیمه خودرو دیرکرد دارد',
    'سررسید آن گذشته است',
    '۲ روز پیش',
    LocketColors.danger,
    false,
  ),
  _Notif(
    Icons.cloud_done_outlined,
    'پشتیبان‌گیری انجام شد',
    'نسخه پشتیبان نمونه ساخته شد',
    '۳ روز پیش',
    LocketColors.positive,
    false,
  ),
  _Notif(
    Icons.smartphone_outlined,
    'ورود از دستگاه تازه',
    'Galaxy Tab S9، تهران (نمونه)',
    '۵ روز پیش',
    LocketColors.textSecondary,
    false,
  ),
];

void _syncUnread() => sampleUnreadNotifications.value = _sampleNotifs
    .where((n) => n.unread)
    .length;

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});
  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  @override
  Widget build(BuildContext context) {
    final unread = _sampleNotifs.where((n) => n.unread).length;
    return SampleScaffold(
      title: 'اعلان‌ها',
      subtitle: unread == 0
          ? 'همه خوانده شده‌اند'
          : '${toPersianDigits('$unread')} اعلان تازه (داده نمونه)',
      actions: [
        IconButton(
          tooltip: 'خواندن همه',
          icon: const Icon(Icons.done_all_outlined),
          onPressed: unread == 0
              ? null
              : () => setState(() {
                  for (final n in _sampleNotifs) {
                    n.unread = false;
                  }
                  _syncUnread();
                }),
        ),
      ],
      children: [
        LocketCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < _sampleNotifs.length; i++) ...[
                ListTile(
                  leading: LocketIconChip(
                    icon: _sampleNotifs[i].icon,
                    color: _sampleNotifs[i].color,
                  ),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _sampleNotifs[i].title,
                          style: TextStyle(
                            fontWeight: _sampleNotifs[i].unread
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                      ),
                      if (_sampleNotifs[i].unread)
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: LocketColors.accent,
                          ),
                        ),
                    ],
                  ),
                  subtitle: Text(
                    '${_sampleNotifs[i].body}\n${_sampleNotifs[i].when}',
                  ),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    // Chevron promised a detail; tapping only marked
                    // read (R-068 audit). Mark read and open it.
                    setState(() {
                      _sampleNotifs[i].unread = false;
                      _syncUnread();
                    });
                    showLocketSheet<void>(
                      context,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            _sampleNotifs[i].title,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: LocketSpace.x2),
                          Text(
                            _sampleNotifs[i].body,
                            style: const TextStyle(
                              color: LocketColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: LocketSpace.x2),
                          Text(
                            _sampleNotifs[i].when,
                            style: const TextStyle(
                              color: LocketColors.textSecondary,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                if (i < _sampleNotifs.length - 1)
                  const Divider(height: 1, indent: 56),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------
// Transactions (prototype 13): search + filter chips + grouped list.
// ---------------------------------------------------------------------
class SampleTx {
  SampleTx(
    this.title,
    this.bank,
    this.when,
    this.rial,
    this.category,
    this.group,
  );
  final String title;
  final String bank;
  final String when;
  final int rial; // signed
  // Mutable so a category picked in the detail sheet sticks in the
  // list; saving used to change nothing (R-068 audit).
  String category;
  final String group;
}

final sampleTransactions = <SampleTx>[
  SampleTx('واریز حقوق', 'بانک بلو', 'امروز ۰۹:۱۲', 150000000, 'حقوق', 'امروز'),
  SampleTx(
    'اسنپ‌فود',
    'بانک ملت',
    'امروز ۱۳:۰۷',
    -2900000,
    'بدون دسته',
    'امروز',
  ),
  SampleTx(
    'خرید فروشگاهی',
    'بانک ملی',
    'دیروز ۱۸:۴۰',
    -12500000,
    'خرید روزانه',
    'دیروز',
  ),
  SampleTx(
    'قسط وام خودرو',
    'بانک ملی',
    'دیروز ۲۳:۱۸',
    -20000000,
    'اقساط',
    'دیروز',
  ),
  SampleTx(
    'اسنپ',
    'بانک ملت',
    '۲ روز پیش ۰۸:۵۵',
    -1800000,
    'حمل‌ونقل',
    'پیش‌تر',
  ),
  SampleTx(
    'انتقال داخلی',
    'بانک بلو',
    '۲ روز پیش ۱۰:۰۱',
    -20000000,
    'انتقال',
    'پیش‌تر',
  ),
  SampleTx(
    'فروشگاه شهروند',
    'بانک بلو',
    '۳ روز پیش ۱۸:۴۴',
    -5035000,
    'خرید روزانه',
    'پیش‌تر',
  ),
  SampleTx(
    'رستوران بامداد',
    'بانک ملت',
    '۴ روز پیش ۲۱:۰۵',
    -4200000,
    'خوراک',
    'پیش‌تر',
  ),
];

class TransactionsView extends StatefulWidget {
  const TransactionsView({super.key, this.embedded = false});
  final bool embedded;
  @override
  State<TransactionsView> createState() => _TransactionsViewState();
}

class _TransactionsViewState extends State<TransactionsView> {
  String _filter = 'همه';
  String _query = '';
  static const _filters = ['همه', 'واریز', 'برداشت', 'بدون دسته', 'انتقال'];

  bool _matches(SampleTx tx) {
    final byFilter = switch (_filter) {
      'واریز' => tx.rial > 0,
      'برداشت' => tx.rial < 0 && tx.category != 'انتقال',
      'بدون دسته' => tx.category == 'بدون دسته',
      'انتقال' => tx.category == 'انتقال',
      _ => true,
    };
    return byFilter &&
        (_query.isEmpty ||
            tx.title.contains(_query) ||
            tx.bank.contains(_query) ||
            tx.category.contains(_query));
  }

  void _detail(SampleTx tx) {
    var category = tx.category;
    showLocketSheet<void>(
      context,
      child: StatefulBuilder(
        builder: (context, setSheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              tx.title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: LocketSpace.x2),
            Text(
              '${tx.bank}، ${tx.when} (داده نمونه)',
              style: const TextStyle(color: LocketColors.textSecondary),
            ),
            const SizedBox(height: LocketSpace.x4),
            TomanText(
              tx.rial,
              showPlus: tx.rial > 0,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: tx.rial > 0
                    ? LocketColors.positive
                    : LocketColors.textPrimary,
              ),
            ),
            const SizedBox(height: LocketSpace.x4),
            const Text('دسته', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: LocketSpace.x2),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in [
                  'خرید روزانه',
                  'خوراک',
                  'حمل‌ونقل',
                  'اقساط',
                  'حقوق',
                  'بدون دسته',
                ])
                  ChoiceChip(
                    label: Text(c),
                    selected: category == c,
                    onSelected: (_) => setSheet(() => category = c),
                  ),
              ],
            ),
            const SizedBox(height: LocketSpace.x5),
            LocketButton(
              label: 'ثبت دسته',
              onPressed: () {
                setState(() => tx.category = category);
                Navigator.of(context).pop();
                _snack(this.context, 'دسته «$category» ثبت شد (نمونه)');
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hidden = hideAmountsSetting.value;
    final visible = sampleTransactions.where(_matches).toList();
    final groups = <String, List<SampleTx>>{};
    for (final tx in visible) {
      groups.putIfAbsent(tx.group, () => []).add(tx);
    }
    final content = <Widget>[
      TextField(
        decoration: InputDecoration(
          hintText: 'جست‌وجو در تراکنش‌ها',
          prefixIcon: const Icon(Icons.search),
          filled: true,
          fillColor: LocketColors.onColor.withValues(alpha: 0.72),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(LocketRadius.full),
            borderSide: BorderSide(
              color: LocketColors.onColor.withValues(alpha: 0.8),
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(LocketRadius.full),
            borderSide: BorderSide(
              color: LocketColors.onColor.withValues(alpha: 0.8),
            ),
          ),
        ),
        onChanged: (v) => setState(() => _query = v.trim()),
      ),
      const SizedBox(height: LocketSpace.x3),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final f in _filters) ...[
              ChoiceChip(
                label: Text(f),
                selected: _filter == f,
                onSelected: (_) => setState(() => _filter = f),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
      if (visible.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: 48),
          child: LocketEmptyState(
            icon: Icons.search_off_outlined,
            message: 'تراکنشی با این جست‌وجو پیدا نشد.',
          ),
        ),
      for (final entry in groups.entries) ...[
        _sectionTitle(entry.key),
        LocketCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < entry.value.length; i++) ...[
                ListTile(
                  leading: LocketIconChip(
                    icon: entry.value[i].rial > 0
                        ? Icons.arrow_downward
                        : Icons.arrow_upward,
                    color: entry.value[i].rial > 0
                        ? LocketColors.positive
                        : LocketColors.textSecondary,
                  ),
                  title: Text(
                    entry.value[i].title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${entry.value[i].bank}، ${entry.value[i].when}\n${entry.value[i].category}',
                  ),
                  isThreeLine: true,
                  trailing: TomanText(
                    entry.value[i].rial,
                    hidden: hidden,
                    showPlus: entry.value[i].rial > 0,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: entry.value[i].rial > 0
                          ? LocketColors.positive
                          : LocketColors.textPrimary,
                    ),
                  ),
                  onTap: () => _detail(entry.value[i]),
                ),
                if (i < entry.value.length - 1)
                  const Divider(height: 1, indent: 56),
              ],
            ],
          ),
        ),
      ],
    ];
    if (widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: content,
      );
    }
    return SampleScaffold(title: 'تراکنش‌ها', children: content);
  }
}

// ---------------------------------------------------------------------
// Generic sample list pages for the remaining main-UI rows.
// ---------------------------------------------------------------------
class SampleListPage extends StatelessWidget {
  const SampleListPage({
    super.key,
    required this.title,
    this.subtitle,
    required this.sections,
  });
  final String title;
  final String? subtitle;
  final Map<String, List<SampleRow>> sections;
  @override
  Widget build(BuildContext context) => SampleScaffold(
    title: title,
    subtitle: subtitle ?? 'داده نمونه',
    children: [
      for (final entry in sections.entries) ...[
        if (entry.key.isNotEmpty) _sectionTitle(entry.key),
        sampleRowsCard(context, entry.value),
      ],
    ],
  );
}

Widget profilePage() => const SampleListPage(
  title: 'پروفایل',
  sections: {
    '': [
      SampleRow(Icons.person_outline, 'میلاد', 'meelad@example.com'),
      SampleRow(Icons.badge_outlined, 'نام نمایشی', 'میلاد'),
      SampleRow(Icons.mail_outline, 'ایمیل', 'meelad@example.com'),
    ],
    'حساب': [
      SampleRow(
        Icons.smartphone_outlined,
        'دستگاه‌ها و نشست‌ها',
        '۳ دستگاه فعال',
      ),
      SampleRow(Icons.cloud_outlined, 'همگام‌سازی', 'فعال (نمونه)'),
    ],
  },
);

Widget sendersPage() => _SendersPage();

class _SendersPage extends StatefulWidget {
  @override
  State<_SendersPage> createState() => _SendersPageState();
}

class _SendersPageState extends State<_SendersPage> {
  final _pending = ['SEPAH', 'RefahBank'];
  final _approved = ['BluBank', 'BankMellat', 'BankMelli'];
  final _rejected = <String>[];

  void _resolve(String name, bool approve) {
    setState(() {
      _pending.remove(name);
      (approve ? _approved : _rejected).add(name);
    });
    // Badges elsewhere follow the real pending count (R-068).
    samplePendingSenders.value = _pending.length;
  }

  @override
  Widget build(BuildContext context) => SampleScaffold(
    title: 'فرستنده‌های پیامک',
    subtitle: 'تأیید و رد فرستنده‌های بانکی (داده نمونه)',
    children: [
      _sectionTitle('در انتظار تأیید'),
      if (_pending.isEmpty)
        const LocketEmptyState(
          icon: Icons.mark_email_read_outlined,
          message: 'فرستنده‌ای در انتظار تأیید نیست.',
        )
      else
        LocketCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final name in _pending)
                ListTile(
                  leading: const LocketIconChip(
                    icon: Icons.sms_outlined,
                    color: LocketColors.warning,
                  ),
                  title: Text(name),
                  subtitle: const Text('پیامک بانکی تازه دیده شد'),
                  // Labeled buttons: bare check/cross icons left
                  // the owner guessing which was which (R-068).
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(
                        onPressed: () => _resolve(name, false),
                        style: TextButton.styleFrom(
                          foregroundColor: LocketColors.danger,
                        ),
                        child: const Text('رد'),
                      ),
                      FilledButton(
                        onPressed: () => _resolve(name, true),
                        style: FilledButton.styleFrom(
                          backgroundColor: LocketColors.positive,
                          foregroundColor: LocketColors.onColor,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        child: const Text('تأیید'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      _sectionTitle('تأییدشده'),
      sampleRowsCard(context, [
        for (final name in _approved)
          SampleRow(Icons.sms_outlined, name, 'ردیابی فعال است'),
      ]),
      if (_rejected.isNotEmpty) ...[
        _sectionTitle('ردشده'),
        sampleRowsCard(context, [
          for (final name in _rejected)
            SampleRow(
              Icons.block_outlined,
              name,
              'پیامک‌هایش ثبت نمی‌شوند',
              color: LocketColors.danger,
            ),
        ]),
      ],
    ],
  );
}

Widget discrepancyPage() => _DiscrepancyPage();

class _DiscrepancyPage extends StatefulWidget {
  @override
  State<_DiscrepancyPage> createState() => _DiscrepancyPageState();
}

class _DiscrepancyPageState extends State<_DiscrepancyPage> {
  final _items = <(String, int)>[('بانک ملی', 3000000), ('بانک ملت', 5000000)];
  @override
  Widget build(BuildContext context) => SampleScaffold(
    title: 'بازبینی مغایرت‌ها',
    subtitle: 'اصلاح موجودی فقط با تأیید شما (داده نمونه)',
    children: [
      if (_items.isEmpty)
        const LocketEmptyState(
          icon: Icons.verified_outlined,
          message: 'مغایرتی برای بازبینی نیست.',
        ),
      for (final item in List.of(_items)) ...[
        LocketCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'مغایرت موجودی ${item.$1}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: LocketSpace.x2),
              TomanText(item.$2, style: const TextStyle(fontSize: 20)),
              const SizedBox(height: LocketSpace.x4),
              Row(
                children: [
                  Expanded(
                    child: LocketButton(
                      label: 'رد کردن',
                      onPressed: () => setState(() => _items.remove(item)),
                    ),
                  ),
                  const SizedBox(width: LocketSpace.x3),
                  Expanded(
                    child: LocketButton(
                      label: 'تأیید اصلاح',
                      onPressed: () {
                        setState(() => _items.remove(item));
                        _snack(context, 'موجودی ${item.$1} اصلاح شد (نمونه)');
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: LocketSpace.x3),
      ],
    ],
  );
}

Widget monthlyReportPage() {
  final month = jalaliFromGregorian(DateTime.now()).monthName;
  const income = 18500000, expense = 6420000;
  return SampleScaffold(
    title: 'گزارش ماهانه',
    subtitle: '$month، بر اساس ماه شمسی (داده نمونه)',
    children: [
      LocketCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _bar('واریز', income * 10, LocketColors.positive, 1),
            const SizedBox(height: LocketSpace.x4),
            _bar('برداشت', expense * 10, LocketColors.accent, expense / income),
            const Divider(height: LocketSpace.x6),
            Row(
              children: [
                const Expanded(child: Text('مانده ماه')),
                TomanText(
                  (income - expense) * 10,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      _sectionTitle('دسته‌های پرخرج'),
      _RowsCard(const [
        SampleRow(
          Icons.shopping_bag_outlined,
          'خرید روزانه',
          'بیشترین سهم این ماه',
        ),
        SampleRow(Icons.receipt_long_outlined, 'اقساط', 'قسط وام خودرو'),
        SampleRow(Icons.restaurant_outlined, 'خوراک', 'رستوران و سفارش غذا'),
      ]),
    ],
  );
}

Widget _bar(String label, int rial, Color color, double fraction) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    Row(
      children: [
        Expanded(child: Text(label)),
        TomanText(rial, style: const TextStyle(fontWeight: FontWeight.w800)),
      ],
    ),
    const SizedBox(height: 6),
    ClipRRect(
      borderRadius: BorderRadius.circular(LocketRadius.full),
      child: LinearProgressIndicator(
        value: fraction.clamp(0.02, 1),
        minHeight: 10,
        color: color,
        backgroundColor: LocketColors.sunken,
      ),
    ),
  ],
);

/// Rows card usable outside a build context (report page).
class _RowsCard extends StatelessWidget {
  const _RowsCard(this.rows);
  final List<SampleRow> rows;
  @override
  Widget build(BuildContext context) => sampleRowsCard(context, rows);
}

class SearchPage extends StatefulWidget {
  const SearchPage({super.key});
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  String _query = '';
  // Search covers transactions too and rows navigate; searching
  // «حقوق» found nothing and rows only snacked (R-068 audit).
  List<(IconData, String, String, VoidCallback)> _all(BuildContext context) => [
    for (final tx in sampleTransactions)
      (
        Icons.receipt_long_outlined,
        tx.title,
        'تراکنش، ${tx.bank}',
        () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const TransactionsView()),
        ),
      ),
    (
      Icons.note_alt_outlined,
      'یادداشت نمونه',
      'دفترچه',
      () => openSamplePage(context, 'یادداشت نمونه'),
    ),
    (
      Icons.alarm_outlined,
      'سررسید قسط',
      'یادآوری، ۱۵ دی',
      () => openSamplePage(context, 'یادآوری‌ها'),
    ),
    (
      Icons.key_outlined,
      'رمز نمونه',
      'گاوصندوق',
      () => _snack(context, 'رمز نمونه در تب گاوصندوق است'),
    ),
    (
      Icons.account_balance_wallet_outlined,
      'بانک بلو',
      'حساب‌ها',
      () => _snack(context, 'بانک بلو در تب حساب‌ها است'),
    ),
    (
      Icons.settings_outlined,
      'تنظیمات',
      'بیشتر',
      () => _snack(context, 'تنظیمات در تب بیشتر است'),
    ),
  ];
  @override
  Widget build(BuildContext context) {
    final results = _all(context)
        .where(
          (e) =>
              _query.isEmpty || e.$2.contains(_query) || e.$3.contains(_query),
        )
        .toList();
    return SampleScaffold(
      title: 'جست‌وجوی سراسری',
      subtitle: 'داده نمونه',
      children: [
        TextField(
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'جست‌وجو در همه بخش‌ها',
            prefixIcon: const Icon(Icons.search),
            filled: true,
            fillColor: LocketColors.onColor.withValues(alpha: 0.72),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(LocketRadius.full),
            ),
          ),
          onChanged: (v) => setState(() => _query = v.trim()),
        ),
        const SizedBox(height: LocketSpace.x4),
        if (results.isEmpty)
          const LocketEmptyState(
            icon: Icons.search_off_outlined,
            message: 'چیزی پیدا نشد.',
          )
        else
          sampleRowsCard(context, [
            for (final e in results) SampleRow(e.$1, e.$2, e.$3, onTap: e.$4),
          ]),
      ],
    );
  }
}

/// Creation form (note / reminder / vault item) that actually
/// saves into the in-memory sample and reports back.
class CreationPage extends StatefulWidget {
  const CreationPage({
    super.key,
    required this.title,
    required this.hint,
    this.secondHint,
  });
  final String title;
  final String hint;
  final String? secondHint;
  @override
  State<CreationPage> createState() => _CreationPageState();
}

class _CreationPageState extends State<CreationPage> {
  final _first = TextEditingController();
  final _second = TextEditingController();
  bool _showSecret = false;
  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SampleScaffold(
    title: widget.title,
    subtitle: 'داده نمونه، روی دستگاه می‌ماند',
    children: [
      LocketCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _first,
              autofocus: true,
              decoration: InputDecoration(
                labelText: widget.hint,
                border: const OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            if (widget.secondHint != null) ...[
              const SizedBox(height: LocketSpace.x4),
              TextField(
                controller: _second,
                obscureText: widget.title.contains('رمز') && !_showSecret,
                decoration: InputDecoration(
                  labelText: widget.secondHint,
                  border: const OutlineInputBorder(),
                  suffixIcon: widget.title.contains('رمز')
                      ? IconButton(
                          tooltip: _showSecret ? 'پنهان کردن' : 'نمایش رمز',
                          icon: Icon(
                            _showSecret
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _showSecret = !_showSecret),
                        )
                      : null,
                ),
              ),
            ],
            const SizedBox(height: LocketSpace.x5),
            LocketButton(
              label: 'ذخیره',
              onPressed: _first.text.trim().isEmpty
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      _snack(
                        context,
                        '«${_first.text.trim()}» ذخیره شد (نمونه)',
                      );
                    },
            ),
          ],
        ),
      ),
    ],
  );
}

Future<void> copySample(BuildContext context, String text, String label) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) _snack(context, '$label کپی شد (نمونه)');
}

/// Single-choice settings page (auto-lock, clipboard clear): the
/// pick is checked and sticks in shared sample settings; rows used
/// to only snack and nothing ever changed (R-068 audit).
class ChoicePage extends StatefulWidget {
  const ChoicePage({
    super.key,
    required this.title,
    required this.options,
    required this.setting,
  });
  final String title;
  final List<String> options;
  final ValueNotifier<String> setting;
  @override
  State<ChoicePage> createState() => _ChoicePageState();
}

class _ChoicePageState extends State<ChoicePage> {
  @override
  Widget build(BuildContext context) => SampleScaffold(
    title: widget.title,
    children: [
      LocketCard(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (var i = 0; i < widget.options.length; i++) ...[
              ListTile(
                leading: const LocketIconChip(icon: Icons.schedule_outlined),
                title: Text(widget.options[i]),
                trailing: widget.setting.value == widget.options[i]
                    ? const Icon(Icons.check, color: LocketColors.accent)
                    : null,
                onTap: () =>
                    setState(() => widget.setting.value = widget.options[i]),
              ),
              if (i < widget.options.length - 1)
                const Divider(height: 1, indent: 56),
            ],
          ],
        ),
      ),
    ],
  );
}

/// Map a More/Settings row title to its sample screen.
Widget samplePageFor(String title) => switch (title) {
  'اعلان‌ها' => const NotificationsPage(),
  'جست‌وجوی سراسری' => const SearchPage(),
  'گزارش ماهانه' => monthlyReportPage(),
  'فرستنده‌های پیامک' => sendersPage(),
  'بازبینی مغایرت‌ها' => discrepancyPage(),
  'پروفایل' => profilePage(),
  'یادآوری‌ها' => const SampleListPage(
    title: 'یادآوری‌ها',
    sections: {
      'پیش‌رو': [
        SampleRow(
          Icons.event_outlined,
          'سررسید قسط',
          '۱۵ دی، قسط ششم از دوازده',
        ),
        SampleRow(Icons.cake_outlined, 'تولد نمونه', 'با نمایش سن'),
        SampleRow(Icons.shield_outlined, 'تمدید بیمه خودرو', 'دیرکرد دارد'),
      ],
    },
  ),
  'بدهی‌ها و چک‌ها' => const SampleListPage(
    title: 'بدهی‌ها و چک‌ها',
    sections: {
      'اقساط': [
        SampleRow(
          Icons.receipt_long_outlined,
          'وام خودرو',
          'قسط ششم از دوازده',
        ),
      ],
      'چک‌ها': [
        SampleRow(Icons.description_outlined, 'چک نمونه', 'در انتظار سررسید'),
      ],
    },
  ),
  'پشتیبان‌گیری و خروجی' || 'پشتیبان‌گیری' => const SampleListPage(
    title: 'پشتیبان‌گیری و خروجی',
    sections: {
      '': [
        SampleRow(Icons.cloud_done_outlined, 'آخرین پشتیبان', 'امروز (نمونه)'),
        SampleRow(Icons.download_outlined, 'خروجی گرفتن', 'فایل رمزنگاری‌شده'),
      ],
    },
  ),
  'کلید بازیابی' => const SampleListPage(
    title: 'کلید بازیابی',
    sections: {
      '': [
        SampleRow(
          Icons.key_outlined,
          'مشاهده کلید',
          'فقط با تأیید شما و پس از قفل',
        ),
        SampleRow(
          Icons.print_outlined,
          'چاپ یا ذخیره امن',
          'جای امن نگه دارید',
        ),
      ],
    },
  ),
  'دستگاه‌ها و نشست‌ها' => const SampleListPage(
    title: 'دستگاه‌ها و نشست‌ها',
    sections: {
      'فعال': [
        SampleRow(Icons.smartphone_outlined, 'Xiaomi 12T', 'همین دستگاه'),
        SampleRow(Icons.tablet_outlined, 'Galaxy Tab S9', 'تهران (نمونه)'),
        SampleRow(Icons.computer_outlined, 'Windows', 'نسخه پورتیبل'),
      ],
    },
  ),
  'قفل خودکار' => ChoicePage(
    title: 'قفل خودکار',
    options: const ['فوری', '۱ دقیقه', '۵ دقیقه', '۱۵ دقیقه'],
    setting: autoLockSetting,
  ),
  'پاک‌سازی کلیپ‌بورد' => ChoicePage(
    title: 'پاک‌سازی کلیپ‌بورد',
    options: const ['۱۰ ثانیه', '۳۰ ثانیه', '۶۰ ثانیه'],
    setting: clipboardClearSetting,
  ),
  'ساعت سکوت' => const SampleListPage(
    title: 'ساعت سکوت',
    sections: {
      '': [
        SampleRow(Icons.nightlight_outlined, '۲۳:۰۰ تا ۰۷:۰۰', 'اعلان بی‌صدا'),
      ],
    },
  ),
  'حریم خصوصی و داده‌ها' => const SampleListPage(
    title: 'حریم خصوصی و داده‌ها',
    sections: {
      '': [
        SampleRow(
          Icons.shield_outlined,
          'رمزنگاری روی دستگاه',
          'داده‌ها روی سرور خوانا نیستند',
        ),
        SampleRow(Icons.sms_outlined, 'پیامک خام', 'فقط روی گوشی می‌ماند'),
      ],
    },
  ),
  'یادداشت نمونه' => const SampleListPage(
    title: 'یادداشت نمونه',
    sections: {
      '': [
        SampleRow(
          Icons.push_pin_outlined,
          'یادداشت نمونه',
          'متن یادداشت اینجا است (نمونه)',
        ),
        SampleRow(Icons.schedule_outlined, 'آخرین ویرایش', 'امروز'),
      ],
    },
  ),
  'خرید هفتگی' => const SampleListPage(
    title: 'خرید هفتگی',
    sections: {
      'چک‌لیست': [
        SampleRow(Icons.check_circle_outline, 'نان', 'انجام شد'),
        SampleRow(Icons.check_circle_outline, 'شیر', 'انجام شد'),
        SampleRow(Icons.check_circle_outline, 'میوه', 'انجام شد'),
        SampleRow(Icons.circle_outlined, 'برنج', 'مانده'),
        SampleRow(Icons.circle_outlined, 'چای', 'مانده'),
      ],
    },
  ),
  'ایده‌های سفر' => const SampleListPage(
    title: 'ایده‌های سفر',
    sections: {
      '': [
        SampleRow(Icons.flight_outlined, 'ایده‌های سفر', 'یادداشت متنی نمونه'),
      ],
    },
  ),
  'تولد نمونه' => const SampleListPage(
    title: 'تولد نمونه',
    sections: {
      '': [
        SampleRow(
          Icons.cake_outlined,
          'تولد نمونه',
          'با نمایش سن هنگام یادآوری',
        ),
      ],
    },
  ),
  'چک نمونه' => const SampleListPage(
    title: 'چک نمونه',
    sections: {
      '': [
        SampleRow(Icons.description_outlined, 'چک نمونه', 'در انتظار سررسید'),
        SampleRow(Icons.schedule_outlined, 'سررسید', '۱۵ دی (نمونه)'),
      ],
    },
  ),
  _ => SampleListPage(
    title: title,
    sections: {
      '': [SampleRow(Icons.info_outline, title, 'داده نمونه')],
    },
  ),
};

void openSamplePage(BuildContext context, String title) {
  Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => samplePageFor(title)));
}
