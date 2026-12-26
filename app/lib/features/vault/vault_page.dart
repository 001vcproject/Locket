import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart' show toPersianDigits;
import '../../core/secure_window.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import '../../ui/motion.dart';
import 'password_tools.dart';
import 'totp.dart';
import 'vault.dart';

/// How long a revealed secret stays visible before it hides
/// itself again (step 7.2). Backgrounding the app hides it at
/// once, whatever the timer says.
const vaultRevealTimeout = Duration(seconds: 30);

/// Vault tab (steps 7.1-7.3, R-017/R-037): real passwords,
/// tokens and live TOTP codes from the encrypted database. No
/// separate vault lock — app PIN/fingerprint entry is enough
/// (R-037). Secrets are masked by default; the detail page
/// reveals with the eye (auto re-hide), copies with clipboard
/// auto-clear, and the editor can generate a password with a
/// strength hint. TOTP rows show the live code with a smooth
/// countdown ring and copy the code, never the seed.
class VaultPage extends StatefulWidget {
  const VaultPage({super.key, this.database, this.clipboard, this.now});

  final LocketDatabase? database;

  /// Injectable clock for tests; when set, the countdown does
  /// not tick on its own.
  final DateTime Function()? now;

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
  // Step 10.2: ticking clock is a notifier scoped to the code
  // rows; the old setState rebuilt the whole vault page at 5fps
  // (including while the tab was hidden).
  late final ValueNotifier<DateTime> _now;
  Timer? _ticker;
  Timer? _searchDebounce;

  VaultService? get _service =>
      widget.database == null ? null : VaultService(widget.database!);

  VaultClipboard get _clipboard => widget.clipboard ?? vaultClipboard;

  /// Copy without ever putting the value in the feedback text.
  Future<void> _copy(String value, String label) async {
    try {
      final delay = await _clipboard.copy(value);
      if (!mounted) return;
      _snack(
        '$label کپی شد؛ کلیپ‌بورد پس از '
        '${toPersianDigits('${delay.inSeconds}')} ثانیه پاک می‌شود',
      );
    } catch (_) {
      // Clipboard failure must say so, never echo the value
      // (phase-7 audit).
      if (mounted) _snack('کپی انجام نشد');
    }
  }

  /// Fresh clock for copying a live code: the ticking [_now]
  /// can be a period stale right after resuming the app, which
  /// copied an expired code (phase-7 audit).
  DateTime get _freshNow => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _now = ValueNotifier(widget.now?.call() ?? DateTime.now());
    _reload();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _searchDebounce?.cancel();
    _now.dispose();
    super.dispose();
  }

  /// Tick the countdown only while a live TOTP row is visible
  /// (and never under an injected test clock).
  void _syncTicker() {
    final needsTick =
        widget.now == null &&
        _entries.any((e) => e.kind == VaultKind.totp && !e.trashed);
    if (needsTick && _ticker == null) {
      _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (!mounted) return;
        // Hidden tab / covered route: do not tick (10.2).
        if (!TickerMode.valuesOf(context).enabled) return;
        if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
        _now.value = DateTime.now();
      });
    } else if (!needsTick) {
      _ticker?.cancel();
      _ticker = null;
    }
  }

  int _reloadGeneration = 0;

  Future<void> _reload() async {
    final service = _service;
    if (service == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    // Rapid typing/filter taps race: only the newest reload may
    // land, or a slow earlier query overwrites fresh results
    // (phase-7 audit).
    final generation = ++_reloadGeneration;
    final List<VaultEntry> entries;
    try {
      entries = await service.list(filter: _filter, query: _query);
    } catch (_) {
      // The database can close under us when auto-lock fires
      // with a pushed page open (phase-7 audit); the reload
      // after that page pops must not throw unhandled.
      if (mounted && generation == _reloadGeneration) {
        setState(() => _loading = false);
      }
      return;
    }
    if (!mounted || generation != _reloadGeneration) return;
    setState(() {
      _entries = entries;
      _loading = false;
    });
    _syncTicker();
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
          now: widget.now,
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
    (VaultFilter.totp, 'کدها'),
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
    VaultFilter.totp => 'کد یک‌بارمصرفی نیست.',
    VaultFilter.trash => 'سطل خالی است.',
  };

  Future<void> _addSheet() async {
    final kind = await showLocketSheet<VaultKind>(
      context,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'افزودن',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: LocketSpace.x3),
          LocketButton(
            label: 'رمز جدید',
            onPressed: () => Navigator.of(context).pop(VaultKind.password),
          ),
          const SizedBox(height: LocketSpace.x3),
          LocketButton(
            label: 'توکن جدید',
            kind: LocketButtonKind.secondary,
            onPressed: () => Navigator.of(context).pop(VaultKind.token),
          ),
          const SizedBox(height: LocketSpace.x3),
          LocketButton(
            label: 'کد یک‌بارمصرف جدید',
            kind: LocketButtonKind.secondary,
            onPressed: () => Navigator.of(context).pop(VaultKind.totp),
          ),
        ],
      ),
    );
    if (kind != null) await _openEditor(kind: kind);
  }

  @override
  Widget build(BuildContext context) {
    // No large repeated section title on main tabs (R-051).
    // R-090 bento + TOTP spotlight + contextual FAB.
    return Stack(
      children: [
        ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            MediaQuery.sizeOf(context).width >= 600 ? 32 : 110,
          ),
          children: [
            TextField(
              decoration: InputDecoration(
                hintText: 'جست‌وجو در گاوصندوق',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: LocketColors.onColor.withValues(alpha: 0.72),
              ),
              onChanged: (v) {
                _query = v.trim();
                // Debounced (10.2): full list load per keystroke
                // before; generation guard already drops stale.
                _searchDebounce?.cancel();
                _searchDebounce = Timer(
                  const Duration(milliseconds: 250),
                  _reload,
                );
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
            if (_filter == VaultFilter.all &&
                _query.isEmpty &&
                !_loading &&
                _entries.isNotEmpty) ...[
              _bentoTiles(),
              const SizedBox(height: LocketSpace.x4),
              if (_entries.any(
                (e) => e.kind == VaultKind.totp && !e.trashed && e.totpValid,
              )) ...[
                const Text(
                  'کدهای یک‌بارمصرف',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: LocketSpace.x3),
                _totpSpotlight(),
                const SizedBox(height: LocketSpace.x4),
              ],
            ],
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
              for (final (index, entry) in _entries.indexed) ...[
                LocketEntrance(index: index, child: _vaultCard(entry)),
                const SizedBox(height: LocketSpace.x3),
              ],
          ],
        ),
        PositionedDirectional(
          end: 16,
          bottom: MediaQuery.sizeOf(context).width >= 600 ? 24 : 104,
          child: FloatingActionButton.extended(
            onPressed: _service == null ? null : _addSheet,
            icon: const Icon(Icons.add),
            label: const Text('رمز جدید'),
          ),
        ),
      ],
    );
  }

  Widget _bentoTiles() {
    int n(VaultKind k) =>
        _entries.where((e) => e.kind == k && !e.trashed).length;
    final favs = _entries.where((e) => e.item.favorite && !e.trashed).length;
    Widget tile(
      IconData icon,
      Color color,
      int count,
      String label,
      VaultFilter f,
    ) => Expanded(
      child: LocketCard(
        onTap: () {
          setState(() => _filter = f);
          _reload();
        },
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LocketIconChip(icon: icon, color: color),
            const SizedBox(height: 8),
            Text(
              toPersianDigits('$count'),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: LocketColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
    return Column(
      children: [
        Row(
          children: [
            tile(
              Icons.key_outlined,
              LocketColors.plum,
              n(VaultKind.password),
              'رمز',
              VaultFilter.passwords,
            ),
            const SizedBox(width: 12),
            tile(
              Icons.timer_outlined,
              LocketColors.teal,
              n(VaultKind.totp),
              'کد یک‌بارمصرف',
              VaultFilter.totp,
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            tile(
              Icons.token_outlined,
              LocketColors.accent,
              n(VaultKind.token),
              'توکن',
              VaultFilter.tokens,
            ),
            const SizedBox(width: 12),
            tile(
              Icons.star_outline,
              LocketColors.warning,
              favs,
              'علاقه‌مندی',
              VaultFilter.favorites,
            ),
          ],
        ),
      ],
    );
  }

  /// Live TOTP spotlight strip (R-090): favorite codes first,
  /// tap copies the code (never the seed); screenshot guard is
  /// already active on the vault tab.
  Widget _totpSpotlight() {
    final codes =
        _entries
            .where((e) => e.kind == VaultKind.totp && !e.trashed && e.totpValid)
            .toList()
          ..sort(
            (a, b) =>
                (b.item.favorite ? 1 : 0).compareTo(a.item.favorite ? 1 : 0),
          );
    return SizedBox(
      height: 118,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: codes.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final e = codes[i];
          return SizedBox(
            width: 210,
            child: LocketCard(
              onTap: () =>
                  _copy(totpAt(e.totpConfig!, _freshNow).code, 'کد یک‌بارمصرف'),
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _monogram(e.item.title),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          e.item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      const Icon(
                        Icons.copy_outlined,
                        size: 16,
                        color: LocketColors.textSecondary,
                      ),
                    ],
                  ),
                  const Spacer(),
                  ValueListenableBuilder<DateTime>(
                    valueListenable: _now,
                    builder: (_, now, _) => TotpCodeView(
                      config: e.totpConfig!,
                      now: now,
                      big: true,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _monogram(String title) {
    final letter = title.trim().isEmpty
        ? '؟'
        : title.trim().characters.first.toUpperCase();
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: LocketColors.plumSoft,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: const TextStyle(
          fontWeight: FontWeight.w800,
          color: LocketColors.plum,
        ),
      ),
    );
  }

  Widget _vaultCard(VaultEntry entry) {
    final item = entry.item;
    return LocketCard(
      onTap: () => _openDetail(entry),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _monogram(item.title),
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
                      Semantics(
                        label: 'علاقه‌مندی',
                        child: Icon(
                          Icons.star,
                          size: 16,
                          color: LocketColors.accent,
                        ),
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
                if (entry.kind == VaultKind.totp &&
                    !entry.trashed &&
                    !entry.totpValid)
                  const Text(
                    'کلید یک‌بارمصرف معتبر نیست',
                    style: TextStyle(color: LocketColors.danger),
                  )
                else if (entry.kind == VaultKind.totp && !entry.trashed)
                  ValueListenableBuilder<DateTime>(
                    valueListenable: _now,
                    builder: (_, now, _) =>
                        TotpCodeView(config: entry.totpConfig!, now: now),
                  )
                else
                  // Masked secret is announced as hidden, not as a
                  // string of bullets (design system 12, audit).
                  Semantics(
                    label: '${entry.kind.label} پنهان است',
                    child: ExcludeSemantics(
                      child: Text(
                        entry.maskedSecret,
                        style: const TextStyle(
                          color: LocketColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (!entry.trashed)
            IconButton(
              tooltip: 'کپی ${entry.kind.label} ${item.title}',
              icon: const Icon(Icons.copy_outlined),
              // A TOTP row copies the live code, never the seed;
              // an invalid seed has nothing safe to copy.
              onPressed: entry.kind == VaultKind.totp && !entry.totpValid
                  ? null
                  : () => entry.kind == VaultKind.totp
                        ? _copy(
                            totpAt(entry.totpConfig!, _freshNow).code,
                            entry.kind.label,
                          )
                        : _copy(item.secret, entry.kind.label),
            ),
          PopupMenuButton<String>(
            tooltip: 'گزینه‌های ${item.title}',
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
    this.now,
  });

  final VaultService service;
  final String itemId;
  final VaultClipboard? clipboard;
  final Duration revealTimeout;

  /// Injectable clock for tests; when set, no self-ticking.
  final DateTime Function()? now;

  @override
  State<VaultDetailPage> createState() => _VaultDetailPageState();
}

class _VaultDetailPageState extends State<VaultDetailPage>
    with WidgetsBindingObserver {
  VaultEntry? _entry;
  bool _loading = true;
  bool _revealed = false;
  Timer? _hideTimer;
  late DateTime _now;
  Timer? _ticker;

  VaultClipboard get _clipboard => widget.clipboard ?? vaultClipboard;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Screenshot/recents block on this page itself (phase-7
    // audit): the shell only holds it while the vault tab is
    // selected, but detail also opens from Home search where
    // another tab is selected. Holders are counted, so the
    // vault-tab hold and this one compose.
    SecureWindow.acquire();
    _now = widget.now?.call() ?? DateTime.now();
    _reload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SecureWindow.release();
    _hideTimer?.cancel();
    _ticker?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // App switcher, lock screen, another app: hide immediately
    // so the secret is not sitting in the recents preview.
    if (state != AppLifecycleState.resumed) {
      _hide();
    } else if (mounted) {
      // The countdown clock may be a period stale after resume.
      setState(() => _now = widget.now?.call() ?? DateTime.now());
    }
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
    try {
      final delay = await _clipboard.copy(value);
      if (!mounted) return;
      _snack(
        '$label کپی شد؛ کلیپ‌بورد پس از '
        '${toPersianDigits('${delay.inSeconds}')} ثانیه پاک می‌شود',
      );
    } catch (_) {
      if (mounted) _snack('کپی انجام نشد');
    }
  }

  Future<void> _reload() async {
    final VaultEntry? entry;
    try {
      entry = await widget.service.get(widget.itemId);
    } catch (_) {
      // Database closed by auto-lock under this page; the lock
      // navigation owns what happens next (phase-7 audit).
      if (mounted) setState(() => _loading = false);
      return;
    }
    if (!mounted) return;
    setState(() {
      _entry = entry;
      _loading = false;
    });
    // Smooth countdown while a live code is on screen.
    final needsTick =
        widget.now == null &&
        entry != null &&
        entry.kind == VaultKind.totp &&
        !entry.trashed;
    if (needsTick && _ticker == null) {
      _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (mounted) setState(() => _now = DateTime.now());
      });
    } else if (!needsTick) {
      _ticker?.cancel();
      _ticker = null;
    }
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
                  // Do not leave the secret revealed under the
                  // editor (phase-7 audit).
                  _hide();
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => VaultEditorPage(
                        service: widget.service,
                        item: entry.item,
                        now: widget.now,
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
                        if (entry.kind == VaultKind.totp && !entry.trashed)
                          _totpRow(entry)
                        else
                          _secretRow(entry),
                        if ((entry.item.url ?? '').isNotEmpty)
                          _copyableRow(
                            'نشانی',
                            entry.item.url!,
                            copyLabel: 'نشانی',
                            canCopy: !entry.trashed,
                          ),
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

  /// Live TOTP code with countdown ring; copies the code, and
  /// the seed itself is never shown or copied here (step 7.3).
  Widget _totpRow(VaultEntry entry) {
    if (!entry.totpValid) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: LocketSpace.x2),
        child: Text(
          'کلید یک‌بارمصرف معتبر نیست؛ مورد را ویرایش کن.',
          style: TextStyle(color: LocketColors.danger),
        ),
      );
    }
    final config = entry.totpConfig!;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LocketSpace.x2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'کد یک‌بارمصرف',
            style: TextStyle(fontSize: 12, color: LocketColors.textSecondary),
          ),
          Row(
            children: [
              Expanded(
                child: TotpCodeView(config: config, now: _now, big: true),
              ),
              IconButton(
                tooltip: 'کپی کد یک‌بارمصرف',
                icon: const Icon(Icons.copy_outlined),
                // Fresh clock at tap time, not the last tick's
                // possibly expired code (phase-7 audit).
                onPressed: () => _copy(
                  totpAt(config, widget.now?.call() ?? DateTime.now()).code,
                  'کد یک‌بارمصرف',
                ),
              ),
            ],
          ),
          const SizedBox(height: LocketSpace.x2),
          Text(
            'کد با ساعت دستگاه ساخته می‌شود؛ اگر ساعت دستگاه درست نباشد، '
            'کد هم درست نیست.',
            style: const TextStyle(
              fontSize: 12,
              color: LocketColors.textSecondary,
            ),
          ),
          if ((entry.item.totpIssuer ?? '').isNotEmpty)
            _row('سرویس‌دهنده', entry.item.totpIssuer!),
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
                        // Plain Text, not SelectableText (phase-7
                        // audit): selection copy bypassed the
                        // clipboard auto-clear entirely. The copy
                        // button beside it is the safe path.
                        // Live region (10.2): reveal announces
                        // instead of silently appearing.
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            entry.item.secret,
                            style: const TextStyle(fontSize: 18),
                            textAlign: TextAlign.right,
                          ),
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
    this.now,
  });

  final VaultService service;

  /// Injectable clock for the live-code preview in tests.
  final DateTime Function()? now;

  /// Existing row when editing; null when creating.
  final VaultItem? item;
  final VaultKind initialKind;

  @override
  State<VaultEditorPage> createState() => _VaultEditorPageState();
}

class _VaultEditorPageState extends State<VaultEditorPage>
    with WidgetsBindingObserver {
  late VaultKind _kind;
  late bool _favorite;
  late final TextEditingController _title;
  late final TextEditingController _username;
  late final TextEditingController _secret;
  late final TextEditingController _url;
  late final TextEditingController _notes;
  late final TextEditingController _link;
  late final TextEditingController _issuer;
  TotpAlgorithm _totpAlgorithm = TotpAlgorithm.sha1;
  int _totpDigits = 6;
  int _totpPeriod = 30;
  String? _linkError;
  bool _saving = false;
  bool _secretVisible = false;

  bool get _isNew => widget.item == null;

  Timer? _previewTicker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Screenshot/recents block here too (phase-7 audit): the
    // editor opens from the Home quick action while another
    // tab is selected, outside the shell's vault-tab hold.
    SecureWindow.acquire();
    // The live-code preview must tick (phase-7 audit): it used
    // to freeze at whatever second the editor opened, so the
    // owner could compare against a stale code.
    _previewTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _kind == VaultKind.totp) setState(() {});
    });
    final item = widget.item;
    _kind = item == null ? widget.initialKind : VaultKind.fromName(item.kind);
    _favorite = item?.favorite ?? false;
    _title = TextEditingController(text: item?.title ?? '');
    _username = TextEditingController(text: item?.username ?? '');
    _secret = TextEditingController(text: item?.secret ?? '');
    _url = TextEditingController(text: item?.url ?? '');
    _notes = TextEditingController(text: item?.notes ?? '');
    _link = TextEditingController();
    _issuer = TextEditingController(text: item?.totpIssuer ?? '');
    if (item != null) {
      _totpAlgorithm =
          TotpAlgorithm.fromName(item.totpAlgorithm) ?? TotpAlgorithm.sha1;
      _totpDigits = item.totpDigits == 8 ? 8 : 6;
      _totpPeriod = item.totpPeriod;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A revealed secret field hides on background, like the
    // detail page (phase-7 audit).
    if (state != AppLifecycleState.resumed && _secretVisible && mounted) {
      setState(() => _secretVisible = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SecureWindow.release();
    _previewTicker?.cancel();
    _title.dispose();
    _username.dispose();
    _secret.dispose();
    _url.dispose();
    _notes.dispose();
    _link.dispose();
    _issuer.dispose();
    super.dispose();
  }

  bool get _totpSecretValid =>
      _kind != VaultKind.totp || isValidTotpSecret(_secret.text);

  bool get _canSave =>
      _title.text.trim().isNotEmpty &&
      _secret.text.isNotEmpty &&
      _totpSecretValid &&
      !_saving;

  /// Fill the form from a pasted otpauth link (QR text). The
  /// error text never echoes the link or the seed.
  void _applyLink() {
    try {
      final config = parseOtpAuthUri(_link.text);
      setState(() {
        _linkError = null;
        _secret.text = config.secretBase32;
        _totpAlgorithm = config.algorithm;
        _totpDigits = config.digits;
        _totpPeriod = config.periodSeconds;
        if ((config.issuer ?? '').isNotEmpty) {
          _issuer.text = config.issuer!;
          if (_title.text.trim().isEmpty) _title.text = config.issuer!;
        }
        if ((config.account ?? '').isNotEmpty) {
          _username.text = config.account!;
        }
        _link.clear();
      });
    } on TotpFormatException catch (e) {
      setState(() => _linkError = totpErrorText(e.error));
    }
  }

  Future<void> _openGenerator() async {
    final generated = await showLocketSheet<String>(
      context,
      child: const PasswordGeneratorSheet(),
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
          totpAlgorithm: _totpAlgorithm,
          totpDigits: _totpDigits,
          totpPeriod: _totpPeriod,
          totpIssuer: _issuer.text,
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
          totpAlgorithm: _totpAlgorithm,
          totpDigits: _totpDigits,
          totpPeriod: _totpPeriod,
          totpIssuer: _issuer.text,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      // Never echo the secret in an error; just say it failed
      // and keep the form (phase-7 audit). Before, a failed
      // save was an unhandled exception with no feedback.
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('ذخیره نشد؛ دوباره تلاش کن')),
          );
      }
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
                ? switch (_kind) {
                    VaultKind.token => 'توکن جدید',
                    VaultKind.totp => 'کد یک‌بارمصرف جدید',
                    VaultKind.password => 'رمز جدید',
                  }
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
                      for (final kind in VaultKind.values)
                        ChoiceChip(
                          label: Text(kind.label),
                          selected: _kind == kind,
                          onSelected: (_) => setState(() => _kind = kind),
                        ),
                    ],
                  ),
                  if (_kind == VaultKind.totp) ...[
                    const SizedBox(height: LocketSpace.x4),
                    TextField(
                      controller: _link,
                      decoration: InputDecoration(
                        labelText: 'پیوند otpauth (متن QR) را بچسبان',
                        helperText: 'یا کلید مخفی را پایین دستی وارد کن.',
                        errorText: _linkError,
                      ),
                      textDirection: TextDirection.ltr,
                      enableSuggestions: false,
                      autocorrect: false,
                      onChanged: (_) => setState(() => _linkError = null),
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: _applyLink,
                        icon: const Icon(Icons.link_outlined),
                        label: const Text('خواندن پیوند'),
                      ),
                    ),
                  ],
                  const SizedBox(height: LocketSpace.x4),
                  TextField(
                    controller: _title,
                    autofocus: _isNew,
                    decoration: const InputDecoration(labelText: 'نام سرویس'),
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: LocketSpace.x4),
                  TextField(
                    controller: _username,
                    decoration: const InputDecoration(labelText: 'نام کاربری'),
                    textDirection: TextDirection.ltr,
                    // Vault fields do not teach the keyboard
                    // (phase-7 audit).
                    enableSuggestions: false,
                    autocorrect: false,
                  ),
                  const SizedBox(height: LocketSpace.x4),
                  TextField(
                    controller: _secret,
                    obscureText: !_secretVisible,
                    enableSuggestions: false,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: _kind == VaultKind.totp
                          ? 'کلید مخفی (Base32)'
                          : _kind.label,
                      helperText: _kind == VaultKind.totp
                          ? 'حروف و عددهای کلیدی که سرویس داده است.'
                          : null,
                      errorText:
                          _kind == VaultKind.totp &&
                              _secret.text.isNotEmpty &&
                              !_totpSecretValid
                          ? 'کلید مخفی معتبر نیست؛ آن را بررسی کن.'
                          : null,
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
                  if (_kind == VaultKind.totp) ...[
                    const SizedBox(height: LocketSpace.x4),
                    TextField(
                      controller: _issuer,
                      decoration: const InputDecoration(
                        labelText: 'سرویس‌دهنده (اختیاری)',
                      ),
                      enableSuggestions: false,
                      autocorrect: false,
                    ),
                    const SizedBox(height: LocketSpace.x3),
                    Wrap(
                      spacing: LocketSpace.x2,
                      runSpacing: LocketSpace.x2,
                      children: [
                        for (final algorithm in TotpAlgorithm.values)
                          ChoiceChip(
                            label: Text(algorithm.label),
                            selected: _totpAlgorithm == algorithm,
                            onSelected: (_) =>
                                setState(() => _totpAlgorithm = algorithm),
                          ),
                        for (final digits in [6, 8])
                          ChoiceChip(
                            label: Text('${toPersianDigits('$digits')} رقمی'),
                            selected: _totpDigits == digits,
                            onSelected: (_) =>
                                setState(() => _totpDigits = digits),
                          ),
                        for (final period in [15, 30, 60])
                          ChoiceChip(
                            label: Text('${toPersianDigits('$period')} ثانیه'),
                            selected: _totpPeriod == period,
                            onSelected: (_) =>
                                setState(() => _totpPeriod = period),
                          ),
                      ],
                    ),
                    if (_totpSecretValid && _secret.text.isNotEmpty) ...[
                      const SizedBox(height: LocketSpace.x4),
                      Row(
                        children: [
                          const Text('کد فعلی: '),
                          TotpCodeView(
                            config: TotpConfig(
                              secretBase32: normalizeBase32(_secret.text),
                              algorithm: _totpAlgorithm,
                              digits: _totpDigits,
                              periodSeconds: _totpPeriod,
                            ),
                            now: widget.now?.call() ?? DateTime.now(),
                          ),
                        ],
                      ),
                      const SizedBox(height: LocketSpace.x2),
                      const Text(
                        'کد با ساعت دستگاه ساخته می‌شود؛ اگر ساعت دستگاه '
                        'درست نباشد، کد هم درست نیست.',
                        style: TextStyle(
                          fontSize: 12,
                          color: LocketColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: LocketSpace.x4),
                  TextField(
                    controller: _url,
                    decoration: const InputDecoration(
                      labelText: 'نشانی (اختیاری)',
                    ),
                    textDirection: TextDirection.ltr,
                    keyboardType: TextInputType.url,
                  ),
                  const SizedBox(height: LocketSpace.x4),
                  TextField(
                    controller: _notes,
                    decoration: const InputDecoration(
                      labelText: 'یادداشت (اختیاری)',
                    ),
                    minLines: 2,
                    maxLines: 4,
                    enableSuggestions: false,
                    autocorrect: false,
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

class _PasswordGeneratorSheetState extends State<PasswordGeneratorSheet>
    with WidgetsBindingObserver {
  PasswordGeneratorOptions _options = const PasswordGeneratorOptions();
  late String _candidate = generatePassword(_options);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The unsaved candidate does not sit on screen across a
    // backgrounding (phase-7 audit); a fresh one is generated.
    // Phase-9 audit: only a real backgrounding (paused/hidden)
    // regenerates; Alt-Tab focus loss (inactive) must not throw
    // away the candidate being evaluated.
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden) &&
        mounted) {
      _regenerate();
    }
  }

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
                    // Plain Text (phase-7 audit): selection copy
                    // bypassed clipboard auto-clear.
                    child: Semantics(
                      liveRegion: true,
                      label: 'رمز پیشنهادی: $_candidate',
                      child: ExcludeSemantics(
                        child: Text(
                          _candidate,
                          style: const TextStyle(fontSize: 18),
                          textAlign: TextAlign.right,
                        ),
                      ),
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
                  child: Semantics(
                    label: 'طول رمز',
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

/// Live TOTP code with a smooth countdown ring (step 7.3).
/// Digits stay Latin, grouped; the ring and the seconds left
/// shrink together and roll over with the code.
class TotpCodeView extends StatelessWidget {
  const TotpCodeView({
    super.key,
    required this.config,
    required this.now,
    this.big = false,
  });

  final TotpConfig config;
  final DateTime now;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final code = totpAt(config, now);
    final urgent = code.secondsRemaining <= 5;
    final color = urgent ? LocketColors.danger : LocketColors.accent;
    return Semantics(
      // Step 10.2: spaced Persian digits so TTS reads the code
      // digit by digit, not as one quantity.
      label:
          'کد یک‌بارمصرف '
          '${toPersianDigits(code.code.split('').join(' '))}، '
          '${toPersianDigits('${code.secondsRemaining}')} ثانیه مانده',
      child: ExcludeSemantics(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  code.grouped,
                  style: TextStyle(
                    fontSize: big ? 30 : 20,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 2,
                    color: color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: LocketSpace.x2),
              SizedBox(
                width: big ? 30 : 24,
                height: big ? 30 : 24,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: code.fractionRemaining,
                      strokeWidth: 3,
                      color: color,
                      backgroundColor: LocketColors.accentSoft,
                    ),
                    Text(
                      toPersianDigits('${code.secondsRemaining}'),
                      style: TextStyle(fontSize: big ? 12 : 10, color: color),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Persian text for a rejected seed/link; never echoes it.
String totpErrorText(TotpParseError error) => switch (error) {
  TotpParseError.emptySecret => 'کلید مخفی خالی است.',
  TotpParseError.invalidBase32 =>
    'کلید مخفی معتبر نیست؛ حروف و عددهای آن را بررسی کن.',
  TotpParseError.secretTooShort => 'کلید مخفی خیلی کوتاه است.',
  TotpParseError.notOtpAuthLink => 'این پیوند otpauth نیست.',
  TotpParseError.hotpNotSupported =>
    'کد شمارشی (HOTP) پشتیبانی نمی‌شود؛ فقط کد زمانی.',
  TotpParseError.missingSecret => 'در پیوند کلید مخفی نیست.',
  TotpParseError.unsupportedAlgorithm =>
    'روش ساخت کد در پیوند پشتیبانی نمی‌شود.',
  TotpParseError.unsupportedDigits => 'فقط کد ۶ یا ۸ رقمی پشتیبانی می‌شود.',
  TotpParseError.invalidPeriod => 'دوره زمانی کد در پیوند معتبر نیست.',
};
