import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/empty_state.dart';
import 'bank_account_card.dart';
import 'ledger_store.dart';

/// History of one bank account, read only from its ledger documents
/// (R-039). Newest first; each row shows the kind, the signed amount,
/// the stated bank balance when the document has one, and the date.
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
    final date = DateTime.fromMillisecondsSinceEpoch(millis).toLocal();
    final text = '${date.year}/${date.month.toString().padLeft(2, '0')}/'
        '${date.day.toString().padLeft(2, '0')} '
        '${date.hour.toString().padLeft(2, '0')}:'
        '${date.minute.toString().padLeft(2, '0')}';
    return widget.locale == 'fa' ? toPersianDigits(text) : text;
  }

  String _kindLabel(String kind) {
    return AppStrings.t(kind, widget.locale);
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${AppStrings.t('history', locale)} — ${widget.account.bankName}',
        ),
      ),
      body: _documents.isEmpty
          ? Center(
              child: EmptyState(
                icon: Icons.receipt_long,
                title: AppStrings.t('noHistory', locale),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(AppSpacing.pagePadding),
              itemCount: _documents.length,
              itemBuilder: (context, index) {
                final doc = _documents[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.cardGap),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .secondaryContainer,
                        child: Icon(
                          doc.kind == 'opening'
                              ? Icons.flag
                              : doc.kind == 'adjustment'
                                  ? Icons.tune
                                  : Icons.receipt,
                          color: Theme.of(context)
                              .colorScheme
                              .onSecondaryContainer,
                        ),
                      ),
                      title: Text(_kindLabel(doc.kind)),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(_formatDate(doc.createdAtMillis)),
                          if (doc.statedBalanceToman != null)
                            Text(
                              '${AppStrings.t('statedBalance', locale)}: '
                              '${formatToman(doc.statedBalanceToman!)}',
                            ),
                        ],
                      ),
                      trailing: Text(
                        formatToman(doc.amountToman),
                        style: AppTypography.numberText,
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
