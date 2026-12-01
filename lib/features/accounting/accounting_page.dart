import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import 'bank_accounts_page.dart';
import 'other_assets_page.dart';

/// Accounting page with two tabs: Bank Accounts and Other Assets.
class AccountingPage extends StatelessWidget {
  const AccountingPage({super.key, required this.locale});

  final String locale;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            tabs: [
              Tab(text: AppStrings.t('bankAccounts', locale)),
              Tab(text: AppStrings.t('otherAssets', locale)),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                BankAccountsPage(locale: locale),
                OtherAssetsPage(locale: locale),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
