import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/storage/local_store.dart';
import 'bank_account_card.dart';

/// Bank accounts list. Accounts are created only through SMS detection,
/// which is not in v0.1.0, so the list starts empty and there is no manual
/// "new account" button. Several accounts are shown as a right-to-left
/// swipe pager.
class BankAccountsPage extends StatefulWidget {
  const BankAccountsPage({super.key, required this.locale});

  final String locale;

  @override
  State<BankAccountsPage> createState() => _BankAccountsPageState();
}

class _BankAccountsPageState extends State<BankAccountsPage> {
  static const String _storeKey = 'bank_accounts';

  final JsonStore _store = JsonStore();
  List<BankAccount> _accounts = [];
  int _pageIndex = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await _store.loadList(_storeKey);
    if (mounted) {
      setState(() {
        _accounts = list.map(BankAccount.fromJson).toList();
      });
    }
  }

  Future<void> _save() async {
    await _store.saveList(
      _storeKey,
      _accounts.map((a) => a.toJson()).toList(),
    );
  }

  void _updateAccount(int index, BankAccount updated) {
    setState(() {
      _accounts[index] = updated;
    });
    _save();
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    if (_accounts.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.account_balance, size: 48),
            const SizedBox(height: 16),
            Text(
              AppStrings.t('noBankAccounts', locale),
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              AppStrings.t('bankAccountsSmsNote', locale),
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            reverse: true,
            itemCount: _accounts.length,
            onPageChanged: (index) {
              setState(() {
                _pageIndex = index;
              });
            },
            itemBuilder: (context, index) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: BankAccountCard(
                  account: _accounts[index],
                  locale: locale,
                  onChanged: (updated) => _updateAccount(index, updated),
                ),
              );
            },
          ),
        ),
        if (_accounts.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_accounts.length, (index) {
                return Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: index == _pageIndex
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outline,
                  ),
                );
              }),
            ),
          ),
      ],
    );
  }
}
