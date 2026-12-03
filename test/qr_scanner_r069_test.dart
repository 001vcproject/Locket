import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/authenticator/qr_scanner_page.dart';
import 'package:locket/features/authenticator/totp.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Widget tests for the first-scan crash fix (R-069).
///
/// The real camera cannot run on this machine, so the mobile_scanner
/// method channel is mocked: the camera start either succeeds (with
/// a fake texture) or throws a PlatformException, and barcode events
/// are injected through the platform event channel. The platform is
/// overridden to Android because the plugin only parses barcode
/// events on Android/iOS/macOS.
void main() {
  const methodChannelName = 'dev.steenbakker.mobile_scanner/scanner/method';
  const eventChannelName = 'dev.steenbakker.mobile_scanner/scanner/event';

  const validUri =
      'otpauth://totp/GitHub:meelad@example.com'
      '?secret=JBSWY3DPEHPK3PXP&issuer=GitHub';

  var startShouldFail = false;
  var startCalls = 0;

  setUp(() {
    startShouldFail = false;
    startCalls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel(methodChannelName),
      (MethodCall call) async {
        switch (call.method) {
          case 'state':
            // Camera permission already granted.
            return 1;
          case 'request':
            return true;
          case 'start':
            startCalls++;
            if (startShouldFail) {
              throw PlatformException(
                code: 'camera_error',
                message: 'Camera unavailable.',
              );
            }
            return <String, Object?>{
              'textureId': 1,
              'cameraDirection': 0,
              'numberOfCameras': 1,
              'currentTorchState': 0,
              'size': <String, double>{'width': 640, 'height': 480},
              'handlesCropAndRotation': true,
              'naturalDeviceOrientation': 'PORTRAIT_UP',
              'sensorOrientation': 90,
            };
          case 'stop':
            return null;
          default:
            return null;
        }
      },
    );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel(methodChannelName),
      null,
    );
  });

  /// Overrides the platform to Android for one test. The reset must be
  /// registered with addTearDown inside the test body: the framework's
  /// postTest invariant check runs before tearDown callbacks.
  void overridePlatformForTest() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });
  }

  /// Injects a barcode detection event as the native side would send it.
  Future<void> sendBarcode(WidgetTester tester, String rawValue) async {
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
      eventChannelName,
      const StandardMethodCodec().encodeSuccessEnvelope(<Object?, Object?>{
        'name': 'barcode',
        'data': <Object?>[
          <Object?, Object?>{
            'rawValue': rawValue,
            'format': 256,
            'type': 0,
          },
        ],
      }),
      (_) {},
    );
    await tester.pump();
  }

  /// Host page that opens the scanner and shows the scanned account.
  Future<void> pumpHost(
    WidgetTester tester, {
    Duration startDelay = Duration.zero,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: _ScannerHost(startDelay: startDelay),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open scanner'));
    // Two pumps: the first lets the tap land and the route push, the
    // second builds the scanner page's first frame.
    await tester.pump();
    await tester.pump();
  }

  testWidgets('the scanner only starts once the page is shown', (tester) async {
    overridePlatformForTest();
    await pumpHost(
      tester,
      startDelay: const Duration(milliseconds: 350),
    );

    // The route just opened: a loading placeholder, no scanner yet.
    expect(find.byType(MobileScanner), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    // Halfway through the delay the camera still must not start.
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(MobileScanner), findsNothing);

    // Once the delay has passed the scanner is created and starts.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.byType(MobileScanner), findsOneWidget);
    expect(startCalls, 1);
  });

  testWidgets('a failed camera start shows retry UI instead of crashing',
      (tester) async {
    overridePlatformForTest();
    startShouldFail = true;
    await pumpHost(tester);
    await tester.pumpAndSettle();

    // No crash, and the retry screen is shown.
    expect(find.byType(MobileScanner), findsOneWidget);
    expect(
      find.text(
        'The camera could not be started. Please try again, or enter the secret by hand.',
      ),
      findsOneWidget,
    );
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Enter manually'), findsOneWidget);
    expect(startCalls, 1);

    // Retry starts the camera again (now succeeding).
    startShouldFail = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(startCalls, 2);
    expect(
      find.text(
        'The camera could not be started. Please try again, or enter the secret by hand.',
      ),
      findsNothing,
    );
  });

  testWidgets('the error screen offers manual entry', (tester) async {
    overridePlatformForTest();
    startShouldFail = true;
    await pumpHost(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Enter manually'));
    await tester.pumpAndSettle();

    // Back on the host page, with no account scanned.
    expect(find.text('Open scanner'), findsOneWidget);
    expect(find.textContaining('scanned:'), findsNothing);
  });

  testWidgets('a valid QR code pops with the parsed account',
      (tester) async {
    overridePlatformForTest();
    await pumpHost(tester);
    await tester.pumpAndSettle();
    expect(find.byType(MobileScanner), findsOneWidget);

    await sendBarcode(tester, validUri);
    await tester.pumpAndSettle();

    expect(find.text('scanned:GitHub'), findsOneWidget);
  });

  testWidgets('an invalid QR code shows a notice and keeps scanning',
      (tester) async {
    overridePlatformForTest();
    await pumpHost(tester);
    await tester.pumpAndSettle();

    await sendBarcode(tester, 'https://example.com/not-a-totp-code');
    await tester.pumpAndSettle();

    expect(
      find.text(
        'This QR code is not a valid authenticator code. Try another one.',
      ),
      findsOneWidget,
    );
    // Still on the scanner page, still scanning.
    expect(find.byType(MobileScanner), findsOneWidget);
    expect(find.text('scanned:'), findsNothing);
    expect(find.text('Open scanner'), findsNothing);
  });
}

class _ScannerHost extends StatefulWidget {
  const _ScannerHost({required this.startDelay});

  final Duration startDelay;

  @override
  State<_ScannerHost> createState() => _ScannerHostState();
}

class _ScannerHostState extends State<_ScannerHost> {
  OtpauthAccount? scanned;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (scanned != null) Text('scanned:${scanned!.issuer}'),
            FilledButton(
              onPressed: () async {
                final result =
                    await Navigator.of(context).push<OtpauthAccount>(
                  MaterialPageRoute<OtpauthAccount>(
                    builder: (_) => QrScannerPage(
                      locale: 'en',
                      startDelay: widget.startDelay,
                    ),
                  ),
                );
                if (mounted) {
                  setState(() {
                    scanned = result;
                  });
                }
              },
              child: const Text('Open scanner'),
            ),
          ],
        ),
      ),
    );
  }
}
