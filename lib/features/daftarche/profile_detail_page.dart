import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';
import '../../core/utils/bidi.dart';
import '../../core/utils/clipboard.dart';
import '../../core/utils/format.dart';
import 'daftarche_page.dart';
import 'notebook_models.dart';
import 'notebook_store.dart';
import 'notebook_sheets.dart';

/// The detail page of one email profile (R-053): the email identity,
/// the optional email password, and the profile's Credentials with
/// their masked values.
///
/// Security behaviour (R-054): email password and Credential values
/// are masked by default and revealed only by the explicit eye action,
/// one value at a time. Copying reads the value from the secret vault
/// into the clipboard without revealing it on screen. Revealed values
/// are re-masked when the app goes to the background; the app-wide PIN
/// lock also replaces the whole shell when it locks.
class ProfileDetailPage extends StatefulWidget {
  const ProfileDetailPage({
    super.key,
    required this.locale,
    required this.store,
    required this.profileId,
  });

  final String locale;
  final NotebookStore store;
  final String profileId;

  @override
  State<ProfileDetailPage> createState() => _ProfileDetailPageState();
}

/// The data needed to put a deleted profile back (U-N1): the profile
/// fields plus every credential title/value, read from the vault
/// before the delete. Returned as the detail route's result so the
/// list page — which stays mounted — can offer the undo.
class DeletedProfile {
  const DeletedProfile({
    required this.email,
    required this.password,
    required this.description,
    required this.credentials,
  });

  final String email;
  final String? password;
  final String description;
  final List<DeletedCredential> credentials;
}

/// One deleted credential: its title and its secret value.
class DeletedCredential {
  const DeletedCredential({required this.title, required this.value});

  final String title;
  final String value;
}

class _ProfileDetailPageState extends State<ProfileDetailPage>
    with WidgetsBindingObserver {
  /// The injected or default store this page reads through.
  NotebookStore get _store => widget.store;

  EmailProfile? _profile;
  List<NotebookCredential> _credentials = [];
  List<CredentialPreset> _presets = [];
  bool _loading = true;

  /// Row keys whose secret is currently revealed.
  final Set<String> _revealed = {};

  /// Secret values already read from the vault for revealed rows. An
  /// empty string means the vault could not be read; the row then
  /// shows a read failure instead of pretending the value is empty.
  final Map<String, String> _loadedSecrets = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void deactivate() {
    // S-N6: leaving the page (for example opening the edit sheet)
    // re-masks revealed secrets too, not only lifecycle changes.
    // The lists are cleared directly, without setState: deactivate
    // can run while the framework is building (the route is replaced
    // mid-build), and setState() there throws.
    _revealed.clear();
    _loadedSecrets.clear();
    super.deactivate();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _maskAll();
    }
  }

  void _maskAll() {
    if (_revealed.isEmpty && _loadedSecrets.isEmpty) {
      return;
    }
    setState(() {
      _revealed.clear();
      _loadedSecrets.clear();
    });
  }

  Future<void> _load() async {
    _revealed.clear();
    _loadedSecrets.clear();
    try {
      List<EmailProfile> profiles;
      try {
        profiles = await _store.loadProfiles();
      } catch (_) {
        profiles = [];
      }
      EmailProfile? profile;
      for (final candidate in profiles) {
        if (candidate.id == widget.profileId) {
          profile = candidate;
          break;
        }
      }
      final credentials = await _store.credentialsOf(widget.profileId);
      final presets = await _store.loadPresets();
      if (mounted) {
        setState(() {
          _profile = profile;
          _credentials = credentials;
          _presets = presets;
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

  String get _locale => widget.locale;

  bool _isRevealed(String key) => _revealed.contains(key);

  /// Reveals one secret: reads it from the vault into memory and
  /// shows it. Hiding clears the value from memory immediately.
  Future<void> _toggleReveal(
    String key,
    Future<String?> Function() read,
  ) async {
    if (_revealed.contains(key)) {
      setState(() {
        _revealed.remove(key);
        _loadedSecrets.remove(key);
      });
      return;
    }
    final value = await read();
    if (!mounted) {
      return;
    }
    setState(() {
      _revealed.add(key);
      _loadedSecrets[key] = value ?? '';
    });
  }

  /// Copies a secret value. Returns true when a value was copied
  /// (the button then shows the check); false when there is nothing
  /// to copy — the error snackbar stays for that case. Copying never
  /// reveals a secret on screen (R-054). R-142: no "Copied" snackbar.
  Future<bool> _copySecret({
    required bool isCredential,
    required String id,
    required String copyLabel,
  }) async {
    final value = isCredential
        ? await _store.readCredentialValue(id)
        : await _store.readProfilePassword(id);
    if (!mounted) {
      return false;
    }
    if (value == null || value.isEmpty) {
      showLocketSnackBar(context, AppStrings.t('valueUnavailable', _locale));
      return false;
    }
    await ClipboardHelper.copyAndClear(value);
    return true;
  }

  Future<void> _openCredentialSheet({NotebookCredential? existing}) async {
    final profile = _profile;
    if (profile == null) {
      return;
    }
    final result = await showCredentialSheet(
      context: context,
      locale: _locale,
      existing: existing,
      presets: _presets,
      store: _store,
    );
    if (result == null) {
      return;
    }
    try {
      if (existing == null) {
        await _store.addCredential(
          profileId: profile.id,
          title: result.title,
          value: result.value,
        );
      } else {
        await _store.updateCredential(
          id: existing.id,
          title: result.title,
          value: result.value.isEmpty ? null : result.value,
        );
      }
      await _load();
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(context, AppStrings.t('secretSaveFailed', _locale));
      }
    }
  }

  Future<void> _confirmDeleteCredential(NotebookCredential credential) async {
    final confirmed = await showLocketDeleteConfirm(
      context: context,
      title: AppStrings.t('deleteConfirmTitle', _locale),
      body: AppStrings.t('deleteConfirmBody', _locale),
      itemName: credential.title,
      deleteLabel: AppStrings.t('delete', _locale),
      cancelLabel: AppStrings.t('cancel', _locale),
    );
    if (confirmed == true) {
      // U-N1: read the secret first so the delete can be undone; the
      // value is held in memory only and never reaches the screen.
      final value = await _store.readCredentialValue(credential.id);
      await _store.deleteCredential(credential.id);
      await _load();
      if (!mounted || value == null) {
        return;
      }
      showLocketSnackBar(
        context,
        AppStrings.t('credentialDeleted', _locale),
        duration: const Duration(seconds: 5),
        actionLabel: AppStrings.t('undo', _locale),
        onAction: () async {
          await _store.addCredential(
            profileId: widget.profileId,
            title: credential.title,
            value: value,
          );
          await _load();
        },
      );
    }
  }

  Future<void> _editProfile() async {
    final profile = _profile;
    if (profile == null) {
      return;
    }
    final allProfiles = await _store.loadProfiles();
    if (!mounted) {
      return;
    }
    final result = await showProfileSheet(
      context: context,
      locale: _locale,
      existing: profile,
      takenEmails: allProfiles
          .where((p) => p.id != profile.id)
          .map((p) => p.normalizedEmail)
          .toSet(),
    );
    if (result == null) {
      return;
    }
    try {
      await _store.updateProfile(
        id: profile.id,
        email: result.email,
        description: result.description,
        password: result.removePassword
            ? ''
            : (result.password.isEmpty ? null : result.password),
      );
      await _load();
    } on DuplicateProfileException {
      if (mounted) {
        showLocketSnackBar(context, AppStrings.t('duplicateEmail', _locale));
      }
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(context, AppStrings.t('secretSaveFailed', _locale));
      }
    }
  }

  Future<void> _confirmDeleteProfile() async {
    final profile = _profile;
    if (profile == null) {
      return;
    }
    final confirmed = await showLocketDeleteConfirm(
      context: context,
      title: AppStrings.t('deleteProfile', _locale),
      body: AppStrings.t('deleteProfileBody', _locale),
      itemName: profile.email,
      deleteLabel: AppStrings.t('delete', _locale),
      cancelLabel: AppStrings.t('cancel', _locale),
    );
    if (confirmed == true) {
      // U-N1: read everything first — the email password and every
      // credential value — so the list page can offer to put the
      // whole profile back. The values are held in memory only.
      final password = await _store.readProfilePassword(profile.id);
      final credentials = <DeletedCredential>[];
      for (final credential in _credentials) {
        final value = await _store.readCredentialValue(credential.id);
        if (value != null) {
          credentials.add(
            DeletedCredential(title: credential.title, value: value),
          );
        }
      }
      await _store.deleteProfile(profile.id);
      if (mounted) {
        Navigator.of(context).pop(
          DeletedProfile(
            email: profile.email,
            password: password,
            description: profile.description,
            credentials: credentials,
          ),
        );
      }
    }
  }

  Future<void> _openPresetManager() async {
    await showPresetManagerSheet(
      context: context,
      locale: _locale,
      store: _store,
    );
    final presets = await _store.loadPresets();
    if (mounted) {
      setState(() {
        _presets = presets;
      });
    }
  }

  String _credentialCountLabel(int count) {
    return '${formatNumber(count, _locale)} '
        '${AppStrings.t('credentialsCount', _locale)}';
  }

  @override
  Widget build(BuildContext context) {
    final locale = _locale;
    final scheme = LocketTheme.colorsOf(context);
    if (_loading) {
      // U-N3: skeleton rows in place of a bare spinner.
      return Scaffold(
        appBar: AppBar(title: Text(AppStrings.t('profile', locale))),
        body: const Padding(
          padding: EdgeInsets.all(LocketSpacing.pagePadding),
          child: LocketSkeletonList(),
        ),
      );
    }
    final profile = _profile;
    if (profile == null) {
      return Scaffold(
        appBar: AppBar(title: Text(AppStrings.t('profile', locale))),
        body: Center(
          child: LocketEmptyState(
            icon: Icons.help_outline,
            title: AppStrings.t('noResults', locale),
            actionLabel: AppStrings.t('cancel', locale),
            onAction: () => Navigator.of(context).pop(),
          ),
        ),
      );
    }
    final initial = profile.email.isNotEmpty
        ? profile.email.characters.first.toUpperCase()
        : '?';
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('profile', locale)),
        actions: [
          // One add action only (owner request 2026-12-07): the
          // AppBar button. The empty state no longer offers it a
          // second time, and the floating button is gone.
          // Narrow screens (R-138): the labelled button plus the
          // edit and delete buttons overflowed the AppBar by 34 px
          // at 320 px, so below 420 px it is an icon-only button
          // with the same label as its tooltip.
          if (MediaQuery.sizeOf(context).width < 420)
            IconButton(
              icon: const Icon(Icons.add),
              tooltip: AppStrings.t('addCredential', locale),
              onPressed: () => _openCredentialSheet(),
            )
          else
            TextButton.icon(
              onPressed: () => _openCredentialSheet(),
              icon: const Icon(Icons.add),
              label: Text(AppStrings.t('addCredential', locale)),
            ),
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: AppStrings.t('editProfile', locale),
            onPressed: _editProfile,
          ),
          IconButton(
            icon: Icon(Icons.delete_outline, color: scheme.error.color),
            tooltip: AppStrings.t('deleteProfile', locale),
            onPressed: _confirmDeleteProfile,
          ),
          const SizedBox(width: LocketSpacing.sm),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LocketLayout.maxContentWidth,
          ),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              LocketSpacing.pagePadding,
              LocketSpacing.pagePadding,
              LocketSpacing.pagePadding,
              LocketSpacing.pagePadding,
            ),
            children: [
              // Identity header.
              LocketCard(
                child: Row(
                  children: [
                    // Identifier tile (R-093, D-156): same accent
                    // container treatment as the profile cards on the
                    // list, so the identity reads by colour before
                    // text.
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        initial,
                        style: LocketTypography.avatarInitialLarge.copyWith(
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
                            // L-5 (UI/UX audit 2026-12-07, D-157):
                            // first-strong direction, as on the profile
                            // cards — a Latin sentence keeps its
                            // trailing punctuation on the right side in
                            // Persian mode.
                            Text(
                              profile.description,
                              textDirection:
                                  bidiTextDirection(profile.description),
                              style: LocketTypography.bodyMedium.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    LocketCopyButton(
                      iconSize: 20,
                      color: scheme.primaryText,
                      tooltip: AppStrings.t('copyEmail', locale),
                      onCopy: () async {
                        await ClipboardHelper.copyAndClear(profile.email);
                        return true;
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: LocketSpacing.cardGap),

              // Email password (optional secret of the profile).
              _SecretRow(
                label: AppStrings.t('emailPassword', locale),
                exists: profile.hasPassword,
                revealed: _isRevealed('profile-password'),
                revealedValue: _loadedSecrets['profile-password'],
                locale: locale,
                onToggleReveal: profile.hasPassword
                    ? () => _toggleReveal(
                        'profile-password',
                        () => _store.readProfilePassword(profile.id),
                      )
                    : null,
                onCopy: profile.hasPassword
                    ? () => _copySecret(
                        isCredential: false,
                        id: profile.id,
                        copyLabel: AppStrings.t('password', locale),
                      )
                    : null,
              ),
              const SizedBox(height: LocketSpacing.sectionGap),

              // Credentials section.
              Row(
                children: [
                  Expanded(
                    child: LocketSectionHeader(
                      title:
                          '${AppStrings.t('credentials', locale)}'
                          ' (${_credentialCountLabel(_credentials.length)})',
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.bookmarks_outlined, size: 22),
                    tooltip: AppStrings.t('managePresets', locale),
                    onPressed: _openPresetManager,
                  ),
                ],
              ),
              const SizedBox(height: LocketSpacing.sm),
              if (_credentials.isEmpty)
                LocketEmptyState(
                  icon: Icons.vpn_key_outlined,
                  title: AppStrings.t('noProfileCredentials', locale),
                )
              else
                for (final credential in _credentials)
                  Padding(
                    padding: const EdgeInsets.only(
                      bottom: LocketSpacing.cardGap,
                    ),
                    child: _CredentialCard(
                      credential: credential,
                      locale: locale,
                      revealed: _isRevealed(credential.id),
                      revealedValue: _loadedSecrets[credential.id],
                      onToggleReveal: () => _toggleReveal(
                        credential.id,
                        () => _store.readCredentialValue(credential.id),
                      ),
                      onCopy: () => _copySecret(
                        isCredential: true,
                        id: credential.id,
                        copyLabel: AppStrings.t('value', locale),
                      ),
                      onEdit: () => _openCredentialSheet(existing: credential),
                      onDelete: () => _confirmDeleteCredential(credential),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The masked/unrevealed display used by every secret row: bullets
/// with a capped length so the mask does not leak the value's length.
Widget maskedSecretText({required Color color}) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Text(
      '•' * 10,
      style: LocketTypography.numberText.copyWith(color: color),
    ),
  );
}

/// The revealed display: the value in LTR, or a read-failure note when
/// the vault could not be read.
Widget revealedSecretText({
  required BuildContext context,
  required String? value,
  required String locale,
}) {
  final scheme = LocketTheme.colorsOf(context);
  if (value == null || value.isEmpty) {
    return Text(
      AppStrings.t('valueUnavailable', locale),
      style: LocketTypography.bodyMedium.copyWith(color: scheme.error.color),
    );
  }
  return Directionality(
    textDirection: TextDirection.ltr,
    child: Text(
      value,
      style: LocketTypography.numberText.copyWith(color: scheme.onSurface),
      // U-S28: a long unbroken token wraps onto its own lines so the
      // whole value is visible; it no longer ellipsizes with no way
      // to see the rest. The copy action still copies the whole value.
      maxLines: null,
      softWrap: true,
    ),
  );
}

/// The optional email password row of a profile: label, masked value
/// (or "not registered"), reveal action and copy action. A masked row
/// is announced as a hidden value, never as its content.
class _SecretRow extends StatelessWidget {
  const _SecretRow({
    required this.label,
    required this.exists,
    required this.revealed,
    required this.revealedValue,
    required this.locale,
    this.onToggleReveal,
    this.onCopy,
  });

  final String label;
  final bool exists;
  final bool revealed;
  final String? revealedValue;
  final String locale;
  final VoidCallback? onToggleReveal;
  final Future<bool> Function()? onCopy;

  @override
  Widget build(BuildContext context) {
    final scheme = LocketTheme.colorsOf(context);
    final isHidden = exists && !revealed;
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Bold section label (R-093): the secret's label in the
          // accent so the row reads as a vault entry, not a
          // settings row. Accent text on the card is 6.24:1 (light)
          // / 7.66:1 (dark).
          Text(
            label,
            style: LocketTypography.overlineLabel.copyWith(
              color: scheme.primaryText,
            ),
          ),
          const SizedBox(height: LocketSpacing.xs),
          Row(
            children: [
              Expanded(
                child: !exists
                    ? Text(
                        '··· ${AppStrings.t('notRegistered', locale)}',
                        style: LocketTypography.bodyMedium.copyWith(
                          color: scheme.onSurface,
                        ),
                      )
                    : isHidden
                    ? Semantics(
                        label: AppStrings.t('maskedValue', locale),
                        excludeSemantics: true,
                        child: maskedSecretText(color: scheme.onSurface),
                      )
                    : revealedSecretText(
                        context: context,
                        value: revealedValue,
                        locale: locale,
                      ),
              ),
              if (exists && onToggleReveal != null)
                IconButton(
                  icon: Icon(
                    revealed
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    size: 22,
                    color: scheme.primaryText,
                  ),
                  tooltip: revealed
                      ? AppStrings.t('hideValue', locale)
                      : AppStrings.t('showValue', locale),
                  onPressed: onToggleReveal,
                ),
              if (exists && onCopy != null)
                LocketCopyButton(
                  iconSize: 20,
                  color: scheme.primaryText,
                  tooltip: AppStrings.t('copyValue', locale),
                  onCopy: onCopy!,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One Credential card: the standalone title, the masked value with
/// reveal and copy, and the edit and delete actions (R-053, R-054).
class _CredentialCard extends StatelessWidget {
  const _CredentialCard({
    required this.credential,
    required this.locale,
    required this.revealed,
    required this.revealedValue,
    required this.onToggleReveal,
    required this.onCopy,
    required this.onEdit,
    required this.onDelete,
  });

  final NotebookCredential credential;
  final String locale;
  final bool revealed;
  final String? revealedValue;
  final VoidCallback onToggleReveal;
  final VoidCallback onCopy;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = LocketTheme.colorsOf(context);
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Bold colour tile (R-093, Paperpillar reference): each
              // credential reads as a product card, identified by its
              // accent tile before its title (D-156).
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(LocketRadii.medium),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.vpn_key_outlined,
                  size: 20,
                  color: scheme.primaryText,
                ),
              ),
              const SizedBox(width: LocketSpacing.sm),
              Expanded(
                child: Text(
                  credential.title,
                  style: LocketTypography.cardTitle.copyWith(
                    color: scheme.onSurface,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.edit_outlined,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
                tooltip: AppStrings.t('editCredential', locale),
                onPressed: onEdit,
              ),
              IconButton(
                icon: Icon(
                  Icons.delete_outlined,
                  size: 20,
                  color: scheme.error.color,
                ),
                tooltip: AppStrings.t('delete', locale),
                onPressed: onDelete,
              ),
            ],
          ),
          const SizedBox(height: LocketSpacing.xs),
          Row(
            children: [
              Expanded(
                child: revealed
                    ? revealedSecretText(
                        context: context,
                        value: revealedValue,
                        locale: locale,
                      )
                    : Semantics(
                        label: AppStrings.t('maskedValue', locale),
                        excludeSemantics: true,
                        child: maskedSecretText(color: scheme.onSurface),
                      ),
              ),
              IconButton(
                icon: Icon(
                  revealed
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 22,
                  color: scheme.primaryText,
                ),
                tooltip: revealed
                    ? AppStrings.t('hideValue', locale)
                    : AppStrings.t('showValue', locale),
                onPressed: onToggleReveal,
              ),
              IconButton(
                icon: Icon(
                  Icons.copy_outlined,
                  size: 20,
                  color: scheme.primaryText,
                ),
                tooltip: AppStrings.t('copyValue', locale),
                onPressed: onCopy,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
