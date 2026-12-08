import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/utils/session_notice.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/edit_sheet.dart';
import '../../core/widgets/jalali_date_picker.dart';
import '../../core/widgets/page_header.dart';
import '../accounting/accounting_models.dart';
import '../notifications/notification_service.dart' as notifications;
import '../sms/bank_detector.dart';
import '../accounting/ledger_store.dart';
import 'dues.dart';

/// The Reminders tab: Dues (سررسیدها) — cheques, installments,
/// debts/credits and monthly bills in one list (R-115, R-127), with
/// a Jalali calendar view beside it, filters (today / this week /
/// overdue), a fixed totals header ("Pay X · Receive Y · Net Z" for
/// the pending items in the current filter) and overdue items in red.
/// Mark-as-paid posts on the linked account with the ledger's
/// double-count protection (R-126); partial payments accumulate
/// (R-127).
class RemindersPage extends StatefulWidget {
  const RemindersPage({
    super.key,
    required this.locale,
    this.syncController,
    this.duesStore,
  });

  final String locale;

  /// Present when the build has a sync configuration (R-102): the
  /// page re-reads the list whenever synchronization applies changes.
  final dynamic syncController;

  /// Injectable so tests use an in-memory backend; production uses
  /// the real store.
  final DuesStore? duesStore;

  @override
  State<RemindersPage> createState() => _RemindersPageState();
}

class _RemindersPageState extends State<RemindersPage> {
  late final DuesStore _store = widget.duesStore ?? DuesStore();
  List<Due> _dues = [];
  bool _loading = true;
  bool _calendarView = false;
  String _filter = 'all';
  DateTime _calendarMonth = DateTime.now();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final dues = await _store.load();
      if (mounted) {
        setState(() {
          _dues = dues;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
        });
        SessionNotice.showOnce(
          context,
          'syncErrorLocalRead',
          AppStrings.t('syncErrorLocalRead', widget.locale),
        );
      }
    }
  }

  List<Due> get _filtered {
    final now = DateTime.now();
    final todayStart = DateTime(
      now.year,
      now.month,
      now.day,
    ).millisecondsSinceEpoch;
    final todayEnd = todayStart + 24 * 60 * 60 * 1000 - 1;
    final weekEnd = todayStart + 7 * 24 * 60 * 60 * 1000;
    final dues = _dues.where((d) => d.isPending).toList();
    switch (_filter) {
      case 'today':
        return dues
            .where(
              (d) =>
                  d.dueDateMillis >= todayStart && d.dueDateMillis <= todayEnd,
            )
            .toList();
      case 'week':
        return dues
            .where(
              (d) =>
                  d.dueDateMillis >= todayStart && d.dueDateMillis <= weekEnd,
            )
            .toList();
      case 'overdue':
        return dues.where((d) => d.isOverdue).toList();
      default:
        return dues;
    }
  }

  /// The fixed header totals for the current filter (R-115 step B):
  /// Pay X · Receive Y · Net Z, in whole Toman.
  ({int pay, int receive, int net}) get _totals {
    var pay = 0;
    var receive = 0;
    for (final due in _filtered) {
      if (due.direction == 'pay') {
        pay += due.remainingToman;
      } else {
        receive += due.remainingToman;
      }
    }
    return (pay: pay, receive: receive, net: receive - pay);
  }

  Future<void> _markPaid(Due due) async {
    try {
      final updated = await _store.markPaid(due.id);
      // R-128: a paid due stops reminding; the zoned schedules for
      // it are cancelled. The sweep skips it too (no longer pending).
      await notifications.cancelDueReminders(updated);
      await _load();
      if (!mounted) {
        return;
      }
      // The message depends on what the mark did (R-126): a posted
      // transaction or a link into the bank's own record.
      showLocketSnackBar(
        context,
        AppStrings.t(
          updated.postedDocumentId == null ? 'duePaidPosted' : 'duePaidLinked',
          widget.locale,
        ),
      );
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(context, AppStrings.t('saveFailed', widget.locale));
      }
    }
  }

  Future<void> _partialPayment(Due due) async {
    final controller = TextEditingController();
    final saved = await showEditSheet<bool>(
      context: context,
      builder: (_) => EditBottomSheet(
        title: AppStrings.t('duePartialPayment', widget.locale),
        formKey: GlobalKey<FormState>(),
        locale: widget.locale,
        fields: [
          LocketTextField(
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(),
            label: AppStrings.t('dueAmount', widget.locale),
            hint: formatNumber(due.remainingToman, widget.locale),
          ),
        ],
        onSave: () {
          final amount =
              parseLocalizedNumber(controller.text.trim())?.round() ?? 0;
          Navigator.of(context).pop(amount > 0);
        },
      ),
    );
    if (saved != true || !mounted) {
      return;
    }
    final amount = parseLocalizedNumber(controller.text.trim())?.round() ?? 0;
    try {
      await _store.payPartial(due.id, amount.clamp(1, due.remainingToman));
      await _load();
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(context, AppStrings.t('saveFailed', widget.locale));
      }
    }
  }

  Future<void> _confirmDelete(Due due) async {
    final confirmed = await showLocketDeleteConfirm(
      context: context,
      title: AppStrings.t('deleteConfirmTitle', widget.locale),
      body: AppStrings.t('deleteConfirmBody', widget.locale),
      itemName: due.title,
      deleteLabel: AppStrings.t('delete', widget.locale),
      cancelLabel: AppStrings.t('cancel', widget.locale),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    try {
      final removed = await _store.remove(due.id);
      for (final r in removed) {
        await notifications.cancelDueReminders(r);
      }
      await _load();
      if (!mounted) {
        return;
      }
      showLocketSnackBar(
        context,
        AppStrings.t('dueDeleted', widget.locale),
        duration: const Duration(seconds: 5),
        actionLabel: AppStrings.t('undo', widget.locale),
        onAction: () {
          _store.restore(removed).then((_) => _load());
        },
      );
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(context, AppStrings.t('saveFailed', widget.locale));
      }
    }
  }

  Future<void> _openEditSheet({Due? existing}) async {
    try {
      final saved = await saveDueFromSheet(
        context: context,
        locale: widget.locale,
        store: _store,
        existing: existing,
      );
      if (!saved || !mounted) {
        return;
      }
      // R-142: no "saved" snackbar — the sheet closed and the list
      // reloaded, which is the confirmation.
      await _load();
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(context, AppStrings.t('saveFailed', widget.locale));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final width = MediaQuery.of(context).size.width;
    final pagePadding = LocketLayout.pagePaddingFor(width);
    final totals = _totals;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LocketLayout.maxContentWidth,
          ),
          child: ListView(
            padding: EdgeInsets.all(pagePadding),
            children: [
              PageHeader(
                title: AppStrings.t('reminders', locale),
                subtitle: AppStrings.t('duesSubtitle', locale),
              ),
              const SizedBox(height: LocketSpacing.md),
              // Fixed totals header (R-115 step B): Pay X · Receive
              // Y · Net Z for the pending items in the filter.
              _totalsCard(totals, locale),
              const SizedBox(height: LocketSpacing.sm),
              // Toolbar row: the List/Calendar switch on the left,
              // the one primary "New due" action on the right. The
              // old layout squeezed the switch beside a wrapping
              // chip block, so it landed mid-page on a phone.
              Row(
                children: [
                  // Icon-only segments in a fixed 96 px: the labels
                  // made the switch 332 px wide, so the toolbar
                  // overflowed a 320 px phone. The tooltips keep the
                  // List/Calendar names for screen readers and
                  // long-press.
                  SizedBox(
                    width: 96,
                    child: SegmentedButton<bool>(
                      segments: [
                        ButtonSegment(
                          value: false,
                          icon: Tooltip(
                            message: AppStrings.t('duesList', locale),
                            child: const Icon(Icons.list, size: 18),
                          ),
                        ),
                        ButtonSegment(
                          value: true,
                          icon: Tooltip(
                            message: AppStrings.t('duesCalendar', locale),
                            child: const Icon(Icons.calendar_month, size: 18),
                          ),
                        ),
                      ],
                      selected: {_calendarView},
                      showSelectedIcon: false,
                      onSelectionChanged: (selection) {
                        setState(() {
                          _calendarView = selection.first;
                        });
                      },
                    ),
                  ),
                  const Spacer(),
                  LocketPrimaryButton(
                    label: AppStrings.t('dueNew', locale),
                    icon: Icons.add,
                    onPressed: () => _openEditSheet(),
                  ),
                ],
              ),
              // Filters: one horizontally scrolling row, list mode
              // only. The old Row + Wrap broke the four chips onto
              // uneven rows on a phone; the chips never filtered the
              // calendar, so they are hidden there instead of
              // pretending to work.
              if (!_loading && !_calendarView) ...[
                const SizedBox(height: LocketSpacing.sm),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: LocketSpacing.sm,
                    children: [
                      for (final f in const ['all', 'today', 'week', 'overdue'])
                        FilterChip(
                          selected: _filter == f,
                          label: Text(
                            AppStrings.t(
                              f == 'all'
                                  ? 'dueFilterAll'
                                  : (f == 'today'
                                        ? 'dueFilterToday'
                                        : (f == 'week'
                                              ? 'dueFilterWeek'
                                              : 'dueFilterOverdue')),
                              locale,
                            ),
                          ),
                          onSelected: (_) {
                            setState(() {
                              _filter = f;
                            });
                          },
                        ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: LocketSpacing.md),
              if (_loading)
                const LocketSkeletonList()
              else if (_calendarView)
                _calendar(locale)
              else if (_filtered.isEmpty)
                LocketEmptyState(
                  icon: Icons.notifications_outlined,
                  title: AppStrings.t('reminders', locale),
                  message: AppStrings.t('duesEmptyHint', locale),
                )
              else
                ..._filtered.map(
                  (due) => Padding(
                    padding: const EdgeInsets.only(
                      bottom: LocketSpacing.cardGap,
                    ),
                    child: _dueCard(due, locale),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _totalsCard(({int pay, int receive, int net}) totals, String locale) {
    final scheme = LocketTheme.colorsOf(context);
    return LocketCard(
      child: Row(
        children: [
          Expanded(
            child: _totalCell(
              AppStrings.t('duesPayTotal', locale),
              totals.pay,
              scheme.error.color,
              locale,
              // L-4 (§5): an explicit sign on every value, so the
              // direction never leans on colour alone.
              sign: '−',
            ),
          ),
          Expanded(
            child: _totalCell(
              AppStrings.t('duesReceiveTotal', locale),
              totals.receive,
              scheme.success.color,
              locale,
              sign: '+',
            ),
          ),
          Expanded(
            child: _totalCell(
              AppStrings.t('duesNetTotal', locale),
              totals.net,
              scheme.primaryText,
              locale,
              sign: totals.net < 0 ? '−' : '+',
            ),
          ),
        ],
      ),
    );
  }

  /// One summary cell. L-4 (UI/UX audit 2026-12-07, D-157): the value
  /// carries the Toman UNIT (`formatToman`), so a bare Persian zero
  /// ("۰" — a lone dot) is never shown as if it were decoration, and
  /// an explicit [sign] prefixes every value so meaning never leans
  /// on colour alone.
  Widget _totalCell(
    String label,
    int amount,
    Color color,
    String locale, {
    required String sign,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: LocketTypography.labelMedium.copyWith(
            color: LocketTheme.colorsOf(context).onSurfaceVariant,
          ),
        ),
        const SizedBox(height: LocketSpacing.hairline),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(
            '$sign${formatToman(amount.abs(), locale)}',
            style: LocketTypography.balanceSmall.copyWith(color: color),
          ),
        ),
      ],
    );
  }

  Widget _dueCard(Due due, String locale) {
    final scheme = LocketTheme.colorsOf(context);
    final overdue = due.isOverdue;
    final incoming = due.direction == 'receive';
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(LocketRadii.medium),
                ),
                alignment: Alignment.center,
                child: Icon(
                  due.kind == 'cheque'
                      ? Icons.receipt_long
                      : due.kind == 'installment'
                      ? Icons.event_repeat
                      : due.kind == 'loan'
                      ? Icons.account_balance
                      : Icons.task_alt,
                  size: 22,
                  color: scheme.primaryText,
                ),
              ),
              const SizedBox(width: LocketSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      due.title,
                      style: LocketTypography.cardTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: LocketSpacing.hairline),
                    Text(
                      _dueSubtitle(due, locale),
                      style: LocketTypography.caption.copyWith(
                        color: overdue
                            ? scheme.error.color
                            : scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: AppStrings.t('moreActions', locale),
                onSelected: (value) {
                  if (value == 'edit') {
                    _openEditSheet(existing: due);
                  } else if (value == 'delete') {
                    _confirmDelete(due);
                  } else if (value == 'partial') {
                    _partialPayment(due);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: 'partial',
                    child: Text(AppStrings.t('duePartialPayment', locale)),
                  ),
                  PopupMenuItem(
                    value: 'edit',
                    child: Text(AppStrings.t('edit', locale)),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(AppStrings.t('delete', locale)),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: LocketSpacing.sm),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        '${incoming ? '+' : '-'}'
                        '${formatNumber(due.remainingToman, locale)}',
                        style: LocketTypography.balanceMedium.copyWith(
                          color: incoming
                              ? scheme.success.color
                              : scheme.error.color,
                        ),
                      ),
                    ),
                    if (due.partialPaidToman > 0) ...[
                      const SizedBox(height: LocketSpacing.hairline),
                      // Partial-payment progress bar (R-127).
                      LinearProgressIndicator(
                        value: due.partialPaidToman / due.amountToman,
                        minHeight: 4,
                      ),
                      const SizedBox(height: LocketSpacing.hairline),
                      Text(
                        '${formatNumber(due.partialPaidToman, locale)} / '
                        '${formatNumber(due.amountToman, locale)}',
                        style: LocketTypography.caption.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: LocketSpacing.sm),
              LocketSecondaryButton(
                label: AppStrings.t('dueMarkPaid', locale),
                icon: Icons.check,
                onPressed: () => _markPaid(due),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _dueSubtitle(Due due, String locale) {
    final parts = <String>[];
    parts.add(formatDateTimeMillis(due.dueDateMillis, locale));
    if (due.isOverdue) {
      parts.add(AppStrings.t('dueOverdue', locale));
    } else if (due.dueDateMillis <=
        DateTime.now().millisecondsSinceEpoch + 24 * 60 * 60 * 1000) {
      parts.add(AppStrings.t('dueToday', locale));
    }
    if (due.seriesIndex != null && due.seriesCount != null) {
      parts.add(
        AppStrings.t('dueSeries', locale)
            .replaceFirst('{index}', formatNumber(due.seriesIndex!, locale))
            .replaceFirst('{count}', formatNumber(due.seriesCount!, locale)),
      );
    }
    if (due.counterparty.isNotEmpty) {
      parts.add(due.counterparty);
    }
    return parts.join(' · ');
  }

  /// The Jalali calendar month grid (R-127): days with dues carry a
  /// dot; tapping a day filters the list below it to that day.
  Widget _calendar(String locale) {
    final scheme = LocketTheme.colorsOf(context);
    final monthStart = DateTime(_calendarMonth.year, _calendarMonth.month, 1);
    final daysInMonth = DateTime(
      monthStart.year,
      monthStart.month + 1,
      1,
    ).subtract(const Duration(days: 1)).day;
    // Saturday-first weeks (R-117): DateTime.weekday 7 = Saturday.
    final leadingBlanks = (monthStart.weekday % 7);
    final monthDues = _dues
        .where(
          (d) =>
              d.isPending &&
              DateTime.fromMillisecondsSinceEpoch(d.dueDateMillis)
                      .toLocal()
                      .year ==
                  monthStart.year &&
              DateTime.fromMillisecondsSinceEpoch(d.dueDateMillis)
                      .toLocal()
                      .month ==
                  monthStart.month,
        )
        .toList();
    final dayNumbersWithDues = monthDues
        .map(
          (d) =>
              DateTime.fromMillisecondsSinceEpoch(d.dueDateMillis)
                  .toLocal()
                  .day,
        )
        .toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () {
                setState(() {
                  _calendarMonth = DateTime(
                    monthStart.year,
                    monthStart.month - 1,
                    1,
                  );
                });
              },
            ),
            Expanded(
              child: Center(
                child: Text(
                  formatMonthYear(monthStart, locale),
                  style: LocketTypography.cardTitle,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: () {
                setState(() {
                  _calendarMonth = DateTime(
                    monthStart.year,
                    monthStart.month + 1,
                    1,
                  );
                });
              },
            ),
          ],
        ),
        const SizedBox(height: LocketSpacing.sm),
        LocketCard(
          child: Column(
            children: [
              Row(
                children: [
                  for (final label in const [
                    'Sa',
                    'Su',
                    'Mo',
                    'Tu',
                    'We',
                    'Th',
                    'Fr',
                  ])
                    Expanded(
                      child: Center(
                        child: Text(
                          isFaLocale(locale)
                              ? const [
                                  'ش',
                                  'ی',
                                  'د',
                                  'س',
                                  'چ',
                                  'پ',
                                  'ج',
                                ][const [
                                  'Sa',
                                  'Su',
                                  'Mo',
                                  'Tu',
                                  'We',
                                  'Th',
                                  'Fr',
                                ].indexOf(label)]
                              : label,
                          style: LocketTypography.labelSmall.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: LocketSpacing.xs),
              for (var row = 0; row < 6; row++)
                Row(
                  children: [
                    for (var col = 0; col < 7; col++)
                      Expanded(
                        child: Builder(
                          builder: (context) {
                            final day = row * 7 + col + 1 - leadingBlanks;
                            if (day < 1 || day > daysInMonth) {
                              return const SizedBox(height: 40);
                            }
                            final hasDue = dayNumbersWithDues.contains(day);
                            return SizedBox(
                              height: 40,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(
                                  LocketRadii.small,
                                ),
                                onTap: () {
                                  final selected = DateTime(
                                    monthStart.year,
                                    monthStart.month,
                                    day,
                                  );
                                  setState(() {
                                    _filter = 'all';
                                    _calendarView = false;
                                    _dayFilterMillis =
                                        selected.millisecondsSinceEpoch;
                                  });
                                },
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      toLocalizedDigits('$day', locale),
                                      style: LocketTypography.bodySmall,
                                    ),
                                    if (hasDue)
                                      Container(
                                        width: 5,
                                        height: 5,
                                        margin: const EdgeInsets.only(top: 2),
                                        decoration: BoxDecoration(
                                          // D-156: the due dot is an
                                          // accent mark, not a primary
                                          // action fill.
                                          color: scheme.primaryText,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
        if (_dayFilterMillis != null) ...[
          const SizedBox(height: LocketSpacing.md),
          LocketSectionHeader(
            title: formatDateTimeMillis(_dayFilterMillis!, locale),
          ),
          const SizedBox(height: LocketSpacing.sm),
          ...monthDues
              .where(
                (d) =>
                    DateTime.fromMillisecondsSinceEpoch(d.dueDateMillis)
                        .toLocal()
                        .day ==
                    DateTime.fromMillisecondsSinceEpoch(_dayFilterMillis!)
                        .toLocal()
                        .day,
              )
              .map(
                (due) => Padding(
                  padding: const EdgeInsets.only(bottom: LocketSpacing.cardGap),
                  child: _dueCard(due, locale),
                ),
              ),
          if (!monthDues.any(
            (d) =>
                DateTime.fromMillisecondsSinceEpoch(d.dueDateMillis)
                    .toLocal()
                    .day ==
                DateTime.fromMillisecondsSinceEpoch(_dayFilterMillis!)
                    .toLocal()
                    .day,
          ))
            Text(
              AppStrings.t('dueNoDuesOnDay', locale),
              style: LocketTypography.bodyMedium.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ],
    );
  }

  /// The selected day in the calendar view, null = none selected.
  int? _dayFilterMillis;
}

/// Opens the due add/edit sheet and saves the result (R-131 quick
/// action "New reminder"; the page's own add/edit flow shares this
/// path so there is exactly one save logic). A monthly task
/// generates its occurrences (R-127, capped at 24) and every saved
/// due gets its reminders (re)scheduled (R-128). Returns true when
/// a due was saved; returns false when the sheet was dismissed.
/// Store failures throw — the caller decides how to report them.
Future<bool> saveDueFromSheet({
  required BuildContext context,
  required String locale,
  DuesStore? store,
  Due? existing,
}) async {
  final duesStore = store ?? DuesStore();
  final saved = await showEditSheet<Due>(
    context: context,
    builder: (_) => DueEditSheet(existing: existing, locale: locale),
  );
  if (saved == null) {
    return false;
  }
  if (existing == null) {
    // A recurring task (rent, bills) generates its occurrences
    // (R-127, capped at 24); a plain due is one row.
    if (saved.recurrence == 'monthly') {
      final occurrences = generateMonthlyTaskOccurrences(
        title: saved.title,
        amountToman: saved.amountToman,
        first: DateTime.fromMillisecondsSinceEpoch(saved.dueDateMillis),
        direction: saved.direction,
        counterparty: saved.counterparty,
        linkedAccountId: saved.linkedAccountId,
        remindThreeDaysBefore: saved.remindThreeDaysBefore,
      );
      for (final due in occurrences) {
        await duesStore.add(due);
      }
    } else {
      await duesStore.add(saved);
    }
  } else {
    await duesStore.update(saved);
  }
  // R-128: (re)schedule the reminders for the saved due.
  final stored = await duesStore.load();
  final match = stored.where((d) => d.title == saved.title).toList();
  for (final d in match) {
    await notifications.scheduleDueReminders(d, locale: locale);
  }
  return true;
}

/// The add/edit sheet for one due (R-115): kind + direction, title,
/// whole-Toman amount, Jalali date picker in Persian mode, optional
/// counterparty/reference/note, optional linked account, monthly
/// recurrence for tasks. Public since Phase 4: the Dashboard's
/// "New reminder" quick action opens the same sheet (R-131).
class DueEditSheet extends StatefulWidget {
  const DueEditSheet({super.key, required this.existing, required this.locale});

  final Due? existing;
  final String locale;

  @override
  State<DueEditSheet> createState() => _DueEditSheetState();
}

class _DueEditSheetState extends State<DueEditSheet> {
  final _formKey = GlobalKey<FormState>();
  late String _kind = widget.existing?.kind ?? 'other';
  late String _direction = widget.existing?.direction ?? 'pay';
  late String _recurrence = widget.existing?.recurrence ?? 'none';
  late DateTime _dueDate = widget.existing == null
      ? DateTime.now().add(const Duration(days: 1))
      : DateTime.fromMillisecondsSinceEpoch(widget.existing!.dueDateMillis);
  late final TextEditingController _titleController = TextEditingController(
    text: widget.existing?.title ?? '',
  );
  late final TextEditingController _amountController = TextEditingController(
    text: widget.existing == null
        ? ''
        : toLocalizedDigits(
            widget.existing!.amountToman.toString(),
            widget.locale,
          ),
  );
  late final TextEditingController _counterpartyController =
      TextEditingController(text: widget.existing?.counterparty ?? '');
  late final TextEditingController _referenceController = TextEditingController(
    text: widget.existing?.reference ?? '',
  );
  late final TextEditingController _noteController = TextEditingController(
    text: widget.existing?.note ?? '',
  );
  List<BankAccount> _accounts = [];
  String _linkedAccountId = '';
  late bool _remindThreeDaysBefore =
      widget.existing?.remindThreeDaysBefore ?? false;

  @override
  void initState() {
    super.initState();
    _linkedAccountId = widget.existing?.linkedAccountId ?? '';
    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    try {
      final accounts = await LedgerStore().loadAccounts();
      if (mounted) {
        setState(() {
          _accounts = accounts;
        });
      }
    } catch (_) {
      // No accounts: the field shows "pays outside the app".
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _counterpartyController.dispose();
    _referenceController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    return EditBottomSheet(
      title: AppStrings.t(
        widget.existing == null ? 'dueNew' : 'dueEdit',
        locale,
      ),
      formKey: _formKey,
      locale: locale,
      onSave: () {
        final amount =
            parseLocalizedNumber(_amountController.text.trim())?.round() ?? 0;
        Navigator.of(context).pop(
          Due(
            id: widget.existing?.id ?? '',
            kind: _kind,
            direction: _direction,
            title: _titleController.text.trim(),
            amountToman: amount,
            dueDateMillis: DateTime(
              _dueDate.year,
              _dueDate.month,
              _dueDate.day,
            ).millisecondsSinceEpoch,
            counterparty: _counterpartyController.text.trim(),
            reference: _referenceController.text.trim(),
            note: _noteController.text.trim(),
            recurrence: _recurrence,
            linkedAccountId: _linkedAccountId,
            remindThreeDaysBefore: _remindThreeDaysBefore,
            partialPaidToman: widget.existing?.partialPaidToman ?? 0,
            createdAtMillis: widget.existing?.createdAtMillis ?? 0,
            updatedAtMillis: widget.existing?.updatedAtMillis ?? 0,
          ),
        );
      },
      fields: [
        SegmentedButton<String>(
          segments: [
            ButtonSegment(
              value: 'pay',
              label: Text(AppStrings.t('duesPay', locale)),
            ),
            ButtonSegment(
              value: 'receive',
              label: Text(AppStrings.t('duesReceive', locale)),
            ),
          ],
          selected: {_direction},
          showSelectedIcon: false,
          onSelectionChanged: (selection) {
            setState(() {
              _direction = selection.first;
            });
          },
        ),
        DropdownButtonFormField<String>(
          initialValue: _kind,
          decoration: InputDecoration(
            labelText: AppStrings.t('kind', locale),
            prefixIcon: Icon(
              Icons.category_outlined,
              size: 20,
              color: scheme.primaryText,
            ),
          ),
          items: dueKinds.map((k) {
            return DropdownMenuItem(
              value: k,
              // R-142: the map keys are capitalized ('dueKindCheque'),
              // so the kind's first letter is capitalized here — the
              // plain 'dueKind$k' lookup missed and the raw key leaked
              // into the dropdown.
              child: Text(
                AppStrings.t(
                  'dueKind${k[0].toUpperCase()}${k.substring(1)}',
                  locale,
                ),
              ),
            );
          }).toList(),
          onChanged: (value) {
            if (value != null) {
              setState(() {
                _kind = value;
              });
            }
          },
        ),
        LocketTextField(
          controller: _titleController,
          label: AppStrings.t('dueTitle', locale),
          validator: (value) {
            if ((value ?? '').trim().isEmpty) {
              return AppStrings.t('invalidAmount', locale);
            }
            return null;
          },
        ),
        LocketTextField(
          controller: _amountController,
          keyboardType: const TextInputType.numberWithOptions(),
          label: AppStrings.t('dueAmount', locale),
          validator: (value) {
            final amount = parseLocalizedNumber(value?.trim() ?? '');
            if (amount == null || amount <= 0) {
              return AppStrings.t('invalidAmount', locale);
            }
            return null;
          },
        ),
        // The date field: Jalali picker in Persian mode, Gregorian in
        // English (R-117). Read-only field; tap opens the picker.
        InkWell(
          borderRadius: BorderRadius.circular(LocketRadii.medium),
          onTap: () async {
            final picked = await showLocketDatePicker(
              context: context,
              initialDate: _dueDate,
              locale: locale,
            );
            if (picked != null) {
              setState(() {
                _dueDate = picked;
              });
            }
          },
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: AppStrings.t('dueDate', locale),
              prefixIcon: Icon(
                Icons.event_outlined,
                size: 20,
                color: scheme.primaryText,
              ),
            ),
            child: Text(
              formatDateTimeMillis(
                DateTime(
                  _dueDate.year,
                  _dueDate.month,
                  _dueDate.day,
                ).millisecondsSinceEpoch,
                locale,
              ),
            ),
          ),
        ),
        if (_kind == 'task')
          CheckboxListTile(
            value: _recurrence == 'monthly',
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(
              AppStrings.t('dueRecurring', locale),
              style: LocketTypography.bodyMedium,
            ),
            onChanged: (value) {
              setState(() {
                _recurrence = (value ?? false) ? 'monthly' : 'none';
              });
            },
          ),
        // R-142 (R-D9, D-160): the −3 d reminder is a per-due opt-in
        // now (default off); the default schedule is day-before +
        // morning-of only.
        CheckboxListTile(
          value: _remindThreeDaysBefore,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(
            AppStrings.t('dueRemindThreeDaysBefore', locale),
            style: LocketTypography.bodyMedium,
          ),
          onChanged: (value) {
            setState(() {
              _remindThreeDaysBefore = value ?? false;
            });
          },
        ),
        LocketTextField(
          controller: _counterpartyController,
          label: AppStrings.t('dueCounterparty', locale),
        ),
        if (_kind == 'cheque')
          LocketTextField(
            controller: _referenceController,
            keyboardType: TextInputType.number,
            label: AppStrings.t('dueReference', locale),
          ),
        LocketTextField(
          controller: _noteController,
          label: AppStrings.t('dueNote', locale),
        ),
        if (_accounts.isNotEmpty)
          DropdownButtonFormField<String>(
            initialValue: _linkedAccountId.isEmpty ? null : _linkedAccountId,
            decoration: InputDecoration(
              labelText: AppStrings.t('dueLinkedAccount', locale),
              prefixIcon: Icon(
                Icons.account_balance_outlined,
                size: 20,
                color: scheme.primaryText,
              ),
            ),
            items: [
              DropdownMenuItem<String>(
                value: '',
                child: Text(AppStrings.t('dueNotLinked', locale)),
              ),
              for (final account in _accounts)
                DropdownMenuItem<String>(
                  value: account.id,
                  child: Text(bankDisplayName(account.bankName, locale)),
                ),
            ],
            onChanged: (value) {
              setState(() {
                _linkedAccountId = value ?? '';
              });
            },
          ),
      ],
    );
  }
}
