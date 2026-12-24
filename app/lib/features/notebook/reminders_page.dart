import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import 'reminders.dart';

/// Reminders list + editor (step 6.2, R-034). Grouped overdue /
/// today / upcoming / done by Tehran calendar day. Notification
/// permission is explained and requested here, never on cold
/// start; on Windows (no background scheduler yet) the page says
/// reminders are in-app only instead of pretending.
class RemindersPage extends StatefulWidget {
  const RemindersPage({super.key, this.database, this.scheduler, this.clock});

  final LocketDatabase? database;
  final ReminderScheduler? scheduler;
  final DateTime Function()? clock;

  @override
  State<RemindersPage> createState() => _RemindersPageState();
}

IconData reminderKindIcon(ReminderKind kind) => switch (kind) {
  ReminderKind.birthday => Icons.cake_outlined,
  ReminderKind.appointment => Icons.event_outlined,
  ReminderKind.anniversary => Icons.favorite_outline,
  ReminderKind.memorial => Icons.local_florist_outlined,
  ReminderKind.bill => Icons.receipt_long_outlined,
  ReminderKind.rent => Icons.home_outlined,
  ReminderKind.expiry => Icons.badge_outlined,
  ReminderKind.subscription => Icons.autorenew_outlined,
  ReminderKind.medication => Icons.medication_outlined,
  ReminderKind.carService => Icons.directions_car_outlined,
  ReminderKind.travel => Icons.flight_outlined,
  ReminderKind.followUp => Icons.call_outlined,
  ReminderKind.custom => Icons.alarm_outlined,
};

class _RemindersPageState extends State<RemindersPage> {
  Map<ReminderGroup, List<ReminderEntry>> _groups = const {};
  bool _loading = true;
  bool? _hasPermission;
  bool? _canExact;

  RemindersService? get _service => widget.database == null
      ? null
      : RemindersService(
          widget.database!,
          clock: widget.clock,
          scheduler: widget.scheduler,
        );

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final service = _service;
    if (service == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final groups = await service.grouped();
    final scheduler = service.scheduler;
    final permission = scheduler.isSupported
        ? await scheduler.hasPermission()
        : null;
    final exact = scheduler.isSupported && permission == true
        ? await scheduler.canScheduleExact()
        : null;
    if (!mounted) return;
    setState(() {
      _groups = groups;
      _hasPermission = permission;
      _canExact = exact;
      _loading = false;
    });
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openEditor(ReminderEntry? entry) async {
    final service = _service;
    if (service == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ReminderEditorPage(
          service: service,
          entry: entry,
          clock: widget.clock,
        ),
      ),
    );
    if (saved == true) await _reload();
  }

  static const _groupTitles = <ReminderGroup, String>{
    ReminderGroup.overdue: 'عقب‌افتاده',
    ReminderGroup.today: 'امروز',
    ReminderGroup.upcoming: 'پیش‌رو',
    ReminderGroup.done: 'انجام‌شده',
  };

  @override
  Widget build(BuildContext context) {
    final service = _service;
    final isEmpty = _groups.values.every((g) => g.isEmpty);
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(title: const Text('یادآوری‌ها')),
        body: ValueListenableBuilder<bool>(
          valueListenable: hideAmountsSetting,
          builder: (context, hidden, _) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              if (service != null) _permissionCard(service),
              if (_loading)
                const LocketSkeleton(height: 96)
              else if (isEmpty)
                const LocketEmptyState(
                  icon: Icons.alarm_outlined,
                  message:
                      'هنوز یادآوری نداری. تولد، قرار، قبض، دارو و هر '
                      'چیز دیگری را با دکمه زیر اضافه کن.',
                )
              else
                for (final group in ReminderGroup.values)
                  if ((_groups[group] ?? const []).isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.only(
                        top: LocketSpace.x4,
                        bottom: LocketSpace.x3,
                      ),
                      child: Text(
                        _groupTitles[group]!,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: group == ReminderGroup.overdue
                              ? LocketColors.danger
                              : null,
                        ),
                      ),
                    ),
                    for (final entry in _groups[group]!) ...[
                      _reminderCard(entry, group, hidden),
                      const SizedBox(height: LocketSpace.x3),
                    ],
                  ],
              const SizedBox(height: LocketSpace.x4),
              LocketButton(
                label: 'یادآوری جدید',
                onPressed: service == null ? null : () => _openEditor(null),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _permissionCard(RemindersService service) {
    final scheduler = service.scheduler;
    if (!scheduler.isSupported) {
      return const Padding(
        padding: EdgeInsets.only(bottom: LocketSpace.x4),
        child: LocketCard(
          child: Row(
            children: [
              LocketIconChip(icon: Icons.info_outline),
              SizedBox(width: LocketSpace.x3),
              Expanded(
                child: Text(
                  'در ویندوز یادآوری فعلاً فقط داخل برنامه دیده می‌شود '
                  'و اعلان پس‌زمینه ندارد. روی گوشی اندرویدی اعلان '
                  'سر وقت می‌آید.',
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_hasPermission == false) {
      return Padding(
        padding: const EdgeInsets.only(bottom: LocketSpace.x4),
        child: LocketCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'برای اینکه یادآوری‌ها سر وقت روی گوشی اعلان شوند، '
                'اجازه اعلان لازم است.',
              ),
              const SizedBox(height: LocketSpace.x3),
              LocketButton(
                label: 'اجازه اعلان',
                onPressed: () async {
                  await scheduler.requestPermission();
                  await service.resync();
                  await _reload();
                },
              ),
            ],
          ),
        ),
      );
    }
    if (_canExact == false) {
      return Padding(
        padding: const EdgeInsets.only(bottom: LocketSpace.x4),
        child: LocketCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'اندروید برای اعلان دقیق سر ساعت، اجازه جداگانه '
                'می‌خواهد. بدون آن یادآوری ممکن است چند دقیقه '
                'دیرتر برسد.',
              ),
              const SizedBox(height: LocketSpace.x3),
              LocketButton(
                label: 'باز کردن تنظیمات اجازه دقیق',
                kind: LocketButtonKind.secondary,
                onPressed: () => scheduler.openExactAlarmSettings(),
              ),
            ],
          ),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _reminderCard(ReminderEntry entry, ReminderGroup group, bool hidden) {
    final service = _service!;
    final done = group == ReminderGroup.done;
    return LocketCard(
      onTap: () => _openEditor(entry),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LocketIconChip(
            icon: reminderKindIcon(entry.kind),
            color: group == ReminderGroup.overdue
                ? LocketColors.danger
                : LocketColors.accent,
          ),
          const SizedBox(width: LocketSpace.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.reminder.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    decoration: done ? TextDecoration.lineThrough : null,
                    color: done ? LocketColors.textSecondary : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hidden ? entry.subtitleWithoutAmount : entry.subtitle,
                  style: const TextStyle(color: LocketColors.textSecondary),
                ),
                if (entry.reminder.snoozedUntil != null && !done)
                  Text(
                    'تعویق تا ${reminderDueLabel(entry.reminder.snoozedUntil!)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: LocketColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          if (!done) ...[
            IconButton(
              tooltip: 'انجام شد',
              icon: const Icon(Icons.check_circle_outline),
              onPressed: () async {
                await service.markDone(entry.reminder.id);
                if (mounted) _snack('انجام شد');
                await _reload();
              },
            ),
            PopupMenuButton<String>(
              tooltip: 'گزینه‌های یادآوری',
              onSelected: (action) async {
                switch (action) {
                  case 'cash':
                    await service.settleCash(entry.reminder.id);
                    if (mounted) _snack('نقدی پرداخت شد');
                  case 'snooze1h':
                    await service.snooze(
                      entry.reminder.id,
                      const Duration(hours: 1),
                    );
                    if (mounted) _snack('یک ساعت تعویق افتاد');
                  case 'snooze3h':
                    await service.snooze(
                      entry.reminder.id,
                      const Duration(hours: 3),
                    );
                    if (mounted) _snack('سه ساعت تعویق افتاد');
                  case 'edit':
                    await _openEditor(entry);
                    return;
                  case 'delete':
                    await service.delete(entry.reminder.id);
                    if (mounted) _snack('یادآوری حذف شد');
                }
                await _reload();
              },
              itemBuilder: (context) => [
                if (entry.reminder.amountToman != null)
                  const PopupMenuItem(
                    value: 'cash',
                    child: Text('پرداخت نقدی'),
                  ),
                const PopupMenuItem(
                  value: 'snooze1h',
                  child: Text('تعویق یک ساعت'),
                ),
                PopupMenuItem(value: 'snooze3h', child: Text('تعویق سه ساعت')),
                PopupMenuItem(value: 'edit', child: Text('ویرایش')),
                PopupMenuItem(value: 'delete', child: Text('حذف')),
              ],
            ),
          ] else
            IconButton(
              tooltip: 'برگرداندن',
              icon: const Icon(Icons.undo_outlined),
              onPressed: () async {
                await service.reopen(entry.reminder.id);
                await _reload();
              },
            ),
        ],
      ),
    );
  }
}

/// Create/edit one reminder: kind, title, Jalali date + Tehran
/// time, repeat, advance notice, and kind-specific fields
/// (person, birth year for age, amount in Toman).
class ReminderEditorPage extends StatefulWidget {
  const ReminderEditorPage({
    super.key,
    required this.service,
    this.entry,
    this.clock,
  });

  final RemindersService service;
  final ReminderEntry? entry;
  final DateTime Function()? clock;

  @override
  State<ReminderEditorPage> createState() => _ReminderEditorPageState();
}

class _ReminderEditorPageState extends State<ReminderEditorPage> {
  late ReminderKind _kind;
  late final TextEditingController _title;
  late final TextEditingController _person;
  late final TextEditingController _note;
  late final TextEditingController _amount;
  late final TextEditingController _birthYear;
  late int _year;
  late int _month;
  late int _day;
  late int _hour;
  late int _minute;
  late ReminderRepeat _repeat;
  late int _advanceMinutes;
  bool _saving = false;

  bool get _isNew => widget.entry == null;

  @override
  void initState() {
    super.initState();
    final r = widget.entry?.reminder;
    final now = (widget.clock?.call() ?? DateTime.now().toUtc()).add(
      tehranOffset,
    );
    final tomorrow = jalaliFromGregorian(now.add(const Duration(days: 1)));
    _kind = r == null
        ? ReminderKind.appointment
        : ReminderKind.fromName(r.kind);
    _title = TextEditingController(text: r?.title ?? '');
    _person = TextEditingController(text: r?.personName ?? '');
    _note = TextEditingController(text: r?.note ?? '');
    _amount = TextEditingController(
      text: r?.amountToman == null ? '' : '${r!.amountToman}',
    );
    _birthYear = TextEditingController(
      text: r?.birthYear == null ? '' : '${r!.birthYear}',
    );
    _year = r?.dueYear ?? tomorrow.year;
    _month = r?.dueMonth ?? tomorrow.month;
    _day = r?.dueDay ?? tomorrow.day;
    _hour = r?.dueHour ?? 9;
    _minute = r?.dueMinute ?? 0;
    _repeat = r == null
        ? _kind.defaultRepeat
        : ReminderRepeat.fromName(r.repeat);
    _advanceMinutes = r?.advanceMinutes ?? _kind.defaultAdvanceMinutes;
  }

  @override
  void dispose() {
    _title.dispose();
    _person.dispose();
    _note.dispose();
    _amount.dispose();
    _birthYear.dispose();
    super.dispose();
  }

  static int? _parseNumber(String text) {
    var s = text.trim().replaceAll('٬', '').replaceAll(',', '');
    s = s.replaceAllMapped(RegExp(r'[۰-۹]'), (m) {
      const fa = '۰۱۲۳۴۵۶۷۸۹';
      return '${fa.indexOf(m.group(0)!)}';
    });
    s = s.replaceAllMapped(RegExp(r'[٠-٩]'), (m) {
      const ar = '٠١٢٣٤٥٦٧٨٩';
      return '${ar.indexOf(m.group(0)!)}';
    });
    return int.tryParse(s);
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('عنوان یادآوری را بنویس')));
      return;
    }
    setState(() => _saving = true);
    final draft = ReminderDraft(
      kind: _kind,
      title: _title.text,
      personName: _person.text,
      note: _note.text,
      dueYear: _year,
      dueMonth: _month,
      dueDay: _day,
      dueHour: _hour,
      dueMinute: _minute,
      repeat: _repeat,
      advanceMinutes: _advanceMinutes,
      amountToman: _kind.wantsAmount ? _parseNumber(_amount.text) : null,
      birthYear: _kind == ReminderKind.birthday
          ? _parseNumber(_birthYear.text)
          : null,
    );
    if (_isNew) {
      await widget.service.create(draft);
    } else {
      await widget.service.update(widget.entry!.reminder.id, draft);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _pickDate() async {
    var year = _year;
    var month = _month;
    var day = _day;
    final picked = await showModalBottomSheet<JalaliDate>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) {
          final days = jalaliMonthDays(year, month);
          if (day > days) day = days;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'تاریخ شمسی',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: LocketSpace.x3),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      IconButton(
                        tooltip: 'سال قبل',
                        icon: const Icon(Icons.chevron_right),
                        onPressed: () => setSheetState(() => year--),
                      ),
                      Text(
                        toPersianDigits('$year'),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      IconButton(
                        tooltip: 'سال بعد',
                        icon: const Icon(Icons.chevron_left),
                        onPressed: () => setSheetState(() => year++),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: LocketSpace.x2,
                    runSpacing: LocketSpace.x2,
                    children: [
                      for (var m = 1; m <= 12; m++)
                        ChoiceChip(
                          label: Text(JalaliDate.monthNames[m - 1]),
                          selected: month == m,
                          onSelected: (_) => setSheetState(() => month = m),
                        ),
                    ],
                  ),
                  const SizedBox(height: LocketSpace.x3),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (var d = 1; d <= days; d++)
                        ChoiceChip(
                          label: Text(toPersianDigits('$d')),
                          selected: day == d,
                          onSelected: (_) => setSheetState(() => day = d),
                        ),
                    ],
                  ),
                  const SizedBox(height: LocketSpace.x4),
                  LocketButton(
                    label: 'تأیید تاریخ',
                    onPressed: () =>
                        Navigator.of(context).pop(JalaliDate(year, month, day)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _year = picked.year;
        _month = picked.month;
        _day = picked.day;
      });
    }
  }

  Widget _stepper({
    required String label,
    required int value,
    required ValueChanged<int> onChanged,
    required int minValue,
    required int maxValue,
    int step = 1,
  }) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: LocketColors.textSecondary)),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'کمتر',
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: () =>
                  onChanged(value - step < minValue ? maxValue : value - step),
            ),
            SizedBox(
              width: 44,
              child: Text(
                toPersianDigits(value.toString().padLeft(2, '0')),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              tooltip: 'بیشتر',
              icon: const Icon(Icons.add_circle_outline),
              onPressed: () =>
                  onChanged(value + step > maxValue ? minValue : value + step),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateLabel =
        '\u200f${toPersianDigits('$_day')} '
        '${JalaliDate.monthNames[_month - 1]} '
        '${toPersianDigits('$_year')}';
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isNew ? 'یادآوری جدید' : 'ویرایش یادآوری'),
          actions: [
            if (!_isNew)
              IconButton(
                tooltip: 'حذف یادآوری',
                icon: const Icon(Icons.delete_outline),
                onPressed: () async {
                  await widget.service.delete(widget.entry!.reminder.id);
                  if (context.mounted) Navigator.of(context).pop(true);
                },
              ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: LocketButton(
              label: 'ذخیره',
              loading: _saving,
              onPressed: _saving ? null : _save,
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            const Text(
              'نوع یادآوری',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: LocketSpace.x2),
            Wrap(
              spacing: LocketSpace.x2,
              runSpacing: LocketSpace.x2,
              children: [
                for (final kind in ReminderKind.values)
                  ChoiceChip(
                    avatar: Icon(reminderKindIcon(kind), size: 18),
                    label: Text(kind.label),
                    selected: _kind == kind,
                    onSelected: (_) => setState(() {
                      _kind = kind;
                      if (_isNew) {
                        _repeat = kind.defaultRepeat;
                        _advanceMinutes = kind.defaultAdvanceMinutes;
                      }
                    }),
                  ),
              ],
            ),
            const SizedBox(height: LocketSpace.x4),
            TextField(
              controller: _title,
              decoration: const InputDecoration(
                labelText: 'عنوان یادآوری',
                border: OutlineInputBorder(),
              ),
            ),
            if (_kind.wantsPerson) ...[
              const SizedBox(height: LocketSpace.x3),
              TextField(
                controller: _person,
                decoration: const InputDecoration(
                  labelText: 'نام شخص (اختیاری)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            if (_kind == ReminderKind.birthday) ...[
              const SizedBox(height: LocketSpace.x3),
              TextField(
                controller: _birthYear,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'سال تولد شمسی (برای نمایش سن)',
                  hintText: 'مثلاً ۱۳۷۵',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            if (_kind.wantsAmount) ...[
              const SizedBox(height: LocketSpace.x3),
              TextField(
                controller: _amount,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'مبلغ به تومان (اختیاری)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: LocketSpace.x4),
            LocketCard(
              onTap: _pickDate,
              child: Row(
                children: [
                  const LocketIconChip(icon: Icons.calendar_month_outlined),
                  const SizedBox(width: LocketSpace.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'تاریخ شمسی',
                          style: TextStyle(color: LocketColors.textSecondary),
                        ),
                        Text(
                          dateLabel,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
            const SizedBox(height: LocketSpace.x3),
            LocketCard(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _stepper(
                    label: 'ساعت',
                    value: _hour,
                    minValue: 0,
                    maxValue: 23,
                    onChanged: (v) => setState(() => _hour = v),
                  ),
                  _stepper(
                    label: 'دقیقه',
                    value: _minute,
                    minValue: 0,
                    maxValue: 55,
                    step: 5,
                    onChanged: (v) => setState(() => _minute = v),
                  ),
                ],
              ),
            ),
            const SizedBox(height: LocketSpace.x4),
            const Text('تکرار', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: LocketSpace.x2),
            Wrap(
              spacing: LocketSpace.x2,
              runSpacing: LocketSpace.x2,
              children: [
                for (final repeat in ReminderRepeat.values)
                  ChoiceChip(
                    label: Text(repeat.label),
                    selected: _repeat == repeat,
                    onSelected: (_) => setState(() => _repeat = repeat),
                  ),
              ],
            ),
            const SizedBox(height: LocketSpace.x4),
            const Text(
              'اعلان زودتر',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: LocketSpace.x2),
            Wrap(
              spacing: LocketSpace.x2,
              runSpacing: LocketSpace.x2,
              children: [
                for (final (minutes, label) in reminderAdvanceChoices)
                  ChoiceChip(
                    label: Text(label),
                    selected: _advanceMinutes == minutes,
                    onSelected: (_) =>
                        setState(() => _advanceMinutes = minutes),
                  ),
              ],
            ),
            const SizedBox(height: LocketSpace.x4),
            TextField(
              controller: _note,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'توضیح (اختیاری)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: LocketSpace.x3),
            const Text(
              'تاریخ‌ها شمسی و ساعت‌ها به وقت تهران‌اند.',
              style: TextStyle(fontSize: 12, color: LocketColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
