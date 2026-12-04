import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';
import '../../core/widgets/edit_sheet.dart';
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
  late final TextEditingController _titleController = TextEditingController(
    text: widget.existing?.title ?? '',
  );
  final TextEditingController _valueController = TextEditingController();
  bool _obscureValue = true;

  @override
  void dispose() {
    _titleController.dispose();
    _valueController.dispose();
    super.dispose();
  }

  Future<void> _pickPreset() async {
    // C-N04: the picker used to be a hand-rolled AlertDialog with raw
    // ListTiles and the raw colour scheme. It is a bottom sheet now,
    // with the same drag handle, title row and list rows as every
    // other sheet, and Design System colours throughout.
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: LocketLayout.maxFormWidth),
      builder: (sheetContext) {
        final scheme = LocketTheme.colorsOf(sheetContext);
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            LocketSpacing.xxl,
            LocketSpacing.md,
            LocketSpacing.xxl,
            LocketSpacing.xxl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 32,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(LocketRadii.full),
                  ),
                ),
              ),
              const SizedBox(height: LocketSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      AppStrings.t('presetsTitle', widget.locale),
                      style: LocketTypography.sectionTitle.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: AppStrings.t('close', widget.locale),
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                ],
              ),
              const SizedBox(height: LocketSpacing.md),
              if (widget.presets.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(LocketSpacing.lg),
                  child: Text(
                    AppStrings.t('noResults', widget.locale),
                    style: LocketTypography.bodyMedium.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: widget.presets.length,
                    itemBuilder: (context, index) {
                      final preset = widget.presets[index];
                      return LocketListRow(
                        icon: Icons.vpn_key_outlined,
                        iconColor: scheme.primaryText,
                        title: preset.title,
                        onTap: () =>
                            Navigator.of(sheetContext).pop(preset.title),
                      );
                    },
                  ),
                ),
              const SizedBox(height: LocketSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  LocketTextButton(
                    label: AppStrings.t('cancel', widget.locale),
                    onPressed: () => Navigator.of(sheetContext).pop(),
                  ),
                  const SizedBox(width: LocketSpacing.sm),
                  LocketSecondaryButton(
                    label: AppStrings.t('managePresets', widget.locale),
                    onPressed: () async {
                      Navigator.of(sheetContext).pop();
                      await showPresetManagerSheet(
                        context: context,
                        locale: widget.locale,
                        store: widget.store,
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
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
    final scheme = LocketTheme.colorsOf(context);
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
        LocketTextField(
          controller: _titleController,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          enableSuggestions: false,
          label: AppStrings.t('title', locale),
          helper: AppStrings.t('choosePreset', locale),
          prefixIcon: Icon(
            Icons.vpn_key_outlined,
            size: 20,
            color: scheme.primaryText,
          ),
          suffixIcon: IconButton(
            icon: Icon(
              Icons.bookmarks_outlined,
              size: 20,
              color: scheme.primaryText,
            ),
            tooltip: AppStrings.t('choosePreset', locale),
            onPressed: _pickPreset,
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return AppStrings.t('requiredField', locale);
            }
            return null;
          },
        ),
        LocketTextField(
          controller: _valueController,
          obscureText: _obscureValue,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.done,
          label: AppStrings.t('value', locale),
          helper: existing != null
              ? AppStrings.t('keepValueHint', locale)
              : null,
          helperMaxLines: 2,
          prefixIcon: Icon(
            Icons.key_outlined,
            size: 20,
            color: scheme.primaryText,
          ),
          suffixIcon: IconButton(
            icon: Icon(
              _obscureValue ? Icons.visibility : Icons.visibility_off,
              color: scheme.primaryText,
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
      // C-S06: a save failure is not a missing field; say so.
      _showError(AppStrings.t('saveFailed', widget.locale));
    }
  }

  Future<void> _renamePreset(CredentialPreset preset) async {
    // C-N04: the rename used to be a hand-rolled AlertDialog; it is a
    // bottom sheet on the shared form pattern now.
    final newTitle = await showEditSheet<String>(
      context: context,
      builder: (_) =>
          _RenamePresetSheet(initial: preset.title, locale: widget.locale),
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
      _showError(AppStrings.t('saveFailed', widget.locale));
    }
  }

  Future<void> _removePreset(CredentialPreset preset) async {
    // C-N04: the shared delete confirmation instead of a hand-rolled
    // AlertDialog (the old one also read the raw colour scheme).
    final confirmed = await showLocketDeleteConfirm(
      context: context,
      title: AppStrings.t('removePreset', widget.locale),
      body: AppStrings.t('removePresetNote', widget.locale),
      itemName: preset.title,
      deleteLabel: AppStrings.t('delete', widget.locale),
      cancelLabel: AppStrings.t('cancel', widget.locale),
    );
    if (confirmed != true) {
      return;
    }
    // C-02: a failed removal used to throw out of the tap handler
    // with no feedback; report it like any other save failure.
    try {
      await widget.store.removePreset(preset.id);
      await _reload();
    } catch (_) {
      _showError(AppStrings.t('saveFailed', widget.locale));
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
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
                  borderRadius: BorderRadius.circular(LocketRadii.small),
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
                      color: scheme.error.color,
                    ),
                    const SizedBox(width: LocketSpacing.xs),
                    Expanded(
                      child: Text(
                        _error!,
                        style: LocketTypography.bodySmall.copyWith(
                          color: scheme.error.color,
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
              child: LocketTextField(
                controller: _addController,
                label: AppStrings.t('presetTitleField', locale),
                prefixIcon: Icon(
                  Icons.add_circle_outline,
                  size: 20,
                  color: scheme.primaryText,
                ),
                suffixIcon: IconButton(
                  icon: Icon(Icons.add, color: scheme.primaryText),
                  tooltip: AppStrings.t('addPreset', locale),
                  onPressed: _addPreset,
                ),
                onSubmitted: (_) => _addPreset(),
              ),
            ),
            Expanded(
              child: _loading
                  // U-N3: skeleton rows in place of a bare spinner.
                  ? const Padding(
                      padding: EdgeInsets.all(LocketSpacing.pagePadding),
                      child: LocketSkeletonList(),
                    )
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
                        return LocketListRow(
                          icon: Icons.vpn_key_outlined,
                          iconColor: scheme.primaryText,
                          title: preset.title,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: Icon(
                                  Icons.edit_outlined,
                                  size: 20,
                                  color: scheme.onSurfaceVariant,
                                ),
                                tooltip: AppStrings.t('renamePreset', locale),
                                onPressed: () => _renamePreset(preset),
                              ),
                              IconButton(
                                icon: Icon(
                                  Icons.delete_outlined,
                                  size: 20,
                                  color: scheme.error.color,
                                ),
                                tooltip: AppStrings.t('removePreset', locale),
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

/// The rename sheet for one preset title, on the shared form
/// pattern. It owns its text controller and form key and disposes the
/// controller in its own State.dispose, so the controller is never
/// disposed while the pop animation still uses it.
class _RenamePresetSheet extends StatefulWidget {
  const _RenamePresetSheet({required this.initial, required this.locale});

  final String initial;
  final String locale;

  @override
  State<_RenamePresetSheet> createState() => _RenamePresetSheetState();
}

class _RenamePresetSheetState extends State<_RenamePresetSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EditBottomSheet(
      title: AppStrings.t('renamePreset', widget.locale),
      formKey: _formKey,
      fields: [
        LocketTextField(
          controller: _controller,
          autofocus: true,
          label: AppStrings.t('presetTitleField', widget.locale),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return AppStrings.t('requiredField', widget.locale);
            }
            return null;
          },
        ),
      ],
      onSave: () => Navigator.of(context).pop(_controller.text),
      locale: widget.locale,
    );
  }
}
