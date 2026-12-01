import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/edit_sheet.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/page_header.dart';
import 'notebook_models.dart';
import 'notebook_store.dart';
import 'profile_detail_page.dart';

/// The result of the add/edit profile sheet: the entered email,
/// description, and the password intent. [password] is the typed
/// password (empty when untouched); [removePassword] is true when the
/// user explicitly asked to delete the saved password.
class ProfileSheetResult {
  const ProfileSheetResult({
    required this.email,
    required this.description,
    this.password = '',
    this.removePassword = false,
  });

  final String email;
  final String description;
  final String password;
  final bool removePassword;
}

/// The redesigned Notebook page (R-053): a list of email profiles.
/// Every profile is one email account; tapping it opens the profile
/// detail page with its email password and Credentials.
///
/// The visible labels are exactly "Notebook" in English and "دفترچه"
/// in Persian (R-051); internal identifiers and storage keys stay
/// unchanged. Legacy entries from the old model are migrated safely on
/// first load (R-054); when the migration cannot complete, the banner
/// explains that the old data is untouched and offers a retry.
class DaftarchePage extends StatefulWidget {
  const DaftarchePage({
    super.key,
    required this.locale,
    this.store,
  });

  final String locale;

  /// Injectable for tests; defaults to the real store with
  /// SharedPreferences and secure storage.
  final NotebookStore? store;

  @override
  State<DaftarchePage> createState() => _DaftarchePageState();
}

class _DaftarchePageState extends State<DaftarchePage> {
  late final NotebookStore _store =
      widget.store ?? NotebookStore();

  final TextEditingController _searchController = TextEditingController();
  List<EmailProfile> _profiles = [];
  Map<String, List<NotebookCredential>> _credentialsByProfile = {};
  bool _loading = true;
  bool _migrationFailed = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    _load();
  }

  @override
  void dispose() {
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    setState(() {
      _query = _searchController.text;
    });
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _migrationFailed = false;
    });
    try {
      await _store.migrateLegacyIfNeeded();
    } catch (_) {
      if (mounted) {
        setState(() {
          _migrationFailed = true;
        });
      }
    }
    try {
      await _store.ensurePresetsSeeded();
      final profiles = await _store.loadProfiles();
      final credentials = await _store.loadCredentials();
      final grouped = <String, List<NotebookCredential>>{};
      for (final credential in credentials) {
        grouped.putIfAbsent(credential.profileId, () => []).add(credential);
      }
      if (mounted) {
        setState(() {
          _profiles = profiles;
          _credentialsByProfile = grouped;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  List<EmailProfile> get _filtered {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) {
      return _profiles;
    }
    bool matches(EmailProfile profile) {
      if (profile.email.toLowerCase().contains(query) ||
          profile.description.toLowerCase().contains(query)) {
        return true;
      }
      final credentials = _credentialsByProfile[profile.id] ?? const [];
      return credentials
          .any((c) => c.title.toLowerCase().contains(query));
    }

    return _profiles.where(matches).toList();
  }

  String _credentialCount(int count, String locale) {
    final number = locale == 'fa'
        ? toPersianDigits('$count')
        : '$count';
    return '$number ${AppStrings.t('credentialsCount', locale)}';
  }

  Future<void> _openProfile(EmailProfile profile) async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ProfileDetailPage(
          locale: widget.locale,
          store: _store,
          profileId: profile.id,
        ),
      ),
    );
    if (changed == true) {
      _load();
    }
  }

  Future<void> _openProfileSheet({EmailProfile? existing}) async {
    final result = await showProfileSheet(
      context: context,
      locale: widget.locale,
      existing: existing,
      takenEmails: _profiles
          .where((p) => p.id != existing?.id)
          .map((p) => p.normalizedEmail)
          .toSet(),
    );
    if (result == null) {
      return;
    }
    try {
      if (existing == null) {
        await _store.addProfile(
          email: result.email,
          password: result.password,
          description: result.description,
        );
      } else {
        await _store.updateProfile(
          id: existing.id,
          email: result.email,
          description: result.description,
          password: result.removePassword
              ? ''
              : (result.password.isEmpty ? null : result.password),
        );
      }
      _load();
    } on DuplicateProfileException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.t('duplicateEmail', widget.locale),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppStrings.t('secretSaveFailed', widget.locale),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final filtered = _filtered;
    final searching = _query.trim().isNotEmpty;
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppLayout.maxContentWidth,
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pagePadding,
                  AppSpacing.pagePadding,
                  AppSpacing.pagePadding,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageHeader(
                      title: AppStrings.t('daftarche', locale),
                      subtitle: AppStrings.t('notebookSubtitle', locale),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: AppStrings.t('searchProfiles', locale),
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: searching
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                tooltip:
                                    AppStrings.t('clearSearch', locale),
                                onPressed: _searchController.clear,
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
              if (_migrationFailed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.pagePadding,
                    0,
                    AppSpacing.pagePadding,
                    AppSpacing.sm,
                  ),
                  child: InfoBanner(
                    severity: BannerSeverity.warning,
                    message:
                        '${AppStrings.t('migrationFailedTitle', locale)}. '
                        '${AppStrings.t('migrationFailedBody', locale)}',
                    actionLabel: AppStrings.t('tryAgain', locale),
                    onAction: _load,
                  ),
                ),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : filtered.isEmpty
                        ? Center(
                            child: searching
                                ? EmptyState(
                                    icon: Icons.search_off,
                                    title:
                                        AppStrings.t('noResults', locale),
                                    actionLabel: AppStrings.t(
                                      'clearSearch',
                                      locale,
                                    ),
                                    onAction: () {
                                      _searchController.clear();
                                      setState(() {
                                        _query = '';
                                      });
                                    },
                                  )
                                : EmptyState(
                                    icon: Icons.mail_outline,
                                    title:
                                        AppStrings.t('noProfiles', locale),
                                    message: AppStrings.t(
                                      'notebookSubtitle',
                                      locale,
                                    ),
                                    actionLabel:
                                        AppStrings.t('addProfile', locale),
                                    onAction: () => _openProfileSheet(),
                                  ),
                          )
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.pagePadding,
                              AppSpacing.sm,
                              AppSpacing.pagePadding,
                              AppSpacing.pagePadding + AppSpacing.xxxl,
                            ),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final profile = filtered[index];
                              final credentials =
                                  _credentialsByProfile[profile.id] ??
                                      const <NotebookCredential>[];
                              return Padding(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.cardGap,
                                ),
                                child: _ProfileCard(
                                  profile: profile,
                                  credentialCountLabel:
                                      _credentialCount(
                                    credentials.length,
                                    locale,
                                  ),
                                  locale: locale,
                                  onOpen: () => _openProfile(profile),
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openProfileSheet(),
        tooltip: AppStrings.t('addProfile', locale),
        icon: const Icon(Icons.add),
        label: Text(AppStrings.t('add', locale)),
      ),
    );
  }
}

/// One profile card: avatar initial, the email address (always LTR so
/// it never reverses in Persian), an optional description snippet and
/// the credential count. Tapping the card opens the profile.
class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.profile,
    required this.credentialCountLabel,
    required this.locale,
    required this.onOpen,
  });

  final EmailProfile profile;
  final String credentialCountLabel;
  final String locale;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final initial = profile.email.isNotEmpty
        ? profile.email.characters.first.toUpperCase()
        : '?';
    return Card(
      child: Tooltip(
        message: AppStrings.t('openProfile', locale),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.large),
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.cardPadding),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: scheme.tertiaryContainer,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    initial,
                    style: AppTypography.titleMedium.copyWith(
                      color: scheme.onTertiaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          profile.email,
                          style: AppTypography.cardTitle.copyWith(
                            color: scheme.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (profile.description.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          profile.description,
                          style: AppTypography.bodySmall.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          Icon(
                            Icons.vpn_key_outlined,
                            size: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          Text(
                            credentialCountLabel,
                            style: AppTypography.labelMedium.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The add/edit profile bottom sheet: a required email address, an
/// optional email password and an optional description (R-053). The
/// email field is validated (format and duplicate normalized address)
/// before saving. The password field starts empty; when editing a
/// profile that has a saved password, leaving it empty keeps the
/// stored password, and an explicit remove action deletes it. The
/// saved password is never shown here.
Future<ProfileSheetResult?> showProfileSheet({
  required BuildContext context,
  required String locale,
  EmailProfile? existing,
  Set<String> takenEmails = const {},
}) {
  return showEditSheet<ProfileSheetResult>(
    context: context,
    builder: (_) => _ProfileEditSheet(
      existing: existing,
      locale: locale,
      takenEmails: takenEmails,
    ),
  );
}

class _ProfileEditSheet extends StatefulWidget {
  const _ProfileEditSheet({
    required this.existing,
    required this.locale,
    required this.takenEmails,
  });

  final EmailProfile? existing;
  final String locale;
  final Set<String> takenEmails;

  @override
  State<_ProfileEditSheet> createState() => _ProfileEditSheetState();
}

class _ProfileEditSheetState extends State<_ProfileEditSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController =
      TextEditingController(text: widget.existing?.email ?? '');
  final TextEditingController _passwordController = TextEditingController();
  late final TextEditingController _descriptionController =
      TextEditingController(text: widget.existing?.description ?? '');
  bool _obscurePassword = true;
  bool _removePassword = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final locale = widget.locale;
    final email = value?.trim() ?? '';
    if (email.isEmpty) {
      return AppStrings.t('requiredField', locale);
    }
    if (!isValidEmail(email)) {
      return AppStrings.t('invalidEmail', locale);
    }
    if (widget.takenEmails.contains(normalizeEmail(email))) {
      return AppStrings.t('duplicateEmail', locale);
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final existing = widget.existing;
    return EditBottomSheet(
      title: AppStrings.t(
        existing == null ? 'newProfile' : 'editProfile',
        locale,
      ),
      formKey: _formKey,
      locale: locale,
      onSave: () {
        Navigator.of(context).pop(
          ProfileSheetResult(
            email: _emailController.text.trim(),
            description: _descriptionController.text.trim(),
            password: _passwordController.text,
            removePassword: _removePassword,
          ),
        );
      },
      fields: [
        Directionality(
          textDirection: TextDirection.ltr,
          child: TextFormField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: AppStrings.t('email', locale),
              prefixIcon: const Icon(Icons.alternate_email, size: 20),
            ),
            validator: _validateEmail,
          ),
        ),
        TextFormField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (_removePassword) {
              setState(() {
                _removePassword = false;
              });
            }
          },
          decoration: InputDecoration(
            labelText: AppStrings.t('emailPassword', locale),
            helperText: (existing != null && existing.hasPassword)
                ? AppStrings.t('keepPasswordHint', locale)
                : null,
            helperMaxLines: 2,
            prefixIcon: const Icon(Icons.lock_outline, size: 20),
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility
                    : Icons.visibility_off,
              ),
              tooltip: _obscurePassword
                  ? AppStrings.t('showPassword', locale)
                  : AppStrings.t('hidePassword', locale),
              onPressed: () {
                setState(() {
                  _obscurePassword = !_obscurePassword;
                });
              },
            ),
          ),
        ),
        if (existing != null && existing.hasPassword && !_removePassword)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              icon: const Icon(Icons.delete_outline, size: 18),
              label: Text(AppStrings.t('removePassword', locale)),
              onPressed: () {
                setState(() {
                  _removePassword = true;
                });
              },
            ),
          ),
        TextFormField(
          controller: _descriptionController,
          maxLines: 2,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: AppStrings.t('description', locale),
            prefixIcon: const Icon(Icons.description_outlined, size: 20),
          ),
        ),
      ],
    );
  }
}

/// Copies [value] to the clipboard and shows the "Copied" snackbar.
/// Shared by the profile detail page; copying never reveals a secret
/// on screen (R-054).
void copyNotebookValue(
  BuildContext context, {
  required String value,
  required String copyLabel,
  required String locale,
}) {
  Clipboard.setData(ClipboardData(text: value));
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text('${AppStrings.t('copied', locale)}: $copyLabel'),
    ),
  );
}
