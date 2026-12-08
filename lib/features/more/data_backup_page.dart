// Data & backup (R-142, R-D8): the Settings data-safety block as its
// own sub-page — export, import, full backup and restore. Moved
// verbatim from SettingsPage, which now keeps a single "Data &
// backup" row. The page carries ONE warning line at the top (the
// export warning); the confirm dialogs keep their own warning, which
// guards the destructive/share action.

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/utils/format.dart';
import '../../core/utils/share_file.dart';
import '../../core/widgets/page_header.dart';
import '../authenticator/backup_password_sheet.dart';
import '../authenticator/picked_backup_file.dart';
import 'data_export.dart';
import 'full_backup.dart';

/// Data & backup sub-page (R-090, R-119): one explicit tap builds a
/// JSON copy of the owner's data and hands it to the platform share
/// sheet; the standard export reads back in; the full backup is the
/// same content plus the vault secrets, encrypted with a password.
/// The warning is shown once, on the page, and again in the export
/// confirmation dialog before the file is created.
class DataBackupPage extends StatefulWidget {
  const DataBackupPage({
    super.key,
    required this.locale,
    this.exporter,
    this.importer,
    this.fullBackupBuilder,
    this.fullBackupService,
    this.shareFileFn,
  });

  final String locale;

  /// Builds the export file. Defaults to the real [DataExporter];
  /// tests inject a fake to control the bytes (or the failure).
  final DataExporter? exporter;

  /// Applies a standard export file (R-119). Defaults to the real
  /// [DataImporter]; tests inject a fake recording the applied rows.
  final DataImporter? importer;

  /// Builds the encrypted full backup (R-119). Defaults to the real
  /// [FullBackupBuilder]; tests inject a fake payload.
  final FullBackupBuilder? fullBackupBuilder;

  /// Encrypts/decrypts/restores the full backup (R-119). Defaults to
  /// the real [FullBackupService]; tests inject a fake.
  final FullBackupService? fullBackupService;

  /// Hands a built file to the platform share sheet. Defaults to
  /// [shareFile]; tests inject a recording fake so the real sheet is
  /// never opened.
  final ShareFileFunction? shareFileFn;

  @override
  State<DataBackupPage> createState() => _DataBackupPageState();
}

class _DataBackupPageState extends State<DataBackupPage> {
  late String _locale;

  @override
  void initState() {
    super.initState();
    _locale = widget.locale;
  }

  @override
  void didUpdateWidget(covariant DataBackupPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.locale != oldWidget.locale) {
      _locale = widget.locale;
    }
  }

  /// True while the export file is being built and shared. The
  /// export button is replaced by a progress row, so a second tap
  /// cannot start a second export while one is running.
  bool _exporting = false;

  /// True while an import is reading its file / writing rows (R-119).
  bool _importing = false;

  /// True while the full backup is being built and shared (R-119).
  bool _backingUp = false;

  /// True while a full backup is being restored (R-119).
  bool _restoringBackup = false;

  /// Data export (R-090). The warning is shown in a confirmation
  /// dialog BEFORE anything is built or shared, so the owner knows
  /// exactly what the file contains before it exists. The file is
  /// built only after the explicit confirm tap, and handed to the
  /// platform share sheet — nothing is uploaded or saved anywhere by
  /// the app itself.
  Future<void> _exportData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.file_download_outlined,
          size: 28,
          color: LocketTheme.colorsOf(context).onSurfaceVariant,
        ),
        title: Text(AppStrings.t('exportConfirmTitle', _locale)),
        content: Text(AppStrings.t('exportWarning', _locale)),
        actions: [
          LocketTextButton(
            label: AppStrings.t('cancel', _locale),
            onPressed: () => Navigator.of(context).pop(false),
          ),
          LocketPrimaryButton(
            label: AppStrings.t('exportConfirmAction', _locale),
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() {
      _exporting = true;
    });
    try {
      final bytes = await (widget.exporter ?? DataExporter()).build();
      final shared = await (widget.shareFileFn ?? shareFile)(
        fileName: DataExport.fileNameFor(DateTime.now()),
        bytes: bytes,
      );
      if (!mounted) {
        return;
      }
      showLocketSnackBar(
        context,
        AppStrings.t(shared ? 'exportShared' : 'exportFailed', _locale),
      );
    } catch (_) {
      // A store read failed (corrupt data): no partial file is ever
      // shared, and the owner is told the export did not happen.
      if (!mounted) {
        return;
      }
      showLocketSnackBar(
        context,
        AppStrings.t('exportLoadFailed', _locale),
      );
    } finally {
      if (mounted) {
        setState(() {
          _exporting = false;
        });
      }
    }
  }

  /// Asks the owner to pick a `.json` file with the native picker
  /// (the R-091 pattern, D-089). The bytes are read into memory
  /// through the picked file handle — on Android the file may live
  /// behind a content URI with no local path — and the same 1 MB cap
  /// applies: a backup is a few KB, so anything over it is not a
  /// file the app wrote (S-S07).
  static Future<PickedBackupFile?> _pickJsonFile() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['json'],
    );
    if (file == null) {
      return null;
    }
    final length = file.lengthSync();
    if (length != null && length > maxPickedBackupFileBytes) {
      throw const PickedBackupFileTooLargeException();
    }
    final bytes = await file.readAsBytes();
    return PickedBackupFile(name: file.name, bytes: bytes);
  }

  /// The preview dialog both imports share (R-119: preview counts,
  /// nothing written until confirmed). One line per section with its
  /// row count; [secretsLine] is null for the standard import (no
  /// secrets there) and the secret count for the full backup.
  Future<bool> _showPreviewDialog({
    required String title,
    required List<String> lines,
    String? secretsLine,
    required String confirmLabel,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.restore_outlined,
          size: 28,
          color: LocketTheme.colorsOf(context).onSurfaceVariant,
        ),
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in lines)
              if (line.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: LocketSpacing.xs),
                  child: Text(
                    line,
                    style: LocketTypography.bodyMedium,
                  ),
                ),
            if (secretsLine != null)
              Padding(
                padding: const EdgeInsets.only(bottom: LocketSpacing.xs),
                child: Text(
                  secretsLine,
                  style: LocketTypography.bodyMedium,
                ),
              ),
          ],
        ),
        actions: [
          LocketTextButton(
            label: AppStrings.t('cancel', _locale),
            onPressed: () => Navigator.of(context).pop(false),
          ),
          LocketPrimaryButton(
            label: confirmLabel,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  /// Import (R-119): pick the standard export file, parse it (a
  /// file that is not a readable Locket export changes nothing),
  /// show the counts, and only after the confirm tap merge the rows
  /// by id — existing ids replaced, new ids added, nothing deleted.
  Future<void> _importData() async {
    if (_importing) {
      return;
    }
    final PickedBackupFile? picked;
    try {
      picked = await _pickJsonFile();
    } on PickedBackupFileTooLargeException {
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('restoreFileTooLarge', _locale),
        );
      }
      return;
    }
    if (picked == null || !mounted) {
      return;
    }
    final DataImportPreview preview;
    try {
      preview = (widget.importer ?? DataImporter()).parse(picked.bytes);
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('importFailed', _locale),
        );
      }
      return;
    }
    final confirmed = await _showPreviewDialog(
      title: AppStrings.t('importConfirmTitle', _locale),
      lines: [
        AppStrings.t('importCountAccounts', _locale).replaceFirst(
          '{count}',
          toLocalizedDigits('${preview.accounts.length}', _locale),
        ),
        AppStrings.t('importCountDocuments', _locale).replaceFirst(
          '{count}',
          toLocalizedDigits('${preview.documents.length}', _locale),
        ),
        AppStrings.t('importCountAssets', _locale).replaceFirst(
          '{count}',
          toLocalizedDigits('${preview.otherAssets.length}', _locale),
        ),
        AppStrings.t('importCountDues', _locale).replaceFirst(
          '{count}',
          toLocalizedDigits('${preview.dues.length}', _locale),
        ),
        AppStrings.t('importCountProfiles', _locale).replaceFirst(
          '{count}',
          toLocalizedDigits('${preview.profiles.length}', _locale),
        ),
        AppStrings.t('importCountCredentials', _locale).replaceFirst(
          '{count}',
          toLocalizedDigits('${preview.credentials.length}', _locale),
        ),
        AppStrings.t('importCountPresets', _locale).replaceFirst(
          '{count}',
          toLocalizedDigits('${preview.presets.length}', _locale),
        ),
      ],
      confirmLabel: AppStrings.t('importConfirmAction', _locale),
    );
    if (!confirmed || !mounted) {
      return;
    }
    setState(() {
      _importing = true;
    });
    try {
      await (widget.importer ?? DataImporter()).apply(preview);
      if (!mounted) {
        return;
      }
      showLocketSnackBar(
        context,
        AppStrings.t('importDone', _locale),
      );
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('importFailed', _locale),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _importing = false;
        });
      }
    }
  }

  /// Full backup (R-119): password (twice), then everything — the
  /// export content plus the vault secrets — is encrypted and handed
  /// to the share sheet. The password is never stored.
  Future<void> _fullBackup() async {
    if (_backingUp) {
      return;
    }
    final password = await showBackupPasswordSheet(
      context: context,
      locale: _locale,
      isRestore: false,
    );
    if (password == null || !mounted) {
      return;
    }
    setState(() {
      _backingUp = true;
    });
    try {
      final payload =
          await (widget.fullBackupBuilder ?? FullBackupBuilder()).build();
      if (payload.document.isEmpty ||
          (payload.authenticatorSecrets.isEmpty &&
              payload.notebookSecrets.isEmpty &&
              payload.cvv2ByAccountId.isEmpty)) {
        // Not a hard rule, but a backup of literally nothing is
        // almost always a mistake — say so instead of writing an
        // empty archive.
        if (mounted) {
          showLocketSnackBar(
            context,
            AppStrings.t('fullBackupEmpty', _locale),
          );
        }
        return;
      }
      final bytes = (widget.fullBackupService ?? FullBackupService())
          .encryptPayload(payload: payload, password: password);
      final shared = await (widget.shareFileFn ?? shareFile)(
        fileName: FullBackupService.backupFileName(),
        bytes: bytes,
      );
      if (!mounted) {
        return;
      }
      showLocketSnackBar(
        context,
        AppStrings.t(
          shared ? 'fullBackupReady' : 'exportFailed',
          _locale,
        ),
      );
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('exportLoadFailed', _locale),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _backingUp = false;
        });
      }
    }
  }

  /// Restore full backup (R-119): pick the file, ask for its
  /// password, decrypt (a wrong password restores nothing), show
  /// the counts including the secret values, and only after the
  /// confirm tap write — secrets first (all-or-nothing, verified by
  /// read-back), then structure merged by id.
  Future<void> _restoreFullBackup() async {
    if (_restoringBackup) {
      return;
    }
    final PickedBackupFile? picked;
    try {
      picked = await _pickJsonFile();
    } on PickedBackupFileTooLargeException {
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('restoreFileTooLarge', _locale),
        );
      }
      return;
    }
    if (picked == null || !mounted) {
      return;
    }
    final password = await showBackupPasswordSheet(
      context: context,
      locale: _locale,
      isRestore: true,
      fileName: picked.name,
    );
    if (password == null || !mounted) {
      return;
    }
    final FullBackupPayload payload;
    try {
      payload = (widget.fullBackupService ?? FullBackupService())
          .decryptPayload(bytes: picked.bytes, password: password);
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('restoreWrongPassword', _locale),
        );
      }
      return;
    }
    final document = payload.document;
    int countOf(String key) {
      final raw = document[key];
      return raw is List ? raw.length : 0;
    }
    final notebook = document['notebook'];
    int notebookCountOf(String key) {
      final host = notebook is Map<String, dynamic> ? notebook[key] : null;
      return host is List ? host.length : 0;
    }

    final confirmed = await _showPreviewDialog(
      title: AppStrings.t('restoreFullBackupConfirmTitle', _locale),
      lines: [
        AppStrings.t('importCountAccounts', _locale).replaceFirst(
          '{count}',
          toLocalizedDigits('${countOf('bankAccounts')}', _locale),
        ),
        AppStrings.t('importCountDocuments', _locale).replaceFirst(
          '{count}',
          toLocalizedDigits('${countOf('ledgerDocuments')}', _locale),
        ),
        AppStrings.t('importCountAssets', _locale).replaceFirst(
          '{count}',
          toLocalizedDigits('${countOf('otherAssets')}', _locale),
        ),
        AppStrings.t('importCountDues', _locale).replaceFirst(
          '{count}',
          toLocalizedDigits('${countOf('dues')}', _locale),
        ),
        AppStrings.t('importCountProfiles', _locale).replaceFirst(
          '{count}',
          toLocalizedDigits('${notebookCountOf('profiles')}', _locale),
        ),
        AppStrings.t('importCountCredentials', _locale).replaceFirst(
          '{count}',
          toLocalizedDigits('${notebookCountOf('credentials')}', _locale),
        ),
      ],
      secretsLine: AppStrings.t('restoreCountSecrets', _locale).replaceFirst(
        '{count}',
        toLocalizedDigits('${payload.secretsCount}', _locale),
      ),
      confirmLabel: AppStrings.t('restoreFullBackup', _locale),
    );
    if (!confirmed || !mounted) {
      return;
    }
    setState(() {
      _restoringBackup = true;
    });
    try {
      await (widget.fullBackupService ?? FullBackupService())
          .applyRestore(payload: payload);
      if (!mounted) {
        return;
      }
      showLocketSnackBar(
        context,
        AppStrings.t('restoreDoneFull', _locale),
      );
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('restoreFailed', _locale),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _restoringBackup = false;
        });
      }
    }
  }
  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    return Scaffold(
      // R-142 (R-D2): the bare AppBar restores the system back
      // affordance on this pushed page (same form as the Settings
      // tab, R-086 F-26); the PageHeader below stays the title.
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
                    title: AppStrings.t('dataBackupSection', _locale),
                  ),
                  const SizedBox(height: LocketSpacing.sectionGap),
                  // R-142 (R-D8): the page's ONE warning line. The
                  // export warning used to ship twice on the
                  // Settings page (page sentence + confirm dialog);
                  // the dialog keeps its own warning, the page
                  // carries this single line.
                  Text(
                    AppStrings.t('exportWarning', _locale),
                    style: LocketTypography.bodySmall.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: LocketSpacing.sectionGap),
                  // Data export (R-090): one explicit tap builds a
                  // JSON copy of the owner's data and hands it to the
                  // platform share sheet. The warning lives once, at
                  // the top of this page, and again in the
                  // confirmation dialog before the file is created.
                  LocketCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LocketListRow(
                          icon: Icons.file_download_outlined,
                          title: AppStrings.t('exportData', _locale),
                          subtitle:
                              AppStrings.t('exportSubtitle', _locale),
                          // U-N03: the subtitle is a full sentence
                          // (407 px at caption size) that needs three
                          // lines in the 200 px column at 320 px and
                          // at 1.3x text scale; two lines truncated
                          // it with "…". Three lines show it in full,
                          // and the cap keeps the row bounded. The
                          // same information is also in the warning
                          // paragraph directly below.
                          subtitleMaxLines: 3,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            LocketSpacing.lg,
                            0,
                            LocketSpacing.lg,
                            LocketSpacing.lg,
                          ),
                          // R-142 (R-D8): no warning paragraph here
                          // any more — the page carries the one
                          // warning line at the top.
                          child: _exporting
                              ? Row(
                                  children: [
                                    SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: colors.primaryText,
                                      ),
                                    ),
                                    const SizedBox(
                                      width: LocketSpacing.md,
                                    ),
                                    Text(
                                      AppStrings.t(
                                        'exportPreparing',
                                        _locale,
                                      ),
                                      style: LocketTypography.bodyMedium
                                          .copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                )
                              : LocketPrimaryButton(
                                  label: AppStrings.t(
                                    'exportData',
                                    _locale,
                                  ),
                                  onPressed: _exportData,
                                ),
                        ),
                      ],
                    ),
                  ),
                  // R-119 Import (Phase 4): the standard export file
                  // read back in — preview counts, nothing written
                  // until the owner confirms, merge by id, no secrets.
                  LocketCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LocketListRow(
                          icon: Icons.file_upload_outlined,
                          title: AppStrings.t('importData', _locale),
                          subtitle:
                              AppStrings.t('importSubtitle', _locale),
                          subtitleMaxLines: 4,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            LocketSpacing.lg,
                            0,
                            LocketSpacing.lg,
                            LocketSpacing.lg,
                          ),
                          child: _importing
                              ? Row(
                                  children: [
                                    SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: colors.primaryText,
                                      ),
                                    ),
                                    const SizedBox(
                                      width: LocketSpacing.md,
                                    ),
                                    Text(
                                      AppStrings.t('scanning', _locale),
                                      style: LocketTypography.bodyMedium
                                          .copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                )
                              : LocketSecondaryButton(
                                  label: AppStrings.t('importData', _locale),
                                  onPressed: _importData,
                                ),
                        ),
                      ],
                    ),
                  ),
                  // R-119 Full backup (Phase 4): one password-
                  // encrypted file with the secrets included, so
                  // export -> wipe -> restore reproduces everything.
                  LocketCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LocketListRow(
                          icon: Icons.enhanced_encryption_outlined,
                          title: AppStrings.t('fullBackup', _locale),
                          subtitle:
                              AppStrings.t('fullBackupSubtitle', _locale),
                          subtitleMaxLines: 4,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            LocketSpacing.lg,
                            0,
                            LocketSpacing.lg,
                            LocketSpacing.lg,
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _backingUp
                                    ? const Center(
                                        child: SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      )
                                    : LocketPrimaryButton(
                                        label: AppStrings.t(
                                          'fullBackup',
                                          _locale,
                                        ),
                                        onPressed: _fullBackup,
                                      ),
                              ),
                              const SizedBox(width: LocketSpacing.md),
                              Expanded(
                                child: _restoringBackup
                                    ? const Center(
                                        child: SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      )
                                    : LocketSecondaryButton(
                                        label: AppStrings.t(
                                          'restoreFullBackup',
                                          _locale,
                                        ),
                                        onPressed: _restoreFullBackup,
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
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
