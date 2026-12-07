import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/widgets/page_header.dart';
import 'bank_accounts_page.dart';
import 'other_assets_page.dart';
import 'spending_report_page.dart';

/// Accounting page: a section header, a segmented sub-section switcher
/// and the two sub-sections (Bank Accounts and Other Assets). The
/// segmented control makes clear that both are sub-sections of
/// Accounting, not independent top-level destinations (R-052
/// section C). An IndexedStack keeps each sub-section's state while
/// switching.
class AccountingPage extends StatefulWidget {
  const AccountingPage({
    super.key,
    required this.locale,
    this.syncController,
  });

  final String locale;

  /// Passed down to both sub-pages so they re-read their data when
  /// synchronization applies changes (R-102).
  final SyncController? syncController;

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
                  const SizedBox(height: LocketSpacing.md),
                  // Monthly spending report (R-087): a pushed page,
                  // not a third sub-section — the report reads the
                  // ledger across all accounts. Bold (R-093): the
                  // report is the page's one primary action, so it
                  // takes the filled accent button; the segmented
                  // switcher above already carries the accent in its
                  // selected segment.
                  LocketPrimaryButton(
                    label: AppStrings.t('monthlyReport', locale),
                    icon: Icons.bar_chart_outlined,
                    expanded: true,
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              SpendingReportPage(locale: locale),
                        ),
                      );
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
              BankAccountsPage(
                locale: locale,
                syncController: widget.syncController,
              ),
              OtherAssetsPage(
                locale: locale,
                syncController: widget.syncController,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
