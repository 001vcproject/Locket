// Reminders tab placeholder (R-121).
//
// The tab exists in Phase 1 so the navigation reshuffle lands
// whole; its real content — Dues (cheques, installments, loans,
// tasks) with list and calendar views, filters and notifications
// (R-115) — is built in Phase 3. Until then the page says so
// plainly instead of showing an empty list that looks broken.

import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/widgets/page_header.dart';

class RemindersPage extends StatelessWidget {
  const RemindersPage({super.key, required this.locale});

  final String locale;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LocketLayout.maxContentWidth,
          ),
          child: ListView(
            padding: EdgeInsets.all(
              LocketLayout.pagePaddingFor(
                MediaQuery.of(context).size.width,
              ),
            ),
            children: [
              PageHeader(
                title: AppStrings.t('reminders', locale),
                subtitle: AppStrings.t('remindersComingSoon', locale),
              ),
              const SizedBox(height: LocketSpacing.sectionGap),
              LocketEmptyState(
                icon: Icons.notifications_outlined,
                title: AppStrings.t('reminders', locale),
                message: AppStrings.t('remindersComingSoon', locale),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
