import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// R-086: Locket must never block SMS delivery to the phone.
void main() {
  final manifest = File(
    'android/app/src/main/AndroidManifest.xml',
  ).readAsStringSync();
  final receiver = File(
    'android/app/src/main/kotlin/ir/locket/locket/SmsInbox.kt',
  ).readAsStringSync();

  test('manifest: passive SMS_RECEIVED, no priority, no SMS_DELIVER', () {
    expect(manifest, contains('android.provider.Telephony.SMS_RECEIVED'));
    expect(manifest, isNot(contains('SMS_DELIVER')));
    expect(manifest, isNot(contains('android:priority')));
    expect(manifest, isNot(contains('WAP_PUSH')));
    expect(manifest, isNot(contains('SEND_SMS')));
  });

  test('receiver never aborts or manipulates the broadcast result', () {
    for (final banned in [
      'abortBroadcast',
      'setResultCode',
      'setResultData',
      'setResultExtras',
      'clearAbortBroadcast',
    ]) {
      expect(receiver, isNot(contains(banned)), reason: banned);
    }
  });

  test('receiver work runs off the broadcast thread via goAsync', () {
    expect(receiver, contains('goAsync()'));
    expect(receiver, contains('pending.finish()'));
  });
}
