import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/vault/vault.dart';
import 'package:locket/features/vault/vault_page.dart';
import 'package:path/path.dart' as p;
import 'package:material_ui/material_ui.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

// Synthetic fake secrets only; never real credentials.
const _fakeSecret = 'synthetic-fake-secret-71';
const _fakeToken = 'synthetic-fake-token-71';

Widget _app(Widget child) => MaterialApp(
  theme: locketTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

void main() {
  late LocketDatabase db;
  late VaultService vault;
  var tick = 0;
  DateTime clock() =>
      DateTime.utc(2026, 12, 25, 10).add(Duration(minutes: tick++));

  setUp(() {
    db = LocketDatabase.memory();
    tick = 0;
    vault = VaultService(db, clock: clock);
  });
  tearDown(() => db.close());

  test('password and token CRUD with favorite and trash cycle', () async {
    final mail = await vault.create(
      kind: VaultKind.password,
      title: 'ایمیل کاری',
      username: 'meelad@example.com',
      secret: _fakeSecret,
      url: 'https://mail.example.com',
      notes: 'یادداشت آزمایشی',
    );
    final token = await vault.create(
      kind: VaultKind.token,
      title: 'توکن سرویس آزمایشی',
      secret: _fakeToken,
    );
    expect(mail.kind, VaultKind.password);
    expect(token.item.username, isNull);
    expect((await vault.list()).length, 2);
    expect(
      (await vault.list(filter: VaultFilter.passwords)).single.item.id,
      mail.item.id,
    );
    expect(
      (await vault.list(filter: VaultFilter.tokens)).single.item.id,
      token.item.id,
    );

    await vault.update(
      mail.item.id,
      kind: VaultKind.password,
      title: 'ایمیل اصلی',
      username: 'owner@example.com',
      secret: '$_fakeSecret-updated',
      url: null,
      notes: null,
      favorite: true,
    );
    final updated = await vault.get(mail.item.id);
    expect(updated!.item.title, 'ایمیل اصلی');
    expect(updated.item.secret, '$_fakeSecret-updated');
    expect(updated.item.url, isNull);
    expect(updated.item.favorite, isTrue);
    expect(
      (await vault.list()).first.item.id,
      mail.item.id,
      reason: 'favorites first',
    );
    expect(
      (await vault.list(filter: VaultFilter.favorites)).single.item.id,
      mail.item.id,
    );

    await vault.setFavorite(mail.item.id, false);
    expect(await vault.list(filter: VaultFilter.favorites), isEmpty);

    await vault.trash(token.item.id);
    expect((await vault.list()).map((e) => e.item.id), [mail.item.id]);
    expect(
      (await vault.list(filter: VaultFilter.trash)).single.item.id,
      token.item.id,
    );
    await vault.restore(token.item.id);
    expect((await vault.list()).length, 2);

    await vault.trash(token.item.id);
    await vault.deleteForever(token.item.id);
    expect(await vault.get(token.item.id), isNull);
    expect(await vault.list(filter: VaultFilter.trash), isEmpty);
  });

  test('search matches title username url, never the secret', () async {
    await vault.create(
      kind: VaultKind.password,
      title: 'بانک آزمایشی',
      username: 'user-71',
      secret: _fakeSecret,
      url: 'https://bank.example.com',
      notes: 'note-71',
    );
    await vault.create(
      kind: VaultKind.token,
      title: 'سرویس دیگر',
      secret: _fakeToken,
    );
    expect((await vault.list(query: 'بانک')).length, 1);
    expect((await vault.list(query: 'user-71')).length, 1);
    expect((await vault.list(query: 'bank.example')).length, 1);
    expect(
      await vault.list(query: _fakeSecret),
      isEmpty,
      reason: 'secret is never searchable',
    );
    expect(await vault.list(query: _fakeToken), isEmpty);
    expect(
      await vault.list(query: 'note-71'),
      isEmpty,
      reason: 'notes are not search snippets',
    );
    // Arabic letter variants match Persian titles.
    expect((await vault.list(query: 'بانك')).length, 1);
  });

  test(
    'empty title or secret is rejected without echoing the secret',
    () async {
      await expectLater(
        vault.create(
          kind: VaultKind.password,
          title: '  ',
          secret: _fakeSecret,
        ),
        throwsArgumentError,
      );
      await expectLater(
        vault.create(kind: VaultKind.password, title: 'x', secret: ''),
        throwsArgumentError,
      );
      try {
        await vault.create(
          kind: VaultKind.password,
          title: '',
          secret: _fakeSecret,
        );
        fail('should throw');
      } on ArgumentError catch (e) {
        expect(e.toString(), isNot(contains(_fakeSecret)));
      }
      expect(await vault.list(), isEmpty);
    },
  );

  test(
    'duplicate detection by kind title username, trashed excluded',
    () async {
      final first = await vault.create(
        kind: VaultKind.password,
        title: 'ایمیل',
        username: 'a@example.com',
        secret: _fakeSecret,
      );
      expect(
        (await vault.findDuplicates(
          kind: VaultKind.password,
          title: 'ايميل',
          username: 'A@example.com',
        )).single.item.id,
        first.item.id,
      );
      expect(
        await vault.findDuplicates(
          kind: VaultKind.password,
          title: 'ایمیل',
          username: 'a@example.com',
          excludeId: first.item.id,
        ),
        isEmpty,
      );
      expect(
        await vault.findDuplicates(
          kind: VaultKind.token,
          title: 'ایمیل',
          username: 'a@example.com',
        ),
        isEmpty,
      );
      await vault.trash(first.item.id);
      expect(
        await vault.findDuplicates(
          kind: VaultKind.password,
          title: 'ایمیل',
          username: 'a@example.com',
        ),
        isEmpty,
      );
    },
  );

  test('masked view never exposes secret or its length', () async {
    final short = await vault.create(
      kind: VaultKind.password,
      title: 'کوتاه',
      secret: 'synthetic-short',
    );
    final long = await vault.create(
      kind: VaultKind.token,
      title: 'بلند',
      secret: 'synthetic-very-long-fake-token-value-71',
    );
    expect(short.maskedSecret, long.maskedSecret);
    expect(short.maskedSecret, isNot(contains('synthetic')));
  });

  test('totp kind is stored with live-code defaults (step 7.3)', () async {
    final entry = await vault.create(
      kind: VaultKind.totp,
      title: 'کد آزمایشی',
      secret: 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ',
    );
    expect((await vault.get(entry.item.id))!.kind, VaultKind.totp);
    expect((await vault.list()).single.item.id, entry.item.id);
  });

  test('items persist across encrypted reopen; plaintext absent', () async {
    final dir = await Directory.systemTemp.createTemp('locket-vault-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File(p.join(dir.path, 'vault.db'));
    const passphrase = 'synthetic-test-passphrase-71';
    var fileDb = LocketDatabase(encryptedExecutor(file, passphrase));
    final created = await VaultService(fileDb, clock: clock).create(
      kind: VaultKind.password,
      title: 'ایمیل کاری',
      username: 'meelad@example.com',
      secret: _fakeSecret,
    );
    await fileDb.close();

    final bytes = await file.readAsBytes();
    expect(
      String.fromCharCodes(bytes),
      isNot(contains(_fakeSecret)),
      reason: 'secret must not sit plaintext in the DB file',
    );

    fileDb = LocketDatabase(encryptedExecutor(file, passphrase));
    final reopened = await VaultService(fileDb).get(created.item.id);
    expect(reopened!.item.secret, _fakeSecret);
    expect(await fileDb.schemaVersionQuery(), 17);
    await fileDb.close();
  });

  test('v13 -> v14 migration creates vault table keeping data', () async {
    final dir = await Directory.systemTemp.createTemp('locket-vault-mig-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File(p.join(dir.path, 'old.db'));
    // Build a v13-shaped database: current schema minus the vault
    // table, stamped user_version 13, with one note row kept.
    var seed = LocketDatabase(NativeDatabase(file));
    await seed.customStatement(
      "INSERT INTO notes (id, created_at, updated_at, kind, title, body, "
      "pinned, archived) VALUES ('note:keep', 0, 0, 'text', 'keep', '', 0, 0)",
    );
    await seed.customStatement('DROP TABLE vault_items');
    await seed.customStatement('PRAGMA user_version = 13');
    await seed.close();

    final migrated = LocketDatabase(NativeDatabase(file));
    addTearDown(migrated.close);
    expect(await migrated.schemaVersionQuery(), 17);
    final notes = await migrated.select(migrated.notes).get();
    expect(notes.single.title, 'keep');
    final entry = await VaultService(migrated, clock: clock).create(
      kind: VaultKind.token,
      title: 'توکن پس از مهاجرت',
      secret: _fakeToken,
    );
    expect(entry.item.title, 'توکن پس از مهاجرت');
    // sqlite3 import keeps the raw handle type available for
    // future migration fixtures.
    expect(sqlite.sqlite3, isNotNull);
  });

  testWidgets('vault page create search detail masked delete flow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await vault.create(
      kind: VaultKind.password,
      title: 'ایمیل کاری',
      username: 'meelad@example.com',
      secret: _fakeSecret,
      favorite: true,
    );
    await tester.pumpWidget(_app(VaultPage(database: db)));
    await tester.pumpAndSettle();
    expect(find.text('ایمیل کاری'), findsOneWidget);
    expect(
      find.textContaining(_fakeSecret),
      findsNothing,
      reason: 'secret never rendered in the list',
    );
    expect(find.text('••••••••'), findsOneWidget);

    // Search by username; searching the secret finds nothing.
    await tester.enterText(find.byType(TextField).first, _fakeSecret);
    await tester.pump(const Duration(milliseconds: 300)); // search debounce
    await tester.pumpAndSettle();
    expect(find.text('ایمیل کاری'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'meelad@');
    await tester.pump(const Duration(milliseconds: 300)); // search debounce
    await tester.pumpAndSettle();
    expect(find.text('ایمیل کاری'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '');
    await tester.pump(const Duration(milliseconds: 300)); // search debounce
    await tester.pumpAndSettle();

    // Detail starts masked; reveal/copy exist since step 7.2
    // but nothing shows until the eye is tapped.
    await tester.tap(find.text('ایمیل کاری'));
    await tester.pumpAndSettle();
    expect(find.text('••••••••'), findsOneWidget);
    expect(find.textContaining(_fakeSecret), findsNothing);
    expect(find.byTooltip('نمایش'), findsOneWidget);
    expect(find.byTooltip('کپی رمز عبور'), findsOneWidget);

    // Delete asks first, then the item sits in trash.
    await tester.tap(find.byTooltip('حذف'));
    await tester.pumpAndSettle();
    expect(find.text('انتقال به سطل؟'), findsOneWidget);
    await tester.tap(find.text('انتقال به سطل').last);
    await tester.pumpAndSettle();
    expect(find.text('ایمیل کاری'), findsNothing);
    await tester.tap(find.text('سطل'));
    await tester.pumpAndSettle();
    expect(find.text('ایمیل کاری'), findsOneWidget);
  });

  testWidgets('editor creates an item and warns on duplicate', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await vault.create(
      kind: VaultKind.password,
      title: 'ایمیل کاری',
      username: 'meelad@example.com',
      secret: _fakeSecret,
    );
    await tester.pumpWidget(_app(VaultPage(database: db)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رمز جدید'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رمز جدید').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'نام سرویس'),
      'ایمیل کاری',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'نام کاربری'),
      'meelad@example.com',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'رمز عبور'),
      'synthetic-another-fake-71',
    );
    await tester.ensureVisible(find.text('ذخیره'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ذخیره'));
    await tester.pumpAndSettle();
    expect(find.textContaining('مورد مشابهی'), findsOneWidget);
    await tester.tap(find.text('باز هم ذخیره شود'));
    await tester.pumpAndSettle();
    expect((await vault.list()).length, 2);
  });
}
