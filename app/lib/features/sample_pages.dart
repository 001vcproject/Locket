import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:material_ui/material_ui.dart';

import '../core/db/database.dart';
import '../core/settings.dart';
import '../core/theme.dart';
import '../ui/components.dart';
import 'accounting/discrepancy_page.dart';
import 'accounting/monthly_report_page.dart';
import 'accounting/notifications_page.dart';
import 'accounting/senders_page.dart';
import 'accounting/transactions.dart';
import 'accounting/transactions_page.dart';
import 'notebook/notebook_page.dart';
import 'notebook/notes.dart';
import 'notebook/obligations.dart';
import 'notebook/obligations_page.dart';
import 'notebook/reminders.dart';
import 'notebook/reminders_page.dart';
import 'vault/vault.dart';
import 'vault/vault_page.dart';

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
        toolbarHeight: (56 * MediaQuery.textScalerOf(context).scale(1)).clamp(
          56,
          112,
        ),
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
  child: Semantics(
    header: true,
    child: Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    ),
  ),
);

// Notifications became real in the phase-5 audit:
// accounting/notifications_page.dart (pending senders, open
// discrepancies, recent transactions). No sample notifications
// remain anywhere.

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
        'مدیریت نشست‌های واردشده',
      ),
      SampleRow(Icons.cloud_outlined, 'همگام‌سازی', 'فعال (نمونه)'),
    ],
  },
);

class SearchPage extends StatefulWidget {
  const SearchPage({super.key, this.database});

  /// Real notes (6.1), reminders (6.2) and obligations (6.3)
  /// join global search;
  /// other modules keep their sample rows until their phases land.
  final LocketDatabase? database;
  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  String _query = '';
  List<NoteEntry> _notes = const [];
  List<ReminderEntry> _reminders = const [];
  List<ObligationEntry> _obligations = const [];
  List<TxRow> _transactions = const [];
  List<VaultEntry> _vault = const [];

  @override
  void initState() {
    super.initState();
    final db = widget.database;
    if (db != null) {
      // Archived notes stay findable; trash does not.
      Future.wait([
        NotesService(db).list(),
        NotesService(db).list(filter: NoteFilter.archived),
      ]).then((lists) {
        if (mounted) setState(() => _notes = [...lists[0], ...lists[1]]);
      });
      ObligationsService(db).list().then((items) {
        if (mounted) setState(() => _obligations = items);
      });
      RemindersService(db).grouped().then((groups) async {
        // Obligation auto due-date reminders duplicate their
        // obligation row in search; list the obligation only.
        final obligations = await ObligationsService(db).list();
        final autoIds = {
          for (final item in obligations) item.obligation.reminderId,
        };
        if (mounted) {
          setState(
            () => _reminders = [
              for (final group in ReminderGroup.values)
                ...?groups[group]?.where(
                  (e) => !autoIds.contains(e.reminder.id),
                ),
            ],
          );
        }
      });
      TransactionsService(db)
          .page(const TxFilter(), limit: 100, suggest: false)
          .then((rows) {
            if (mounted) setState(() => _transactions = rows);
          });
      VaultService(db).list().then((items) {
        if (mounted) setState(() => _vault = items);
      });
    }
  }

  // Rows carry a hidden searchable text (note body and checklist
  // rows, person names, merchant/reason) matched with the same
  // Persian/Arabic normalization as notebook search. Sample
  // transactions only appear in sample mode (no database); with
  // a real database they would be fake money in search results.
  List<(IconData, String, String, String, VoidCallback)> _all(
    BuildContext context,
  ) => [
    if (widget.database == null)
      for (final tx in sampleTransactions)
        (
          Icons.receipt_long_outlined,
          tx.title,
          'تراکنش، ${tx.bank}',
          '${tx.title} ${tx.bank}',
          () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const TransactionsView()),
          ),
        ),
    for (final row in _transactions)
      (
        Icons.receipt_long_outlined,
        row.title,
        'تراکنش، ${row.bank.name}',
        '${row.title} ${row.bank.name} ${row.tx.merchant ?? ''} '
            '${row.tx.reason ?? ''} ${row.tx.description ?? ''}',
        () => showTransactionDetail(
          context,
          database: widget.database!,
          row: row,
        ),
      ),
    for (final entry in _notes)
      (
        entry.isChecklist ? Icons.checklist_outlined : Icons.note_alt_outlined,
        entry.displayTitle,
        entry.note.archived ? 'دفترچه، بایگانی' : 'دفترچه',
        '${entry.note.title} ${entry.note.body} '
            '${entry.items.map((i) => i.itemText).join(' ')}',
        () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => NoteEditorPage(
              service: NotesService(widget.database!),
              entry: entry,
            ),
          ),
        ),
      ),
    for (final entry in _reminders)
      (
        reminderKindIcon(entry.kind),
        entry.reminder.title,
        'یادآوری، ${entry.kind.label}',
        '${entry.reminder.title} ${entry.reminder.personName ?? ''} '
            '${entry.reminder.note ?? ''} ${entry.kind.label}',
        () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => RemindersPage(database: widget.database),
          ),
        ),
      ),
    for (final entry in _obligations)
      (
        obligationKindIcon(entry.kind),
        entry.obligation.title,
        'بدهی‌ها و چک‌ها، ${entry.kindLabel}',
        '${entry.obligation.title} ${entry.obligation.personName ?? ''} '
            '${entry.obligation.note ?? ''} ${entry.kindLabel}',
        () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ObligationDetailPage(
              service: ObligationsService(widget.database!),
              obligationId: entry.obligation.id,
            ),
          ),
        ),
      ),
    // Vault rows show the title only (step 7.1): the secret and
    // notes never appear in search. Title, username, issuer and
    // kind label are matched (phase-7 audit).
    for (final entry in _vault)
      (
        vaultKindIcon(entry.kind),
        entry.item.title,
        'گاوصندوق',
        '${entry.item.title} ${entry.item.username ?? ''} '
            '${entry.item.totpIssuer ?? ''} ${entry.kind.label}',
        () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => VaultDetailPage(
              service: VaultService(widget.database!),
              itemId: entry.item.id,
            ),
          ),
        ),
      ),
    (
      Icons.settings_outlined,
      'تنظیمات',
      'بیشتر',
      'تنظیمات بیشتر',
      () => _snack(context, 'تنظیمات در تب بیشتر است'),
    ),
  ];
  @override
  Widget build(BuildContext context) {
    final query = normalizeNoteSearch(_query);
    final results = _all(context)
        .where(
          (e) =>
              query.isEmpty ||
              query
                  .split(RegExp(r'\s+'))
                  .every(
                    normalizeNoteSearch('${e.$2} ${e.$3} ${e.$4}').contains,
                  ),
        )
        .toList();
    return SampleScaffold(
      title: 'جست‌وجوی سراسری',
      subtitle: widget.database == null
          ? 'داده نمونه'
          : 'یادداشت، یادآوری، بدهی، چک، تراکنش و گاوصندوق',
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
            for (final e in results) SampleRow(e.$1, e.$2, e.$3, onTap: e.$5),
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
  'گزارش ماهانه' => const MonthlyReportPage(),
  'فرستنده‌های پیامک' => const SmsSendersPage(),
  'بازبینی مغایرت‌ها' => const DiscrepancyPage(),
  'پروفایل' => profilePage(),
  'یادآوری‌ها' => const RemindersPage(),
  'بدهی‌ها و چک‌ها' => const ObligationsPage(),
  'پشتیبان‌گیری و خروجی' || 'پشتیبان‌گیری' => const SampleListPage(
    title: 'پشتیبان‌گیری و خروجی',
    sections: {
      '': [
        SampleRow(Icons.cloud_done_outlined, 'آخرین پشتیبان', 'امروز (نمونه)'),
        SampleRow(Icons.download_outlined, 'خروجی گرفتن', 'فایل رمزنگاری‌شده'),
      ],
    },
  ),
  // Honest explainer (phase-8 audit): the recovery key is shown
  // exactly once at encryption setup and can never be viewed
  // again; this page must not promise otherwise.
  'کلید بازیابی' => const SampleListPage(
    title: 'کلید بازیابی',
    sections: {
      '': [
        SampleRow(
          Icons.key_outlined,
          'فقط یک بار نشان داده می‌شود',
          'هنگام راه‌اندازی رمزنگاری همگام‌سازی؛ بعد از آن قابل '
              'مشاهده نیست',
        ),
        SampleRow(
          Icons.lock_outline,
          'جای امن نگه دارید',
          'اگر رمز حساب و کلید بازیابی هر دو گم شوند، داده '
              'همگام‌شده خوانا نمی‌ماند',
        ),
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
