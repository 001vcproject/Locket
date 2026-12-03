import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';
import '../../core/utils/clipboard.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/edit_sheet.dart';
import '../../core/widgets/page_header.dart';
import 'authenticator_models.dart';
import 'authenticator_store.dart';
import 'qr_scanner_page.dart';
import 'totp.dart';

/// The result of the add/edit account sheet.
class AuthenticatorSheetResult {
  const AuthenticatorSheetResult({
    required this.issuer,
    required this.accountName,
    required this.secretText,
    required this.algorithm,
    required this.digits,
    required this.period,
  });

  final String issuer;
  final String accountName;

  /// The typed secret; empty when the user left it untouched while
  /// editing (the saved secret is kept then).
  final String secretText;
  final TotpAlgorithm algorithm;
  final int digits;
  final int period;
}

/// The Authenticator section (R-059): a list of TOTP accounts, each
/// showing its current code with a countdown ring for the seconds left
/// in the current period.
///
/// Codes are generated on this device from secrets held in the
/// secret vault (and synced through the owner's private sync, R-070);
/// the page reads each secret once on load and keeps it in memory
/// only while the page is alive. Codes are identifiers:
/// they are shown with Latin digits, laid out left-to-right, and
/// copied verbatim, in both locales (R-055). The countdown number is
/// a user-facing number and follows the locale digits.
///
/// The one-second refresh ticker runs only while [isActive] is true:
/// the shell keeps every page mounted in an IndexedStack, so a ticker
/// that ran on a hidden tab would schedule frames forever (and break
/// tests that wait for the UI to settle). The shell passes true only
/// for the selected tab.
class AuthenticatorPage extends StatefulWidget {
  const AuthenticatorPage({
    super.key,
    required this.locale,
    this.store,
    this.clock,
    this.isActive = true,
  });

  final String locale;

  /// Injectable for tests; defaults to the real store with
  /// SharedPreferences and secure storage.
  final AuthenticatorStore? store;

  /// Injectable clock for tests; defaults to [DateTime.now].
  final DateTime Function()? clock;

  /// True when this page is the selected tab. The refresh ticker
  /// runs only then.
  final bool isActive;

  @override
  State<AuthenticatorPage> createState() => _AuthenticatorPageState();
}

class _AuthenticatorPageState extends State<AuthenticatorPage> {
  late final AuthenticatorStore _store = widget.store ?? AuthenticatorStore();
  DateTime get _now => widget.clock?.call() ?? DateTime.now();

  List<AuthenticatorAccount> _accounts = [];
  final Map<String, String> _secrets = {};
  bool _loading = true;
  Timer? _ticker;
  // U-N5: search over issuer / account name.
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _updateTicker();
    _load();
  }

  @override
  void didUpdateWidget(covariant AuthenticatorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) {
      _updateTicker();
    }
  }

  /// Starts the refresh ticker when this tab is selected, stops it
  /// otherwise, so a hidden tab never schedules frames. The 200 ms
  /// tick (U-S23) makes the countdown ring sweep smoothly instead of
  /// jumping once a second; the code itself still changes only when
  /// the 30-second window rolls over. 200 ms, not 100 ms: the test
  /// harness advances fake time in 100 ms steps, so a 100 ms timer
  /// fires on every pump and pumpAndSettle never ends.
  void _updateTicker() {
    _ticker?.cancel();
    _ticker = null;
    if (widget.isActive) {
      _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (mounted) {
          setState(() {});
        }
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _searchController.dispose();
    _secrets.clear();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
    });
    try {
      final accounts = await _store.loadAccounts();
      final secrets = <String, String>{};
      for (final account in accounts) {
        final secret = await _store.readSecret(account.id);
        if (secret != null) {
          secrets[account.id] = secret;
        }
      }
      if (mounted) {
        setState(() {
          _accounts = accounts;
          _secrets
            ..clear()
            ..addAll(secrets);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  String _codeFor(AuthenticatorAccount account) {
    final secretText = _secrets[account.id];
    if (secretText == null) {
      return '';
    }
    try {
      final config = account.toConfig(decodeBase32(secretText));
      return generateTotp(config, _now);
    } on TotpException {
      return '';
    }
  }

  /// Groups a code for readability ("123 456" or "1234 5678").
  /// Digits stay Latin and the text is laid out LTR (R-055).
  static String groupCode(String code) {
    if (code.length == 8) {
      return '${code.substring(0, 4)} ${code.substring(4)}';
    }
    if (code.length == 6) {
      return '${code.substring(0, 3)} ${code.substring(3)}';
    }
    return code;
  }

  Future<void> _copyCode(AuthenticatorAccount account) async {
    final code = _codeFor(account);
    if (code.isEmpty) {
      return;
    }
    await ClipboardHelper.copyCode(code);
    if (mounted) {
      showLocketSnackBar(context, AppStrings.t('copied', widget.locale));
    }
  }

  Future<void> _openAccountSheet({AuthenticatorAccount? existing}) async {
    final result = await showAuthenticatorSheet(
      context: context,
      locale: widget.locale,
      existing: existing,
      onScan: Platform.isAndroid ? _scanQrCode : null,
    );
    if (result == null) {
      return;
    }
    try {
      if (existing == null) {
        await _store.addAccount(
          issuer: result.issuer,
          accountName: result.accountName,
          secretText: result.secretText,
          algorithm: result.algorithm,
          digits: result.digits,
          period: result.period,
        );
      } else {
        await _store.updateAccount(
          id: existing.id,
          issuer: result.issuer,
          accountName: result.accountName,
          algorithm: result.algorithm,
          digits: result.digits,
          period: result.period,
          secretText: result.secretText.isEmpty ? null : result.secretText,
        );
      }
      _load();
    } on TotpException {
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('invalidSecret', widget.locale),
        );
      }
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('secretSaveFailed', widget.locale),
        );
      }
    }
  }

  /// Asks for the camera permission and opens the QR scanner. Returns
  /// the parsed otpauth:// account, or null when scanning did not
  /// produce one.
  Future<OtpauthAccount?> _scanQrCode() async {
    final status = await Permission.camera.request();
    if (!status.isGranted) {
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('cameraPermissionDenied', widget.locale),
        );
      }
      return null;
    }
    if (!mounted) {
      return null;
    }
    return Navigator.of(context).push<OtpauthAccount>(
      MaterialPageRoute<OtpauthAccount>(
        builder: (_) => QrScannerPage(locale: widget.locale),
      ),
    );
  }

  Future<void> _deleteAccount(AuthenticatorAccount account) async {
    final confirmed = await showLocketDeleteConfirm(
      context: context,
      title: AppStrings.t('deleteAccount', widget.locale),
      body: AppStrings.t('deleteAccountBody', widget.locale),
      itemName: account.accountName,
      deleteLabel: AppStrings.t('delete', widget.locale),
      cancelLabel: AppStrings.t('cancel', widget.locale),
    );
    if (confirmed != true) {
      return;
    }
    // U-N1: read the secret first so the delete can be undone; the
    // value is held in memory only and never reaches the screen.
    final secret = await _store.readSecret(account.id);
    try {
      await _store.deleteAccount(account.id);
      _load();
    } catch (_) {
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('secretSaveFailed', widget.locale),
        );
      }
      return;
    }
    if (!mounted || secret == null) {
      return;
    }
    showLocketSnackBar(
      context,
      AppStrings.t('accountDeleted', widget.locale),
      duration: const Duration(seconds: 5),
      actionLabel: AppStrings.t('undo', widget.locale),
      onAction: () async {
        try {
          await _store.addAccount(
            issuer: account.issuer,
            accountName: account.accountName,
            secretText: secret,
            algorithm: account.algorithm,
            digits: account.digits,
            period: account.period,
          );
          _load();
        } catch (_) {
          if (mounted) {
            showLocketSnackBar(
              context,
              AppStrings.t('secretSaveFailed', widget.locale),
            );
          }
        }
      },
    );
  }

  Widget _countdownRing(AuthenticatorAccount account) {
    // U-S23: fractional remaining time from the clock's milliseconds,
    // so the ring sweeps continuously; the label is the ceiling of
    // the remaining seconds.
    final periodMs = account.period * 1000;
    final nowMs = _now.millisecondsSinceEpoch;
    final remainingMs = periodMs - (nowMs % periodMs);
    final fraction = remainingMs / periodMs;
    final label = (remainingMs / 1000).ceil();
    return LocketCountdownRing(
      progress: fraction,
      label: toLocalizedDigits(label.toString(), widget.locale),
    );
  }

  /// Accounts matching the search query (issuer or account name),
  /// or all of them when the query is empty (U-N5).
  List<AuthenticatorAccount> _visibleAccounts() {
    if (_query.trim().isEmpty) {
      return _accounts;
    }
    final query = _query.trim().toLowerCase();
    return _accounts
        .where(
          (a) =>
              a.issuer.toLowerCase().contains(query) ||
              a.accountName.toLowerCase().contains(query),
        )
        .toList();
  }

  Widget _accountCard(AuthenticatorAccount account) {
    final scheme = LocketTheme.colorsOf(context);
    final code = _codeFor(account);
    final title = account.issuer.isEmpty ? account.accountName : account.issuer;
    final subtitle = account.issuer.isEmpty ? null : account.accountName;
    return LocketCard(
      padding: const EdgeInsets.all(LocketSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: LocketTypography.cardTitle.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: LocketSpacing.xs),
                      Text(
                        subtitle,
                        style: LocketTypography.bodyMedium.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              _countdownRing(account),
            ],
          ),
          const SizedBox(height: LocketSpacing.md),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: () => _copyCode(account),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      code.isEmpty ? '••••••' : groupCode(code),
                      style: LocketTypography.numberText.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
              IconButton(
                // U-M2: 40 px compact buttons fit the 320 px card
                // (the default 48 px trio overflowed it).
                style: IconButton.styleFrom(
                  minimumSize: const Size(40, 40),
                  padding: const EdgeInsets.all(4),
                  iconSize: 20,
                ),
                icon: const Icon(Icons.copy),
                tooltip: AppStrings.t('copyCode', widget.locale),
                onPressed: () => _copyCode(account),
              ),
              IconButton(
                style: IconButton.styleFrom(
                  minimumSize: const Size(40, 40),
                  padding: const EdgeInsets.all(4),
                  iconSize: 20,
                ),
                icon: const Icon(Icons.edit_outlined),
                tooltip: AppStrings.t('edit', widget.locale),
                onPressed: () => _openAccountSheet(existing: account),
              ),
              IconButton(
                style: IconButton.styleFrom(
                  minimumSize: const Size(40, 40),
                  padding: const EdgeInsets.all(4),
                  iconSize: 20,
                ),
                icon: Icon(
                  Icons.delete_outline,
                  color: scheme.error.color,
                ),
                tooltip: AppStrings.t('delete', widget.locale),
                onPressed: () => _deleteAccount(account),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = LocketTheme.colorsOf(context);
    return Scaffold(
      floatingActionButton: FloatingActionButton(
        heroTag: 'authenticatorAdd',
        onPressed: () => _openAccountSheet(),
        tooltip: AppStrings.t('addAccount', widget.locale),
        child: const Icon(Icons.add),
      ),
      body: SingleChildScrollView(
        // U-S18: the body gutter is the 16 px page padding every
        // other page uses, not xxl (24 px).
        padding: const EdgeInsets.fromLTRB(
          LocketSpacing.pagePadding,
          LocketSpacing.pagePadding,
          LocketSpacing.pagePadding,
          LocketSpacing.fabClearance,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LocketLayout.maxContentWidth,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageHeader(
                  title: AppStrings.t('authenticator', widget.locale),
                  subtitle: AppStrings.t(
                    'authenticatorSubtitle',
                    widget.locale,
                  ),
                ),
                const SizedBox(height: LocketSpacing.xl),
                if (_loading)
                  // U-N3: skeleton rows in place of a bare spinner.
                  const LocketSkeletonList()
                else if (_accounts.isEmpty)
                  LocketEmptyState(
                    icon: Icons.verified_user_outlined,
                    title: AppStrings.t('noAccounts', widget.locale),
                    message: AppStrings.t(
                      'authenticatorEmptyHint',
                      widget.locale,
                    ),
                    actionLabel: AppStrings.t('addAccount', widget.locale),
                    onAction: () => _openAccountSheet(),
                    secondaryActionLabel: Platform.isAndroid
                        ? AppStrings.t('scanQrCode', widget.locale)
                        : null,
                    onSecondaryAction: Platform.isAndroid
                        ? () async {
                            final scanned = await _scanQrCode();
                            if (scanned == null) {
                              return;
                            }
                            try {
                              await _store.addFromOtpauth(scanned);
                              _load();
                            } catch (_) {
                              if (context.mounted) {
                                showLocketSnackBar(
                                  context,
                                  AppStrings.t(
                                    'secretSaveFailed',
                                    widget.locale,
                                  ),
                                );
                              }
                            }
                          }
                        : null,
                  )
                else ...[
                  LocketSearchField(
                    controller: _searchController,
                    hint: AppStrings.t('search', widget.locale),
                    locale: widget.locale,
                    onChanged: (value) {
                      setState(() {
                        _query = value;
                      });
                    },
                    onClear: () {
                      setState(() {
                        _query = '';
                      });
                    },
                  ),
                  const SizedBox(height: LocketSpacing.md),
                  ..._visibleAccounts().indexed.map((entry) {
                    final (i, account) = entry;
                    return Padding(
                      padding: EdgeInsets.only(
                        bottom: i < _visibleAccounts().length - 1
                            ? LocketSpacing.md
                            : 0,
                      ),
                      // Round 3 (D-073): accounts settle in with a
                      // short stagger instead of appearing all at
                      // once; the delay is capped so a long list
                      // never takes seconds to settle.
                      child: LocketEntrance(
                        delay: locketStaggerDelay(i),
                        child: _accountCard(account),
                      ),
                    );
                  }),
                  if (_visibleAccounts().isEmpty)
                    LocketEmptyState(
                      icon: Icons.search_off_outlined,
                      title: AppStrings.t('noResults', widget.locale),
                    ),
                ],
                const SizedBox(height: LocketSpacing.xxl),
                Text(
                  AppStrings.t('authenticatorPrivacyNote', widget.locale),
                  style: LocketTypography.bodySmall.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The add/edit account sheet: issuer, account name, secret,
/// algorithm, digits and period. On Android it also offers the QR
/// scanner, which fills the fields from the scanned otpauth:// URI.
/// Returns the entered values, or null when the sheet was dismissed.
Future<AuthenticatorSheetResult?> showAuthenticatorSheet({
  required BuildContext context,
  required String locale,
  AuthenticatorAccount? existing,
  Future<OtpauthAccount?> Function()? onScan,
}) {
  final issuerController = TextEditingController(text: existing?.issuer ?? '');
  final accountController = TextEditingController(
    text: existing?.accountName ?? '',
  );
  final secretController = TextEditingController();
  final periodController = TextEditingController(
    text: (existing?.period ?? 30).toString(),
  );
  final formKey = GlobalKey<FormState>();
  var algorithm = existing?.algorithm ?? TotpAlgorithm.sha1;
  var digits = existing?.digits ?? 6;
  var scannedNotice = false;

  return showEditSheet<AuthenticatorSheetResult>(
    context: context,
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          Future<void> scan() async {
            final scanFn = onScan;
            if (scanFn == null) {
              return;
            }
            final scanned = await scanFn();
            if (scanned == null) {
              return;
            }
            setSheetState(() {
              issuerController.text = scanned.issuer;
              accountController.text = scanned.accountName;
              secretController.text = scanned.secretText;
              algorithm = scanned.config.algorithm;
              digits = scanned.config.digits;
              periodController.text = scanned.config.period.toString();
              scannedNotice = true;
            });
          }

          return EditBottomSheet(
            title: AppStrings.t(
              existing == null ? 'addAccount' : 'editAccount',
              locale,
            ),
            formKey: formKey,
            locale: locale,
            onSave: () {
              Navigator.of(sheetContext).pop(
                AuthenticatorSheetResult(
                  issuer: issuerController.text,
                  accountName: accountController.text,
                  secretText: secretController.text,
                  algorithm: algorithm,
                  digits: digits,
                  period: parseLocalizedInt(periodController.text) ?? 30,
                ),
              );
            },
            fields: [
              if (onScan != null)
                LocketSecondaryButton(
                  label: AppStrings.t('scanQrCode', locale),
                  icon: Icons.qr_code_scanner,
                  expanded: true,
                  onPressed: scan,
                ),
              if (scannedNotice)
                Text(
                  AppStrings.t('scannedQrFilled', locale),
                  style: LocketTypography.bodySmall.copyWith(
                    color: LocketTheme.colorsOf(context).success.color,
                  ),
                ),
              LocketTextField(
                controller: issuerController,
                label: AppStrings.t('issuer', locale),
                textInputAction: TextInputAction.next,
              ),
              LocketTextField(
                controller: accountController,
                label: AppStrings.t('account', locale),
                textInputAction: TextInputAction.next,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return AppStrings.t('requiredField', locale);
                  }
                  return null;
                },
              ),
              LocketTextField(
                controller: secretController,
                label: AppStrings.t('secret', locale),
                hint: existing == null
                    ? null
                    : AppStrings.t('keepSecretHint', locale),
                textInputAction: TextInputAction.next,
                validator: (value) {
                  final text = value ?? '';
                  if (existing == null && text.trim().isEmpty) {
                    return AppStrings.t('requiredField', locale);
                  }
                  if (text.trim().isNotEmpty) {
                    try {
                      decodeBase32(text);
                    } on TotpException {
                      return AppStrings.t('invalidSecret', locale);
                    }
                  }
                  return null;
                },
              ),
              DropdownButtonFormField<TotpAlgorithm>(
                initialValue: algorithm,
                decoration: InputDecoration(
                  labelText: AppStrings.t('algorithm', locale),
                ),
                items: TotpAlgorithm.values
                    .map(
                      (a) => DropdownMenuItem<TotpAlgorithm>(
                        value: a,
                        child: Text(a.displayName),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setSheetState(() {
                      algorithm = value;
                    });
                  }
                },
              ),
              DropdownButtonFormField<int>(
                initialValue: digits,
                decoration: InputDecoration(
                  labelText: AppStrings.t('digits', locale),
                ),
                // The digit counts are numbers, so they follow the
                // locale digits (R-064); the stored value stays the
                // Latin int 6 or 8.
                items: [6, 8]
                    .map(
                      (d) => DropdownMenuItem<int>(
                        value: d,
                        child: Text(toLocalizedDigits(d.toString(), locale)),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setSheetState(() {
                      digits = value;
                    });
                  }
                },
              ),
              LocketTextField(
                controller: periodController,
                label: AppStrings.t('period', locale),
                keyboardType: TextInputType.number,
                validator: (value) {
                  final parsed = parseLocalizedInt(value ?? '');
                  if (parsed == null || parsed <= 0) {
                    return AppStrings.t('invalidPeriod', locale);
                  }
                  return null;
                },
              ),
            ],
          );
        },
      );
    },
  );
}
