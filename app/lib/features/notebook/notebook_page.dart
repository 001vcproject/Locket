import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import '../../ui/motion.dart';
import 'notes.dart';
import 'obligations_page.dart';
import 'reminders_page.dart';

/// Notebook tab (step 6.1, R-014/R-033/R-036): real notes and
/// checklists from the encrypted database. Minimal by owner
/// preference: pin, archive, search, simple filters, trash with
/// restore; no labels or colors. Reminders (6.2) and
/// debts/installments/checks (6.3) are real too.
class NotebookPage extends StatefulWidget {
  const NotebookPage({super.key, this.database, this.active = true});

  final LocketDatabase? database;

  /// True while this is the visible tab (step 10.2 reload guard).
  final bool active;

  @override
  State<NotebookPage> createState() => _NotebookPageState();
}

class _NotebookPageState extends State<NotebookPage> {
  NoteFilter _filter = NoteFilter.all;
  String _query = '';
  List<NoteEntry> _entries = const [];
  bool _loading = true;
  Timer? _searchDebounce;
  int _reloadGeneration = 0;

  NotesService? get _service =>
      widget.database == null ? null : NotesService(widget.database!);

  @override
  void initState() {
    super.initState();
    _reload();
  }

  @override
  void didUpdateWidget(NotebookPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Phase-9 audit: notes created from Home/Ctrl+N must appear
    // when the tab is shown again; state (query/filter) is kept.
    // Step 10.2: only on becoming visible / database change, not
    // on every shell rebuild.
    if (oldWidget.database != widget.database ||
        (!oldWidget.active && widget.active)) {
      _reload();
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  Future<void> _reload() async {
    final service = _service;
    if (service == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final generation = ++_reloadGeneration;
    final entries = await service.list(filter: _filter, query: _query);
    if (!mounted || generation != _reloadGeneration) return;
    setState(() {
      _entries = entries;
      _loading = false;
    });
  }

  Future<void> _open(NoteEntry? entry, {NoteKind kind = NoteKind.text}) async {
    final service = _service;
    if (service == null) return;
    final target = entry ?? await service.create(kind: kind);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NoteEditorPage(service: service, entry: target),
      ),
    );
    await _reload();
  }

  Future<void> _act(Future<void> Function(NotesService s) action) async {
    final service = _service;
    if (service == null) return;
    await action(service);
    await _reload();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmDeleteForever(NoteEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف همیشگی؟'),
        content: Text(
          '«${entry.displayTitle}» برای همیشه حذف می‌شود و برگشتی ندارد.',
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
      await _act((s) => s.deleteForever(entry.note.id));
      if (mounted) _snack('یادداشت برای همیشه حذف شد');
    }
  }

  static const _filters = <(NoteFilter, String)>[
    (NoteFilter.all, 'همه'),
    (NoteFilter.pinned, 'سنجاق‌شده'),
    (NoteFilter.checklists, 'چک‌لیست‌ها'),
    (NoteFilter.archived, 'بایگانی'),
    (NoteFilter.trash, 'سطل'),
  ];

  String get _emptyMessage => switch (_filter) {
    NoteFilter.all =>
      _query.isEmpty
          ? 'هنوز یادداشتی نداری. با دکمه زیر اولین یادداشت را بساز.'
          : 'یادداشتی با این جست‌وجو پیدا نشد.',
    NoteFilter.pinned => 'یادداشت سنجاق‌شده‌ای نیست.',
    NoteFilter.checklists => 'چک‌لیستی نیست.',
    NoteFilter.archived => 'بایگانی خالی است.',
    NoteFilter.trash => 'سطل خالی است.',
  };

  Future<void> _addSheet() async {
    final kind = await showLocketSheet<NoteKind>(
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
            label: 'یادداشت جدید',
            onPressed: () => Navigator.of(context).pop(NoteKind.text),
          ),
          const SizedBox(height: LocketSpace.x3),
          LocketButton(
            label: 'چک‌لیست جدید',
            kind: LocketButtonKind.secondary,
            onPressed: () => Navigator.of(context).pop(NoteKind.checklist),
          ),
        ],
      ),
    );
    if (kind != null) await _open(null, kind: kind);
  }

  @override
  Widget build(BuildContext context) {
    // No large repeated section title on main tabs (R-051).
    // R-090 bento + contextual FAB (prototype).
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
                hintText: 'جست‌وجو در یادداشت‌ها',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: LocketColors.onColor.withValues(alpha: 0.72),
              ),
              onChanged: (v) {
                _query = v.trim();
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
            if (_filter == NoteFilter.all && _query.isEmpty && !_loading) ...[
              _bentoTiles(context),
              const SizedBox(height: LocketSpace.x4),
            ],
            if (_loading)
              const LocketSkeleton(height: 96)
            else if (_entries.isEmpty)
              LocketEmptyState(
                icon: _filter == NoteFilter.trash
                    ? Icons.delete_outline
                    : Icons.note_alt_outlined,
                message: _emptyMessage,
              )
            else ...[
              // Pinned hero (wide) + 2-column bento grid (R-090).
              if (_entries.first.note.pinned && !_entries.first.trashed) ...[
                LocketEntrance(index: 0, child: _noteCard(_entries.first)),
                const SizedBox(height: LocketSpace.x3),
              ],
              LayoutBuilder(
                builder: (context, c) {
                  final rest =
                      (_entries.first.note.pinned && !_entries.first.trashed)
                      ? _entries.skip(1).toList()
                      : _entries;
                  final cols = c.maxWidth >= 560 ? 3 : 2;
                  final w = (c.maxWidth - (cols - 1) * 12) / cols;
                  return Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final (i, e) in rest.indexed)
                        SizedBox(
                          width: w,
                          child: LocketEntrance(index: i, child: _noteTile(e)),
                        ),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
        PositionedDirectional(
          end: 16,
          bottom: MediaQuery.sizeOf(context).width >= 600 ? 24 : 104,
          child: FloatingActionButton.extended(
            onPressed: _service == null ? null : _addSheet,
            icon: const Icon(Icons.add),
            label: const Text('یادداشت جدید'),
          ),
        ),
      ],
    );
  }

  Widget _bentoTiles(BuildContext context) {
    final pinned = _entries.where((e) => e.note.pinned).length;
    final checks = _entries.where((e) => e.isChecklist).length;
    Widget tile(
      IconData icon,
      Color color,
      String value,
      String label,
      VoidCallback? onTap,
    ) => Expanded(
      child: LocketCard(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LocketIconChip(icon: icon, color: color),
            const SizedBox(height: 8),
            Text(
              value,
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
              Icons.note_alt_outlined,
              LocketColors.teal,
              toPersianDigits('${_entries.length}'),
              'یادداشت',
              null,
            ),
            const SizedBox(width: 12),
            tile(
              Icons.push_pin_outlined,
              LocketColors.accent,
              toPersianDigits('$pinned'),
              'سنجاق‌شده',
              () {
                setState(() => _filter = NoteFilter.pinned);
                _reload();
              },
            ),
            const SizedBox(width: 12),
            tile(
              Icons.checklist_outlined,
              LocketColors.plum,
              toPersianDigits('$checks'),
              'چک‌لیست',
              () {
                setState(() => _filter = NoteFilter.checklists);
                _reload();
              },
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            tile(
              Icons.alarm_outlined,
              LocketColors.warning,
              'یادآوری‌ها',
              'تولد، قرار، سررسید',
              () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RemindersPage(database: widget.database),
                ),
              ),
            ),
            const SizedBox(width: 12),
            tile(
              Icons.receipt_long_outlined,
              LocketColors.danger,
              'بدهی و چک',
              'وضعیت و مانده',
              () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ObligationsPage(database: widget.database),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _noteTile(NoteEntry entry) {
    final note = entry.note;
    return LocketCard(
      onTap: () => _open(entry),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                entry.isChecklist
                    ? Icons.checklist_outlined
                    : Icons.note_alt_outlined,
                size: 18,
                color: LocketColors.accent,
              ),
              const Spacer(),
              if (note.pinned && !entry.trashed)
                const Icon(
                  Icons.push_pin,
                  size: 15,
                  color: LocketColors.accent,
                ),
              _noteMenu(entry),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            entry.displayTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (entry.preview.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              entry.preview,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: LocketColors.textSecondary,
              ),
            ),
          ],
          if (entry.isChecklist && entry.items.isNotEmpty) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: entry.doneCount / entry.items.length,
              minHeight: 4,
              borderRadius: BorderRadius.circular(99),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            noteUpdatedLabel(note.updatedAt),
            style: const TextStyle(
              fontSize: 11,
              color: LocketColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _noteMenu(NoteEntry entry) {
    final note = entry.note;
    return PopupMenuButton<String>(
      tooltip: 'گزینه‌های ${entry.displayTitle}',
      onSelected: (action) async {
        switch (action) {
          case 'pin':
            await _act((s) => s.setPinned(note.id, !note.pinned));
          case 'archive':
            await _act((s) => s.setArchived(note.id, !note.archived));
            if (mounted) {
              _snack(note.archived ? 'از بایگانی برگشت' : 'بایگانی شد');
            }
          case 'trash':
            await _act((s) => s.trash(note.id));
            if (mounted) _snack('به سطل رفت');
          case 'restore':
            await _act((s) => s.restore(note.id));
            if (mounted) _snack('یادداشت برگشت');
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
                value: 'pin',
                child: Text(note.pinned ? 'برداشتن سنجاق' : 'سنجاق کردن'),
              ),
              PopupMenuItem(
                value: 'archive',
                child: Text(note.archived ? 'برگرداندن از بایگانی' : 'بایگانی'),
              ),
              const PopupMenuItem(value: 'trash', child: Text('انتقال به سطل')),
            ],
    );
  }

  Widget _noteCard(NoteEntry entry) {
    final note = entry.note;
    // R-087 swipe shortcut (menu stays primary): one side pins,
    // the other archives; both reversible, card springs back.
    return LocketSwipeAction(
      dismissKey: ValueKey('note-swipe-${note.id}'),
      startAction: entry.trashed
          ? null
          : (
              icon: note.pinned ? Icons.push_pin_outlined : Icons.push_pin,
              label: note.pinned ? 'برداشتن سنجاق' : 'سنجاق',
              color: LocketColors.accent,
              run: () => _act((s) => s.setPinned(note.id, !note.pinned)),
            ),
      endAction: entry.trashed
          ? null
          : (
              icon: note.archived
                  ? Icons.unarchive_outlined
                  : Icons.archive_outlined,
              label: note.archived ? 'برگرداندن' : 'بایگانی',
              color: LocketColors.warning,
              run: () async {
                await _act((s) => s.setArchived(note.id, !note.archived));
                if (mounted) {
                  _snack(note.archived ? 'از بایگانی برگشت' : 'بایگانی شد');
                }
              },
            ),
      child: LocketCard(
        onTap: () => _open(entry),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LocketIconChip(
              icon: entry.isChecklist
                  ? Icons.checklist_outlined
                  : Icons.note_alt_outlined,
            ),
            const SizedBox(width: LocketSpace.x3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          entry.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (note.pinned && !entry.trashed)
                        Semantics(
                          label: 'سنجاق‌شده',
                          child: const Icon(
                            Icons.push_pin,
                            size: 16,
                            color: LocketColors.accent,
                          ),
                        ),
                    ],
                  ),
                  if (entry.preview.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      entry.preview,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: LocketColors.textSecondary),
                    ),
                  ],
                  if (entry.isChecklist && entry.items.isNotEmpty) ...[
                    const SizedBox(height: LocketSpace.x2),
                    Semantics(
                      label:
                          '${toPersianDigits('${entry.doneCount}')} از '
                          '${toPersianDigits('${entry.items.length}')} انجام شده',
                      child: ExcludeSemantics(
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(
                            end: entry.doneCount / entry.items.length,
                          ),
                          duration: motionDuration(
                            context,
                            const Duration(milliseconds: 420),
                          ),
                          curve: LocketMotion.spring,
                          builder: (context, value, _) =>
                              LinearProgressIndicator(
                                value: value,
                                minHeight: 4,
                                borderRadius: BorderRadius.circular(
                                  LocketRadius.full,
                                ),
                              ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: LocketSpace.x2),
                  Text(
                    noteUpdatedLabel(note.updatedAt),
                    style: const TextStyle(
                      fontSize: 12,
                      color: LocketColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            _noteMenu(entry),
          ],
        ),
      ),
    );
  }
}

/// Note editor: title + body (text note) or checklist rows, with
/// debounced autosave. An empty note left behind is discarded.
/// Trashed notes open read-only with restore / delete-forever.
class NoteEditorPage extends StatefulWidget {
  const NoteEditorPage({super.key, required this.service, required this.entry});

  final NotesService service;
  final NoteEntry entry;

  @override
  State<NoteEditorPage> createState() => _NoteEditorPageState();
}

class _NoteEditorPageState extends State<NoteEditorPage> {
  late final TextEditingController _title;
  late final TextEditingController _body;
  late bool _pinned;
  late bool _archived;
  late bool _trashed;
  List<NoteChecklistItem> _items = const [];
  final _itemControllers = <String, TextEditingController>{};
  final _itemFocus = <String, FocusNode>{};
  Timer? _saveTimer;
  bool _dirtyText = false;
  bool _leaving = false;

  Note get _note => widget.entry.note;
  bool get _isChecklist => widget.entry.isChecklist;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: _note.title);
    _body = TextEditingController(text: _note.body);
    _pinned = _note.pinned;
    _archived = _note.archived;
    _trashed = widget.entry.trashed;
    _items = List.of(widget.entry.items);
    for (final item in _items) {
      _controllerFor(item);
    }
  }

  TextEditingController _controllerFor(NoteChecklistItem item) =>
      _itemControllers.putIfAbsent(
        item.id,
        () => TextEditingController(text: item.itemText),
      );

  FocusNode _focusFor(String itemId) =>
      _itemFocus.putIfAbsent(itemId, FocusNode.new);

  @override
  void dispose() {
    _saveTimer?.cancel();
    _title.dispose();
    _body.dispose();
    for (final c in _itemControllers.values) {
      c.dispose();
    }
    for (final f in _itemFocus.values) {
      f.dispose();
    }
    super.dispose();
  }

  /// Flush pending autosave, then drop a still-empty note so
  /// backing out of a fresh note leaves no trace. Runs before
  /// the pop completes (PopScope), so the list never reloads
  /// ahead of the discard.
  Future<void> _flushAndDiscard() async {
    _saveTimer?.cancel();
    if (_dirtyText && !_trashed) {
      _dirtyText = false;
      await widget.service.updateText(
        _note.id,
        title: _title.text,
        body: _body.text,
      );
    }
    if (!_trashed) await widget.service.discardIfEmpty(_note.id);
  }

  void _scheduleSave() {
    _dirtyText = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 400), () async {
      _dirtyText = false;
      await widget.service.updateText(
        _note.id,
        title: _title.text,
        body: _body.text,
      );
    });
  }

  Future<void> _addItem() async {
    final item = await widget.service.addItem(_note.id, '');
    if (!mounted) return;
    setState(() => _items = [..._items, item]);
    _controllerFor(item);
    _focusFor(item.id).requestFocus();
  }

  Future<void> _confirmDeleteForever() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف همیشگی؟'),
        content: const Text(
          'این یادداشت برای همیشه حذف می‌شود و برگشتی ندارد.',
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
      _trashed = true; // stop autosave/discard racing the delete
      _leaving = true;
      await widget.service.deleteForever(_note.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _leaving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _leaving) return;
        _leaving = true;
        await _flushAndDiscard();
        if (context.mounted) Navigator.of(context).pop();
      },
      child: LocketWideCap(
        child: Scaffold(
          appBar: AppBar(
            title: Text(_isChecklist ? 'چک‌لیست' : 'یادداشت'),
            actions: [
              if (!_trashed) ...[
                IconButton(
                  tooltip: _pinned ? 'برداشتن سنجاق' : 'سنجاق کردن',
                  icon: Icon(
                    _pinned ? Icons.push_pin : Icons.push_pin_outlined,
                  ),
                  onPressed: () async {
                    setState(() => _pinned = !_pinned);
                    await widget.service.setPinned(_note.id, _pinned);
                  },
                ),
                IconButton(
                  tooltip: _archived ? 'برگرداندن از بایگانی' : 'بایگانی',
                  icon: Icon(
                    _archived
                        ? Icons.unarchive_outlined
                        : Icons.archive_outlined,
                  ),
                  onPressed: () async {
                    setState(() => _archived = !_archived);
                    await widget.service.setArchived(_note.id, _archived);
                  },
                ),
                IconButton(
                  tooltip: 'انتقال به سطل',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    _saveTimer?.cancel();
                    if (_dirtyText) {
                      _dirtyText = false;
                      await widget.service.updateText(
                        _note.id,
                        title: _title.text,
                        body: _body.text,
                      );
                    }
                    await widget.service.trash(_note.id);
                    _trashed = true;
                    _leaving = true;
                    if (context.mounted) Navigator.of(context).pop();
                  },
                ),
              ],
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              if (_trashed) ...[
                LocketCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('این یادداشت در سطل است.'),
                      const SizedBox(height: LocketSpace.x3),
                      Row(
                        children: [
                          Expanded(
                            child: LocketButton(
                              label: 'بازگردانی',
                              onPressed: () async {
                                await widget.service.restore(_note.id);
                                _trashed = false;
                                _leaving = true;
                                if (context.mounted) {
                                  Navigator.of(context).pop();
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: LocketSpace.x3),
                          Expanded(
                            child: LocketButton(
                              label: 'حذف همیشگی',
                              kind: LocketButtonKind.destructive,
                              onPressed: _confirmDeleteForever,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: LocketSpace.x4),
              ],
              TextField(
                controller: _title,
                autofocus: !_trashed && _title.text.isEmpty,
                enabled: !_trashed,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
                decoration: const InputDecoration(
                  hintText: 'عنوان',
                  border: InputBorder.none,
                ),
                onChanged: (_) => _scheduleSave(),
              ),
              Text(
                'آخرین ویرایش: ${noteUpdatedLabel(_note.updatedAt)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: LocketColors.textSecondary,
                ),
              ),
              const SizedBox(height: LocketSpace.x3),
              if (!_isChecklist)
                TextField(
                  controller: _body,
                  enabled: !_trashed,
                  maxLines: null,
                  minLines: 8,
                  decoration: const InputDecoration(
                    hintText: 'متن یادداشت…',
                    border: InputBorder.none,
                  ),
                  onChanged: (_) => _scheduleSave(),
                )
              else ...[
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  buildDefaultDragHandles: false,
                  itemCount: _items.length,
                  onReorderItem: (oldIndex, newIndex) async {
                    setState(() {
                      final item = _items.removeAt(oldIndex);
                      _items.insert(newIndex, item);
                    });
                    await widget.service.reorderItems(
                      _note.id,
                      _items.map((i) => i.id).toList(),
                    );
                  },
                  itemBuilder: (context, index) {
                    final item = _items[index];
                    final controller = _controllerFor(item);
                    return Row(
                      key: ValueKey(item.id),
                      children: [
                        Semantics(
                          label: item.itemText.isEmpty
                              ? 'مورد چک‌لیست'
                              : item.itemText,
                          child: LocketAnimatedCheck(
                            value: item.done,
                            onChanged: _trashed
                                ? null
                                : (v) async {
                                    setState(() {
                                      _items[index] = item.copyWith(done: v);
                                    });
                                    await widget.service.setItemDone(
                                      item.id,
                                      v,
                                    );
                                  },
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: controller,
                            focusNode: _focusFor(item.id),
                            enabled: !_trashed,
                            style: TextStyle(
                              decoration: item.done
                                  ? TextDecoration.lineThrough
                                  : null,
                              color: item.done
                                  ? LocketColors.textSecondary
                                  : null,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'مورد چک‌لیست',
                              border: InputBorder.none,
                            ),
                            onChanged: (v) =>
                                widget.service.updateItemText(item.id, v),
                            onSubmitted: (_) => _addItem(),
                          ),
                        ),
                        if (!_trashed) ...[
                          IconButton(
                            tooltip: 'حذف مورد',
                            icon: const Icon(Icons.close, size: 20),
                            onPressed: () async {
                              setState(
                                () => _items = _items
                                    .where((i) => i.id != item.id)
                                    .toList(),
                              );
                              await widget.service.deleteItem(item.id);
                            },
                          ),
                          Semantics(
                            label:
                                'جابه‌جایی ${item.itemText.isEmpty ? 'مورد' : item.itemText}؛ '
                                'نگه دار و بکش',
                            child: ReorderableDragStartListener(
                              index: index,
                              child: const SizedBox(
                                width: 48,
                                height: 48,
                                child: Icon(Icons.drag_handle, size: 20),
                              ),
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
                if (!_trashed)
                  TextButton.icon(
                    onPressed: _addItem,
                    icon: const Icon(Icons.add),
                    label: const Text('افزودن مورد'),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
