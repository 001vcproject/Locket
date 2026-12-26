import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/notebook/notebook_page.dart';
import 'package:locket/features/notebook/notes.dart';
import 'package:locket/ui/motion.dart';
import 'package:path/path.dart' as p;
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

Widget _app(Widget child) => MaterialApp(
  theme: locketTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

void main() {
  late LocketDatabase db;
  late NotesService notes;
  var tick = 0;
  DateTime clock() =>
      DateTime.utc(2026, 12, 25, 10).add(Duration(minutes: tick++));

  setUp(() {
    db = LocketDatabase.memory();
    tick = 0;
    notes = NotesService(db, clock: clock);
  });
  tearDown(() => db.close());

  test('text note create/edit/pin/archive/trash/restore cycle', () async {
    final a = await notes.create(title: 'ایده سفر', body: 'اردبیل در بهار');
    final b = await notes.create(title: 'خرید', body: 'نان');
    expect((await notes.list()).map((e) => e.note.id), [
      b.note.id,
      a.note.id,
    ], reason: 'most recently edited first');

    await notes.updateText(a.note.id, body: 'اردبیل و سرعین');
    expect((await notes.get(a.note.id))!.note.body, 'اردبیل و سرعین');
    expect((await notes.list()).first.note.id, a.note.id);

    await notes.setPinned(b.note.id, true);
    expect((await notes.list()).first.note.id, b.note.id, reason: 'pin wins');
    expect(
      (await notes.list(filter: NoteFilter.pinned)).single.note.id,
      b.note.id,
    );

    await notes.setArchived(a.note.id, true);
    expect((await notes.list()).map((e) => e.note.id), [b.note.id]);
    expect(
      (await notes.list(filter: NoteFilter.archived)).single.note.id,
      a.note.id,
    );
    await notes.setArchived(a.note.id, false);
    expect((await notes.list()).length, 2);

    await notes.trash(a.note.id);
    expect((await notes.list()).map((e) => e.note.id), [b.note.id]);
    expect(
      (await notes.list(filter: NoteFilter.trash)).single.note.id,
      a.note.id,
    );
    await notes.restore(a.note.id);
    expect((await notes.list()).length, 2);
    expect(await notes.list(filter: NoteFilter.trash), isEmpty);

    await notes.trash(a.note.id);
    await notes.deleteForever(a.note.id);
    expect(await notes.get(a.note.id), isNull);
    expect(await notes.list(filter: NoteFilter.trash), isEmpty);
  });

  test('checklist items check/add/reorder/delete with progress', () async {
    final entry = await notes.create(
      kind: NoteKind.checklist,
      title: 'خرید هفتگی',
      checklistItems: ['شیر', 'نان', 'تخم‌مرغ'],
    );
    expect(entry.items.map((i) => i.itemText), ['شیر', 'نان', 'تخم‌مرغ']);
    expect(entry.preview, '۰ از ۳ انجام شده');

    await notes.setItemDone(entry.items[0].id, true);
    final added = await notes.addItem(entry.note.id, 'پنیر');
    await notes.updateItemText(added.id, 'پنیر لیقوان');
    var current = (await notes.get(entry.note.id))!;
    expect(current.doneCount, 1);
    expect(current.items.length, 4);
    expect(current.items.last.itemText, 'پنیر لیقوان');

    final ids = current.items.map((i) => i.id).toList();
    await notes.reorderItems(entry.note.id, [ids[3], ids[0], ids[1], ids[2]]);
    current = (await notes.get(entry.note.id))!;
    expect(current.items.map((i) => i.itemText), [
      'پنیر لیقوان',
      'شیر',
      'نان',
      'تخم‌مرغ',
    ]);

    await notes.deleteItem(current.items[1].id);
    current = (await notes.get(entry.note.id))!;
    expect(current.items.map((i) => i.itemText), [
      'پنیر لیقوان',
      'نان',
      'تخم‌مرغ',
    ]);
    expect(
      (await notes.list(filter: NoteFilter.checklists)).single.note.id,
      entry.note.id,
    );

    // Permanent delete removes checklist rows too.
    await notes.deleteForever(entry.note.id);
    expect(await db.select(db.noteChecklistItems).get(), isEmpty);
  });

  test('search matches title/body/items, normalized Persian', () async {
    await notes.create(title: 'جلسه کاری', body: 'درباره بودجه 1405');
    await notes.create(
      kind: NoteKind.checklist,
      title: 'سفر',
      checklistItems: ['رزرو هتل در كيش'],
    );
    await notes.create(title: 'دیگر', body: 'بی‌ربط');

    expect((await notes.list(query: 'بودجه')).single.displayTitle, 'جلسه کاری');
    expect(
      (await notes.list(query: '۱۴۰۵')).single.displayTitle,
      'جلسه کاری',
      reason: 'Persian digits match Latin digits',
    );
    expect(
      (await notes.list(query: 'کیش')).single.displayTitle,
      'سفر',
      reason: 'Arabic ك in item matches Persian ک query',
    );
    expect(await notes.list(query: 'ناموجود'), isEmpty);
  });

  test('empty note is discarded, non-empty kept', () async {
    final empty = await notes.create();
    expect(await notes.discardIfEmpty(empty.note.id), isTrue);
    expect(await notes.get(empty.note.id), isNull);

    final emptyChecklist = await notes.create(kind: NoteKind.checklist);
    await notes.addItem(emptyChecklist.note.id, '  ');
    expect(await notes.discardIfEmpty(emptyChecklist.note.id), isTrue);

    final kept = await notes.create(title: 'مانده');
    expect(await notes.discardIfEmpty(kept.note.id), isFalse);
    expect(await notes.get(kept.note.id), isNotNull);
  });

  test('notes persist across database reopen (file)', () async {
    final dir = await Directory.systemTemp.createTemp('locket-notes-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File(p.join(dir.path, 'notes.db'));
    var fileDb = LocketDatabase(NativeDatabase(file));
    final service = NotesService(fileDb, clock: clock);
    final entry = await service.create(
      kind: NoteKind.checklist,
      title: 'ماندگار',
      checklistItems: ['یک', 'دو'],
    );
    await service.setPinned(entry.note.id, true);
    await fileDb.close();

    fileDb = LocketDatabase(NativeDatabase(file));
    addTearDown(fileDb.close);
    final reopened = await NotesService(fileDb).list();
    expect(reopened.single.displayTitle, 'ماندگار');
    expect(reopened.single.note.pinned, isTrue);
    expect(reopened.single.items.length, 2);
    expect(await fileDb.schemaVersionQuery(), 17);
  });

  test('schema v8 migrates to v9 keeping existing data', () async {
    final dir = await Directory.systemTemp.createTemp('locket-notes-mig-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File(p.join(dir.path, 'v8.db'));
    final raw = sqlite.sqlite3.open(file.path);
    // Minimal v8 shape: one pre-existing table with a row.
    raw.execute('''
      CREATE TABLE app_meta (
        key TEXT NOT NULL PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      );
      INSERT INTO app_meta VALUES ('device', 'synthetic', 0);
      PRAGMA user_version = 8;
    ''');
    raw.close();

    final migrated = LocketDatabase(NativeDatabase(file));
    addTearDown(migrated.close);
    expect(await migrated.schemaVersionQuery(), 17);
    final meta = await migrated.select(migrated.appMeta).get();
    expect(meta.single.value, 'synthetic');
    final entry = await NotesService(
      migrated,
      clock: clock,
    ).create(title: 'پس از مهاجرت');
    expect(entry.displayTitle, 'پس از مهاجرت');
  });

  test('updated label is Jalali Tehran time', () {
    // 2026-12-25 10:00 UTC = 13:30 Tehran, 4 Dey 1405.
    final label = noteUpdatedLabel(
      DateTime.utc(2026, 12, 25, 10),
      nowUtc: DateTime.utc(2026, 12, 27, 10),
    );
    expect(label, '۴ دی ۱۴۰۵، ۱۳:۳۰');
    expect(
      noteUpdatedLabel(
        DateTime.utc(2026, 12, 25, 10),
        nowUtc: DateTime.utc(2026, 12, 25, 12),
      ),
      'امروز، ۱۳:۳۰',
    );
  });

  testWidgets('notebook page: create, edit, pin, trash, restore', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(NotebookPage(database: db)));
    await tester.pumpAndSettle();
    expect(find.textContaining('هنوز یادداشتی نداری'), findsOneWidget);

    await tester.tap(find.text('یادداشت جدید'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('یادداشت جدید').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'عنوان'),
      'یادداشت آزمایشی',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'متن یادداشت…'),
      'متن بدنه',
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('یادداشت آزمایشی'), findsOneWidget);
    expect(find.text('متن بدنه'), findsOneWidget);

    // Search narrows, then clear.
    await tester.enterText(
      find.widgetWithText(TextField, 'جست‌وجو در یادداشت‌ها'),
      'ناموجود',
    );
    await tester.pump(const Duration(milliseconds: 300)); // search debounce
    await tester.pumpAndSettle();
    expect(find.text('یادداشت آزمایشی'), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextField, 'جست‌وجو در یادداشت‌ها'),
      '',
    );
    await tester.pump(const Duration(milliseconds: 300)); // search debounce
    await tester.pumpAndSettle();
    expect(find.text('یادداشت آزمایشی'), findsOneWidget);

    // Menu: pin, then trash, then restore from trash filter.
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('سنجاق کردن'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.push_pin), findsOneWidget);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('انتقال به سطل'));
    await tester.pumpAndSettle();
    expect(find.text('یادداشت آزمایشی'), findsNothing);

    await tester.tap(find.text('سطل'));
    await tester.pumpAndSettle();
    expect(find.text('یادداشت آزمایشی'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بازگردانی'));
    await tester.pumpAndSettle();
    expect(find.textContaining('سطل خالی است'), findsOneWidget);

    await tester.tap(find.text('همه'));
    await tester.pumpAndSettle();
    expect(find.text('یادداشت آزمایشی'), findsOneWidget);
  });

  testWidgets('checklist editor: add, check, progress in list', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(NotebookPage(database: db)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('یادداشت جدید'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('چک‌لیست جدید'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'عنوان'),
      'خرید هفتگی',
    );
    await tester.tap(find.text('افزودن مورد'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'مورد چک‌لیست'),
      'شیر',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byType(LocketAnimatedCheck));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('خرید هفتگی'), findsOneWidget);
    expect(find.text('۱ از ۱ انجام شده'), findsOneWidget);
  });

  testWidgets('empty new note leaves no trace', (tester) async {
    await tester.pumpWidget(_app(NotebookPage(database: db)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('یادداشت جدید'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('یادداشت جدید').last);
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('هنوز یادداشتی نداری'), findsOneWidget);
    expect(await notes.list(), isEmpty);
  });
}
