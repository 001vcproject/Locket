import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';import '../../core/widgets/page_header.dart';
import 'bank_accounts_page.dart';
import 'other_assets_page.dart';

/// Accounting page: a section header, a segmented sub-section switcher
/// and the two sub-sections (Bank Accounts and Other Assets). The
/// segmented control makes clear that both are sub-sections of
/// Accounting, not independent top-level destinations (R-052
/// section C). An IndexedStack keeps each sub-section's state while
/// switching.
class AccountingPage extends StatefulWidget {
  const AccountingPage({super.key, required this.locale});

  final String locale;

  @override
  State<AccountingPage> createState() => _AccountingPageState();
}

class _AccountingPageState extends State<AccountingPage> {
  int _section = 0;

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    return Column(
      children: [
        // Capped like Dashboard and More, so the header and the
        // segmented switcher line up with the content below on wide
        // windows instead of stretching across the whole window.
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LocketLayout.maxContentWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                LocketSpacing.pagePadding,
                LocketSpacing.pagePadding,
                LocketSpacing.pagePadding,
                LocketSpacing.sm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(
                    title: AppStrings.t('accounting', locale),
                    subtitle: AppStrings.t('accountingSubtitle', locale),
                    module: LocketModule.accounting,
                  ),
                  const SizedBox(height: LocketSpacing.md),
                  SegmentedButton<int>(
                    segments: [
                      ButtonSegment(
                        value: 0,
                        icon: const Icon(Icons.account_balance_outlined),
                        label: Text(AppStrings.t('bankAccounts', locale)),
                      ),
                      ButtonSegment(
                        value: 1,
                        icon: const Icon(Icons.pie_chart_outline),
                        label: Text(AppStrings.t('otherAssets', locale)),
                      ),
                    ],
                    selected: {_section},
                    showSelectedIcon: false,
                    onSelectionChanged: (selection) {
                      setState(() {
                        _section = selection.first;
                      });
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: IndexedStack(
            index: _section,
            children: [
              BankAccountsPage(locale: locale),
              OtherAssetsPage(locale: locale),
            ],
          ),
        ),
      ],
    );
  }
}
