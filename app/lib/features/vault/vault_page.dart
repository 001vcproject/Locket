import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart' show toPersianDigits;
import '../../core/theme.dart';
import '../../ui/components.dart';
import 'password_tools.dart';
import 'vault.dart';

/// How long a revealed secret stays visible before it hides
/// itself again (step 7.2). Backgrounding the app hides it at
/// once, whatever the timer says.
const vaultRevealTimeout = Duration(seconds: 30);

/// Vault tab (steps 7.1-7.2, R-017/R-037): real passwords and
/// tokens from the encrypted database. No separate vault lock —
/// app PIN/fingerprint entry is enough (R-037). Secrets are
/// masked by default; the detail page reveals with the eye
/// (auto re-hide), copies with clipboard auto-clear, and the
/// editor can generate a password with a strength hint. Live
/// TOTP codes are step 7.3.
class VaultPage extends StatefulWidget {
  const VaultPage({super.key, this.database, this.clipboard});

  final LocketDatabase? database;

  /// Injectable for tests; defaults to the shared clipboard.
  final VaultClipboard? clipboard;

  @override
  State<VaultPage> createState() => _VaultPageState();
}

class _VaultPageState extends State<VaultPage> {
  VaultFilter _filter = VaultFilter.all;
  String _query = '';
  List<VaultEntry> _entries = const [];
  bool _loading = true;

  VaultService? get _service =>
      widget.database == null ? null : VaultService(widget.database!);

  VaultClipboard get _clipboard => widget.clipboard ?? vaultClipboard;

  /// Copy without ever putting the value in the feedback text.
  Future<void> _copy(String value, String label) async {
    final delay = await _clipboard.copy(value);
    if (!mounted) return;
    _snack(
      '$label کپی شد؛ کلیپ‌بورد پس از '
      '${toPersianDigits('${delay.inSeconds}')} ثانیه پاک می‌شود',
    );
  }

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final service = _service;
    if (service == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final entries = await service.list(filter: _filter, query: _query);
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _loading = false;
    });
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openDetail(VaultEntry entry) async {
    final service = _service;
    if (service == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VaultDetailPage(
          service: service,
          itemId: entry.item.id,
          clipboard: _clipboard,
        ),
      ),
    );
    await _reload();
  }

  Future<void> _openEditor({VaultKind kind = VaultKind.password}) async {
    final service = _service;
    if (service == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => VaultEditorPage(service: service, initialKind: kind),
      ),
    );
    await _reload();
  }

  Future<void> _act(Future<void> Function(VaultService s) action) async {
    final service = _service;
    if (service == null) return;
    await action(service);
    await _reload();
  }

  Future<void> _confirmDeleteForever(VaultEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف همیشگی؟'),
        content: Text(
          '«${entry.item.title}» برای همیشه حذف می‌شود و برگشتی ندارد.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('انصراف'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'حذف همیشگی',
              style: TextStyle(color: LocketColors.danger),
            ),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _act((s) => s.deleteForever(entry.item.id));
      if (mounted) _snack('برای همیشه حذف شد');
    }
  }

  static const _filters = <(VaultFilter, String)>[
    (VaultFilter.all, 'همه'),
    (VaultFilter.favorites, 'علاقه‌مندی‌ها'),
    (VaultFilter.passwords, 'رمزها'),
    (VaultFilter.tokens, 'توکن‌ها'),
    (VaultFilter.trash, 'سطل'),
  ];

  String get _emptyMessage => switch (_filter) {
    VaultFilter.all =>
      _query.isEmpty
          ? 'هنوز چیزی در گاوصندوق نیست. با دکمه زیر اولین رمز را اضافه کن.'
          : 'چیزی با این جست‌وجو پیدا نشد.',
    VaultFilter.favorites => 'مورد علاقه‌ای نیست.',
    VaultFilter.passwords => 'رمزی نیست.',
    VaultFilter.tokens => 'توکنی نیست.',
    VaultFilter.trash => 'سطل خالی است.',
  };

  @override
  Widget build(BuildContext context) {
    // No large repeated section title on main tabs (R-051).
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
      children: [
        TextField(
          decoration: InputDecoration(
            hintText: 'جست‌وجو در گاوصندوق',
            prefixIcon: const Icon(Icons.search),
            filled: true,
            fillColor: LocketColors.onColor.withValues(alpha: 0.72),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(LocketRadius.full),
              borderSide: BorderSide.none,
            ),
          ),
          onChanged: (v) {
            _query = v.trim();
            _reload();
          },
        ),
        const SizedBox(height: LocketSpace.x3),
        Wrap(
          spacing: LocketSpace.x2,
          runSpacing: LocketSpace.x2,
          children: [
            for (final (filter, label) in _filters)
              ChoiceChip(
                label: Text(label),
                selected: _filter == filter,
                onSelected: (_) {
                  setState(() => _filter = filter);
                  _reload();
                },
              ),
          ],
        ),
        const SizedBox(height: LocketSpace.x4),
        if (_loading)
          const LocketSkeleton(height: 96)
        else if (_entries.isEmpty)
          LocketEmptyState(
            icon: _filter == VaultFilter.trash
                ? Icons.delete_outline
                : Icons.lock_outline,
            message: _emptyMessage,
          )
        else
          for (final entry in _entries) ...[
            _vaultCard(entry),
            const SizedBox(height: LocketSpace.x3),
          ],
        const SizedBox(height: LocketSpace.x2),
        Row(
          children: [
            Expanded(
              child: LocketButton(
                label: 'رمز جدید',
                onPressed: _service == null ? null : () => _openEditor(),
              ),
            ),
            const SizedBox(width: LocketSpace.x3),
            Expanded(
              child: LocketButton(
                label: 'توکن جدید',
                kind: LocketButtonKind.secondary,
                onPressed: _service == null
                    ? null
                    : () => _openEditor(kind: VaultKind.token),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _vaultCard(VaultEntry entry) {
    final item = entry.item;
    return LocketCard(
      onTap: () => _openDetail(entry),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LocketIconChip(icon: vaultKindIcon(entry.kind)),
          const SizedBox(width: LocketSpace.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        item.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (item.favorite && !entry.trashed)
                      const Icon(
                        Icons.star,
                        size: 16,
                        color: LocketColors.accent,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  entry.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: LocketColors.textSecondary),
                ),
                const SizedBox(height: 2),
                // Masked secret is announced as hidden, not as a
                // string of bullets (design system 12, audit).
                Semantics(
                  label: '${entry.kind.label} پنهان است',
                  child: ExcludeSemantics(
                    child: Text(
                      entry.maskedSecret,
                      style: const TextStyle(color: LocketColors.textSecondary),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!entry.trashed)
            IconButton(
              tooltip: 'کپی ${entry.kind.label}',
              icon: const Icon(Icons.copy_outlined),
              onPressed: () => _copy(item.secret, entry.kind.label),
            ),
          PopupMenuButton<String>(
            tooltip: 'گزینه‌های مورد',
            onSelected: (action) async {
              switch (action) {
                case 'favorite':
                  await _act((s) => s.setFavorite(item.id, !item.favorite));
                case 'trash':
                  await _act((s) => s.trash(item.id));
                  if (mounted) _snack('به سطل رفت');
                case 'restore':
                  await _act((s) => s.restore(item.id));
                  if (mounted) _snack('برگشت');
                case 'delete':
                  await _confirmDeleteForever(entry);
              }
            },
            itemBuilder: (context) => entry.trashed
                ? const [
                    PopupMenuItem(value: 'restore', child: Text('بازگردانی')),
                    PopupMenuItem(value: 'delete', child: Text('حذف همیشگی')),
                  ]
                : [
                    PopupMenuItem(
                      value: 'favorite',
                      child: Text(
                        item.favorite
                            ? 'برداشتن از علاقه‌مندی‌ها'
                            : 'افزودن به علاقه‌مندی‌ها',
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'trash',
                      child: Text('انتقال به سطل'),
                    ),
                  ],
          ),
        ],
      ),
    );
  }
}

IconData vaultKindIcon(VaultKind kind) => switch (kind) {
  VaultKind.password => Icons.key_outlined,
  VaultKind.token => Icons.token_outlined,
  VaultKind.totp => Icons.timer_outlined,
};

/// Vault item detail: masked by default; the eye reveals for
/// [vaultRevealTimeout] and backgrounding hides at once (step
/// 7.2). Copy clears the clipboard after the owner's setting.
/// Trashed items open read-only with restore / delete-forever
/// and no reveal or copy.
class VaultDetailPage extends StatefulWidget {
  const VaultDetailPage({
    super.key,
    required this.service,
    required this.itemId,
    this.clipboard,
    this.revealTimeout = vaultRevealTimeout,
  });

  final VaultService service;
  final String itemId;
  final VaultClipboard? clipboard;
  final Duration revealTimeout;

  @override
  State<VaultDetailPage> createState() => _VaultDetailPageState();
}

class _VaultDetailPageState extends State<VaultDetailPage>
    with WidgetsBindingObserver {
  VaultEntry? _entry;
  bool _loading = true;
  bool _revealed = false;
  Timer? _hideTimer;

  VaultClipboard get _clipboard => widget.clipboard ?? vaultClipboard;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _hideTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // App switcher, lock screen, another app: hide immediately
    // so the secret is not sitting in the recents preview.
    if (state != AppLifecycleState.resumed) _hide();
  }

  void _hide() {
    _hideTimer?.cancel();
    _hideTimer = null;
    if (_revealed && mounted) setState(() => _revealed = false);
  }

  void _toggleReveal() {
    if (_revealed) {
      _hide();
      return;
    }
    setState(() => _revealed = true);
    _hideTimer?.cancel();
    _hideTimer = Timer(widget.revealTimeout, _hide);
  }

  Future<void> _copy(String value, String label) async {
    final delay = await _clipboard.copy(value);
    if (!mounted) return;
    _snack(
      '$label کپی شد؛ کلیپ‌بورد پس از '
      '${toPersianDigits('${delay.inSeconds}')} ثانیه پاک می‌شود',
    );
  }

  Future<void> _reload() async {
    final entry = await widget.service.get(widget.itemId);
    if (!mounted) return;
    setState(() {
      _entry = entry;
      _loading = false;
    });
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmTrash(VaultEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('انتقال به سطل؟'),
        content: Text(
          '«${entry.item.title}» به سطل می‌رود و از آنجا قابل برگرداندن است.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('انصراف'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('انتقال به سطل'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await widget.service.trash(entry.item.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _confirmDeleteForever(VaultEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف همیشگی؟'),
        content: Text(
          '«${entry.item.title}» برای همیشه حذف می‌شود و برگشتی ندارد.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('انصراف'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'حذف همیشگی',
              style: TextStyle(color: LocketColors.danger),
            ),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await widget.service.deleteForever(entry.item.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = _entry;
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(
          title: Text(entry?.item.title ?? 'گاوصندوق'),
          actions: [
            if (entry != null && !entry.trashed) ...[
              IconButton(
                tooltip: entry.item.favorite
                    ? 'برداشتن از علاقه‌مندی‌ها'
                    : 'افزودن به علاقه‌مندی‌ها',
                icon: Icon(
                  entry.item.favorite ? Icons.star : Icons.star_outline,
                ),
                onPressed: () async {
                  await widget.service.setFavorite(
                    entry.item.id,
                    !entry.item.favorite,
                  );
                  await _reload();
                },
              ),
              IconButton(
                tooltip: 'ویرایش',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => VaultEditorPage(
                        service: widget.service,
                        item: entry.item,
                      ),
                    ),
                  );
                  await _reload();
                },
              ),
              IconButton(
                tooltip: 'حذف',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _confirmTrash(entry),
              ),
            ],
          ],
        ),
        body: _loading
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: LocketSkeleton(height: 96),
              )
            : entry == null
            ? const LocketEmptyState(
                icon: Icons.lock_outline,
                message: 'این مورد دیگر نیست.',
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  LocketCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _row('نوع', entry.kind.label),
                        if ((entry.item.username ?? '').isNotEmpty)
                          _copyableRow(
                            'نام کاربری',
                            entry.item.username!,
                            copyLabel: 'نام کاربری',
                            canCopy: !entry.trashed,
                          ),
                        _secretRow(entry),
                        if ((entry.item.url ?? '').isNotEmpty)
                          _row('نشانی', entry.item.url!, ltr: true),
                        if ((entry.item.notes ?? '').isNotEmpty)
                          _row('یادداشت', entry.item.notes!),
                      ],
                    ),
                  ),
                  if (entry.trashed) ...[
                    const SizedBox(height: LocketSpace.x4),
                    LocketButton(
                      label: 'بازگردانی',
                      onPressed: () async {
                        await widget.service.restore(entry.item.id);
                        if (context.mounted) {
                          _snack('برگشت');
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                    const SizedBox(height: LocketSpace.x3),
                    LocketButton(
                      label: 'حذف همیشگی',
                      kind: LocketButtonKind.destructive,
                      onPressed: () => _confirmDeleteForever(entry),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _row(String label, String value, {bool ltr = false}) {
    final text = Text(value, style: const TextStyle(fontSize: 16));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LocketSpace.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: LocketColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          ltr
              ? Directionality(textDirection: TextDirection.ltr, child: text)
              : text,
        ],
      ),
    );
  }

  Widget _copyableRow(
    String label,
    String value, {
    required String copyLabel,
    required bool canCopy,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LocketSpace.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: LocketColors.textSecondary,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    value,
                    style: const TextStyle(fontSize: 16),
                    textAlign: TextAlign.right,
                  ),
                ),
              ),
              if (canCopy)
                IconButton(
                  tooltip: 'کپی $copyLabel',
                  icon: const Icon(Icons.copy_outlined),
                  onPressed: () => _copy(value, copyLabel),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _secretRow(VaultEntry entry) {
    final revealed = _revealed && !entry.trashed;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LocketSpace.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            entry.kind.label,
            style: const TextStyle(
              fontSize: 12,
              color: LocketColors.textSecondary,
            ),
          ),
          Row(
            children: [
              Expanded(
                child: revealed
                    ? Directionality(
                        textDirection: TextDirection.ltr,
                        child: SelectableText(
                          entry.item.secret,
                          style: const TextStyle(fontSize: 18),
                          textAlign: TextAlign.right,
                        ),
                      )
                    : Semantics(
                        label: '${entry.kind.label} پنهان است',
                        child: ExcludeSemantics(
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              entry.maskedSecret,
                              style: const TextStyle(fontSize: 18),
                              textAlign: TextAlign.right,
                            ),
                          ),
                        ),
                      ),
              ),
              if (!entry.trashed) ...[
                IconButton(
                  tooltip: revealed ? 'پنهان کردن' : 'نمایش',
                  icon: Icon(
                    revealed
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                  ),
                  onPressed: _toggleReveal,
                ),
                IconButton(
                  tooltip: 'کپی ${entry.kind.label}',
                  icon: const Icon(Icons.copy_outlined),
                  onPressed: () => _copy(entry.item.secret, entry.kind.label),
                ),
              ],
            ],
          ),
          if (revealed)
            Text(
              'پس از ${toPersianDigits('${widget.revealTimeout.inSeconds}')} '
              'ثانیه خودش پنهان می‌شود',
              style: const TextStyle(
                fontSize: 12,
                color: LocketColors.textSecondary,
              ),
            ),
        ],
      ),
    );
  }
}

/// Vault item editor. The secret field is obscured with an eye
/// toggle, a strength hint for passwords and a generator sheet
/// (step 7.2). Saving a near-duplicate (same kind, title and
/// username) asks first.
class VaultEditorPage extends StatefulWidget {
  const VaultEditorPage({
    super.key,
    required this.service,
    this.item,
    this.initialKind = VaultKind.password,
  });

  final VaultService service;

  /// Existing row when editing; null when creating.
  final VaultItem? item;
  final VaultKind initialKind;

  @override
  State<VaultEditorPage> createState() => _VaultEditorPageState();
}

class _VaultEditorPageState extends State<VaultEditorPage> {
  late VaultKind _kind;
  late bool _favorite;
  late final TextEditingController _title;
  late final TextEditingController _username;
  late final TextEditingController _secret;
  late final TextEditingController _url;
  late final TextEditingController _notes;
  bool _saving = false;
  bool _secretVisible = false;

  bool get _isNew => widget.item == null;

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _kind = item == null ? widget.initialKind : VaultKind.fromName(item.kind);
    _favorite = item?.favorite ?? false;
    _title = TextEditingController(text: item?.title ?? '');
    _username = TextEditingController(text: item?.username ?? '');
    _secret = TextEditingController(text: item?.secret ?? '');
    _url = TextEditingController(text: item?.url ?? '');
    _notes = TextEditingController(text: item?.notes ?? '');
  }

  @override
  void dispose() {
    _title.dispose();
    _username.dispose();
    _secret.dispose();
    _url.dispose();
    _notes.dispose();
    super.dispose();
  }

  bool get _canSave =>
      _title.text.trim().isNotEmpty && _secret.text.isNotEmpty && !_saving;

  Future<void> _openGenerator() async {
    final generated = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const PasswordGeneratorSheet(),
    );
    if (generated == null || !mounted) return;
    setState(() {
      _secret.text = generated;
      // Show what was generated so the owner can check it
      // before saving; the eye can hide it again.
      _secretVisible = true;
    });
  }

  Future<void> _save() async {
    // Duplicate check first: the loading spinner must not spin
    // behind the warning dialog.
    try {
      final duplicates = await widget.service.findDuplicates(
        kind: _kind,
        title: _title.text,
        username: _username.text,
        excludeId: widget.item?.id,
      );
      if (duplicates.isNotEmpty && mounted) {
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('مورد مشابهی هست'),
            content: Text(
              '«${duplicates.first.item.title}» با همین نام کاربری '
              'در گاوصندوق هست. باز هم ذخیره شود؟',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('انصراف'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('باز هم ذخیره شود'),
              ),
            ],
          ),
        );
        if (ok != true) return;
      }
      if (mounted) setState(() => _saving = true);
      if (_isNew) {
        await widget.service.create(
          kind: _kind,
          title: _title.text,
          username: _username.text,
          secret: _secret.text,
          url: _url.text,
          notes: _notes.text,
          favorite: _favorite,
        );
      } else {
        await widget.service.update(
          widget.item!.id,
          kind: _kind,
          title: _title.text,
          username: _username.text,
          secret: _secret.text,
          url: _url.text,
          notes: _notes.text,
          favorite: _favorite,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _isNew
                ? (_kind == VaultKind.token ? 'توکن جدید' : 'رمز جدید')
                : 'ویرایش مورد',
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            LocketCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: LocketSpace.x2,
                    children: [
                      for (final kind in [VaultKind.password, VaultKind.token])
                        ChoiceChip(
                          label: Text(kind.label),
                          selected: _kind == kind,
                          onSelected: (_) => setState(() => _kind = kind),
                        ),
                      // A TOTP seed created later (7.3) keeps its
                      // kind here; it is not creatable yet.
                      if (_kind == VaultKind.totp)
                        ChoiceChip(
                          label: Text(VaultKind.totp.label),
                          selected: true,
                          onSelected: (_) {},
                        ),
                    ],
                  ),
                  const SizedBox(height: LocketSpace.x4),
                  TextField(
                    controller: _title,
                    autofocus: _isNew,
                    decoration: const InputDecoration(
                      labelText: 'نام سرویس',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: LocketSpace.x4),
                  TextField(
                    controller: _username,
                    decoration: const InputDecoration(
                      labelText: 'نام کاربری',
                      border: OutlineInputBorder(),
                    ),
                    textDirection: TextDirection.ltr,
                  ),
                  const SizedBox(height: LocketSpace.x4),
                  TextField(
                    controller: _secret,
                    obscureText: !_secretVisible,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: _kind.label,
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: _secretVisible ? 'پنهان کردن' : 'نمایش',
                        icon: Icon(
                          _secretVisible
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () =>
                            setState(() => _secretVisible = !_secretVisible),
                      ),
                    ),
                    textDirection: TextDirection.ltr,
                    onChanged: (_) => setState(() {}),
                  ),
                  if (_kind == VaultKind.password &&
                      _secret.text.isNotEmpty) ...[
                    const SizedBox(height: LocketSpace.x2),
                    PasswordStrengthMeter(
                      strength: estimatePasswordStrength(_secret.text),
                    ),
                  ],
                  if (_kind == VaultKind.password) ...[
                    const SizedBox(height: LocketSpace.x2),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: _openGenerator,
                        icon: const Icon(Icons.auto_fix_high_outlined),
                        label: const Text('ساختن رمز قوی'),
                      ),
                    ),
                  ],
                  const SizedBox(height: LocketSpace.x4),
                  TextField(
                    controller: _url,
                    decoration: const InputDecoration(
                      labelText: 'نشانی (اختیاری)',
                      border: OutlineInputBorder(),
                    ),
                    textDirection: TextDirection.ltr,
                    keyboardType: TextInputType.url,
                  ),
                  const SizedBox(height: LocketSpace.x4),
                  TextField(
                    controller: _notes,
                    decoration: const InputDecoration(
                      labelText: 'یادداشت (اختیاری)',
                      border: OutlineInputBorder(),
                    ),
                    minLines: 2,
                    maxLines: 4,
                  ),
                  const SizedBox(height: LocketSpace.x2),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('علاقه‌مندی'),
                    value: _favorite,
                    onChanged: (v) => setState(() => _favorite = v),
                  ),
                  const SizedBox(height: LocketSpace.x4),
                  LocketButton(
                    label: 'ذخیره',
                    loading: _saving,
                    onPressed: _canSave ? _save : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Strength bar + Persian label (step 7.2). The estimate is
/// computed locally; nothing about the password leaves the app.
class PasswordStrengthMeter extends StatelessWidget {
  const PasswordStrengthMeter({super.key, required this.strength});

  final PasswordStrength strength;

  @override
  Widget build(BuildContext context) {
    final color = switch (strength.score) {
      0 || 1 => LocketColors.danger,
      2 => LocketColors.warning,
      _ => LocketColors.accent,
    };
    return Semantics(
      label: 'قدرت رمز: ${strength.label}',
      child: ExcludeSemantics(
        child: Row(
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(LocketRadius.full),
                child: LinearProgressIndicator(
                  value: strength.fraction,
                  minHeight: 6,
                  color: color,
                  backgroundColor: LocketColors.accentSoft,
                ),
              ),
            ),
            const SizedBox(width: LocketSpace.x2),
            Text(strength.label, style: TextStyle(fontSize: 12, color: color)),
          ],
        ),
      ),
    );
  }
}

/// Generator sheet (step 7.2): length and character classes,
/// regenerate, strength of the candidate, then use it. Pops
/// with the chosen password or null.
class PasswordGeneratorSheet extends StatefulWidget {
  const PasswordGeneratorSheet({super.key});

  @override
  State<PasswordGeneratorSheet> createState() => _PasswordGeneratorSheetState();
}

class _PasswordGeneratorSheetState extends State<PasswordGeneratorSheet> {
  PasswordGeneratorOptions _options = const PasswordGeneratorOptions();
  late String _candidate = generatePassword(_options);

  void _regenerate([PasswordGeneratorOptions? options]) {
    setState(() {
      if (options != null) _options = options;
      _candidate = generatePassword(_options);
    });
  }

  void _toggle(
    bool Function(PasswordGeneratorOptions) read,
    PasswordGeneratorOptions Function(bool value) write,
    bool value,
  ) {
    final next = write(value);
    // At least one character class must stay on.
    if (next.classCount == 0) return;
    _regenerate(next);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'ساختن رمز قوی',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: LocketSpace.x4),
            LocketCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: SelectableText(
                      _candidate,
                      style: const TextStyle(fontSize: 18),
                      textAlign: TextAlign.right,
                    ),
                  ),
                  const SizedBox(height: LocketSpace.x3),
                  PasswordStrengthMeter(
                    strength: estimatePasswordStrength(_candidate),
                  ),
                ],
              ),
            ),
            const SizedBox(height: LocketSpace.x4),
            Row(
              children: [
                const Text('طول رمز'),
                const SizedBox(width: LocketSpace.x2),
                Text(toPersianDigits('${_options.length}')),
                Expanded(
                  child: Slider(
                    value: _options.length.toDouble(),
                    min: 8,
                    max: 32,
                    divisions: 24,
                    label: toPersianDigits('${_options.length}'),
                    onChanged: (v) =>
                        _regenerate(_options.copyWith(length: v.round())),
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: LocketSpace.x2,
              runSpacing: LocketSpace.x2,
              children: [
                FilterChip(
                  label: const Text('حروف کوچک'),
                  selected: _options.lowercase,
                  onSelected: (v) => _toggle(
                    (o) => o.lowercase,
                    (v) => _options.copyWith(lowercase: v),
                    v,
                  ),
                ),
                FilterChip(
                  label: const Text('حروف بزرگ'),
                  selected: _options.uppercase,
                  onSelected: (v) => _toggle(
                    (o) => o.uppercase,
                    (v) => _options.copyWith(uppercase: v),
                    v,
                  ),
                ),
                FilterChip(
                  label: const Text('عدد'),
                  selected: _options.digits,
                  onSelected: (v) => _toggle(
                    (o) => o.digits,
                    (v) => _options.copyWith(digits: v),
                    v,
                  ),
                ),
                FilterChip(
                  label: const Text('نشانه'),
                  selected: _options.symbols,
                  onSelected: (v) => _toggle(
                    (o) => o.symbols,
                    (v) => _options.copyWith(symbols: v),
                    v,
                  ),
                ),
                FilterChip(
                  label: const Text('بدون نویسه‌های شبیه هم'),
                  selected: _options.excludeAmbiguous,
                  onSelected: (v) =>
                      _regenerate(_options.copyWith(excludeAmbiguous: v)),
                ),
              ],
            ),
            const SizedBox(height: LocketSpace.x4),
            Row(
              children: [
                Expanded(
                  child: LocketButton(
                    label: 'یکی دیگر بساز',
                    kind: LocketButtonKind.secondary,
                    onPressed: () => _regenerate(),
                  ),
                ),
                const SizedBox(width: LocketSpace.x3),
                Expanded(
                  child: LocketButton(
                    label: 'استفاده از این رمز',
                    onPressed: () => Navigator.of(context).pop(_candidate),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
