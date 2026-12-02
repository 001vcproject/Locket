import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import 'totp.dart';

/// Full-screen QR code scanner for the Authenticator add flow
/// (R-059).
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
class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key, required this.locale});

  final String locale;

  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  bool _handled = false;
  bool _notSupported = false;
  String? _notice;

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

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('scanQrCode', widget.locale)),
      ),
      body: _notSupported
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xxl),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.qr_code_scanner,
                      size: 40,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      AppStrings.t('scanNotAvailable', widget.locale),
                      style: AppTypography.bodyLarge,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppSpacing.xxl),
                    FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        AppStrings.t('enterManually', widget.locale),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  onDetect: _onDetect,
                  onDetectError: _onDetectError,
                ),
                Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.xxl),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg,
                        vertical: AppSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest.withValues(
                          alpha: 0.92,
                        ),
                        borderRadius: BorderRadius.circular(AppRadii.large),
                      ),
                      child: Text(
                        _notice ??
                            AppStrings.t('scanQrHint', widget.locale),
                        style: AppTypography.bodyMedium.copyWith(
                          color: scheme.onSurface,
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
