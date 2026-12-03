import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';import '../../core/utils/format.dart';
import '../../core/widgets/empty_state.dart';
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
    final docs = await store.documentsForAccount(widget.account.id);
    if (mounted) {
      setState(() {
        _documents = docs;
      });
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
  /// formatting, so direction never depends on colour alone.
  Widget _amountText(int amount, LocketColorScheme colors) {
    // Semantic colours (R-072): a loss is the error colour, a gain
    // the success colour — never a module colour.
    final color = amount < 0 ? colors.error.color : colors.success.color;
    final sign = amount < 0 ? '−' : '+';
    final digits = formatToman(amount.abs(), widget.locale);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(
        '$sign$digits',
        style: LocketTypography.signedAmount.copyWith(color: color),
        maxLines: 1,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = Theme.of(context).colorScheme;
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
                    child: EmptyState(
                      icon: Icons.receipt_long,
                      tone: EmptyStateTone.neutral,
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
                      return Card(
                        margin: const EdgeInsets.only(
                          bottom: LocketSpacing.cardGap,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(
                            LocketSpacing.cardPadding,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: LocketTheme.colorsOf(context)
                                      .module(LocketModule.accounting)
                                      .container,
                                  shape: BoxShape.circle,
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  Icons.account_balance,
                                  color: LocketTheme.colorsOf(context)
                                      .module(LocketModule.accounting)
                                      .accent,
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
                                    const SizedBox(height: 2),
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
                                    const SizedBox(height: 2),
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
                                            LocketTypography.balanceCompact,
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
                    return Card(
                      margin: const EdgeInsets.only(
                        bottom: LocketSpacing.cardGap,
                      ),
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: doc.kind == 'opening'
                              ? scheme.primaryContainer
                              : doc.kind == 'adjustment'
                                  ? scheme.tertiaryContainer
                                  : scheme.secondaryContainer,
                          child: Icon(
                            _kindIcon(doc.kind),
                            size: 20,
                            color: doc.kind == 'opening'
                                ? scheme.onPrimaryContainer
                                : doc.kind == 'adjustment'
                                    ? scheme.onTertiaryContainer
                                    : scheme.onSecondaryContainer,
                          ),
                        ),
                        title: Text(
                          _kindLabel(doc.kind),
                          style: LocketTypography.cardTitle,
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 2),
                            Text(_formatDate(doc.createdAtMillis)),
                            if (doc.statedBalanceToman != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Text(
                                  '${AppStrings.t('statedBalance', locale)}: '
                                  '${formatToman(doc.statedBalanceToman!, locale)}',
                                ),
                              ),
                          ],
                        ),
                        // ConstrainedBox + FittedBox: a large amount
                        // scales down instead of overflowing the row.
                        trailing: ConstrainedBox(
                          constraints:
                              const BoxConstraints(maxWidth: 180),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment:
                                AlignmentDirectional.centerEnd,
                            child: _amountText(doc.amountToman, LocketTheme.colorsOf(context)),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
