import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/sync/sync_reload_watcher.dart';
import '../../core/utils/bidi.dart';
import '../../core/utils/clipboard.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/edit_sheet.dart';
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
    this.syncController,
  });

  final String locale;

  /// Injectable for tests; defaults to the real store with
  /// SharedPreferences and secure storage.
  final NotebookStore? store;

  /// Present when the build has a sync configuration (R-102): the
  /// page re-reads its profiles when synchronization applies changes,
  /// instead of keeping the initState snapshot while the IndexedStack
  /// keeps it mounted.
  final SyncController? syncController;

  @override
  State<DaftarchePage> createState() => _DaftarchePageState();
}

class _DaftarchePageState extends State<DaftarchePage> {
  late final NotebookStore _store = widget.store ?? NotebookStore();

  final TextEditingController _searchController = TextEditingController();
  List<EmailProfile> _profiles = [];
  Map<String, List<NotebookCredential>> _credentialsByProfile = {};
  bool _loading = true;
  bool _migrationFailed = false;
  String _query = '';

  /// Re-reads the profiles when synchronization applies data (R-102).
  late final SyncReloadWatcher _syncWatcher = SyncReloadWatcher(
    widget.syncController,
    _onSyncDataChanged,
  );

  void _onSyncDataChanged() {
    _load();
  }

  @override
  void initState() {
    super.initState();
    _searchController.addListener(_onSearchChanged);
    _syncWatcher.start();
    _load();
  }

  @override
  void dispose() {
    _syncWatcher.stop();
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
      return credentials.any((c) => c.title.toLowerCase().contains(query));
    }

    return _profiles.where(matches).toList();
  }

  String _credentialCount(int count, String locale) {
    // U-S04: plural-aware in English ("1 credential" / "2
    // credentials"); Persian uses the same word either way, so the
    // fa strings for both keys are identical.
    final key = count == 1 ? 'credentialCount' : 'credentialsCount';
    return '${formatNumber(count, locale)} ${AppStrings.t(key, locale)}';
  }

  Future<void> _openProfile(EmailProfile profile) async {
    final result = await Navigator.of(context).push<Object?>(
      MaterialPageRoute<Object?>(
        builder: (_) => ProfileDetailPage(
          locale: widget.locale,
          store: _store,
          profileId: profile.id,
        ),
      ),
    );
    if (result is DeletedProfile) {
      // U-N1: the profile was deleted on the detail page; the list is
      // the page that stays mounted, so the undo lives here.
      await _load();
      if (!mounted) {
        return;
      }
      showLocketSnackBar(
        context,
        AppStrings.t('profileDeleted', widget.locale),
        duration: const Duration(seconds: 5),
        actionLabel: AppStrings.t('undo', widget.locale),
        onAction: () async {
          try {
            final restored = await _store.addProfile(
              email: result.email,
              password: result.password ?? '',
              description: result.description,
            );
            for (final credential in result.credentials) {
              await _store.addCredential(
                profileId: restored.id,
                title: credential.title,
                value: credential.value,
              );
            }
            await _load();
          } catch (_) {
            if (mounted) {
              showLocketSnackBar(
                context,
                AppStrings.t('saveFailed', widget.locale),
              );
            }
          }
        },
      );
    } else if (result == true) {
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
        showLocketSnackBar(
          context,
          AppStrings.t('duplicateEmail', widget.locale),
        );
      }
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('secretSaveFailed', widget.locale),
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
            maxWidth: LocketLayout.maxContentWidth,
          ),
          child: Column(
            children: [
              Padding(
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
                      title: AppStrings.t('daftarche', locale),
                      subtitle: AppStrings.t('notebookSubtitle', locale),
                      // One add action only (owner request
                      // 2026-12-07): the header button. The empty
                      // state no longer offers it a second time, and
                      // the floating button is gone.
                      actions: [
                        LocketPrimaryButton(
                          label: AppStrings.t('addProfile', locale),
                          icon: Icons.add,
                          onPressed: () => _openProfileSheet(),
                        ),
                      ],
                    ),
                    const SizedBox(height: LocketSpacing.md),
                    LocketSearchField(
                      controller: _searchController,
                      hint: AppStrings.t('searchProfiles', locale),
                      onClear: searching
                          ? () => _searchController.clear()
                          : null,
                    ),
                  ],
                ),
              ),
              if (_migrationFailed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    LocketSpacing.pagePadding,
                    0,
                    LocketSpacing.pagePadding,
                    LocketSpacing.sm,
                  ),
                  child: LocketBanner(
                    severity: LocketSeverity.warning,
                    message:
                        '${AppStrings.t('migrationFailedTitle', locale)}. '
                        '${AppStrings.t('migrationFailedBody', locale)}',
                    actionLabel: AppStrings.t('tryAgain', locale),
                    onAction: _load,
                  ),
                ),
              Expanded(
                // The loading and empty states scroll instead of
                // overflowing when the keyboard is open: with the
                // header button the title wraps taller, so the
                // remaining space can be shorter than the skeleton
                // or the empty state. The min-height box keeps the
                // content centred when it fits and scrollable when
                // it does not.
                child: _loading
                    ? LayoutBuilder(
                        builder: (context, constraints) {
                          return SingleChildScrollView(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: constraints.maxHeight,
                              ),
                              child: const Padding(
                                padding: EdgeInsets.all(
                                  LocketSpacing.pagePadding,
                                ),
                                child: LocketSkeletonList(),
                              ),
                            ),
                          );
                        },
                      )
                    : filtered.isEmpty
                    ? LayoutBuilder(
                        builder: (context, constraints) {
                          return SingleChildScrollView(
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: constraints.maxHeight,
                              ),
                              child: Center(
                                child: searching
                                    ? LocketEmptyState(
                                        icon: Icons.search_off,
                                        title: AppStrings.t(
                                          'noResults',
                                          locale,
                                        ),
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
                                    : LocketEmptyState(
                                        icon: Icons.mail_outline,
                                        title: AppStrings.t(
                                          'noProfiles',
                                          locale,
                                        ),
                                        message: AppStrings.t(
                                          'notebookSubtitle',
                                          locale,
                                        ),
                                      ),
                              ),
                            ),
                          );
                        },
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(
                          LocketSpacing.pagePadding,
                          LocketSpacing.sm,
                          LocketSpacing.pagePadding,
                          LocketSpacing.pagePadding,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final profile = filtered[index];
                          final credentials =
                              _credentialsByProfile[profile.id] ??
                              const <NotebookCredential>[];
                          return Padding(
                            padding: const EdgeInsets.only(
                              bottom: LocketSpacing.cardGap,
                            ),
                            child: _ProfileCard(
                              profile: profile,
                              credentialCountLabel: _credentialCount(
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
    final scheme = LocketTheme.colorsOf(context);
    final initial = profile.email.isNotEmpty
        ? profile.email.characters.first.toUpperCase()
        : '?';
    return LocketCard(
      onTap: onOpen,
      child: Tooltip(
        message: AppStrings.t('openProfile', locale),
        child: Row(
          children: [
            // Identifier tile (R-093, D-156): the vault list scans
            // by colour before text, so the initial sits on the
            // accent container with accent text — the tile language
            // the rest of the app uses — not on a solid fill. Accent
            // text on the container clears 4.5:1 in both themes.
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                initial,
                style: LocketTypography.avatarInitial.copyWith(
                  color: scheme.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: LocketSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      profile.email,
                      style: LocketTypography.cardTitle.copyWith(
                        color: scheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (profile.description.isNotEmpty) ...[
                    const SizedBox(height: LocketSpacing.xs),
                    // L-5 (UI/UX audit 2026-12-07, D-157): the
                    // description follows the direction of its own
                    // first strong character, so a Latin sentence in
                    // a Persian row keeps its trailing punctuation on
                    // the right side ("Personal email with 2FA.")
                    // instead of rendering as ".Personal email with
                    // 2FA". A Persian (or neutral) string inherits the
                    // ambient direction as before.
                    Text(
                      profile.description,
                      textDirection: bidiTextDirection(profile.description),
                      style: LocketTypography.bodyMedium.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: LocketSpacing.xs),
                  Row(
                    children: [
                      Icon(
                        Icons.vpn_key_outlined,
                        size: 14,
                        color: scheme.primaryText,
                      ),
                      const SizedBox(width: LocketSpacing.xs),
                      // The count label ellipsizes on narrow phones:
                      // at 320 px the row overflowed by ~1 px.
                      Flexible(
                        child: Text(
                          credentialCountLabel,
                          style: LocketTypography.labelMedium.copyWith(
                            color: scheme.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: scheme.primaryText),
          ],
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
  late final TextEditingController _emailController = TextEditingController(
    text: widget.existing?.email ?? '',
  );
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
    final scheme = LocketTheme.colorsOf(context);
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
          child: LocketTextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.next,
            label: AppStrings.t('email', locale),
            prefixIcon: Icon(
              Icons.alternate_email,
              size: 20,
              color: scheme.primaryText,
            ),
            validator: _validateEmail,
          ),
        ),
        LocketTextField(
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
          label: AppStrings.t('emailPassword', locale),
          helper: (existing != null && existing.hasPassword)
              ? AppStrings.t('keepPasswordHint', locale)
              : null,
          helperMaxLines: 2,
          prefixIcon: Icon(
            Icons.lock_outline,
            size: 20,
            color: scheme.primaryText,
          ),
          suffixIcon: IconButton(
            icon: Icon(
              _obscurePassword ? Icons.visibility : Icons.visibility_off,
              color: scheme.primaryText,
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
        if (existing != null && existing.hasPassword && !_removePassword)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: LocketTextButton(
              label: AppStrings.t('removePassword', locale),
              icon: Icons.delete_outline,
              onPressed: () {
                setState(() {
                  _removePassword = true;
                });
              },
            ),
          ),
        LocketTextField(
          controller: _descriptionController,
          maxLines: 2,
          textInputAction: TextInputAction.next,
          label: AppStrings.t('description', locale),
          prefixIcon: Icon(
            Icons.description_outlined,
            size: 20,
            color: scheme.primaryText,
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
  unawaited(ClipboardHelper.copyAndClear(value));
  showLocketSnackBar(context, '${AppStrings.t('copied', locale)}: $copyLabel');
}
