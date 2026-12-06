// Notifications & background placeholder (R-113, R-121).
//
// The More row for it lands in Phase 1 so the navigation is whole;
// the real screen — notification categories, quiet hours, the
// Permissions Center — is built in Phase 3. Until then the page
// says so plainly instead of showing settings that do nothing.

import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/widgets/page_header.dart';

class NotificationsSettingsPage extends StatelessWidget {
  const NotificationsSettingsPage({super.key, required this.locale});

  final String locale;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LocketLayout.maxContentWidth,
            ),
            child: Padding(
              padding: EdgeInsets.all(
                LocketLayout.pagePaddingFor(
                  MediaQuery.of(context).size.width,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(
                    title: AppStrings.t('notificationsBackground', locale),
                    subtitle: AppStrings.t('notificationsComingSoon', locale),
                  ),
                  const SizedBox(height: LocketSpacing.sectionGap),
                  LocketEmptyState(
                    icon: Icons.notifications_outlined,
                    title: AppStrings.t('notificationsBackground', locale),
                    message: AppStrings.t('notificationsComingSoon', locale),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
