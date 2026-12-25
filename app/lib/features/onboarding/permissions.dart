import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/services.dart' show MethodChannel;

/// Onboarding permission state (R-072). SMS + notifications are
/// runtime permissions the owner required before entering the
/// app; exact alarm and battery exemption are system-settings
/// grants; Xiaomi autostart cannot be read back at all, so it is
/// tracked as an owner-confirmed manual step.
class PermissionStatus {
  const PermissionStatus({
    this.sms = false,
    this.notifications = false,
    this.exactAlarm = false,
    this.batteryExempt = false,
    this.manufacturer = '',
    this.isXiaomi = false,
    this.supported = true,
  });

  final bool sms;
  final bool notifications;
  final bool exactAlarm;
  final bool batteryExempt;
  final String manufacturer;
  final bool isXiaomi;

  /// False on Windows/desktop: phone-only permissions are
  /// labelled, never faked (step 9.3 honesty rule).
  final bool supported;

  bool get requiredGranted => !supported || (sms && notifications);
}

/// Platform bridge; injectable for tests.
abstract interface class PermissionsPlatform {
  Future<PermissionStatus> status();
  Future<bool> requestSms();
  Future<bool> requestNotifications();
  Future<void> openExactAlarmSettings();
  Future<void> requestBatteryExemption();

  /// True when a MIUI autostart screen opened; false means the
  /// UI must show manual guidance instead.
  Future<bool> openAutostartSettings();
  Future<void> openAppSettings();
  Future<void> setPersistentNotification(bool show);
}

class MethodChannelPermissions implements PermissionsPlatform {
  MethodChannelPermissions({MethodChannel? channel, TargetPlatform? platform})
    : _channel = channel ?? const MethodChannel('ir.locket.locket/permissions'),
      _platform = platform ?? defaultTargetPlatform;

  final MethodChannel _channel;
  final TargetPlatform _platform;

  bool get _isAndroid => _platform == TargetPlatform.android;

  @override
  Future<PermissionStatus> status() async {
    if (!_isAndroid) return const PermissionStatus(supported: false);
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>('status');
      if (raw == null) return const PermissionStatus();
      return PermissionStatus(
        sms: raw['sms'] == true,
        notifications: raw['notifications'] == true,
        exactAlarm: raw['exactAlarm'] == true,
        batteryExempt: raw['batteryExempt'] == true,
        manufacturer: raw['manufacturer'] as String? ?? '',
        isXiaomi: raw['isXiaomi'] == true,
      );
    } catch (_) {
      // A broken bridge must not fake grants; onboarding shows
      // everything as not granted and offers app settings.
      return const PermissionStatus();
    }
  }

  Future<bool> _boolCall(String method) async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _voidCall(String method) async {
    if (!_isAndroid) return;
    try {
      await _channel.invokeMethod<void>(method);
    } catch (_) {
      // Settings screens are best-effort; status re-check on
      // resume tells the truth either way.
    }
  }

  @override
  Future<bool> requestSms() => _boolCall('requestSms');

  @override
  Future<bool> requestNotifications() => _boolCall('requestNotifications');

  @override
  Future<void> openExactAlarmSettings() => _voidCall('openExactAlarmSettings');

  @override
  Future<void> requestBatteryExemption() =>
      _voidCall('requestBatteryExemption');

  @override
  Future<bool> openAutostartSettings() => _boolCall('openAutostartSettings');

  @override
  Future<void> openAppSettings() => _voidCall('openAppSettings');

  @override
  Future<void> setPersistentNotification(bool show) => _voidCall(
    show ? 'showPersistentNotification' : 'hidePersistentNotification',
  );
}
