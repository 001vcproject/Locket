import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';import '../../core/widgets/edit_sheet.dart';
import 'notebook_models.dart';
import 'notebook_store.dart';

/// The result of the add/edit credential sheet: the title (preset or
/// custom) and the typed value. For an edit, an empty [value] means
/// "keep the stored value"; a new credential always saves [value].
class CredentialSheetResult {
  const CredentialSheetResult({required this.title, required this.value});

  final String title;
  final String value;
}

/// The add/edit Credential bottom sheet (R-053): a title selected from
/// the preset catalog or typed as custom text, plus a required value.
///
/// The title field is always editable; "Choose from presets" opens a
/// picker dialog with the full catalog and a link to the preset
/// manager. Values are entered masked with an eye toggle, and when
/// editing, an empty value keeps the stored one (the stored value is
/// never shown in the form).
Future<CredentialSheetResult?> showCredentialSheet({
  required BuildContext context,
  required String locale,
  required List<CredentialPreset> presets,
  required NotebookStore store,
  NotebookCredential? existing,
}) {
  return showEditSheet<CredentialSheetResult>(
    context: context,
    builder: (_) => _CredentialEditSheet(
      locale: locale,
      presets: presets,
      store: store,
      existing: existing,
    ),
  );
}

class _CredentialEditSheet extends StatefulWidget {
  const _CredentialEditSheet({
    required this.locale,
    required this.presets,
    required this.store,
    required this.existing,
  });

  final String locale;
  final List<CredentialPreset> presets;
  final NotebookStore store;
  final NotebookCredential? existing;

  @override
  State<_CredentialEditSheet> createState() => _CredentialEditSheetState();
}

class _CredentialEditSheetState extends State<_CredentialEditSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController =
      TextEditingController(text: widget.existing?.title ?? '');
  final TextEditingController _valueController = TextEditingController();
  bool _obscureValue = true;

  @override
  void dispose() {
    _titleController.dispose();
    _valueController.dispose();
    super.dispose();
  }

  Future<void> _pickPreset() async {
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final scheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          icon: const Icon(Icons.bookmarks_outlined, size: 26),
          title: Text(AppStrings.t('presetsTitle', widget.locale)),
          content: SizedBox(
            width: 320,
            child: widget.presets.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(LocketSpacing.lg),
                    child: Text(
                      AppStrings.t('noResults', widget.locale),
                      style: LocketTypography.bodyMedium.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: widget.presets.length,
                    itemBuilder: (context, index) {
                      final preset = widget.presets[index];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.vpn_key_outlined,
                          size: 20,
                          color: scheme.onSurfaceVariant,
                        ),
                        title: Text(
                          preset.title,
                          style: LocketTypography.bodyLarge.copyWith(
                            color: scheme.onSurface,
                          ),
                        ),
                        onTap: () =>
                            Navigator.of(dialogContext).pop(preset.title),
                      );
                    },
                  ),
          ),
          actions: [
            LocketTextButton(
              label: AppStrings.t('cancel', widget.locale),
              onPressed: () => Navigator.of(dialogContext).pop(),
            ),
            LocketTextButton(
              label: AppStrings.t('managePresets', widget.locale),
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                await showPresetManagerSheet(
                  context: context,
                  locale: widget.locale,
                  store: widget.store,
                );
              },
            ),
          ],
        );
      },
    );
    if (selected != null && mounted) {
      setState(() {
        _titleController.text = selected;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final existing = widget.existing;
    return EditBottomSheet(
      title: AppStrings.t(
        existing == null ? 'newCredential' : 'editCredential',
        locale,
      ),
      formKey: _formKey,
      locale: locale,
      onSave: () {
        Navigator.of(context).pop(
          CredentialSheetResult(
            title: _titleController.text.trim(),
            value: _valueController.text,
          ),
        );
      },
      fields: [
        TextFormField(
          controller: _titleController,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: AppStrings.t('title', locale),
            helperText: AppStrings.t('choosePreset', locale),
            prefixIcon: const Icon(Icons.vpn_key_outlined, size: 20),
            suffixIcon: IconButton(
              icon: const Icon(Icons.bookmarks_outlined, size: 20),
              tooltip: AppStrings.t('choosePreset', locale),
              onPressed: _pickPreset,
            ),
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return AppStrings.t('requiredField', locale);
            }
            return null;
          },
        ),
        TextFormField(
          controller: _valueController,
          obscureText: _obscureValue,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: AppStrings.t('value', locale),
            helperText: existing != null
                ? AppStrings.t('keepValueHint', locale)
                : null,
            helperMaxLines: 2,
            prefixIcon: const Icon(Icons.key_outlined, size: 20),
            suffixIcon: IconButton(
              icon: Icon(
                _obscureValue ? Icons.visibility : Icons.visibility_off,
              ),
              tooltip: _obscureValue
                  ? AppStrings.t('showValue', locale)
                  : AppStrings.t('hideValue', locale),
              onPressed: () {
                setState(() {
                  _obscureValue = !_obscureValue;
                });
              },
            ),
          ),
          validator: (value) {
            if (existing == null && (value == null || value.isEmpty)) {
              return AppStrings.t('requiredField', locale);
            }
            return null;
          },
        ),
      ],
    );
  }
}

/// The preset catalog manager (R-053): add, rename and remove preset
/// titles. Catalog edits change only the catalog; saved Credentials
/// keep their own titles. Each destructive action confirms first and
/// explains that saved credentials are untouched.
Future<void> showPresetManagerSheet({
  required BuildContext context,
  required String locale,
  required NotebookStore store,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: LocketLayout.maxFormWidth),
    builder: (_) => _PresetManagerSheet(locale: locale, store: store),
  );
}

class _PresetManagerSheet extends StatefulWidget {
  const _PresetManagerSheet({required this.locale, required this.store});

  final String locale;
  final NotebookStore store;

  @override
  State<_PresetManagerSheet> createState() => _PresetManagerSheetState();
}

class _PresetManagerSheetState extends State<_PresetManagerSheet> {
  List<CredentialPreset> _presets = [];
  bool _loading = true;
  final TextEditingController _addController = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void dispose() {
    _addController.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    final presets = await widget.store.loadPresets();
    if (mounted) {
      setState(() {
        _presets = presets;
        _loading = false;
      });
    }
  }

  void _showError(String message) {
    if (mounted) {
      setState(() {
        _error = message;
      });
    }
  }

  Future<void> _addPreset() async {
    final title = _addController.text.trim();
    if (title.isEmpty) {
      _showError(AppStrings.t('requiredField', widget.locale));
      return;
    }
    try {
      await widget.store.addPreset(title);
      _addController.clear();
      await _reload();
    } on DuplicatePresetException {
      _showError(AppStrings.t('presetExists', widget.locale));
    } catch (_) {
      _showError(AppStrings.t('requiredField', widget.locale));
    }
  }

  Future<void> _renamePreset(CredentialPreset preset) async {
    // The dialog widget owns its text controller and disposes it when
    // the dialog itself is disposed, so the controller is never
    // disposed while the pop animation still uses it.
    final newTitle = await showDialog<String>(
      context: context,
      builder: (_) => _RenamePresetDialog(
        initial: preset.title,
        locale: widget.locale,
      ),
    );
    if (newTitle == null) {
      return;
    }
    final value = newTitle.trim();
    if (value.isEmpty || value == preset.title) {
      return;
    }
    try {
      await widget.store.renamePreset(preset.id, value);
      await _reload();
    } on DuplicatePresetException {
      _showError(AppStrings.t('presetExists', widget.locale));
    } catch (_) {
      _showError(AppStrings.t('requiredField', widget.locale));
    }
  }

  Future<void> _removePreset(CredentialPreset preset) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          icon: Icon(
            Icons.delete_outline,
            color: Theme.of(dialogContext).colorScheme.error,
            size: 28,
          ),
          title: Text(AppStrings.t('removePreset', widget.locale)),
          content: Text(
            '${preset.title}\n\n'
            '${AppStrings.t('removePresetNote', widget.locale)}',
          ),
          actions: [
            LocketTextButton(
              label: AppStrings.t('cancel', widget.locale),
              onPressed: () => Navigator.of(dialogContext).pop(false),
            ),
            LocketDangerButton(
              label: AppStrings.t('delete', widget.locale),
              icon: Icons.delete_outline,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await widget.store.removePreset(preset.id);
      await _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(
          children: [
            Center(
              child: Container(
                width: 32,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius:
                      BorderRadius.circular(LocketRadii.small),
                ),
              ),
            ),
            const SizedBox(height: LocketSpacing.lg),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                LocketSpacing.xxl,
                0,
                LocketSpacing.xxl,
                0,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      AppStrings.t('presetsTitle', locale),
                      style: LocketTypography.sectionTitle.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: AppStrings.t('cancel', locale),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  LocketSpacing.xxl,
                  LocketSpacing.xs,
                  LocketSpacing.xxl,
                  0,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 18,
                      color: scheme.error,
                    ),
                    const SizedBox(width: LocketSpacing.xs),
                    Expanded(
                      child: Text(
                        _error!,
                        style: LocketTypography.bodySmall.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                LocketSpacing.xxl,
                LocketSpacing.md,
                LocketSpacing.xxl,
                0,
              ),
              child: TextField(
                controller: _addController,
                decoration: InputDecoration(
                  labelText: AppStrings.t('presetTitleField', locale),
                  prefixIcon:
                      const Icon(Icons.add_circle_outline, size: 20),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.add),
                    tooltip: AppStrings.t('addPreset', locale),
                    onPressed: _addPreset,
                  ),
                ),
                onSubmitted: (_) => _addPreset(),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _presets.isEmpty
                      ? Center(
                          child: Text(
                            AppStrings.t('noResults', locale),
                            style: LocketTypography.bodyMedium.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(
                            LocketSpacing.xxl,
                            LocketSpacing.md,
                            LocketSpacing.xxl,
                            LocketSpacing.xxl,
                          ),
                          itemCount: _presets.length,
                          itemBuilder: (context, index) {
                            final preset = _presets[index];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                Icons.vpn_key_outlined,
                                size: 20,
                                color: scheme.onSurfaceVariant,
                              ),
                              title: Text(
                                preset.title,
                                style: LocketTypography.bodyLarge.copyWith(
                                  color: scheme.onSurface,
                                ),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: Icon(
                                      Icons.edit_outlined,
                                      size: 20,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                    tooltip: AppStrings.t(
                                      'renamePreset',
                                      locale,
                                    ),
                                    onPressed: () => _renamePreset(preset),
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      Icons.delete_outlined,
                                      size: 20,
                                      color: scheme.error,
                                    ),
                                    tooltip: AppStrings.t(
                                      'removePreset',
                                      locale,
                                    ),
                                    onPressed: () => _removePreset(preset),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}


/// The rename dialog for one preset title. It owns its text controller
/// and disposes it in its own State.dispose, so the controller is never
/// disposed while the dialog's pop animation is still running.
class _RenamePresetDialog extends StatefulWidget {
  const _RenamePresetDialog({required this.initial, required this.locale});

  final String initial;
  final String locale;

  @override
  State<_RenamePresetDialog> createState() => _RenamePresetDialogState();
}

class _RenamePresetDialogState extends State<_RenamePresetDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(AppStrings.t('renamePreset', widget.locale)),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(
          labelText: AppStrings.t('presetTitleField', widget.locale),
        ),
      ),
      actions: [
        LocketTextButton(
          label: AppStrings.t('cancel', widget.locale),
          onPressed: () => Navigator.of(context).pop(),
        ),
        LocketPrimaryButton(
          label: AppStrings.t('save', widget.locale),
          onPressed: () => Navigator.of(context).pop(_controller.text),
        ),
      ],
    );
  }
}
