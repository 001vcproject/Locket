import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/features/notebook/notebook_page.dart';
import 'package:locket/features/notebook/notes.dart';
import 'package:locket/features/vault/vault.dart';
import 'package:locket/features/vault/vault_page.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test_support.dart';

Widget _app(Widget child) => MaterialApp(
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

void main() {
  testWidgets('R-090 attention deck + balance sparkline on Home', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(() {
      pendingSmsSenders.value = 0;
      openDiscrepancies.value = 0;
    });
    await t.pumpWidget(await testLockApp(seedAccounts: true));
    await t.pumpAndSettle();
    for (final d in ['۱', '۲', '۳', '۴']) {
      await t.tap(find.text(d));
      await t.pump();
    }
    await t.pumpAndSettle();
    pendingSmsSenders.value = 2;
    openDiscrepancies.value = 1;
    await t.pumpAndSettle();
    expect(find.textContaining('نیازمند توجه'), findsWidgets);
    expect(find.text('فرستنده پیامک جدید'), findsOneWidget);
    expect(find.text('مورد بعدی'), findsOneWidget);
    await t.tap(find.text('مورد بعدی'));
    await t.pumpAndSettle();
    expect(find.text('مغایرت موجودی'), findsOneWidget);
    expect(find.bySemanticsLabel('روند موجودی ۳۰ روز گذشته'), findsOneWidget);
  });

  testWidgets('R-090 notebook bento tiles + FAB sheet', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    final notes = NotesService(db);
    await notes.create(title: 'یادداشت یک', body: 'متن');
    await notes.create(
      kind: NoteKind.checklist,
      title: 'خرید',
      checklistItems: ['شیر'],
    );
    await t.pumpWidget(_app(NotebookPage(database: db)));
    await t.pumpAndSettle();
    expect(find.text('یادآوری‌ها'), findsOneWidget);
    expect(find.text('بدهی و چک'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    await t.tap(find.text('یادداشت جدید'));
    await t.pumpAndSettle();
    expect(find.text('چک‌لیست جدید'), findsOneWidget);
  });

  testWidgets('R-090 vault bento + TOTP spotlight + FAB', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    final vault = VaultService(db);
    await vault.create(
      kind: VaultKind.password,
      title: 'ایمیل',
      secret: 'synthetic-fake-123',
    );
    await vault.create(
      kind: VaultKind.totp,
      title: 'GitHub',
      secret: 'JBSWY3DPEHPK3PXP',
      favorite: true,
    );
    await t.pumpWidget(
      _app(VaultPage(database: db, now: () => DateTime.utc(2026, 12, 26))),
    );
    await t.pumpAndSettle();
    expect(find.text('کدهای یک‌بارمصرف'), findsOneWidget);
    expect(find.text('GitHub'), findsWidgets);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    await t.tap(find.text('رمز جدید'));
    await t.pumpAndSettle();
    expect(find.text('توکن جدید'), findsOneWidget);
    expect(find.text('کد یک‌بارمصرف جدید'), findsOneWidget);
  });
}
