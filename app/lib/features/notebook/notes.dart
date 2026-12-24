import 'dart:math';

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart';

/// Notebook notes service (step 6.1, R-014/R-033/R-036).
///
/// Text notes and checklists only; no attachments, labels or
/// colors. Organization is minimal: pin, archive, search and
/// simple type filters. Trashing is the sync soft delete
/// (deletedAt) so restore is exact; permanent delete removes the
/// note and its checklist rows for real. Everything lives in the
/// encrypted database, so notes travel inside encrypted backups
/// and will sync in phase 8.
enum NoteKind { text, checklist }

enum NoteFilter { all, pinned, checklists, archived, trash }

/// A note plus its checklist rows (empty for text notes).
class NoteEntry {
  const NoteEntry(this.note, this.items);

  final Note note;
  final List<NoteChecklistItem> items;

  bool get isChecklist => note.kind == NoteKind.checklist.name;
  bool get trashed => note.deletedAt != null;
  int get doneCount => items.where((i) => i.done).length;

  /// First non-empty line for list previews.
  String get preview {
    if (isChecklist) {
      if (items.isEmpty) return 'چک‌لیست خالی';
      return '${toPersianDigits('$doneCount')} از '
          '${toPersianDigits('${items.length}')} انجام شده';
    }
    for (final line in note.body.split('\n')) {
      if (line.trim().isNotEmpty) return line.trim();
    }
    return '';
  }

  String get displayTitle =>
      note.title.trim().isEmpty ? 'بدون عنوان' : note.title.trim();
}

/// Persian Jalali stamp for a note's last edit, Tehran wall time:
/// «۳ دی ۱۴۰۴، ۲۱:۴۵». Relative words for today/yesterday.
String noteUpdatedLabel(DateTime updatedAtUtc, {DateTime? nowUtc}) {
  final local = updatedAtUtc.toUtc().add(tehranOffset);
  final now = (nowUtc ?? DateTime.now().toUtc()).add(tehranOffset);
  final time =
      '${toPersianDigits(local.hour.toString().padLeft(2, '0'))}:'
      '${toPersianDigits(local.minute.toString().padLeft(2, '0'))}';
  final sameDay =
      local.year == now.year &&
      local.month == now.month &&
      local.day == now.day;
  final yesterday = now.subtract(const Duration(days: 1));
  final isYesterday =
      local.year == yesterday.year &&
      local.month == yesterday.month &&
      local.day == yesterday.day;
  if (sameDay) return 'امروز، $time';
  if (isYesterday) return 'دیروز، $time';
  final j = jalaliFromGregorian(local);
  return '${toPersianDigits('${j.day}')} ${j.monthName} '
      '${toPersianDigits('${j.year}')}'
      '، $time';
}

/// Normalizes Persian/Arabic text for search: Arabic ي/ك become
/// Persian ی/ک, alef variants fold to ا, ZWNJ and diacritics drop
/// (so «می‌شود», «میشود» and «می شود» all match), digits unify,
/// case folds.
String normalizeNoteSearch(String input) {
  var s = input
      .replaceAll('ي', 'ی')
      .replaceAll('ى', 'ی')
      .replaceAll('ئ', 'ی')
      .replaceAll('ك', 'ک')
      .replaceAll('ة', 'ه')
      .replaceAll('ؤ', 'و')
      .replaceAll(RegExp(r'[آأإ]'), 'ا')
      .replaceAll('\u200c', '')
      .replaceAll(RegExp(r'[\u064b-\u0652\u0640]'), '');
  s = s.replaceAllMapped(RegExp(r'[۰-۹]'), (m) {
    const fa = '۰۱۲۳۴۵۶۷۸۹';
    return '${fa.indexOf(m.group(0)!)}';
  });
  s = s.replaceAllMapped(RegExp(r'[٠-٩]'), (m) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    return '${ar.indexOf(m.group(0)!)}';
  });
  return s.toLowerCase().trim();
}

class NotesService {
  NotesService(this.db, {DateTime Function()? clock, Random? random})
    : _clock = clock ?? (() => DateTime.now().toUtc()),
      _random = random ?? Random.secure();

  final LocketDatabase db;
  final DateTime Function() _clock;
  final Random _random;

  String _newId(String prefix) {
    final bytes = List.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '$prefix:${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  Future<List<NoteEntry>> _entries(List<Note> notes) async {
    if (notes.isEmpty) return const [];
    final ids = notes.map((n) => n.id).toList();
    final items =
        await (db.select(db.noteChecklistItems)
              ..where((t) => t.noteId.isIn(ids) & t.deletedAt.isNull())
              ..orderBy([
                (t) => OrderingTerm.asc(t.sortOrder),
                (t) => OrderingTerm.asc(t.createdAt),
              ]))
            .get();
    final byNote = <String, List<NoteChecklistItem>>{};
    for (final item in items) {
      byNote.putIfAbsent(item.noteId, () => []).add(item);
    }
    return [for (final n in notes) NoteEntry(n, byNote[n.id] ?? const [])];
  }

  /// Notes for one filter, pinned first then most recently edited.
  /// Search matches title, body and checklist rows (normalized).
  Future<List<NoteEntry>> list({
    NoteFilter filter = NoteFilter.all,
    String query = '',
  }) async {
    final rows =
        await (db.select(db.notes)..orderBy([
              (t) => OrderingTerm.desc(t.pinned),
              (t) => OrderingTerm.desc(t.updatedAt),
            ]))
            .get();
    final entries = await _entries(rows);
    final q = normalizeNoteSearch(query);
    return entries.where((e) {
      final n = e.note;
      final inFilter = switch (filter) {
        NoteFilter.all => !e.trashed && !n.archived,
        NoteFilter.pinned => !e.trashed && !n.archived && n.pinned,
        NoteFilter.checklists => !e.trashed && !n.archived && e.isChecklist,
        NoteFilter.archived => !e.trashed && n.archived,
        NoteFilter.trash => e.trashed,
      };
      if (!inFilter) return false;
      if (q.isEmpty) return true;
      final haystack = normalizeNoteSearch(
        '${n.title}\n${n.body}\n${e.items.map((i) => i.itemText).join('\n')}',
      );
      return q.split(RegExp(r'\s+')).every(haystack.contains);
    }).toList();
  }

  Future<NoteEntry?> get(String id) async {
    final note = await (db.select(
      db.notes,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (note == null) return null;
    return (await _entries([note])).single;
  }

  Future<NoteEntry> create({
    NoteKind kind = NoteKind.text,
    String title = '',
    String body = '',
    List<String> checklistItems = const [],
  }) async {
    final now = _clock();
    final id = _newId('note');
    await db.transaction(() async {
      await db
          .into(db.notes)
          .insert(
            NotesCompanion.insert(
              id: id,
              createdAt: now,
              updatedAt: now,
              kind: Value(kind.name),
              title: Value(title),
              body: Value(body),
            ),
          );
      for (var i = 0; i < checklistItems.length; i++) {
        await _insertItem(id, checklistItems[i], i, now);
      }
    });
    return (await get(id))!;
  }

  Future<void> _insertItem(
    String noteId,
    String text,
    int sortOrder,
    DateTime now,
  ) => db
      .into(db.noteChecklistItems)
      .insert(
        NoteChecklistItemsCompanion.insert(
          id: _newId('note-item'),
          createdAt: now,
          updatedAt: now,
          noteId: noteId,
          itemText: Value(text),
          sortOrder: Value(sortOrder),
        ),
      );

  Future<void> _touch(String noteId, DateTime now) async {
    await (db.update(db.notes)..where((t) => t.id.equals(noteId))).write(
      NotesCompanion(updatedAt: Value(now)),
    );
  }

  /// Autosave from the editor: title/body only, stamps updatedAt.
  Future<void> updateText(String id, {String? title, String? body}) async {
    await (db.update(db.notes)..where((t) => t.id.equals(id))).write(
      NotesCompanion(
        title: title == null ? const Value.absent() : Value(title),
        body: body == null ? const Value.absent() : Value(body),
        updatedAt: Value(_clock()),
      ),
    );
  }

  Future<void> setPinned(String id, bool pinned) async {
    await (db.update(db.notes)..where((t) => t.id.equals(id))).write(
      NotesCompanion(pinned: Value(pinned), updatedAt: Value(_clock())),
    );
  }

  Future<void> setArchived(String id, bool archived) async {
    await (db.update(db.notes)..where((t) => t.id.equals(id))).write(
      NotesCompanion(archived: Value(archived), updatedAt: Value(_clock())),
    );
  }

  /// Move to trash (soft delete). Restore is exact.
  Future<void> trash(String id) async {
    final now = _clock();
    await (db.update(db.notes)..where((t) => t.id.equals(id))).write(
      NotesCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Future<void> restore(String id) async {
    await (db.update(db.notes)..where((t) => t.id.equals(id))).write(
      NotesCompanion(deletedAt: const Value(null), updatedAt: Value(_clock())),
    );
  }

  /// Permanent delete: note and its checklist rows are removed.
  /// The UI confirms first; there is no undo after this.
  Future<void> deleteForever(String id) async {
    await db.transaction(() async {
      await (db.delete(
        db.noteChecklistItems,
      )..where((t) => t.noteId.equals(id))).go();
      await (db.delete(db.notes)..where((t) => t.id.equals(id))).go();
    });
  }

  /// An empty note the owner backed out of leaves no trace:
  /// hard-deletes a note with no title, body or item text.
  Future<bool> discardIfEmpty(String id) async {
    final entry = await get(id);
    if (entry == null) return false;
    final empty =
        entry.note.title.trim().isEmpty &&
        entry.note.body.trim().isEmpty &&
        entry.items.every((i) => i.itemText.trim().isEmpty);
    if (empty) await deleteForever(id);
    return empty;
  }

  Future<NoteChecklistItem> addItem(String noteId, String text) async {
    final now = _clock();
    final existing = await (db.select(
      db.noteChecklistItems,
    )..where((t) => t.noteId.equals(noteId) & t.deletedAt.isNull())).get();
    final next = existing.fold<int>(
      0,
      (m, i) => i.sortOrder >= m ? i.sortOrder + 1 : m,
    );
    final id = _newId('note-item');
    await db.transaction(() async {
      await db
          .into(db.noteChecklistItems)
          .insert(
            NoteChecklistItemsCompanion.insert(
              id: id,
              createdAt: now,
              updatedAt: now,
              noteId: noteId,
              itemText: Value(text),
              sortOrder: Value(next),
            ),
          );
      await _touch(noteId, now);
    });
    return (db.select(
      db.noteChecklistItems,
    )..where((t) => t.id.equals(id))).getSingle();
  }

  Future<void> updateItemText(String itemId, String text) async {
    final now = _clock();
    final item = await (db.select(
      db.noteChecklistItems,
    )..where((t) => t.id.equals(itemId))).getSingleOrNull();
    if (item == null) return;
    await db.transaction(() async {
      await (db.update(
        db.noteChecklistItems,
      )..where((t) => t.id.equals(itemId))).write(
        NoteChecklistItemsCompanion(
          itemText: Value(text),
          updatedAt: Value(now),
        ),
      );
      await _touch(item.noteId, now);
    });
  }

  Future<void> setItemDone(String itemId, bool done) async {
    final now = _clock();
    final item = await (db.select(
      db.noteChecklistItems,
    )..where((t) => t.id.equals(itemId))).getSingleOrNull();
    if (item == null) return;
    await db.transaction(() async {
      await (db.update(
        db.noteChecklistItems,
      )..where((t) => t.id.equals(itemId))).write(
        NoteChecklistItemsCompanion(done: Value(done), updatedAt: Value(now)),
      );
      await _touch(item.noteId, now);
    });
  }

  /// Soft-deletes one checklist row (sync-ready), order of the
  /// rest is preserved.
  Future<void> deleteItem(String itemId) async {
    final now = _clock();
    final item = await (db.select(
      db.noteChecklistItems,
    )..where((t) => t.id.equals(itemId))).getSingleOrNull();
    if (item == null) return;
    await db.transaction(() async {
      await (db.update(
        db.noteChecklistItems,
      )..where((t) => t.id.equals(itemId))).write(
        NoteChecklistItemsCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        ),
      );
      await _touch(item.noteId, now);
    });
  }

  /// Persists a new row order (ids in display order).
  Future<void> reorderItems(String noteId, List<String> orderedIds) async {
    final now = _clock();
    await db.transaction(() async {
      for (var i = 0; i < orderedIds.length; i++) {
        await (db.update(
          db.noteChecklistItems,
        )..where((t) => t.id.equals(orderedIds[i]))).write(
          NoteChecklistItemsCompanion(
            sortOrder: Value(i),
            updatedAt: Value(now),
          ),
        );
      }
      await _touch(noteId, now);
    });
  }
}
