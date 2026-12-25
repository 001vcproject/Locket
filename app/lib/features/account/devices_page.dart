import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart' show toPersianDigits;
import '../../core/theme.dart';
import '../../ui/components.dart';
import 'auth_service.dart';
import 'device_service.dart';
import 'sync_crypto.dart';
import 'sync_key_service.dart';

/// Devices and sessions (step 8.5, R-019, R-020): every signed-in
/// device, rename, revoke another device, sign out everywhere.
/// Revoking stops that device's sync server-side (D-022); its
/// local data and per-device PIN stay untouched, and signing in
/// again with the account password is the way back.
class DevicesPage extends StatelessWidget {
  const DevicesPage({super.key, this.service, this.database, this.devices});

  final AuthService? service;
  final LocketDatabase? database;
  final DeviceService? devices;

  @override
  Widget build(BuildContext context) {
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(title: const Text('دستگاه‌ها و نشست‌ها')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            DevicesSection(
              service: service,
              database: database,
              devices: devices,
            ),
          ],
        ),
      ),
    );
  }
}

/// The devices list as a section, embedded in the account page
/// and shown standalone from More/Settings.
class DevicesSection extends StatefulWidget {
  const DevicesSection({
    super.key,
    this.service,
    this.database,
    this.devices,
    this.onSignedOutEverywhere,
  });

  final AuthService? service;
  final LocketDatabase? database;
  final DeviceService? devices;

  /// Called after sign-out-everywhere so the account page can
  /// fall back to its sign-in form.
  final VoidCallback? onSignedOutEverywhere;

  @override
  State<DevicesSection> createState() => _DevicesSectionState();
}

class _DevicesSectionState extends State<DevicesSection> {
  late final AuthService _service = widget.service ?? AuthService();
  late final DeviceService _devices =
      widget.devices ??
      DeviceService(auth: _service, database: widget.database);
  late final SyncKeyService _keys = SyncKeyService(
    auth: _service,
    database: widget.database,
  );

  AuthSession? _session;
  SyncDataKey? _dataKey;
  List<DeviceInfo>? _list;
  bool _loading = true;
  bool _loadFailed = false;
  bool _busy = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    AuthSession? session;
    try {
      session = await _service.restoreSession();
    } catch (_) {
      session = null;
    }
    if (session == null) {
      if (mounted) {
        setState(() {
          _session = null;
          _loading = false;
        });
      }
      return;
    }
    SyncDataKey? dataKey;
    try {
      dataKey = await _keys.cachedKey(session.userId);
      await _devices.ensureRegistered(session, dataKey: dataKey);
      final list = await _devices.list(session, dataKey: dataKey);
      if (!mounted) return;
      setState(() {
        _session = session;
        _dataKey = dataKey;
        _list = list;
        _loading = false;
        _loadFailed = false;
      });
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _session = session;
        _dataKey = dataKey;
        _loading = false;
        _loadFailed = true;
        _message = e.failure == AuthFailure.deviceRevoked
            ? 'این دستگاه از حساب حذف شده است و دیگر همگام نمی‌شود. '
                  'برای ادامه دوباره با رمز حسابتان وارد شوید.'
            : 'فهرست دستگاه‌ها خوانده نشد؛ اینترنت را بررسی کنید و '
                  'دوباره تلاش کنید.';
        _messageIsError = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _session = session;
        _dataKey = dataKey;
        _loading = false;
        _loadFailed = true;
        _message =
            'فهرست دستگاه‌ها خوانده نشد؛ اینترنت را بررسی کنید و '
            'دوباره تلاش کنید.';
        _messageIsError = true;
      });
    }
  }

  void _setMessage(String text, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _message = text;
      _messageIsError = error;
    });
  }

  String _jalaliStamp(DateTime utc) {
    final tehran = utc.toUtc().add(const Duration(hours: 3, minutes: 30));
    final jalali = jalaliFromGregorian(tehran);
    final hh = tehran.hour.toString().padLeft(2, '0');
    final mm = tehran.minute.toString().padLeft(2, '0');
    return '${toPersianDigits('${jalali.year}/${jalali.month}/${jalali.day}')}'
        '، ${toPersianDigits('$hh:$mm')} (به وقت تهران)';
  }

  IconData _platformIcon(String platform) => switch (platform) {
    'android' => Icons.smartphone_outlined,
    'windows' => Icons.computer_outlined,
    _ => Icons.devices_other_outlined,
  };

  Future<void> _rename(DeviceInfo device) async {
    final session = _session;
    final dataKey = _dataKey;
    if (session == null) return;
    if (dataKey == null) {
      _setMessage(
        'برای تغییر نام، اول رمزنگاری همگام‌سازی را روی همین دستگاه '
        'باز کنید؛ نام دستگاه رمزنگاری‌شده نگه داشته می‌شود.',
        error: true,
      );
      return;
    }
    final controller = TextEditingController(text: device.displayName);
    final label = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('نام دستگاه'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 60,
          textInputAction: TextInputAction.done,
          onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
          decoration: const InputDecoration(
            labelText: 'نام تازه',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('ذخیره'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (label == null) return;
    if (label.isEmpty) {
      _setMessage('نام دستگاه نمی‌تواند خالی باشد.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await _devices.rename(session, device, label, dataKey);
      _setMessage('نام دستگاه عوض شد.');
      await _load();
    } catch (_) {
      _setMessage('نام دستگاه عوض نشد؛ دوباره تلاش کنید.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(DeviceInfo device) async {
    final session = _session;
    if (session == null || device.isCurrent || device.isRevoked) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('حذف «${device.displayName}»؟'),
        content: Text(
          'آخرین فعالیت: ${_jalaliStamp(device.lastSeenAt)}\n'
          'همگام‌سازی این دستگاه همان لحظه روی سرور قطع می‌شود؛ '
          'تغییراتی که هنوز از آن دستگاه فرستاده نشده‌اند نمی‌رسند. '
          'داده‌های روی خودش سر جایشان می‌مانند و اگر دوباره با رمز '
          'حساب وارد شود، برمی‌گردد.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حذف دستگاه'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await _devices.revoke(session, device);
      _setMessage('«${device.displayName}» حذف شد و دیگر همگام نمی‌شود.');
      await _load();
    } catch (_) {
      _setMessage('حذف دستگاه انجام نشد؛ دوباره تلاش کنید.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOutEverywhere() async {
    final session = _session;
    if (session == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('خروج از همه دستگاه‌ها؟'),
        content: const Text(
          'همه دستگاه‌ها، از جمله همین دستگاه، از حساب بیرون '
          'می‌افتند و همگام‌سازی‌شان قطع می‌شود. داده‌های روی هر '
          'دستگاه سر جایشان می‌مانند.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('انصراف'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('خروج از همه'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _busy = true);
    try {
      await _devices.signOutEverywhere(session);
      await _keys.clearCachedKey(session.userId);
      if (!mounted) return;
      setState(() {
        _session = null;
        _list = null;
        _dataKey = null;
        _busy = false;
      });
      _setMessage('از همه دستگاه‌ها خارج شدید.');
      widget.onSignedOutEverywhere?.call();
    } on AuthException catch (e) {
      _setMessage(
        e.failure == AuthFailure.offline
            ? 'اینترنت نیست؛ خروج از همه دستگاه‌ها نیاز به اتصال دارد.'
            : 'خروج از همه دستگاه‌ها کامل انجام نشد؛ فهرست تازه '
                  'خوانده شد، وضعیت دستگاه‌ها را ببینید و دوباره '
                  'تلاش کنید.',
        error: true,
      );
      await _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return Padding(
        padding: const EdgeInsets.only(top: 32),
        child: Center(
          child: Semantics(
            label: 'در حال بارگذاری',
            child: CircularProgressIndicator(),
          ),
        ),
      );
    }
    if (_session == null) {
      return LocketCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'دستگاه‌ها و نشست‌ها',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: LocketSpace.x2),
            const Text(
              'برای دیدن دستگاه‌های واردشده، اول از صفحه حساب کاربری '
              'وارد حسابتان شوید.',
              style: TextStyle(color: LocketColors.textSecondary),
            ),
            if (_message != null) ...[
              const SizedBox(height: LocketSpace.x3),
              Text(
                _message!,
                style: TextStyle(
                  color: _messageIsError
                      ? LocketColors.danger
                      : LocketColors.textSecondary,
                ),
              ),
            ],
          ],
        ),
      );
    }
    final devices = _list ?? const <DeviceInfo>[];
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Row(
            children: [
              LocketIconChip(icon: Icons.devices_outlined),
              SizedBox(width: LocketSpace.x3),
              Expanded(
                child: Text(
                  'دستگاه‌ها و نشست‌ها',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: LocketSpace.x2),
          const Text(
            'حذف یک دستگاه، همگام‌سازی‌اش را همان لحظه روی سرور '
            'قطع می‌کند؛ رمز قفل هر دستگاه فقط روی خودش می‌ماند.',
            style: TextStyle(color: LocketColors.textSecondary),
          ),
          if (_message != null) ...[
            const SizedBox(height: LocketSpace.x3),
            Semantics(
              liveRegion: true,
              child: Text(
                _message!,
                style: TextStyle(
                  color: _messageIsError
                      ? LocketColors.danger
                      : LocketColors.textSecondary,
                ),
              ),
            ),
          ],
          const SizedBox(height: LocketSpace.x3),
          if (_loadFailed) ...[
            const Text(
              'فهرست دستگاه‌ها خوانده نشد.',
              style: TextStyle(color: LocketColors.danger),
            ),
            const SizedBox(height: LocketSpace.x2),
            OutlinedButton.icon(
              onPressed: _busy
                  ? null
                  : () {
                      setState(() => _loading = true);
                      _load();
                    },
              icon: const Icon(Icons.refresh_outlined),
              label: const Text('تلاش دوباره'),
            ),
          ] else if (devices.isEmpty)
            const Text(
              'هنوز دستگاهی ثبت نشده است.',
              style: TextStyle(color: LocketColors.textSecondary),
            ),
          for (final device in devices) ...[
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: LocketIconChip(icon: _platformIcon(device.platform)),
              title: Text(
                device.isCurrent
                    ? '${device.displayName} (همین دستگاه)'
                    : device.displayName,
              ),
              subtitle: Text(
                device.isRevoked
                    ? 'حذف‌شده؛ دیگر همگام نمی‌شود'
                    : 'آخرین فعالیت: ${_jalaliStamp(device.lastSeenAt)}',
              ),
              trailing: device.isRevoked
                  ? null
                  : PopupMenuButton<String>(
                      tooltip: 'گزینه‌های ${device.displayName}',
                      enabled: !_busy,
                      onSelected: (value) {
                        if (value == 'rename') _rename(device);
                        if (value == 'revoke') _revoke(device);
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'rename',
                          enabled: _dataKey != null,
                          child: const Text('تغییر نام'),
                        ),
                        if (!device.isCurrent)
                          const PopupMenuItem(
                            value: 'revoke',
                            child: Text('حذف این دستگاه'),
                          ),
                      ],
                    ),
            ),
          ],
          const SizedBox(height: LocketSpace.x3),
          OutlinedButton.icon(
            onPressed: _busy || _loadFailed ? null : _signOutEverywhere,
            icon: const Icon(Icons.logout_outlined),
            label: const Text('خروج از همه دستگاه‌ها'),
          ),
        ],
      ),
    );
  }
}
