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

  /// True while the camera-error screen is shown (U-M01). The
  /// viewfinder frame, torch button and hint pill are siblings of
  /// the scanner in the Stack, so they would paint over the error
  /// content — the frame's bottom edge cut straight through the
  /// "Enter manually" button — unless they are hidden while the
  /// error state is up.
  bool _cameraError = false;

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
    // The camera states stay dark in both themes (Q4, R-142 R-D12):
    // every colour below is read from the resolved dark scheme, never
    // a raw LocketColors constant.
    final dark = LocketColorScheme.dark;
    // U-M01: the error screen is painted by the scanner, below the
    // viewfinder overlay in the Stack — flag the error after this
    // frame so the overlay is hidden while the error is shown.
    // (setState cannot run during build, hence the post-frame
    // callback; the guard keeps a rebuild from scheduling it again.)
    if (!_cameraError) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _cameraError = true;
          });
        }
      });
    }
    // The camera states stay dark in both themes (a camera surface),
    // but the colour is the dark scheme's surface, never pure black.
    // The text and icon use the dark onSurface (U-M1): the light-theme
    // onSurface (#191C1F) on the dark surface (#0C0C0B) was ~1.2:1 and
    // unreadable in the default theme.
    return ColoredBox(
      color: dark.surface,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(LocketSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Bold treatment (R-093 §5, §11): the camera states
              // stay dark in both themes, but the failure icon sits
              // in a vivid accent tile so the state reads at a
              // glance on the dark surface.
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: dark.primaryText,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.videocam_off_outlined,
                  size: 32,
                  color: dark.onSurface,
                ),
              ),
              const SizedBox(height: LocketSpacing.lg),
              Text(
                AppStrings.t('cameraStartFailed', widget.locale),
                style: LocketTypography.sectionTitle.copyWith(
                  color: dark.onSurface,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: LocketSpacing.xxl),
              // M-4 (D-157): the camera surface is always black in
              // both themes. The override dates from when the
              // light-theme primary was the near-black fill and
              // vanished into the camera surface; it is kept (R-D12,
              // the scanner stays dark): the dark scheme's pale-blue
              // surface text (`dark.onSurface`, `#EAF2FC`) with navy
              // text (`dark.surface`, `#0D1B2E`, 15.33:1) is the
              // primary action ON the dark camera surface;
              // "Enter manually" below stays outlined.
              LocketPrimaryButton(
                label: AppStrings.t('tryAgain', widget.locale),
                backgroundColor: dark.onSurface,
                foregroundColor: dark.surface,
                onPressed: () {
                  setState(() {
                    // U-M01: the retry starts a fresh camera, so the
                    // error flag clears with it; if the camera fails
                    // again the error builder flags it once more.
                    _cameraError = false;
                    _scannerKey++;
                  });
                },
              ),
              const SizedBox(height: LocketSpacing.md),
              LocketSecondaryButton(
                label: AppStrings.t('enterManually', widget.locale),
                foregroundColor: dark.onSurface,
                borderColor: dark.primaryText,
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
    // R-D12: the scanner is a dark camera surface in both themes
    // (Q4) — read the resolved dark scheme, never raw constants.
    final dark = LocketColorScheme.dark;
    return Scaffold(
      // The scanner is a full-screen dark camera sheet (R-093 §5):
      // the app bar stays dark in both themes so the camera surface
      // is unbroken, with white text on the dark surface.
      appBar: AppBar(
        backgroundColor: dark.surface,
        foregroundColor: dark.onSurface,
        title: Text(
          AppStrings.t('scanQrCode', widget.locale),
          style: LocketTypography.titleLarge.copyWith(
            color: dark.onSurface,
          ),
        ),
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
                      size: 48,
                      color: scheme.primaryText,
                    ),
                    const SizedBox(height: LocketSpacing.lg),
                    Text(
                      AppStrings.t('scanNotAvailable', widget.locale),
                      style: LocketTypography.sectionTitle.copyWith(
                        color: scheme.onSurface,
                      ),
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
                  color: dark.surface,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(
                          color: dark.primaryText,
                        ),
                        const SizedBox(height: LocketSpacing.lg),
                        Text(
                          AppStrings.t('scanQrHint', widget.locale),
                          style: LocketTypography.bodyMedium.copyWith(
                            color: dark.onSurface,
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
                    // buttons sit in its middle. The frame is a
                    // vivid accent ring on the dark camera surface
                    // (R-093 §5), so the scan target is unmistakable.
                    // U-M01: hidden while the camera-error screen
                    // is shown — the frame would paint over it.
                    if (!_cameraError)
                      IgnorePointer(
                      child: Center(
                        child: Container(
                          width: 240,
                          height: 240,
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: dark.primaryText,
                              width: 3,
                            ),
                            borderRadius: BorderRadius.circular(
                              LocketRadii.large,
                            ),
                          ),
                        ),
                      ),
                    ),
                    // U-M01: hidden with the frame on the error screen.
                    if (!_cameraError)
                      Positioned(
                      top: LocketSpacing.lg,
                      right: LocketSpacing.lg,
                      child: ValueListenableBuilder<MobileScannerState>(
                        valueListenable: _controller,
                        builder: (context, state, _) {
                          final on = state.torchState == TorchState.on;
                          return Material(
                            color: dark.surface.withValues(
                              alpha: 0.54,
                            ),
                            shape: const CircleBorder(),
                            child: IconButton(
                              icon: Icon(
                                on
                                    ? Icons.flashlight_on
                                    : Icons.flashlight_off,
                                // The torch state is an accent
                                // on the dark surface when it is on.
                                color: on
                                    ? dark.primaryText
                                    : dark.onSurface,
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
                    // U-M01: hidden with the frame on the error screen.
                    if (!_cameraError)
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
                            // A dark pill on the camera surface in
                            // both themes, with an accent hairline:
                            // white text on the dark surface, never the light
                            // theme surface over the camera.
                            color: dark.surface.withValues(
                              alpha: 0.82,
                            ),
                            borderRadius:
                                BorderRadius.circular(LocketRadii.large),
                            border: Border.all(
                              color: dark.primaryText.withValues(
                                alpha: 0.55,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_notice != null) ...[
                                Icon(
                                  Icons.error_outline,
                                  size: 20,
                                  color: scheme.error.color,
                                ),
                                const SizedBox(width: LocketSpacing.sm),
                              ],
                              Flexible(
                                child: Text(
                                  _notice ??
                                      AppStrings.t(
                                        'scanQrHint',
                                        widget.locale,
                                      ),
                                  style: LocketTypography.bodyMedium.copyWith(
                                    color: dark.onSurface,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }
}
