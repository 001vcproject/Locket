import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';import 'totp.dart';

/// Full-screen QR code scanner for the Authenticator add flow
/// (R-059, R-069).
///
/// Android only: the caller shows the Scan button only on Android,
/// because mobile_scanner ships no Windows implementation — on
/// Windows the plugin is absent and only manual entry is offered.
/// This page is therefore never pushed on Windows; if it ever is, the
/// scanner simply reports that scanning is unavailable instead of
/// crashing.
///
/// The camera permission is requested by the caller (permission_handler)
/// before this page opens. When a code is detected its text is parsed
/// as an otpauth:// URI; a valid URI pops the page with the parsed
/// account, anything else shows a short message and keeps scanning.
///
/// First-scan crash (R-069): on the owner's phone the first scan
/// crashed the app while the second one worked. The camera used to
/// start the moment this page was built — while the route transition
/// was still running and right after the permission dialog had been
/// dismissed — and on some phones that first start crashes. The
/// scanner is therefore only created once the page is fully shown
/// (after [startDelay] past the first frame), and a camera that
/// fails to start shows a retry screen instead of crashing the app.
class QrScannerPage extends StatefulWidget {
  const QrScannerPage({
    super.key,
    required this.locale,
    this.startDelay = const Duration(milliseconds: 350),
  });

  final String locale;

  /// Delay after the first frame before the camera is started, so
  /// the route transition has settled. Tests pass Duration.zero.
  final Duration startDelay;

  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  bool _handled = false;
  bool _notSupported = false;

  /// True once the page is fully shown and the scanner may start.
  bool _ready = false;

  /// Bumped to rebuild the scanner and retry a failed camera start.
  int _scannerKey = 0;

  String? _notice;

  /// Own controller so the torch can be toggled (U-S22). The
  /// scanner widget creates one internally when none is passed.
  final MobileScannerController _controller = MobileScannerController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _armScanner();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _armScanner() async {
    await Future<void>.delayed(widget.startDelay);
    if (!mounted) {
      return;
    }
    setState(() {
      _ready = true;
    });
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled) {
      return;
    }
    final raw = capture.barcodes.firstOrNull?.rawValue;
    if (raw == null || raw.trim().isEmpty) {
      return;
    }
    OtpauthAccount parsed;
    try {
      parsed = parseOtpauthUri(raw);
    } on TotpException {
      // Not a TOTP QR code: tell the owner once and keep scanning.
      if (mounted) {
        setState(() {
          _notice = AppStrings.t('invalidQrCode', widget.locale);
        });
      }
      return;
    }
    _handled = true;
    if (mounted) {
      Navigator.of(context).pop<OtpauthAccount>(parsed);
    }
  }

  void _onDetectError(Object error, StackTrace stackTrace) {
    // MissingPluginException on a platform without a scanner
    // implementation lands here: report it instead of crashing.
    if (mounted) {
      setState(() {
        _notSupported = true;
      });
    }
  }

  /// A camera that fails to start shows a retry screen instead of
  /// crashing the app. Retry rebuilds the scanner with a fresh
  /// controller, which starts the camera again now that the page is
  /// fully shown; "Enter manually" goes back to the add form.
  Widget _onCameraError(BuildContext context, MobileScannerException error) {
    // The camera states stay dark in both themes (a camera surface),
    // but the colour is the Design System dark paper, never pure black.
    // The text and icon use the dark-theme ink (U-M1): the light-theme
    // onSurface (#1E2A32) on dark paper (#12191D) was 1.21:1 and
    // unreadable in the default theme.
    return ColoredBox(
      color: LocketColors.darkPaper,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(LocketSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.videocam_off_outlined,
                size: 40,
                color: LocketColors.darkInk,
              ),
              const SizedBox(height: LocketSpacing.lg),
              Text(
                AppStrings.t('cameraStartFailed', widget.locale),
                style: LocketTypography.bodyLarge.copyWith(
                  color: LocketColors.darkInk,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: LocketSpacing.xxl),
              LocketPrimaryButton(
                label: AppStrings.t('tryAgain', widget.locale),
                onPressed: () {
                  setState(() {
                    _scannerKey++;
                  });
                },
              ),
              const SizedBox(height: LocketSpacing.md),
              LocketSecondaryButton(
                label: AppStrings.t('enterManually', widget.locale),
                foregroundColor: LocketColors.darkInk,
                borderColor: LocketColors.darkInk.withValues(alpha: 0.5),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = LocketTheme.colorsOf(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('scanQrCode', widget.locale)),
      ),
      body: _notSupported
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(LocketSpacing.xxl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.qr_code_scanner,
                      size: 40,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: LocketSpacing.lg),
                    Text(
                      AppStrings.t('scanNotAvailable', widget.locale),
                      style: LocketTypography.bodyLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: LocketSpacing.xxl),
                    LocketPrimaryButton(
                      label: AppStrings.t('enterManually', widget.locale),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
            )
          : !_ready
              // The camera has not started yet: show a loading
              // placeholder while the route transition settles (R-069).
              ? ColoredBox(
                  color: LocketColors.darkPaper,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(
                          color: LocketColors.darkInk,
                        ),
                        const SizedBox(height: LocketSpacing.lg),
                        Text(
                          AppStrings.t('scanQrHint', widget.locale),
                          style: LocketTypography.bodyMedium.copyWith(
                            color: LocketColors.darkInk,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    MobileScanner(
                      key: ValueKey<int>(_scannerKey),
                      controller: _controller,
                      onDetect: _onDetect,
                      onDetectError: _onDetectError,
                      errorBuilder: _onCameraError,
                    ),
                    // U-S22: a viewfinder frame shows where the code
                    // belongs, and the torch button helps in the dark.
                    // The frame is pointer-transparent: a decorated
                    // box swallows taps, and the error screen's
                    // buttons sit in its middle.
                    IgnorePointer(
                      child: Center(
                        child: Container(
                          width: 240,
                          height: 240,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: LocketColors.darkInk,
                              width: 2,
                            ),
                            borderRadius: BorderRadius.circular(
                              LocketRadii.large,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      top: LocketSpacing.lg,
                      right: LocketSpacing.lg,
                      child: ValueListenableBuilder<MobileScannerState>(
                        valueListenable: _controller,
                        builder: (context, state, _) {
                          final on = state.torchState == TorchState.on;
                          return Material(
                            color: LocketColors.darkPaper.withValues(
                              alpha: 0.54,
                            ),
                            shape: const CircleBorder(),
                            child: IconButton(
                              icon: Icon(
                                on
                                    ? Icons.flashlight_on
                                    : Icons.flashlight_off,
                                color: LocketColors.darkInk,
                              ),
                              tooltip: AppStrings.t(
                                on ? 'torchOff' : 'torchOn',
                                widget.locale,
                              ),
                              onPressed: () {
                                _controller.toggleTorch();
                              },
                            ),
                          );
                        },
                      ),
                    ),
                    Align(
                      alignment: Alignment.bottomCenter,
                      child: Padding(
                        padding: const EdgeInsets.all(LocketSpacing.xxl),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: LocketSpacing.lg,
                            vertical: LocketSpacing.md,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest.withValues(
                              alpha: 0.92,
                            ),
                            borderRadius:
                                BorderRadius.circular(LocketRadii.large),
                          ),
                          child: Text(
                            _notice ??
                                AppStrings.t('scanQrHint', widget.locale),
                            style: LocketTypography.bodyMedium.copyWith(
                              color: _notice != null
                                  ? scheme.error.color
                                  : scheme.onSurface,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}
