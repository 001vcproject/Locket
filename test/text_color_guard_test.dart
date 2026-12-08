import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/security/lock_screen.dart';
import 'package:locket/features/accounting/account_history_page.dart';
import 'package:locket/features/accounting/accounting_page.dart';
import 'package:locket/features/accounting/bank_accounts_page.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:locket/features/accounting/detected_senders_page.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:locket/features/accounting/spending_report_page.dart';
import 'package:locket/features/authenticator/authenticator_page.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:locket/features/daftarche/daftarche_page.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:locket/features/more/settings_page.dart';
import 'package:locket/features/sync/sync_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'memory_backend.dart';
import 'notebook_fakes.dart';

/// Text-colour guard (R-109).
///
/// The R-109 bug was a selected SegmentedButton label rendering
/// near-black ink on the accent fill: the theme set the label colour
/// through textStyle, but Flutter's ButtonStyleButton builds the
/// label as textStyle.copyWith(color: foregroundColor), so
/// foregroundColor wins and the theme set none. A "pure black only"
/// check would miss it — the colour was ink (0xFF191C1F), not pure
/// black — so this guard checks the real invariant instead: no text
/// with a contrast ratio below 3:1 may sit on a saturated
/// (coloured) background, in either theme and either language. The
/// R-109 label measured 2.83:1 without the fix (ink on the accent) and
/// 6.06:1 with it. The bar is deliberately not
/// the full WCAG AA 4.5:1: the design's standard pairings on pale
/// tints sit just under it (light muted text on surface-2 is 4.42:1,
/// the accent on the Highest container tone is 3.68:1) and are
/// readable, not the R-109 failure family. The theme-level test pins
/// the foregroundColor fix directly.
///
/// Disabled controls are exempt, per WCAG 1.4.3 (inactive components
/// need no contrast): the guard skips text inside a button whose
/// onPressed is null. That matters since the Ocean Blue palette
/// (D-159): the lock screen's disabled Unlock button renders its
/// label in onSurface at 38% over its fill at 12%, and both are the
/// same saturated navy, so the raw pair reads 1.00:1 — but the
/// button is disabled (it enables at 4 PIN digits) and the treatment
/// is Material's standard disabled state, identical in spirit to the
/// old palette's near-black-on-near-black ghost. It is a known
/// limitation, recorded in D-159, not a failure of the guard.

// The Color channels (r/g/b/a) are doubles in 0..1, not 0..255:
// truncating them to int collapses every colour to near-black and
// every contrast ratio to ~1.0.
double _linearChannel(double c) {
  return c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4)
      .toDouble();
}

double _relativeLuminance(Color color) {
  return 0.2126 * _linearChannel(color.r) +
      0.7152 * _linearChannel(color.g) +
      0.0722 * _linearChannel(color.b);
}

double _contrastRatio(Color a, Color b) {
  final l1 = _relativeLuminance(a);
  final l2 = _relativeLuminance(b);
  final light = math.max(l1, l2);
  final dark = math.min(l1, l2);
  return (light + 0.05) / (dark + 0.05);
}

/// A background counts as coloured when it is saturated: pale tints
/// and neutral surfaces never trigger the guard, so quiet text on a
/// page surface is untouched. Accent, teal and semantic fills are.
bool _isColoured(Color color) {
  return HSLColor.fromColor(color).saturation > 0.25;
}

/// The nearest ancestor that paints a background colour, or null
/// when the text sits on the (surface) scaffold background. A
/// gradient contributes its first colour: the design uses solid
/// fills (D-093), so a gradient's colours are the same fill.
Color? _nearestBackground(Element element) {
  Color? found;
  element.visitAncestorElements((ancestor) {
    if (found != null) {
      return false;
    }
    final widget = ancestor.widget;
    Color? color;
    if (widget is Material) {
      color = widget.color;
    } else if (widget is ColoredBox) {
      color = widget.color;
    } else if (widget is Container) {
      color = widget.color ??
          _decorationColor(widget.decoration);
    } else if (widget is DecoratedBox) {
      color = _decorationColor(widget.decoration);
    } else if (widget is Card) {
      color = widget.color;
    } else if (widget is Ink) {
      color = _decorationColor(widget.decoration);
    } else if (widget is PhysicalModel) {
      color = widget.color;
    } else if (widget is Scaffold) {
      color = widget.backgroundColor;
    }
    if (color != null && color.a > 0) {
      found = color;
      return false;
    }
    return true;
  });
  return found;
}

Color? _decorationColor(Decoration? decoration) {
  if (decoration is BoxDecoration) {
    if (decoration.color != null) {
      return decoration.color;
    }
    final gradient = decoration.gradient;
    if (gradient is LinearGradient && gradient.colors.isNotEmpty) {
      return gradient.colors.first;
    }
  }
  return null;
}

void main() {
  group('segmented button theme (R-109)', () {
    test('selected label resolves to onPrimaryContainer in both themes',
        () {
      for (final theme in [
        LocketTheme.lightTheme,
        LocketTheme.darkTheme,
      ]) {
        final foreground = theme
            .segmentedButtonTheme.style?.foregroundColor;
        expect(
          foreground?.resolve({WidgetState.selected}),
          isNotNull,
          reason: 'foregroundColor must be set, not only textStyle',
        );
      }
      // D-156: the selected segment is the accent container, so its
      // label is the on-container accent text — not onPrimary, which
      // belongs to the primary action fill.
      expect(
        LocketTheme.lightTheme.segmentedButtonTheme.style?.foregroundColor
            ?.resolve({WidgetState.selected}),
        LocketColorScheme.light.onPrimaryContainer,
      );
      expect(
        LocketTheme.darkTheme.segmentedButtonTheme.style?.foregroundColor
            ?.resolve({WidgetState.selected}),
        LocketColorScheme.dark.onPrimaryContainer,
      );
    });

    test('unselected label resolves to onSurfaceVariant in both themes',
        () {
      expect(
        LocketTheme.lightTheme.segmentedButtonTheme.style?.foregroundColor
            ?.resolve({}),
        LocketColorScheme.light.onSurfaceVariant,
      );
      expect(
        LocketTheme.darkTheme.segmentedButtonTheme.style?.foregroundColor
            ?.resolve({}),
        LocketColorScheme.dark.onSurfaceVariant,
      );
    });
  });

  group('no dark text on coloured surfaces', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'bank_accounts':
            '[{"bankName":"Mellat","cardNumber":"6037991123456789","accountNumber":"","iban":"IR120570028180101607356101","balanceToman":125000000,"id":"a1","sender":"+989912345678"},'
            '{"bankName":"Tejarat","cardNumber":"6037999999999999","accountNumber":"","iban":"","balanceToman":38500000,"id":"a2","sender":"+989351234567"}]',
        'other_assets':
            '[{"kind":"cash","name":"کیف پول","amount":35000000},{"kind":"dollar","name":"USD","amount":850},{"kind":"gold","name":"طلای ۱۸","amount":12.5},{"kind":"cryptocurrency","name":"BTC","amount":0.42}]',
        'daftarche_profiles_v2':
            '[{"id":"p1","email":"meelad@example.com","description":"Personal email with 2FA.","hasPassword":true}]',
        'daftarche_credentials_v2':
            '[{"id":"c1","profileId":"p1","title":"GitHub PAT","hasValue":true}]',
        'daftarche_model_v2': '1',
        'daftarche_presets_seeded': '1',
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (MethodCall call) async => null,
      );
    });

    Future<LedgerStore> seededLedger() async {
      final ledger = LedgerStore(backend: MemoryBackend());
      await ledger.saveDocuments([
        LedgerDocument(
          id: 't1',
          accountId: 'a1',
          kind: 'transaction',
          amountToman: -50000,
          description: 'Test',
          createdAtMillis: DateTime(2026, 10, 5, 12).millisecondsSinceEpoch,
        ),
        LedgerDocument(
          id: 't2',
          accountId: 'a1',
          kind: 'transaction',
          amountToman: 200000,
          description: 'Test',
          createdAtMillis: DateTime(2026, 10, 7, 12).millisecondsSinceEpoch,
        ),
      ]);
      return ledger;
    }

    BankAccount historyAccount() => BankAccount(
          bankName: 'Mellat',
          cardNumber: '6037991123456789',
          accountNumber: '1234567890',
          iban: 'IR120570028180101607356101',
          balanceToman: 125000000,
          id: 'a1',
          ledgerAccountId: 'acc-1',
        );

    /// Renders one page in both themes and both languages and
    /// returns every text that fails the contrast rule, with its
    /// location, so a failure names the exact text.
    Future<List<String>> guardPage(
      WidgetTester tester,
      Widget Function(String locale) build,
      String name,
    ) async {
      final failures = <String>[];
      for (final locale in ['en', 'fa']) {
        for (final brightness in [
          Brightness.light,
          Brightness.dark,
        ]) {
          final key = '${name}_${locale}_${brightness.name}';
          tester.view.physicalSize = const Size(390, 844);
          tester.view.devicePixelRatio = 1.0;
          tester.platformDispatcher.platformBrightnessTestValue =
              brightness;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          await tester.pumpWidget(
            MaterialApp(
              key: ValueKey(key),
              debugShowCheckedModeBanner: false,
              theme: LocketTheme.lightTheme,
              darkTheme: LocketTheme.darkTheme,
              themeMode: brightness == Brightness.dark
                  ? ThemeMode.dark
                  : ThemeMode.light,
              locale: Locale(locale),
              supportedLocales: const [Locale('en'), Locale('fa')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: Scaffold(body: build(locale)),
            ),
          );
          await tester.pumpAndSettle();
          // Walk the whole tree once: every Text resolves its
          // effective colour (its own style, else the inherited
          // default — the button label inherits the resolved
          // foreground colour this way) and is checked against the
          // nearest painted background.
          void visit(Element element) {
            final widget = element.widget;
            if (widget is Text) {
              // Disabled controls are exempt (WCAG 1.4.3, inactive
              // components): skip text inside a button whose
              // onPressed is null — Material's disabled treatment,
              // not an R-109 failure.
              var disabled = false;
              element.visitAncestorElements((ancestor) {
                final parent = ancestor.widget;
                if ((parent is FilledButton && parent.onPressed == null) ||
                    (parent is OutlinedButton &&
                        parent.onPressed == null) ||
                    (parent is TextButton && parent.onPressed == null) ||
                    (parent is ElevatedButton &&
                        parent.onPressed == null)) {
                  disabled = true;
                  return false;
                }
                return true;
              });
              if (!disabled) {
                final style = DefaultTextStyle.of(element).style;
                final color = widget.style?.color ?? style.color;
                if (color != null) {
                  final background = _nearestBackground(element);
                  if (background != null && _isColoured(background)) {
                    final ratio = _contrastRatio(color, background);
                    if (ratio < 3.0) {
                      failures.add(
                        '$key: "${widget.data}" in $color on $background '
                        '(contrast ${ratio.toStringAsFixed(2)})',
                      );
                    }
                  }
                }
              }
            }
            element.visitChildElements(visit);
          }

          tester.element(find.byType(MaterialApp)).visitChildElements(visit);
        }
      }
      return failures;
    }

    testWidgets('Dashboard', (tester) async {
      final failures = await guardPage(
        tester,
        (locale) => DashboardPage(
          locale: locale,
          onNavigate: (_) {},
          ratesService: offlineRatesService(),
        ),
        'dashboard',
      );
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('Accounting switcher', (tester) async {
      final failures = await guardPage(
        tester,
        (locale) => AccountingPage(locale: locale),
        'accounting',
      );
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('Bank Accounts', (tester) async {
      final failures = await guardPage(
        tester,
        (locale) => BankAccountsPage(
          locale: locale,
          cvvStore: CvvStore(vault: InMemorySecretVault()),
        ),
        'bank',
      );
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('Other Assets', (tester) async {
      final failures = await guardPage(
        tester,
        (locale) => OtherAssetsPage(locale: locale),
        'assets',
      );
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('Notebook', (tester) async {
      final failures = await guardPage(
        tester,
        (locale) => DaftarchePage(locale: locale),
        'notebook',
      );
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('Authenticator', (tester) async {
      final failures = await guardPage(
        tester,
        (locale) => AuthenticatorPage(
          locale: locale,
          store: AuthenticatorStore(
            backend: MemoryBackend(),
            vault: InMemorySecretVault(),
          ),
        ),
        'authenticator',
      );
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('Settings', (tester) async {
      final failures = await guardPage(
        tester,
        (locale) => SettingsPage(
          locale: locale,
          onLocaleChanged: (_) {},
          themeMode: ThemeMode.light,
          onThemeModeChanged: (_) {},
        ),
        'settings',
      );
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('Sync', (tester) async {
      final failures = await guardPage(
        tester,
        (locale) => SyncPage(locale: locale),
        'sync',
      );
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('History', (tester) async {
      final ledger = await seededLedger();
      final failures = await guardPage(
        tester,
        (locale) => AccountHistoryPage(
          account: historyAccount(),
          locale: locale,
          ledgerStore: ledger,
        ),
        'history',
      );
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('Monthly report', (tester) async {
      final ledger = await seededLedger();
      final failures = await guardPage(
        tester,
        (locale) => SpendingReportPage(
          locale: locale,
          ledgerStore: ledger,
          initialMonth: DateTime(2026, 10),
        ),
        'report',
      );
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('Lock screen', (tester) async {
      final failures = await guardPage(
        tester,
        (locale) => LockScreen(locale: locale, onUnlocked: () {}),
        'lock',
      );
      expect(failures, isEmpty, reason: failures.join('\n'));
    });

    testWidgets('Detected senders', (tester) async {
      final failures = await guardPage(
        tester,
        (locale) => DetectedSendersPage(locale: locale),
        'senders',
      );
      expect(failures, isEmpty, reason: failures.join('\n'));
    });
  });
}
