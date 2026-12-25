import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../core/backup.dart';
import '../core/db/database.dart';
import '../core/jalali.dart';
import '../core/money.dart';
import '../core/sample_state.dart';
import '../core/settings_store.dart';
import '../core/theme.dart';
import '../ui/components.dart';

/// File save/pick seam so widget tests fake the platform dialogs.
abstract interface class BackupFileGateway {
  /// Returns true when the user saved the file, false on cancel.
  Future<bool> saveBackup(String fileName, Uint8List bytes);

  /// Returns the picked file bytes, or null on cancel.
  Future<Uint8List?> pickBackup();
}

class PlatformBackupFileGateway implements BackupFileGateway {
  const PlatformBackupFileGateway();

  @override
  Future<bool> saveBackup(String fileName, Uint8List bytes) async {
    // Phase-9 audit: the native dialog deactivates the Windows
    // window; suppress auto-lock while it is open.
    autoLockSuppressed.value = true;
    try {
      return await _save(fileName, bytes);
    } finally {
      autoLockSuppressed.value = false;
    }
  }

  Future<bool> _save(String fileName, Uint8List bytes) async {
    final uri = await FilePicker.saveFile(
      dialogTitle: 'ذخیره پشتیبان لاکت',
      fileName: fileName,
      bytes: bytes,
    );
    return uri != null;
  }

  @override
  Future<Uint8List?> pickBackup() async {
    autoLockSuppressed.value = true;
    try {
      return await _pick();
    } finally {
      autoLockSuppressed.value = false;
    }
  }

  Future<Uint8List?> _pick() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: [BackupService.fileExtension],
    );
    if (file == null) return null;
    return file.readAsBytes();
  }
}

/// Backup/export and restore page (R-048, step 4.4). Replaces the
/// sample backup screen. The backup passphrase is separate from the
/// app PIN and is explained as such; restore warns that it replaces
/// current data before anything is written.
class BackupPage extends StatefulWidget {
  const BackupPage({super.key, this.database, this.fileGateway, this.service});

  final LocketDatabase? database;
  final BackupFileGateway? fileGateway;

  /// Test seam: cheap-KDF service over an in-memory database.
  final BackupService? service;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool _busy = false;

  BackupService? get _service =>
      widget.service ??
      (widget.database == null ? null : BackupService(widget.database!));

  BackupFileGateway get _gateway =>
      widget.fileGateway ?? const PlatformBackupFileGateway();

  @override
  Widget build(BuildContext context) {
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(title: const Text('پشتیبان‌گیری و خروجی')),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.sizeOf(context).width >= 600 ? 32 : 110,
          ),
          children: [
            LocketCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Row(
                    children: [
                      LocketIconChip(icon: Icons.cloud_done_outlined),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'پشتیبان رمزنگاری‌شده',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'یک فایل پشتیبان از داده‌های لاکت می‌سازد که فقط با '
                    'گذرواژه پشتیبان باز می‌شود. این گذرواژه جدا از رمز '
                    'قفل برنامه است و اگر فراموش شود، فایل پشتیبان '
                    'دیگر قابل بازیابی نیست؛ آن را جای امن نگه دارید.',
                    style: TextStyle(
                      color: LocketColors.textSecondary,
                      height: 1.7,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _busy ? null : _export,
                    icon: const Icon(Icons.download_outlined),
                    label: const Text('ساختن فایل پشتیبان'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _restore,
                    icon: const Icon(Icons.upload_outlined),
                    label: const Text('بازیابی از فایل پشتیبان'),
                  ),
                  if (_busy) ...[
                    const SizedBox(height: 16),
                    Center(
                      child: Semantics(
                        label: 'در حال بارگذاری',
                        child: const CircularProgressIndicator(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _errorText(BackupException e) => switch (e.kind) {
    BackupErrorKind.wrongPassphrase =>
      'گذرواژه پشتیبان درست نیست یا فایل خراب شده است',
    BackupErrorKind.corrupted => 'این فایل پشتیبان لاکت نیست یا خراب شده است',
    BackupErrorKind.unsupportedVersion =>
      'این پشتیبان با نسخه تازه‌تری از لاکت ساخته شده است',
    BackupErrorKind.weakPassphrase => 'گذرواژه پشتیبان خیلی کوتاه است',
  };

  Future<void> _export() async {
    final service = _service;
    if (service == null) {
      _snack('دیتابیس هنوز باز نشده است');
      return;
    }
    final passphrase = await showLocketSheet<String>(
      context,
      child: const _PassphraseSheet(exportMode: true),
    );
    if (passphrase == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final bytes = await service.exportEncrypted(passphrase);
      final saved = await _gateway.saveBackup(
        service.suggestedFileName(),
        bytes,
      );
      _snack(saved ? 'فایل پشتیبان ذخیره شد' : 'ذخیره پشتیبان لغو شد');
    } on BackupException catch (e) {
      _snack(_errorText(e));
    } catch (_) {
      _snack('ساختن پشتیبان انجام نشد');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    final service = _service;
    if (service == null) {
      _snack('دیتابیس هنوز باز نشده است');
      return;
    }
    final bytes = await _gateway.pickBackup();
    if (bytes == null || !mounted) return;
    final passphrase = await showLocketSheet<String>(
      context,
      child: const _PassphraseSheet(exportMode: false),
    );
    if (passphrase == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final summary = await service.inspect(bytes, passphrase);
      if (!mounted) return;
      final date = jalaliFromGregorian(summary.createdAt.toLocal());
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('بازیابی پشتیبان؟'),
          content: Text(
            'این پشتیبان در ${toPersianDigits('${date.day}')} '
            '${date.monthName} ${toPersianDigits('${date.year}')} ساخته '
            'شده و ${toPersianDigits('${summary.rowCount}')} رکورد دارد. '
            'بازیابی، داده‌های فعلی لاکت را با داده‌های این فایل '
            'جایگزین می‌کند و برگشت‌پذیر نیست.',
            style: const TextStyle(height: 1.7),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('انصراف'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('بازیابی کن'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await service.restore(bytes, passphrase);
      // Restored settings apply immediately (step 4.5).
      await SettingsPersistence.reload();
      _snack('پشتیبان بازیابی شد');
    } on BackupException catch (e) {
      _snack(_errorText(e));
    } catch (_) {
      _snack('بازیابی پشتیبان انجام نشد');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

/// Passphrase entry for export (with confirmation + strength hint)
/// or restore (single entry). Returns the passphrase or null.
class _PassphraseSheet extends StatefulWidget {
  const _PassphraseSheet({required this.exportMode});
  final bool exportMode;

  @override
  State<_PassphraseSheet> createState() => _PassphraseSheetState();
}

class _PassphraseSheetState extends State<_PassphraseSheet> {
  final _first = TextEditingController();
  final _second = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strength = backupPassphraseStrength(_first.text);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.exportMode ? 'گذرواژه پشتیبان' : 'گذرواژه فایل پشتیبان',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            widget.exportMode
                ? 'گذرواژه‌ای جدا از رمز قفل برنامه انتخاب کنید؛ '
                      'دست‌کم ${toPersianDigits('$backupPassphraseMinLength')} '
                      'نویسه. بدون آن فایل پشتیبان باز نمی‌شود.'
                : 'گذرواژه‌ای را که هنگام ساختن این پشتیبان انتخاب '
                      'کردید وارد کنید.',
            style: const TextStyle(
              color: LocketColors.textSecondary,
              height: 1.7,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _first,
            autofocus: true,
            textInputAction: widget.exportMode
                ? TextInputAction.next
                : TextInputAction.done,
            onSubmitted: widget.exportMode ? null : (_) => _submit(),
            obscureText: _obscure,
            textDirection: TextDirection.ltr,
            onChanged: (_) => setState(() => _error = null),
            decoration: InputDecoration(
              labelText: 'گذرواژه پشتیبان',
              suffixIcon: IconButton(
                tooltip: _obscure ? 'نمایش گذرواژه' : 'پنهان کردن گذرواژه',
                icon: Icon(
                  _obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
          ),
          if (widget.exportMode) ...[
            const SizedBox(height: 10),
            _StrengthHint(strength: strength),
            const SizedBox(height: 12),
            TextField(
              controller: _second,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              obscureText: _obscure,
              textDirection: TextDirection.ltr,
              onChanged: (_) => setState(() => _error = null),
              decoration: const InputDecoration(
                labelText: 'تکرار گذرواژه پشتیبان',
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: LocketColors.danger)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _submit,
            child: Text(widget.exportMode ? 'ادامه' : 'بررسی فایل'),
          ),
        ],
      ),
    );
  }

  void _submit() {
    final passphrase = _first.text;
    if (widget.exportMode) {
      if (passphrase.length < backupPassphraseMinLength) {
        setState(
          () => _error =
              'گذرواژه باید دست‌کم '
              '${toPersianDigits('$backupPassphraseMinLength')} نویسه باشد',
        );
        return;
      }
      if (passphrase != _second.text) {
        setState(() => _error = 'دو گذرواژه یکسان نیستند');
        return;
      }
    } else if (passphrase.isEmpty) {
      setState(() => _error = 'گذرواژه را وارد کنید');
      return;
    }
    Navigator.of(context).pop(passphrase);
  }
}

class _StrengthHint extends StatelessWidget {
  const _StrengthHint({required this.strength});
  final int strength;

  @override
  Widget build(BuildContext context) {
    final labels = ['خیلی کوتاه', 'ضعیف', 'متوسط', 'قوی'];
    final colors = [
      LocketColors.danger,
      LocketColors.warning,
      LocketColors.accent,
      LocketColors.positive,
    ];
    return Row(
      children: [
        for (var i = 0; i < 3; i++) ...[
          Expanded(
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                color: i < strength ? colors[strength] : LocketColors.separator,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          if (i < 2) const SizedBox(width: 6),
        ],
        const SizedBox(width: 10),
        Text(
          labels[strength],
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: colors[strength],
          ),
        ),
      ],
    );
  }
}
