import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/features/vault/password_tools.dart';
import 'package:locket/features/vault/vault.dart';
import 'package:locket/features/vault/vault_page.dart';
import 'package:material_ui/material_ui.dart';

// Synthetic fake secrets only; never real credentials.
const _fakeSecret = 'synthetic-fake-secret-72';

Widget _app(Widget child) => MaterialApp(
  theme: locketTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

void main() {
  group('password generator', () {
    test('meets chosen length and classes, one of each class', () {
      final rng = Random(72);
      for (var i = 0; i < 50; i++) {
        final pw = generatePassword(
          const PasswordGeneratorOptions(length: 20),
          random: rng,
        );
        expect(pw.length, 20);
        expect(pw, matches(RegExp(r'[a-z]')));
        expect(pw, matches(RegExp(r'[A-Z]')));
        expect(pw, matches(RegExp(r'[0-9]')));
        expect(pw, matches(RegExp(r'[^a-zA-Z0-9]')));
      }
    });

    test('digits-only and no-ambiguous options are honored', () {
      final rng = Random(7);
      final pin = generatePassword(
        const PasswordGeneratorOptions(
          length: 12,
          lowercase: false,
          uppercase: false,
          symbols: false,
        ),
        random: rng,
      );
      expect(pin, matches(RegExp(r'^[0-9]{12}$')));
      for (var i = 0; i < 50; i++) {
        final pw = generatePassword(
          const PasswordGeneratorOptions(length: 24, excludeAmbiguous: true),
          random: rng,
        );
        expect(pw, isNot(matches(RegExp(r'[O0oIl1|`]'))));
      }
    });

    test('secure default is not constant; impossible options throw', () {
      final values = {
        for (var i = 0; i < 20; i++)
          generatePassword(const PasswordGeneratorOptions(length: 16)),
      };
      expect(values.length, greaterThan(15));
      expect(
        () => generatePassword(
          const PasswordGeneratorOptions(
            lowercase: false,
            uppercase: false,
            digits: false,
            symbols: false,
          ),
        ),
        throwsArgumentError,
      );
      expect(
        () => generatePassword(const PasswordGeneratorOptions(length: 2)),
        throwsArgumentError,
      );
    });
  });

  group('strength estimate', () {
    test('weak < medium < strong, common and sequences punished', () {
      final weak = estimatePasswordStrength('password');
      final sequence = estimatePasswordStrength('abcd1234');
      final medium = estimatePasswordStrength('river42x');
      final strong = estimatePasswordStrength('Xq7!mZ2#vL9&');
      final generated = estimatePasswordStrength(
        generatePassword(const PasswordGeneratorOptions(length: 16)),
      );
      expect(weak.score, 0);
      expect(sequence.score, lessThan(medium.score));
      expect(medium.score, lessThan(strong.score));
      expect(strong.score, greaterThanOrEqualTo(3));
      expect(generated.score, 4);
      expect(weak.label, 'خیلی ضعیف');
      expect(generated.label, 'خیلی قوی');
    });

    test('repeats and digits-only stay weak', () {
      expect(estimatePasswordStrength('aaaaaaaaaaaa').score, 0);
      expect(estimatePasswordStrength('abababababab').score, lessThan(2));
      expect(estimatePasswordStrength('123456').score, 0);
      expect(estimatePasswordStrength('').score, 0);
    });
  });

  group('clipboard auto-clear', () {
    test('setting label parses to seconds with fallback', () {
      expect(clipboardClearDuration('۱۰ ثانیه'), const Duration(seconds: 10));
      expect(clipboardClearDuration('۳۰ ثانیه'), const Duration(seconds: 30));
      expect(clipboardClearDuration('۶۰ ثانیه'), const Duration(seconds: 60));
      expect(clipboardClearDuration('نامشخص'), const Duration(seconds: 30));
      clipboardClearSetting.value = '۱۰ ثانیه';
      addTearDown(() => clipboardClearSetting.value = '۳۰ ثانیه');
      expect(clipboardClearDuration(), const Duration(seconds: 10));
    });

    test('clears after timeout when clipboard unchanged', () async {
      String? stored;
      final clip = VaultClipboard(
        read: () async => stored,
        write: (v) async => stored = v,
      );
      final delay = await clip.copy(
        _fakeSecret,
        clearAfter: const Duration(milliseconds: 40),
      );
      expect(delay, const Duration(milliseconds: 40));
      expect(stored, _fakeSecret);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(stored, '', reason: 'unchanged secret must be cleared');
    });

    test('does not clear something copied afterwards', () async {
      String? stored;
      final clip = VaultClipboard(
        read: () async => stored,
        write: (v) async => stored = v,
      );
      await clip.copy(
        _fakeSecret,
        clearAfter: const Duration(milliseconds: 40),
      );
      stored = 'owner copied this later';
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(stored, 'owner copied this later');
    });

    test('a newer copy replaces the older schedule', () async {
      String? stored;
      final clip = VaultClipboard(
        read: () async => stored,
        write: (v) async => stored = v,
      );
      await clip.copy(
        'first-synthetic',
        clearAfter: const Duration(milliseconds: 40),
      );
      await clip.copy(
        'second-synthetic',
        clearAfter: const Duration(milliseconds: 200),
      );
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(stored, 'second-synthetic');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(stored, '');
    });
  });

  group('detail reveal and copy', () {
    late LocketDatabase db;
    late VaultService vault;
    late String? stored;
    late VaultClipboard clip;

    setUp(() async {
      db = LocketDatabase.memory();
      vault = VaultService(db);
      stored = null;
      clip = VaultClipboard(
        read: () async => stored,
        write: (v) async => stored = v,
      );
      await vault.create(
        kind: VaultKind.password,
        title: 'ایمیل کاری',
        username: 'meelad@example.com',
        secret: _fakeSecret,
      );
    });
    tearDown(() async {
      clip.cancelPendingClear();
      await db.close();
    });

    testWidgets('eye reveals, timer re-hides, copy clears clipboard', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      clipboardClearSetting.value = '۱۰ ثانیه';
      addTearDown(() => clipboardClearSetting.value = '۳۰ ثانیه');
      await tester.pumpWidget(_app(VaultPage(database: db, clipboard: clip)));
      await tester.pumpAndSettle();

      // Quick copy from the list; feedback never shows the secret.
      await tester.tap(find.byTooltip('کپی رمز عبور ایمیل کاری'));
      await tester.pump();
      expect(stored, _fakeSecret);
      expect(find.textContaining('کپی شد'), findsOneWidget);
      expect(find.textContaining(_fakeSecret), findsNothing);
      // Clipboard auto-clears after the setting (10s here).
      await tester.pump(const Duration(seconds: 11));
      expect(stored, '');

      await tester.tap(find.text('ایمیل کاری'));
      await tester.pumpAndSettle();
      expect(find.text('••••••••'), findsOneWidget);
      await tester.tap(find.byTooltip('نمایش'));
      await tester.pump();
      expect(find.text(_fakeSecret), findsOneWidget);
      // Auto re-hide after the reveal timeout.
      await tester.pump(vaultRevealTimeout + const Duration(seconds: 1));
      expect(find.text(_fakeSecret), findsNothing);
      expect(find.text('••••••••'), findsOneWidget);

      // Copy username from detail.
      await tester.tap(find.byTooltip('کپی نام کاربری'));
      await tester.pump();
      expect(stored, 'meelad@example.com');
      await tester.pump(const Duration(seconds: 11));
      expect(stored, '');
    });

    testWidgets('backgrounding hides a revealed secret at once', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(VaultPage(database: db, clipboard: clip)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ایمیل کاری'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('نمایش'));
      await tester.pump();
      expect(find.text(_fakeSecret), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.text(_fakeSecret), findsNothing);
      expect(find.text('••••••••'), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text(_fakeSecret), findsNothing);
    });
  });

  testWidgets('editor strength meter and generator fill the field', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await tester.pumpWidget(_app(VaultPage(database: db)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رمز جدید'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('رمز جدید').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'رمز عبور'),
      'password',
    );
    await tester.pump();
    expect(find.text('خیلی ضعیف'), findsOneWidget);

    await tester.ensureVisible(find.text('ساختن رمز قوی'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ساختن رمز قوی'));
    await tester.pumpAndSettle();
    expect(find.text('استفاده از این رمز'), findsOneWidget);
    expect(find.text('خیلی قوی'), findsOneWidget);
    await tester.tap(find.text('استفاده از این رمز'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.widgetWithText(TextField, 'رمز عبور'),
    );
    expect(field.controller!.text.length, 16);
    expect(field.controller!.text, isNot('password'));
    expect(field.obscureText, isFalse);
    expect(find.text('خیلی قوی'), findsOneWidget);
  });
}
