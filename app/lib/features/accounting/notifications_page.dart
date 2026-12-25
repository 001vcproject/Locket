/// Real notifications center (phase-5 audit, R-028/R-054).
///
/// Replaces the sample notifications: everything here comes from
/// the encrypted database -- SMS senders waiting for approval,
/// open balance discrepancies, and the newest recorded
/// transactions (tapping one opens its detail sheet, where the
/// owner records the reason, R-028). The badge count is pending
/// senders + open discrepancies, kept honest by the services that
/// refresh those counters.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import 'discrepancy_page.dart';
import 'reconciliation.dart';
import 'sender_approval.dart';
import 'senders_page.dart';
import 'transactions.dart';
import '../notebook/obligations.dart';
import '../notebook/obligations_page.dart';
import '../notebook/link_suggestions_ui.dart';
import '../notebook/reminders.dart';
import '../notebook/reminders_page.dart';
import '../notebook/transaction_linking.dart';
import 'transactions_page.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, this.database});

  /// Encrypted database opened at unlock; null in sample tests.
  final LocketDatabase? database;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  List<SenderReview> _pending = const [];
  List<DiscrepancyReview> _openDiscrepancies = const [];
  List<ReminderEntry> _dueReminders = const [];
  List<ObligationEntry> _dueObligations = const [];
  List<TxRow> _recent = const [];
  List<LinkSuggestion> _linkSuggestions = const [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = widget.database;
    if (db == null) {
      setState(() => _loaded = true);
      return;
    }
    final review = await SenderApprovalService(db).review();
    final discrepancies = await ReconciliationService(db).review();
    final recent = await TransactionsService(db)
        .page(const TxFilter(), limit: 10, suggest: false);
    final reminderGroups = await RemindersService(db).grouped();
    final obligations = await ObligationsService(db).list();
    final linkSuggestions = await TransactionLinkingService(db)
        .suggestions(limit: 1000);
    final linkedReminderIds = {
      for (final item in obligations) item.obligation.reminderId,
    };
    if (!mounted) return;
    setState(() {
      _pending = review[SenderStatus.pending] ?? const [];
      _openDiscrepancies = [
        for (final item in discrepancies)
          if (item.discrepancy.status == 'open') item,
      ];
      _recent = recent;
      _dueReminders = [
        ...?reminderGroups[ReminderGroup.overdue],
        ...?reminderGroups[ReminderGroup.today],
      ].where((e) => !linkedReminderIds.contains(e.reminder.id)).toList();
      _dueObligations = [
        for (final item in obligations)
          if (!item.isSettled &&
              !item.isReturned &&
              (item.isBounced ||
                  (item.daysUntilDue != null && item.daysUntilDue! <= 7)))
            item,
      ];
      _linkSuggestions = linkSuggestions;
      _loaded = true;
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => page));
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    // One count per item needing attention: a link suggestion
    // for an already-listed due reminder/obligation is the same
    // item, not a second alert.
    final dueReminderIds = {for (final e in _dueReminders) e.reminder.id};
    final dueObligationIds = {for (final e in _dueObligations) e.obligation.id};
    final extraSuggestions = _linkSuggestions
        .where(
          (s) =>
              !dueReminderIds.contains(s.targetId) &&
              !dueObligationIds.contains(s.targetId),
        )
        .length;
    final alerts =
        _pending.length +
        _openDiscrepancies.length +
        _dueReminders.length +
        _dueObligations.length +
        extraSuggestions;
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: (56 * MediaQuery.textScalerOf(context).scale(1)).clamp(
            56,
            112,
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('اعلان‌ها'),
              Text(
                alerts == 0
                    ? 'موردی نیازمند توجه نیست'
                    : '${toPersianDigits('$alerts')} مورد نیازمند توجه',
                style: const TextStyle(
                  fontSize: 12,
                  color: LocketColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        body: !_loaded
            ? Center(
                child: Semantics(
                  label: 'در حال بارگذاری',
                  child: const CircularProgressIndicator(),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (_pending.isEmpty &&
                      _openDiscrepancies.isEmpty &&
                      _dueReminders.isEmpty &&
                      _dueObligations.isEmpty &&
                      _linkSuggestions.isEmpty &&
                      _recent.isEmpty)
                    const LocketEmptyState(
                      icon: Icons.notifications_none_outlined,
                      message:
                          'اعلانی نیست؛ فرستنده تازه، مغایرت موجودی، '
                          'یادآوری سررسیدشده و تراکنش‌های ثبت‌شده '
                          'اینجا دیده می‌شوند.',
                    ),
                  if (_pending.isNotEmpty ||
                      _openDiscrepancies.isNotEmpty ||
                      _dueReminders.isNotEmpty ||
                      _dueObligations.isNotEmpty) ...[
                    _sectionTitle('نیازمند توجه'),
                    LocketCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (final item in _pending)
                            ListTile(
                              leading: const LocketIconChip(
                                icon: Icons.sms_outlined,
                                color: LocketColors.warning,
                              ),
                              title: Text(
                                'فرستنده ناشناخته ${item.sender.senderId}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                '${bankDisplayName(item.sender.bank)}، '
                                'برای ثبت تراکنش‌ها تأیید شما لازم است',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => _open(
                                SmsSendersPage(database: widget.database),
                              ),
                            ),
                          for (final item in _openDiscrepancies)
                            ListTile(
                              leading: const LocketIconChip(
                                icon: Icons.info_outline,
                                color: LocketColors.warning,
                              ),
                              title: Text(
                                'مغایرت موجودی '
                                '${bankDisplayName(item.account.bank)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                hideAmountsSetting.value
                                    ? 'اختلاف موجودی، نیازمند تأیید شما'
                                    : 'اختلاف '
                                          '${formatToman(item.discrepancy.diffRial)} '
                                          'تومان، نیازمند تأیید شما',
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => _open(
                                DiscrepancyPage(database: widget.database),
                              ),
                            ),
                          for (final item in _dueReminders)
                            ListTile(
                              leading: LocketIconChip(
                                icon: reminderKindIcon(item.kind),
                                color: LocketColors.warning,
                              ),
                              title: Text(
                                item.reminder.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                hideAmountsSetting.value
                                    ? item.subtitleWithoutAmount
                                    : item.subtitle,
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => _open(
                                RemindersPage(database: widget.database),
                              ),
                            ),
                          for (final item in _dueObligations)
                            ListTile(
                              leading: LocketIconChip(
                                icon: obligationKindIcon(item.kind),
                                color: LocketColors.warning,
                              ),
                              title: Text(
                                item.obligation.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                hideAmountsSetting.value
                                    ? item.subtitleWithoutAmount
                                    : item.subtitle,
                              ),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => _open(
                                ObligationsPage(database: widget.database),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (_linkSuggestions.isNotEmpty) ...[
                    _sectionTitle('پیشنهاد پیوند'),
                    for (final suggestion in _linkSuggestions.take(20)) ...[
                      LinkSuggestionCard(
                        suggestion: suggestion,
                        onConfirm: () async {
                          final db = widget.database;
                          if (db == null) return;
                          final messenger = ScaffoldMessenger.of(context);
                          await TransactionLinkingService(db)
                              .confirm(suggestion);
                          messenger.showSnackBar(
                            const SnackBar(content: Text('پیوند ثبت شد')),
                          );
                          await _load();
                        },
                        onReject: () async {
                          final db = widget.database;
                          if (db == null) return;
                          await TransactionLinkingService(db)
                              .reject(suggestion);
                          await _load();
                        },
                      ),
                      const SizedBox(height: LocketSpace.x3),
                    ],
                  ],
                  if (_recent.isNotEmpty) ...[
                    _sectionTitle('تراکنش‌های اخیر'),
                    LocketCard(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          for (var i = 0; i < _recent.length; i++) ...[
                            ListTile(
                              leading: LocketIconChip(
                                icon: _recent[i].isCredit
                                    ? Icons.arrow_downward
                                    : Icons.arrow_upward,
                                color: _recent[i].isCredit
                                    ? LocketColors.positive
                                    : LocketColors.accent,
                              ),
                              title: Text(
                                _recent[i].title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                '${_recent[i].bank.name}، '
                                '${jalaliDayLabel(_recent[i].effectiveAt)}'
                                '${_recent[i].tx.reason == null ? '، دلیل ثبت نشده' : ''}',
                              ),
                              trailing: TomanText(
                                _recent[i].signedRial,
                                hidden: hideAmountsSetting.value,
                                showPlus: _recent[i].isCredit,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              onTap: () async {
                                final db = widget.database;
                                if (db == null) return;
                                await showTransactionDetail(
                                  context,
                                  database: db,
                                  row: _recent[i],
                                );
                                await _load();
                              },
                            ),
                            if (i < _recent.length - 1)
                              const Divider(height: 1, indent: 56),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(top: LocketSpace.x5, bottom: LocketSpace.x3),
    child: Text(
      text,
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
    ),
  );
}
