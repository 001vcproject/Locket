/// The owner's profile (R-150, D-167).
///
/// One page, opened from the header avatar: the owner views and edits
/// his basic info (display name, email, phone). The fields start
/// empty and the owner fills them in — nothing is hardcoded, so a
/// future owner of Locket replaces them with their own info. Saving
/// stores the profile locally only (see [UserProfileStore]); a failed
/// save shows an error and stays on the page, a successful save pops
/// back to the tab, where the header avatar already shows the new
/// name.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/storage/local_store.dart';
import '../../core/widgets/page_header.dart';
import 'user_profile.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.locale, this.backend});

  final String locale;

  /// Injectable for tests; defaults to the real store.
  final LedgerBackend? backend;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final profile = await UserProfileStore.load(widget.backend);
    if (!mounted) {
      return;
    }
    setState(() {
      _nameController.text = profile.displayName;
      _emailController.text = profile.email;
      _phoneController.text = profile.phone;
      _loading = false;
    });
  }

  Future<void> _save() async {
    if (_saving) {
      return;
    }
    setState(() {
      _saving = true;
    });
    final saved = await UserProfileStore.save(
      UserProfile(
        displayName: _nameController.text,
        email: _emailController.text,
        phone: _phoneController.text,
      ),
      widget.backend,
    );
    if (!mounted) {
      return;
    }
    setState(() {
      _saving = false;
    });
    if (saved) {
      Navigator.of(context).pop();
    } else {
      showLocketSnackBar(
        context,
        AppStrings.t('profileSaveFailed', widget.locale),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    return Scaffold(
      // R-142: the bare AppBar restores the system back affordance
      // on this pushed page (same form as the Settings tab, R-086
      // F-26); the PageHeader below stays the title.
      appBar: AppBar(),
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
                title: AppStrings.t('profile', locale),
                subtitle: AppStrings.t('profileSubtitle', locale),
              ),
              const SizedBox(height: LocketSpacing.lg),
              if (_loading)
                const LocketSkeletonList()
              else ...[
                Center(
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: scheme.surfaceContainerHigh,
                    foregroundColor: scheme.onSurfaceVariant,
                    child: _nameController.text.trim().isEmpty
                        ? const Icon(Icons.person, size: 40)
                        : Text(
                            UserProfile(
                              displayName: _nameController.text,
                            ).initial,
                            style: LocketTypography.displaySmall,
                          ),
                  ),
                ),
                const SizedBox(height: LocketSpacing.xxl),
                LocketTextField(
                  controller: _nameController,
                  label: AppStrings.t('displayName', locale),
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.name],
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: LocketSpacing.md),
                LocketTextField(
                  controller: _emailController,
                  label: AppStrings.t('email', locale),
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                ),
                const SizedBox(height: LocketSpacing.md),
                LocketTextField(
                  controller: _phoneController,
                  label: AppStrings.t('phone', locale),
                  keyboardType: TextInputType.phone,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _save(),
                ),
                const SizedBox(height: LocketSpacing.xxl),
                LocketPrimaryButton(
                  label: AppStrings.t('save', locale),
                  onPressed: _saving ? null : _save,
                  expanded: true,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
