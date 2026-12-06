// Vault tab (R-121): Notebook and Authenticator under one tab.
//
// The two pages are unchanged children (no logic moves): a
// SegmentedButton switches between the existing DaftarchePage and
// AuthenticatorPage, kept mounted in an IndexedStack so switching
// never loses their state. The Authenticator's refresh ticker runs
// only when the Vault tab is active AND the Authenticator segment
// is selected. The internal SecretVault class (secure-storage
// abstraction) is a different thing from this tab; the names are
// kept apart on purpose.

import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/sync/sync_controller.dart';
import '../authenticator/authenticator_page.dart';
import '../daftarche/daftarche_page.dart';

class VaultPage extends StatefulWidget {
  const VaultPage({
    super.key,
    required this.locale,
    this.syncController,
    this.isActive = true,
    this.initialSegment = 0,
  });

  final String locale;

  /// Present when the build has a sync configuration (R-102).
  final SyncController? syncController;

  /// True when this tab is the selected destination. The
  /// Authenticator's ticker runs only then.
  final bool isActive;

  /// The initially selected segment: 0 = Notebook, 1 =
  /// Authenticator. Tests use it to render the second segment.
  final int initialSegment;

  @override
  State<VaultPage> createState() => _VaultPageState();
}

class _VaultPageState extends State<VaultPage> {
  late int _segment = widget.initialSegment;

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              LocketSpacing.pagePadding,
              LocketSpacing.pagePadding,
              LocketSpacing.pagePadding,
              LocketSpacing.sm,
            ),
            child: SegmentedButton<int>(
              segments: [
                ButtonSegment<int>(
                  value: 0,
                  icon: const Icon(Icons.menu_book_outlined),
                  label: Text(AppStrings.t('daftarche', locale)),
                ),
                ButtonSegment<int>(
                  value: 1,
                  icon: const Icon(Icons.verified_user_outlined),
                  label: Text(AppStrings.t('authenticator', locale)),
                ),
              ],
              selected: {_segment},
              onSelectionChanged: (selected) {
                if (selected.isNotEmpty) {
                  setState(() {
                    _segment = selected.first;
                  });
                }
              },
            ),
          ),
          Expanded(
            child: IndexedStack(
              index: _segment,
              children: [
                DaftarchePage(
                  locale: locale,
                  syncController: widget.syncController,
                ),
                AuthenticatorPage(
                  locale: locale,
                  isActive: widget.isActive && _segment == 1,
                  syncController: widget.syncController,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
