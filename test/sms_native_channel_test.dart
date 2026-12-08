import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/sms/sms_models.dart';
import 'package:locket/features/sms/sms_service.dart';

/// Tests for the native SMS channel (R-141, D-158).
///
/// another_telephony is gone: SmsService now speaks to the app's own
/// `locket/android/sms` method channel. The native side cannot run in
/// the test harness, so the channel is mocked here and the incoming
/// messages are injected the way the real receiver would deliver them.
/// These tests pin the crash-fix contract: every failure reads as an
/// empty inbox or a detached listener, never a crash, and the public
/// SmsService surface is unchanged.
void main() {
  const channel = MethodChannel('locket/android/sms');
  // The channel uses the default codec, so the simulated native
  // invokes must be encoded with it too.
  const codec = StandardMethodCodec();

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  /// Delivers a native-initiated invoke to the service's handler, the
  /// same way the BroadcastReceiver's onIncomingSms invoke arrives.
  Future<void> deliverIncoming(Map<Object?, Object?> arguments) async {
    await TestDefaultBinaryMessengerBinding
        .instance.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(
        MethodCall('onIncomingSms', arguments),
      ),
      (_) {},
    );
    await TestWidgetsFlutterBinding.instance.runAsync(() async {});
  }

  test('readInbox parses the native rows in order', () async {
    final calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return <Map<Object?, Object?>>[
        <Object?, Object?>{
          'sender': 'Mellat',
          'body': 'واریز ۲۰۰٬۰۰۰ تومان',
          'dateMillis': 2000,
        },
        <Object?, Object?>{
          'sender': 'Blu',
          'body': 'برداشت ۱۰۰٬۰۰۰ تومان',
          'dateMillis': 1000,
        },
      ];
    });

    final service = SmsService(forAndroidOverride: true);
    final records = await service.readInbox();

    expect(records.length, 2);
    expect(records.first.sender, 'Mellat');
    expect(records.first.body, 'واریز ۲۰۰٬۰۰۰ تومان');
    expect(records.first.dateMillis, 2000);
    expect(records.last.sender, 'Blu');
    expect(calls.single.method, 'readSmsInbox');
    expect(calls.single.arguments, {'limit': 500});
  });

  test('readInbox applies the caller limit', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      return <Map<Object?, Object?>>[
        for (var i = 0; i < 10; i++)
          <Object?, Object?>{
            'sender': 'S$i',
            'body': 'body $i',
            'dateMillis': i,
          },
      ];
    });

    final service = SmsService(forAndroidOverride: true);
    final records = await service.readInbox(limit: 3);

    expect(records.length, 3);
    expect(records.first.sender, 'S0');
    expect(records.last.sender, 'S2');
  });

  test('a native error reads as an empty inbox, not a crash', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'smsReadFailed', message: 'no access');
    });

    final service = SmsService(forAndroidOverride: true);
    final records = await service.readInbox();

    expect(records, isEmpty);
  });

  test('a missing permission (native empty list) reads as empty', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      return <Map<Object?, Object?>>[];
    });

    final service = SmsService(forAndroidOverride: true);
    final records = await service.readInbox();

    expect(records, isEmpty);
  });

  test('non-Android never touches the channel', () async {
    var calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls++;
      return <Map<Object?, Object?>>[];
    });

    final service = SmsService();
    final records = await service.readInbox();
    service.startListening(onMessage: (_) {});
    await service.isPermissionGranted;

    expect(records, isEmpty);
    expect(calls, 0);
    expect(service.supportsSms, isFalse);
  });

  test('a malformed native row falls back to empty fields', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      return <Object?>[
        <Object?, Object?>{'sender': null, 'body': 'only body'},
        <Object?, Object?>{'sender': 'Bank'},
        'not-a-map',
      ];
    });

    final service = SmsService(forAndroidOverride: true);
    final records = await service.readInbox();

    // The non-map row is skipped by design: one malformed entry must
    // not take the whole read down.
    expect(records.length, 2);
    expect(records[0].sender, '');
    expect(records[0].body, 'only body');
    expect(records[0].dateMillis, 0);
    expect(records[1].sender, 'Bank');
    expect(records[1].body, '');
    expect(records[1].dateMillis, 0);
  });

  test('startListening registers natively and delivers incoming messages',
      () async {
    final outgoing = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      outgoing.add(call);
      return true;
    });

    final service = SmsService(forAndroidOverride: true);
    final received = <SmsRecord>[];
    service.startListening(onMessage: received.add);

    // Let the fire-and-forget native registration settle.
    await TestWidgetsFlutterBinding.instance.runAsync(() async {});

    expect(outgoing.single.method, 'startSmsListening');

    await deliverIncoming(<Object?, Object?>{
      'sender': 'Mellat',
      'body': 'موجودی: ۱٬۲۰۰٬۰۰۰ تومان',
      'dateMillis': 42,
    });

    expect(received.length, 1);
    expect(received.first.sender, 'Mellat');
    expect(received.first.body, 'موجودی: ۱٬۲۰۰٬۰۰۰ تومان');
    expect(received.first.dateMillis, 42);
  });

  test('stopListening detaches the handler and calls the native stop',
      () async {
    final outgoing = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      outgoing.add(call);
      return true;
    });

    final service = SmsService(forAndroidOverride: true);
    final received = <SmsRecord>[];
    service.startListening(onMessage: received.add);
    await TestWidgetsFlutterBinding.instance.runAsync(() async {});

    service.stopListening();
    await TestWidgetsFlutterBinding.instance.runAsync(() async {});

    expect(outgoing.map((c) => c.method).toList(),
        containsAll(['startSmsListening', 'stopSmsListening']));

    await deliverIncoming(<Object?, Object?>{
      'sender': 'Late',
      'body': 'after stop',
      'dateMillis': 7,
    });

    expect(received, isEmpty);
  });

  test('a broken incoming payload does not break the listener', () async {
    // A payload with wrong types is skipped (never delivered) — it can
    // only come from a native defect, and the reliable inbox re-scan
    // covers anything the live listener misses. The contract is: no
    // exception escapes into the caller.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => true);

    final service = SmsService(forAndroidOverride: true);
    final received = <SmsRecord>[];
    service.startListening(onMessage: received.add);
    await TestWidgetsFlutterBinding.instance.runAsync(() async {});

    await deliverIncoming(<Object?, Object?>{
      'sender': 12,
      'body': <String>['not', 'a', 'string'],
      'dateMillis': 'not-a-number',
    });

    expect(received, isEmpty);

    // A well-formed message right after the broken one still arrives.
    await deliverIncoming(<Object?, Object?>{
      'sender': 'Bank',
      'body': 'موجودی ۱۰۰ تومان',
      'dateMillis': 9,
    });

    expect(received.length, 1);
    expect(received.first.sender, 'Bank');
  });
}
