import 'dart:io' show Platform;

import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';
import '../l10n/app_strings.dart';
import '../utils/format.dart';
import 'biometric_service.dart';
import 'flag_secure.dart';
import 'pin_lock.dart';

/// Screen to set a new PIN or change an existing one. When a PIN already
/// exists the current PIN must be verified first.
class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({
    super.key,
    required this.locale,
    this.biometricService,
  });

  final String locale;

  /// Injectable for tests; defaults to the real Android-only service.
  final BiometricService? biometricService;

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  final TextEditingController _currentController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  final PinLock _pinLock = PinLock();
  late final BiometricService _biometric =
      widget.biometricService ?? BiometricService();
  bool _hasPin = false;
  bool _loadingHasPin = true;
  bool _loadError = false;
  bool _fingerprintCapable = false;
  bool _biometricEnabled = false;

  /// R-130: the FLAG_SECURE choice (hide from screenshots and the
  /// recents snapshot). Default OFF; the row appears on Android only,
  /// because Windows has no equivalent of the flag.
  bool _flagSecure = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    bool hasPin;
    try {
      hasPin = await _pinLock.hasPin();
    } on PinStorageException {
      // Fail closed: when storage cannot answer, the screen must not
      // pretend no PIN exists (that would let a new PIN overwrite the
      // old one without knowing it). Show the error instead.
      if (mounted) {
        setState(() {
          _loadError = true;
          _loadingHasPin = false;
        });
      }
      return;
    }
    // The fingerprint switch is offered only where the device really
    // supports it (Android with enrolled fingerprints) and only when a
    // PIN exists: fingerprint unlock is an alternative to the PIN, so
    // without a PIN there is nothing to switch on.
    final capability = await _biometric.capability();
    final biometricEnabled = await _pinLock.isBiometricEnabled();
    // R-130: the flag setting was applied at app start; the screen
    // mirrors the live value so the switch reads true right away.
    final flagSecure = FlagSecure.enabled.value;
    if (mounted) {
      setState(() {
        _hasPin = hasPin;
        _fingerprintCapable = capability == BiometricCapability.available;
        _biometricEnabled = biometricEnabled;
        _flagSecure = flagSecure;
        _loadError = false;
        _loadingHasPin = false;
      });
    }
  }

  Future<void> _toggleFlagSecure(bool value) async {
    await FlagSecure.setEnabled(value);
    if (mounted) {
      setState(() {
        _flagSecure = value;
      });
    }
  }

  Future<void> _toggleBiometric(bool value) async {
    await _pinLock.setBiometricEnabled(value);
    if (mounted) {
      setState(() {
        _biometricEnabled = value;
      });
    }
  }

  @override
  void dispose() {
    _currentController.dispose();
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final locale = widget.locale;
    final pin = toLatinDigits(_pinController.text.trim());
    final confirm = toLatinDigits(_confirmController.text.trim());
    if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
      setState(() {
        _error = AppStrings.t('pinMustBeDigits', locale);
      });
      return;
    }
    if (pin != confirm) {
      setState(() {
        _error = AppStrings.t('pinsDoNotMatch', locale);
      });
      return;
    }
    if (_hasPin) {
      final remaining = await _pinLock.lockoutRemaining();
      if (remaining > Duration.zero) {
        if (mounted) {
          setState(() {
            _error = AppStrings.t('pinLockedOut', locale).replaceFirst(
              '{seconds}',
              toLocalizedDigits('${remaining.inSeconds + 1}', locale),
            );
          });
        }
        return;
      }
      final ok = await _pinLock.verifyPin(
        toLatinDigits(_currentController.text.trim()),
      );
      if (!ok) {
        if (mounted) {
          setState(() {
            _error = AppStrings.t('wrongPin', locale);
          });
        }
        return;
      }
    }
    try {
      await _pinLock.setPin(pin);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = AppStrings.t('pinMustBeDigits', locale);
        });
      }
      return;
    }
    if (mounted) {
      // R-142: no "PIN set" snackbar — the screen closes, which is
      // the confirmation.
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    // BOLD (R-093, R-139, D-154): the same colour flood as the lock
    // screen — the full screen is the solid accent flood, with an
    // on-hero lock circle, the title and the hint in the on-hero ink.
    // The form sits on a surface panel so the fields, the error text
    // and the fingerprint switch keep their verified contrast (an
    // error in the semantic error colour would not read on the
    // flood). The 64 px circle with the 30 px password icon stays
    // centred above the hint; the AppBar is gone, so the back action
    // is the on-hero BackButton at the top of the flood.
    final white = scheme.onHero;
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          color: scheme.heroFill,
        ),
        child: SafeArea(
          // R-095: the same fill-to-bottom treatment as the lock
          // screen — the form panel stretches to the bottom of
          // the viewport instead of ending above an empty
          // flood band; tall content still scrolls.
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: Padding(
                            padding: const EdgeInsetsDirectional.only(
                              start: LocketSpacing.sm,
                            ),
                            child: BackButton(color: white),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: LocketSpacing.xxl,
                          ),
                          child: Column(
                            children: [
                              Center(
                                child: Container(
                                  width: 64,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    color: white,
                                    shape: BoxShape.circle,
                                  ),
                                  alignment: Alignment.center,
                                  child: Icon(
                                    Icons.password,
                                    size: 30,
                                    color: scheme.heroFill,
                                  ),
                                ),
                              ),
                              const SizedBox(height: LocketSpacing.lg),
                              Text(
                                AppStrings.t('setPin', locale),
                                style: LocketTypography.pageTitle.copyWith(
                                  color: white,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: LocketSpacing.sm),
                              Text(
                                AppStrings.t('pinHint', locale),
                                style: LocketTypography.bodyMedium.copyWith(
                                  color: white,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: LocketSpacing.xxxl),
                        // A Material panel, not a decorated Container: the
                        // fingerprint SwitchListTile paints its background and
                        // ink on the nearest Material ancestor, and a
                        // DecoratedBox between them hides those effects (the
                        // framework asserts on it in debug builds).
                        // Expanded (R-095): the panel stretches to the
                        // bottom of the viewport instead of ending above
                        // an empty accent band.
                        Expanded(
                          child: Material(
                            color: scheme.surface,
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.vertical(
                                top: Radius.circular(LocketRadii.extraLarge),
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                LocketSpacing.xxl,
                                LocketSpacing.lg,
                                LocketSpacing.xxl,
                                LocketSpacing.xxl,
                              ),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: LocketLayout.maxFormWidth,
                                ),
                                child: Column(
                                    // M-6 (UI/UX audit 2026-12-07, D-157):
                                    // the form starts at the TOP of the
                                    // panel, directly under the header —
                                    // the old vertical centring left a
                                    // dead zone of roughly 40% of the
                                    // screen between the header and the
                                    // first field, and the form looked
                                    // lost at the bottom of the page. The
                                    // panel still stretches to the bottom
                                    // (R-095), so the spare space reads as
                                    // intentional whitespace below Save
                                    // instead of a hole in the middle.
                                    // The form takes only the height its
                                    // content needs.
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (_error != null) ...[
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.error_outline,
                                              size: 18,
                                              color: scheme.error.color,
                                            ),
                                            const SizedBox(
                                              width: LocketSpacing.xs,
                                            ),
                                            Flexible(
                                              child: Text(
                                                _error!,
                                                style: LocketTypography
                                                    .bodyMedium
                                                    .copyWith(
                                                      color: scheme.error.color,
                                                    ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(
                                          height: LocketSpacing.xxl,
                                        ),
                                      ],
                                      if (_loadingHasPin)
                                        // U-N3: skeleton bars in place of a bare spinner.
                                        const Column(
                                          children: [
                                            LocketSkeleton(
                                              width: 200,
                                              height: 20,
                                            ),
                                            SizedBox(height: LocketSpacing.lg),
                                            LocketSkeleton(
                                              width: 280,
                                              height: 56,
                                            ),
                                            SizedBox(height: LocketSpacing.md),
                                            LocketSkeleton(
                                              width: 280,
                                              height: 56,
                                            ),
                                          ],
                                        )
                                      else if (_loadError) ...[
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Icon(
                                              Icons.error_outline,
                                              size: 18,
                                              color: scheme.error.color,
                                            ),
                                            const SizedBox(
                                              width: LocketSpacing.xs,
                                            ),
                                            Flexible(
                                              child: Text(
                                                AppStrings.t(
                                                  'pinCheckFailed',
                                                  locale,
                                                ),
                                                style: LocketTypography
                                                    .bodyMedium
                                                    .copyWith(
                                                      color: scheme.error.color,
                                                    ),
                                                textAlign: TextAlign.center,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(
                                          height: LocketSpacing.xxl,
                                        ),
                                        LocketPrimaryButton(
                                          label: AppStrings.t(
                                            'tryAgain',
                                            locale,
                                          ),
                                          rounded: true,
                                          onPressed: () {
                                            setState(() {
                                              _loadingHasPin = true;
                                              _loadError = false;
                                            });
                                            _load();
                                          },
                                        ),
                                      ] else ...[
                                        if (_hasPin) ...[
                                          LocketTextField(
                                            controller: _currentController,
                                            obscureText: true,
                                            keyboardType: TextInputType.number,
                                            textDirection: TextDirection.ltr,
                                            maxLength: 6,
                                            buildCounter: (
                                              context, {
                                              required currentLength,
                                              required isFocused,
                                              required maxLength,
                                            }) => null,
                                            label: AppStrings.t(
                                              'currentPin',
                                              locale,
                                            ),
                                            prefixIcon: const Icon(
                                              Icons.lock_outline,
                                              size: 20,
                                            ),
                                          ),
                                          const SizedBox(
                                            height: LocketSpacing.md,
                                          ),
                                        ],
                                        LocketTextField(
                                          controller: _pinController,
                                          obscureText: true,
                                          keyboardType: TextInputType.number,
                                          textDirection: TextDirection.ltr,
                                          maxLength: 6,
                                          buildCounter: (
                                            context, {
                                            required currentLength,
                                            required isFocused,
                                            required maxLength,
                                          }) => null,
                                          label: AppStrings.t(
                                            'enterPin',
                                            locale,
                                          ),
                                          prefixIcon: const Icon(
                                            Icons.password,
                                            size: 20,
                                          ),
                                        ),
                                        const SizedBox(
                                          height: LocketSpacing.md,
                                        ),
                                        LocketTextField(
                                          controller: _confirmController,
                                          obscureText: true,
                                          keyboardType: TextInputType.number,
                                          textDirection: TextDirection.ltr,
                                          maxLength: 6,
                                          buildCounter: (
                                            context, {
                                            required currentLength,
                                            required isFocused,
                                            required maxLength,
                                          }) => null,
                                          label: AppStrings.t(
                                            'confirmPin',
                                            locale,
                                          ),
                                          prefixIcon: const Icon(
                                            Icons.repeat,
                                            size: 20,
                                          ),
                                        ),
                                        // Fingerprint unlock (R-024, D-029): offered only on
                                        // Android devices with enrolled fingerprints and an
                                        // existing PIN. On Windows the switch never appears;
                                        // the lock stays PIN only there, honestly.
                                        if (_hasPin && _fingerprintCapable) ...[
                                          const SizedBox(
                                            height: LocketSpacing.lg,
                                          ),
                                          SwitchListTile(
                                            value: _biometricEnabled,
                                            onChanged: _toggleBiometric,
                                            title: Text(
                                              AppStrings.t(
                                                'fingerprintUnlockSetting',
                                                locale,
                                              ),
                                              style: LocketTypography.bodyLarge,
                                            ),
                                            secondary: const Icon(
                                              Icons.fingerprint,
                                            ),
                                          ),
                                        ],
                                        // R-130: hide from screenshots and the recents
                                        // snapshot. Android only (Windows has no equivalent); the
                                        // subtitle carries the trade-off in words — screenshots
                                        // stop working while this is on (the R-084 lesson).
                                        if (Platform.isAndroid) ...[
                                          const SizedBox(
                                            height: LocketSpacing.lg,
                                          ),
                                          SwitchListTile(
                                            value: _flagSecure,
                                            onChanged: _toggleFlagSecure,
                                            title: Text(
                                              AppStrings.t(
                                                'flagSecureSetting',
                                                locale,
                                              ),
                                              style: LocketTypography.bodyLarge,
                                            ),
                                            subtitle: Text(
                                              AppStrings.t(
                                                'flagSecureHint',
                                                locale,
                                              ),
                                              style: LocketTypography.bodySmall,
                                            ),
                                            secondary: const Icon(
                                              Icons.security_outlined,
                                            ),
                                          ),
                                        ],
                                        const SizedBox(
                                          height: LocketSpacing.xxl,
                                        ),
                                        LocketPrimaryButton(
                                          label: AppStrings.t('save', locale),
                                          expanded: true,
                                          rounded: true,
                                          onPressed: _save,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
