import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';import '../../core/utils/format.dart';
import '../../core/utils/session_notice.dart';
import '../sms/bank_detector.dart';
import 'bank_account_card.dart';
import 'ledger_store.dart';

/// History of one bank account, read only from its ledger documents
/// (R-039). Newest first; each row shows the document kind, the signed
/// amount, the stated bank balance when the document has one, and the
/// date. Opening, transaction and adjustment documents are told apart
/// by icon, label and tone — never by colour alone (R-052 section H).
class AccountHistoryPage extends StatefulWidget {
  const AccountHistoryPage({
    super.key,
    required this.account,
    required this.locale,
    this.ledgerStore,
  });

  final BankAccount account;
  final String locale;

  /// Injectable for tests; defaults to the real store.
  final LedgerStore? ledgerStore;

  @override
  State<AccountHistoryPage> createState() => _AccountHistoryPageState();
}

class _AccountHistoryPageState extends State<AccountHistoryPage> {
  List<LedgerDocument> _documents = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final store = widget.ledgerStore ?? LedgerStore();
    try {
      final docs = await store.documentsForAccount(widget.account.id);
      if (mounted) {
        setState(() {
          _documents = docs;
        });
      }
    } catch (_) {
      // C-01: corrupt stored data throws; an empty history would
      // hide real transactions.
      if (mounted) {
        SessionNotice.showOnce(
          context,
          'syncErrorLocalRead',
          AppStrings.t('syncErrorLocalRead', widget.locale),
        );
      }
    }
  }

  String _formatDate(int millis) {
    return formatDateTimeMillis(millis, widget.locale);
  }

  String _kindLabel(String kind) {
    return AppStrings.t(kind, widget.locale);
  }

  IconData _kindIcon(String kind) {
    switch (kind) {
      case 'opening':
        return Icons.flag_outlined;
      case 'adjustment':
        return Icons.tune;
      case 'transaction':
      default:
        return Icons.receipt_long_outlined;
    }
  }

  /// Signed amount: an explicit sign character plus the full Toman
  /// formatting, so direction never depends on colour alone. Bold
  /// (R-093): the amount is a heavy 20 px numeral, colour-blocked
  /// green for money in and red for money out.
  Widget _amountText(int amount, LocketColorScheme colors) {
    // Semantic colours (D-052): a loss is the muted error colour, a
    // gain the muted success colour — never a module colour.
    final color = amount < 0 ? colors.error.color : colors.success.color;
    final sign = amount < 0 ? '−' : '+';
    final digits = formatToman(amount.abs(), widget.locale);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(
        '$sign$digits',
        style: LocketTypography.balanceSmall.copyWith(color: color),
        maxLines: 1,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('history', locale)),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LocketLayout.maxContentWidth,
          ),
          child: _documents.isEmpty
              ? Center(
                  child: SingleChildScrollView(
                    child: LocketEmptyState(
                      icon: Icons.receipt_long,
                      tone: LocketEmptyStateTone.neutral,
                      title: AppStrings.t('noHistory', locale),
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(LocketSpacing.pagePadding),
                  itemCount: _documents.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      // Account identity header: which account this
                      // history belongs to, and its current balance.
                      // A flat Design System card with an accent icon
                      // tile (R-093), like every other card in the
                      // app, and a heavy 24 px balance.
                      return Padding(
                        padding: const EdgeInsets.only(
                          bottom: LocketSpacing.cardGap,
                        ),
                        child: LocketCard(
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer,
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  Icons.account_balance,
                                  color: scheme.primaryText,
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: LocketSpacing.md),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      widget.account.bankName.isEmpty
                                          ? '··· ${AppStrings.t('notRegistered', locale)}'
                                          : bankDisplayName(
                                              widget.account.bankName,
                                              locale,
                                            ),
                                      style: LocketTypography.cardTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: LocketSpacing.hairline),
                                    Text(
                                      widget.account.cardNumber.isEmpty
                                          ? '··· ${AppStrings.t('notRegistered', locale)}'
                                          : maskNumber(
                                              widget.account.cardNumber,
                                              locale,
                                            ),
                                      style: LocketTypography.caption
                                          .copyWith(
                                        color:
                                            scheme.onSurfaceVariant,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              // Flexible + FittedBox: a large balance
                              // scales down instead of squeezing the
                              // account identity out of the row.
                              Flexible(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      AppStrings.t(
                                          'currentBalance', locale),
                                      style:
                                          LocketTypography.caption.copyWith(
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(height: LocketSpacing.hairline),
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: AlignmentDirectional
                                          .centerEnd,
                                      child: Text(
                                        formatToman(
                                          widget.account.balanceToman,
                                          locale,
                                        ),
                                        style:
                                            LocketTypography.balanceMedium,
                                        maxLines: 1,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    final doc = _documents[index - 1];
                    // One document row: the Design System list row with
                    // a neutral icon tile. Opening, transaction and
                    // adjustment documents are told apart by icon,
                    // label and the signed amount — never by a coloured
                    // avatar, so the kind never depends on colour.
                    // M-2 (UI/UX audit 2026-12-07, D-157): the row
                    // title is the transaction's own DESCRIPTION when
                    // one exists (the merchant or the text the owner
                    // typed) — two same-day transactions were
                    // indistinguishable before, both reading
                    // "Transaction" + date. The date keeps the
                    // subtitle line it always had (the one-line guard
                    // at 320 px, U-N02), and the kind label moves to
                    // the detail lines when they would otherwise be
                    // empty, so the kind still reads as text and not
                    // only as the row icon.
                    final description = doc.description.trim();
                    final kind = _kindLabel(doc.kind);
                    final title = description.isEmpty
                        ? kind
                        : description;
                    final subtitle = _formatDate(doc.createdAtMillis);
                    // R-088: the stated balance and the reason share
                    // the detail lines (two lines at most): the
                    // reason is stored exactly as typed, so it is
                    // shown verbatim, never reformatted.
                    final detailLines = <String>[];
                    if (doc.statedBalanceToman != null) {
                      detailLines.add(
                        '${AppStrings.t('statedBalance', locale)}: '
                        '${formatToman(doc.statedBalanceToman!, locale)}',
                      );
                    }
                    if (doc.reason.isNotEmpty) {
                      detailLines.add(
                        '${AppStrings.t('reason', locale)}: ${doc.reason}',
                      );
                    }
                    if (description.isNotEmpty && detailLines.isEmpty) {
                      detailLines.add(kind);
                    }
                    final subtitleDetail = detailLines.isEmpty
                        ? null
                        : detailLines.join('\n');
                    return LayoutBuilder(
                      builder: (context, constraints) {
                        // U-N02: at 320 px the 110 px amount slot left
                        // only 82 px for the text column, so the
                        // "Transaction" title ellipsized and the date
                        // wrapped to two lines. On a narrow card the
                        // slot drops to 92 px (the amount scales down
                        // inside it through its FittedBox and stays
                        // fully visible) and the row padding drops to
                        // 12 px in LocketListRow, so the text column
                        // grows to 108 px: the title (85 px) and the
                        // date (97 px) both fit on one line. At 390 px
                        // and wider the slot stays 110 px.
                        final amountMaxWidth =
                            constraints.maxWidth < 340 ? 92.0 : 110.0;
                        return Padding(
                          padding: const EdgeInsets.only(
                            bottom: LocketSpacing.cardGap,
                          ),
                          child: LocketCard(
                            padding: EdgeInsets.zero,
                            child: LocketListRow(
                              icon: _kindIcon(doc.kind),
                              title: title,
                              subtitle: subtitle,
                              subtitleDetail: subtitleDetail,
                              // U-M3: a 180 px amount slot left 12-40 px
                              // for the title at 320 px wide, so the kind
                              // label ellipsized to one or two characters.
                              // R-089: a manual entry carries a small
                              // "manual" marker under its amount, so it is
                              // distinguishable from an SMS transaction at
                              // a glance without touching the detail lines
                              // the reason flow (R-088) owns.
                              trailing: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: amountMaxWidth,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment:
                                          AlignmentDirectional.centerEnd,
                                      child: _amountText(
                                        doc.amountToman,
                                        LocketTheme.colorsOf(context),
                                      ),
                                    ),
                                    if (doc.source == 'manual') ...[
                                      const SizedBox(height: LocketSpacing.hairline),
                                      Text(
                                        AppStrings.t('manual', locale),
                                        style: LocketTypography.caption
                                            .copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
        ),
      ),
    );
  }
}
