import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/sync/realtime_source.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/info_banner.dart';
import '../../core/widgets/page_header.dart';

/// Synchronization page (R-026): sign in or create the owner account,
/// see the sync state, run a manual sync, sign out. When the build has
/// no Supabase configuration the page explains that instead of
/// pretending the feature exists.
///
/// The page shows no secret material ever: the account email, the sync
/// state and the privacy note are the only content besides the forms.
class SyncPage extends StatefulWidget {
  const SyncPage({super.key, this.controller, required this.locale});

  final SyncController? controller;
  final String locale;

  @override
  State<SyncPage> createState() => _SyncPageState();
}

class _SyncPageState extends State<SyncPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _signUpMode = false;
  bool _obscurePassword = true;
  String? _formError;
  bool _submitting = false;

  SyncController? get _controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _controller?.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant SyncPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onControllerChanged);
      _controller?.addListener(_onControllerChanged);
    }
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onControllerChanged);
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final controller = _controller;
    if (controller == null || _submitting) {
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    setState(() {
      _submitting = true;
      _formError = null;
    });
    try {
      if (_signUpMode) {
        await controller.signUp(_email.text.trim(), _password.text);
      } else {
        await controller.signIn(_email.text.trim(), _password.text);
      }
      _password.clear();
    } on Exception catch (_) {
      setState(() {
        _formError = AppStrings.t('syncSignInFailed', widget.locale);
      });
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  String _formatLastSync(int? ms) {
    if (ms == null || ms <= 0) {
      return AppStrings.t('syncNever', widget.locale);
    }
    return formatDateTimeMillis(ms, widget.locale);
  }

  /// The realtime status text. Disconnected is never shown: the row
  /// itself is hidden when the user is signed out.
  String _realtimeLabel(RealtimeState state, String locale) {
    switch (state) {
      case RealtimeState.connected:
        return AppStrings.t('syncRealtimeLive', locale);
      case RealtimeState.connecting:
        return AppStrings.t('syncRealtimeConnecting', locale);
      case RealtimeState.offline:
        return AppStrings.t('syncRealtimeOffline', locale);
      case RealtimeState.disconnected:
        return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final locale = widget.locale;
    final controller = _controller;
    final configured = controller != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('sync', locale)),
      ),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.pagePadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(
                    title: AppStrings.t('sync', locale),
                    subtitle: AppStrings.t('syncSubtitle', locale),
                  ),
                  const SizedBox(height: AppSpacing.sectionGap),
                  if (!configured) ...[
                    InfoBanner(
                      message:
                          AppStrings.t('syncNotConfigured', locale),
                      severity: BannerSeverity.info,
                    ),
                  ] else ...[
                    if (controller.error != null) ...[
                      InfoBanner(
                        // The localized message for the failure: the
                        // raw error text is debug detail only and is
                        // never shown to the user.
                        message: AppStrings.t(
                          controller.errorKey ?? 'syncErrorGeneric',
                          locale,
                        ),
                        severity: BannerSeverity.error,
                        actionLabel: AppStrings.t('syncRetry', locale),
                        onAction: controller.synchronize,
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    if (controller.signedIn) ...[
                      _statusCard(scheme, controller, locale),
                    ] else ...[
                      _authForm(scheme, controller, locale),
                    ],
                    const SizedBox(height: AppSpacing.sectionGap),
                    InfoBanner(
                      message: AppStrings.t('syncPrivacyNote', locale),
                      severity: BannerSeverity.info,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusCard(ColorScheme scheme, SyncController controller,
      String locale) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  controller.email != null
                      ? Icons.mark_email_read_outlined
                      : Icons.account_circle_outlined,
                  size: 20,
                  color: scheme.primary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: AppTypography.bodyLarge.copyWith(
                        color: scheme.onSurface,
                      ),
                      children: [
                        TextSpan(
                          text: '${AppStrings.t('syncSignedInAs', locale)} ',
                        ),
                        WidgetSpan(
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              controller.email ?? '',
                              style: AppTypography.bodyLarge,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Text(
                  '${AppStrings.t('syncLastSync', locale)}: ',
                  style: AppTypography.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  _formatLastSync(controller.lastSyncMs),
                  style: AppTypography.bodyMedium,
                ),
              ],
            ),
            if (controller.realtimeState != RealtimeState.disconnected) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Text(
                    '${AppStrings.t('syncRealtime', locale)}: ',
                    style: AppTypography.bodyMedium.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  Text(
                    _realtimeLabel(controller.realtimeState, locale),
                    style: AppTypography.bodyMedium,
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: controller.syncing
                        ? null
                        : controller.synchronize,
                    icon: controller.syncing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2),
                          )
                        : const Icon(Icons.sync),
                    label: Text(
                      AppStrings.t(
                        controller.syncing ? 'syncRunning' : 'syncNow',
                        locale,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                IconButton.outlined(
                  tooltip: AppStrings.t('syncSignOut', locale),
                  onPressed:
                      controller.syncing ? null : controller.signOut,
                  icon: const Icon(Icons.logout),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _authForm(ColorScheme scheme, SyncController controller,
      String locale) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.cardPadding),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                enableSuggestions: false,
                // Email addresses are LTR even in the Persian layout.
                textDirection: TextDirection.ltr,
                decoration: InputDecoration(
                  labelText: AppStrings.t('syncEmail', locale),
                  prefixIcon: const Icon(Icons.alternate_email),
                ),
                validator: (value) {
                  final text = value?.trim() ?? '';
                  if (text.isEmpty) {
                    return AppStrings.t('requiredField', locale);
                  }
                  if (!text.contains('@') || !text.contains('.')) {
                    return AppStrings.t('invalidEmail', locale);
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),
              TextFormField(
                controller: _password,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  labelText: AppStrings.t('syncPassword', locale),
                  prefixIcon: const Icon(Icons.password),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    tooltip: _obscurePassword ? AppStrings.t('showPassword', locale) : AppStrings.t('hidePassword', locale),
                    onPressed: () {
                      setState(() {
                        _obscurePassword = !_obscurePassword;
                      });
                    },
                  ),
                ),
                validator: (value) {
                  if ((value ?? '').length < 6) {
                    return AppStrings.t('syncPasswordTooShort', locale);
                  }
                  return null;
                },
              ),
              if (_formError != null) ...[
                const SizedBox(height: AppSpacing.md),
                InfoBanner(
                  message: _formError!,
                  severity: BannerSeverity.error,
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
              FilledButton(
                onPressed: _submitting
                    ? null
                    : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child:
                            CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(
                        AppStrings.t(
                          _signUpMode ? 'syncSignUp' : 'syncSignIn',
                          locale,
                        ),
                      ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: _submitting
                    ? null
                    : () {
                        setState(() {
                          _signUpMode = !_signUpMode;
                          _formError = null;
                        });
                      },
                child: Text(
                  AppStrings.t(
                    _signUpMode ? 'syncToSignIn' : 'syncToSignUp',
                    locale,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
