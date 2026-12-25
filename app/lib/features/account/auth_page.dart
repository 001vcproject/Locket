import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../ui/components.dart';
import 'auth_service.dart';

/// Account page (step 8.2, R-018, R-039): invite-only registration
/// with email verification, sign-in, password reset and sign-out.
/// Sync itself arrives in steps 8.3-8.4; signing in here only proves
/// the account and stores the session in secure storage.
class AuthPage extends StatefulWidget {
  const AuthPage({super.key, this.service});

  /// Injectable for tests; production uses the build-time config.
  final AuthService? service;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

enum _Mode { signIn, register, reset }

class _AuthPageState extends State<AuthPage> {
  late final AuthService _service = widget.service ?? AuthService();
  final _email = TextEditingController();
  final _password = TextEditingController();
  _Mode _mode = _Mode.signIn;
  AuthSession? _session;
  bool _loading = true;
  bool _busy = false;
  bool _showPassword = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    AuthSession? session;
    try {
      session = await _service.restoreSession();
    } catch (_) {
      session = null;
    }
    if (!mounted) return;
    setState(() {
      _session = session;
      _loading = false;
    });
  }

  String _failureText(AuthFailure failure) => switch (failure) {
    AuthFailure.notConfigured => 'همگام‌سازی در این نسخه تنظیم نشده است؛ برنامه بدون حساب هم کامل کار می‌کند.',
    AuthFailure.inviteRequired =>
      'ثبت‌نام فقط با دعوت ممکن است؛ این ایمیل در فهرست دعوت نیست.',
    AuthFailure.emailNotConfirmed =>
      'ایمیل هنوز تأیید نشده است؛ پیوند تأیید را از صندوق ایمیل باز کنید.',
    AuthFailure.invalidCredentials => 'ایمیل یا رمز عبور درست نیست.',
    AuthFailure.weakPassword =>
      'رمز عبور ضعیف است؛ دست‌کم ۸ نویسه با ترکیب حرف و عدد بگذارید.',
    AuthFailure.emailTaken =>
      'با این ایمیل قبلاً حساب ساخته شده است؛ وارد شوید.',
    AuthFailure.rateLimited =>
      'درخواست‌های زیادی فرستاده شد؛ کمی صبر کنید و دوباره تلاش کنید.',
    AuthFailure.offline =>
      'اتصال اینترنت نیست؛ برنامه آفلاین کار می‌کند و بعداً دوباره تلاش کنید.',
    AuthFailure.unknown => 'انجام نشد؛ دوباره تلاش کنید.',
  };

  Future<void> _submit() async {
    final email = _email.text.trim();
    if (!email.contains('@') || email.length < 5) {
      setState(() {
        _message = 'ایمیل درست وارد کنید.';
        _messageIsError = true;
      });
      return;
    }
    if (_mode != _Mode.reset && _password.text.length < 8) {
      setState(() {
        _message = 'رمز عبور دست‌کم ۸ نویسه باشد.';
        _messageIsError = true;
      });
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      switch (_mode) {
        case _Mode.register:
          await _service.register(email, _password.text);
          if (!mounted) return;
          setState(() {
            _mode = _Mode.signIn;
            _message =
                'حساب ساخته شد؛ پیوند تأیید به ایمیل‌تان فرستاده شد. '
                'بعد از تأیید، اینجا وارد شوید.';
            _messageIsError = false;
          });
        case _Mode.signIn:
          final session = await _service.signIn(email, _password.text);
          if (!mounted) return;
          setState(() {
            _session = session;
            _message = 'وارد حساب شدید.';
            _messageIsError = false;
          });
        case _Mode.reset:
          await _service.requestPasswordReset(email);
          if (!mounted) return;
          setState(() {
            _mode = _Mode.signIn;
            _message =
                'اگر حسابی با این ایمیل باشد، پیوند بازیابی رمز فرستاده شد.';
            _messageIsError = false;
          });
      }
    } on AuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _message = _failureText(e.failure);
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    await _service.signOut();
    if (!mounted) return;
    setState(() {
      _session = null;
      _busy = false;
      _message = 'از حساب خارج شدید؛ داده‌های روی دستگاه سر جایشان می‌مانند.';
      _messageIsError = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(title: const Text('حساب کاربری')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_session != null)
              _signedInCard()
            else
              _formCard(),
            if (_message != null) ...[
              const SizedBox(height: LocketSpace.x4),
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
      ),
    );
  }

  Widget _signedInCard() {
    final session = _session!;
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const LocketIconChip(icon: Icons.cloud_done_outlined),
              const SizedBox(width: LocketSpace.x3),
              const Expanded(
                child: Text(
                  'وارد حساب هستید',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: LocketSpace.x3),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              session.email,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: LocketColors.textSecondary),
            ),
          ),
          const SizedBox(height: LocketSpace.x2),
          const Text(
            'همگام‌سازی رمزنگاری‌شده در قدم‌های بعدی روشن می‌شود؛ '
            'تا آن وقت داده‌ها فقط روی همین دستگاه‌اند.',
            style: TextStyle(color: LocketColors.textSecondary),
          ),
          const SizedBox(height: LocketSpace.x4),
          OutlinedButton.icon(
            onPressed: _busy ? null : _signOut,
            icon: const Icon(Icons.logout_outlined),
            label: const Text('خروج از حساب'),
          ),
        ],
      ),
    );
  }

  Widget _formCard() {
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<_Mode>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: _Mode.signIn, label: Text('ورود')),
              ButtonSegment(value: _Mode.register, label: Text('ثبت‌نام')),
              ButtonSegment(value: _Mode.reset, label: Text('بازیابی رمز')),
            ],
            selected: {_mode},
            onSelectionChanged: _busy
                ? null
                : (selection) => setState(() {
                    _mode = selection.first;
                    _message = null;
                  }),
          ),
          const SizedBox(height: LocketSpace.x3),
          Text(switch (_mode) {
            _Mode.signIn => 'با ایمیل و رمز حسابتان وارد شوید.',
            _Mode.register =>
              'ثبت‌نام فقط برای ایمیل‌های دعوت‌شده ممکن است؛ '
                  'بعد از ثبت‌نام پیوند تأیید به ایمیل‌تان می‌آید.',
            _Mode.reset => 'پیوند بازیابی رمز به ایمیل‌تان فرستاده می‌شود.',
          }, style: const TextStyle(color: LocketColors.textSecondary)),
          const SizedBox(height: LocketSpace.x4),
          Directionality(
            textDirection: TextDirection.ltr,
            child: TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'ایمیل',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          if (_mode != _Mode.reset) ...[
            const SizedBox(height: LocketSpace.x3),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextField(
                controller: _password,
                obscureText: !_showPassword,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'رمز عبور',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _showPassword = !_showPassword),
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(height: LocketSpace.x4),
          FilledButton(
            onPressed: _busy ? null : _submit,
            child: Text(
              _busy
                  ? 'در حال انجام…'
                  : switch (_mode) {
                      _Mode.signIn => 'ورود',
                      _Mode.register => 'ساختن حساب',
                      _Mode.reset => 'فرستادن پیوند بازیابی',
                    },
            ),
          ),
          if (!_service.isConfigured) ...[
            const SizedBox(height: LocketSpace.x3),
            const Text(
              'همگام‌سازی در این نسخه تنظیم نشده است؛ '
              'برنامه بدون حساب هم کامل کار می‌کند.',
              style: TextStyle(color: LocketColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}
