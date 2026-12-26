// Phase-7 audit regression tests (R-069). Synthetic secrets only.
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/secure_window.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/lock.dart';
import 'package:locket/features/shell.dart';
import 'package:locket/features/vault/password_tools.dart';
import 'package:locket/features/vault/totp.dart';
import 'package:locket/features/vault/vault.dart';
import 'package:locket/features/vault/vault_page.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test_support.dart';

const _fakeSecret = 'synthetic-audit-secret-7';
const _fakeSeed = 'JBSWY3DPEHPK3PXPEHPK3PXP';

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('fa', 'IR'),
  theme: locketTheme(),
  home: Directionality(textDirection: TextDirection.rtl, child: child),
);

void main() {
  late LocketDatabase db;
  late VaultService vault;
  var tick = 0;

  setUp(() {
    db = LocketDatabase.memory();
    tick = 0;
    vault = VaultService(
      db,
      clock: () => DateTime.utc(2026, 12, 25, 9).add(Duration(minutes: tick++)),
    );
  });
  tearDown(() async {
    try {
      await db.close();
    } catch (_) {
      // The auto-lock test closes it through the lock path.
    }
  });

  testWidgets(
    'auto-lock with a pushed vault detail cannot be bypassed by back',
    (tester) async {
      final service = testLockService(MemorySecureStore());
      await service.setupPin('1234');
      await service.setAutoLockOption(AutoLockOption.immediate);
      await vault.create(
        kind: VaultKind.password,
        title: 'ایمیل کاری',
        username: 'owner@example.com',
        secret: _fakeSecret,
      );
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fa', 'IR'),
          theme: locketTheme(),
          home: LocketShell(database: db, lockService: service),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.lock_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ایمیل کاری'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('نمایش'));
      await tester.pumpAndSettle();
      expect(find.text(_fakeSecret), findsOneWidget);

      // Background the app: immediate auto-lock fires with the
      // revealed detail pushed above the shell.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(PinLockPage), findsOneWidget);
      expect(find.text(_fakeSecret), findsNothing);

      // System back must not return to the shell under the PIN.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(PinLockPage), findsOneWidget);
      expect(find.text('ایمیل کاری'), findsNothing);
      expect(find.text(_fakeSecret), findsNothing);
    },
  );

  testWidgets('vault detail and editor hold the secure window', (tester) async {
    final entry = await vault.create(
      kind: VaultKind.password,
      title: 'ایمیل کاری',
      secret: _fakeSecret,
    );
    final baseline = SecureWindow.holders;
    await tester.pumpWidget(
      _app(VaultDetailPage(service: vault, itemId: entry.item.id)),
    );
    await tester.pumpAndSettle();
    expect(SecureWindow.holders, baseline + 1);
    await tester.pumpWidget(_app(const SizedBox()));
    await tester.pumpAndSettle();
    expect(SecureWindow.holders, baseline);

    await tester.pumpWidget(_app(VaultEditorPage(service: vault)));
    await tester.pumpAndSettle();
    expect(SecureWindow.holders, baseline + 1);
    await tester.pumpWidget(_app(const SizedBox()));
    await tester.pumpAndSettle();
    expect(SecureWindow.holders, baseline);
  });

  testWidgets('revealed secret and generator candidate are not selectable', (
    tester,
  ) async {
    final entry = await vault.create(
      kind: VaultKind.password,
      title: 'ایمیل کاری',
      secret: _fakeSecret,
    );
    await tester.pumpWidget(
      _app(VaultDetailPage(service: vault, itemId: entry.item.id)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('نمایش'));
    await tester.pumpAndSettle();
    expect(find.text(_fakeSecret), findsOneWidget);
    // Selection copy would bypass clipboard auto-clear.
    expect(find.byType(SelectableText), findsNothing);

    await tester.pumpWidget(
      _app(const Scaffold(body: PasswordGeneratorSheet())),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SelectableText), findsNothing);
  });

  testWidgets('editor secret hides and generator candidate rotates '
      'on background', (tester) async {
    final entry = await vault.create(
      kind: VaultKind.password,
      title: 'ایمیل کاری',
      secret: _fakeSecret,
    );
    await tester.pumpWidget(
      _app(VaultEditorPage(service: vault, item: entry.item)),
    );
    await tester.pumpAndSettle();
    bool secretObscured() => tester
        .widgetList<EditableText>(find.byType(EditableText))
        .firstWhere((e) => e.controller.text == _fakeSecret)
        .obscureText;
    await tester.tap(find.byTooltip('نمایش'));
    await tester.pumpAndSettle();
    expect(secretObscured(), isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(secretObscured(), isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      _app(const Scaffold(body: PasswordGeneratorSheet())),
    );
    await tester.pumpAndSettle();
    String candidate() => tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .firstWhere((d) => d.length == 16 && !d.contains(' '));
    final before = candidate();
    // Phase-9 audit: Alt-Tab (inactive) keeps the candidate;
    // a real backgrounding (paused) rotates it.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(candidate(), before);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(candidate(), isNot(before));
    await tester.pumpAndSettle();
  });

  testWidgets('invalid TOTP row warns instead of crashing', (tester) async {
    final now = DateTime.utc(2026, 12, 25, 9);
    await db
        .into(db.vaultItems)
        .insert(
          VaultItemsCompanion.insert(
            id: 'vault:crafted',
            createdAt: now,
            updatedAt: now,
            kind: const Value('totp'),
            title: 'کد خراب',
            secret: 'not!base32',
            totpPeriod: const Value(0),
          ),
        );
    final entry = (await vault.list()).single;
    expect(entry.totpValid, isFalse);
    expect(entry.totpConfig!.periodSeconds, 30);

    await tester.pumpWidget(
      _app(
        Scaffold(
          body: VaultPage(database: db, now: () => now),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('کلید یک‌بارمصرف معتبر نیست'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final copy = tester.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip('کپی کد یک‌بارمصرف کد خراب'),
        matching: find.byType(IconButton),
      ),
    );
    expect(copy.onPressed, isNull);

    await tester.pumpWidget(
      _app(VaultDetailPage(service: vault, itemId: entry.item.id)),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('کلید یک‌بارمصرف معتبر نیست؛ مورد را ویرایش کن.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  test('totpAt survives zero period and pre-epoch clock', () {
    const zeroPeriod = TotpConfig(secretBase32: _fakeSeed, periodSeconds: 0);
    final atEpoch = totpAt(zeroPeriod, DateTime.utc(1970));
    expect(atEpoch.code.length, 6);
    expect(atEpoch.secondsRemaining, 30);
    final beforeEpoch = totpAt(
      const TotpConfig(secretBase32: _fakeSeed),
      DateTime.utc(1960),
    );
    expect(beforeEpoch.code.length, 6);
    expect(beforeEpoch.counter, 0);
    // Digits other than 6/8 fall back to 6, padding included.
    expect(hotp(decodeBase32(_fakeSeed), 1, digits: 7).length, 6);
  });

  test('otpauth label is decoded once and empty issuer falls back', () {
    final config = parseOtpAuthUri(
      'otpauth://totp/Example:acc%2520name?secret=$_fakeSeed&issuer=',
    );
    expect(config.account, 'acc%20name');
    expect(config.issuer, 'Example');
  });

  test('decorated common passwords stay weak', () {
    expect(estimatePasswordStrength('Password1!').score, lessThanOrEqualTo(1));
    expect(
      estimatePasswordStrength('Sunshine2024!').score,
      lessThanOrEqualTo(1),
    );
    expect(estimatePasswordStrength(r'P@ssw0rd!').score, lessThanOrEqualTo(1));
    expect(
      estimatePasswordStrength('correct-horse-battery-staple-9').score,
      greaterThanOrEqualTo(3),
    );
  });

  test(
    'vault search matches issuer and kind label, never the secret',
    () async {
      await vault.create(
        kind: VaultKind.totp,
        title: 'حساب من',
        secret: _fakeSeed,
        totpIssuer: 'GitHubExample',
      );
      await vault.create(
        kind: VaultKind.token,
        title: 'کلید سرویس',
        secret: 'synthetic-audit-token-7',
      );
      expect((await vault.list(query: 'githubexample')).length, 1);
      expect((await vault.list(query: 'توکن')).length, 1);
      expect((await vault.list(query: 'synthetic-audit')).length, 0);
    },
  );

  testWidgets('TOTP editor preview ticks with the clock', (tester) async {
    final entry = await vault.create(
      kind: VaultKind.totp,
      title: 'حساب آزمایشی',
      secret: _fakeSeed,
    );
    var current = DateTime.utc(2026, 12, 25, 10, 0, 10);
    await tester.pumpWidget(
      _app(
        VaultEditorPage(service: vault, item: entry.item, now: () => current),
      ),
    );
    await tester.pumpAndSettle();
    final first = totpAt(entry.totpConfig!, current).grouped;
    expect(find.text(first), findsWidgets);
    current = current.add(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 1));
    final next = totpAt(entry.totpConfig!, current).grouped;
    expect(next, isNot(first));
    expect(find.text(next), findsWidgets);
  });

  testWidgets('list copy uses the fresh clock, not the last tick', (
    tester,
  ) async {
    final entry = await vault.create(
      kind: VaultKind.totp,
      title: 'حساب آزمایشی',
      secret: _fakeSeed,
    );
    var current = DateTime.utc(2026, 12, 25, 10, 0, 10);
    var copied = '';
    final clipboard = VaultClipboard(
      read: () async => copied,
      write: (v) async => copied = v,
    );
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: VaultPage(
            database: db,
            clipboard: clipboard,
            now: () => current,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Time rolls into the next period without a rebuild.
    current = current.add(const Duration(seconds: 30));
    await tester.ensureVisible(find.byTooltip('کپی کد یک‌بارمصرف حساب آزمایشی'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('کپی کد یک‌بارمصرف حساب آزمایشی'));
    await tester.pumpAndSettle();
    expect(copied, totpAt(entry.totpConfig!, current).code);
    clipboard.cancelPendingClear();
  });

  testWidgets('failed save and failed copy say so in Persian', (tester) async {
    final entry = await vault.create(
      kind: VaultKind.password,
      title: 'ایمیل کاری',
      secret: _fakeSecret,
    );
    final brokenClipboard = VaultClipboard(
      read: () async => null,
      write: (_) async => throw StateError('no clipboard'),
    );
    await tester.pumpWidget(
      _app(
        VaultDetailPage(
          service: vault,
          itemId: entry.item.id,
          clipboard: brokenClipboard,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('کپی رمز عبور'));
    await tester.pumpAndSettle();
    expect(find.text('کپی انجام نشد'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(_app(VaultEditorPage(service: vault)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'سرویس تازه');
    await tester.enterText(find.byType(TextField).at(2), _fakeSecret);
    await db.close();
    await tester.ensureVisible(find.text('ذخیره'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ذخیره'));
    await tester.pumpAndSettle();
    expect(find.text('ذخیره نشد؛ دوباره تلاش کن'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
