import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/sync/realtime_source.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/sync/sync_transport.dart';
import '../../core/design_system/design_system.dart';
import '../../core/utils/format.dart';

/// Synchronization page (R-026): sign in to the owner account, see
/// the sync state, run a manual sync, sign out. When the build has
/// no Supabase configuration the page explains that instead of
/// pretending the feature exists.
///
/// Sign-up (R-097) is a mode of the same Email + Password form,
/// switched by the link under the button: it calls the transport's
/// existing signUp, and a successful sign-up signs the user in at
/// once (the project auto-confirms new accounts), so the page then
/// shows the signed-in status card exactly as after a sign-in. When
/// the server has self-registration closed the attempt fails and the
/// page shows the closed-registration message (the transport maps
/// the signup_disabled server error to it); the sign-in flow itself
/// is unchanged. The page shows no secret material ever: the account
/// email, the sync state and the privacy note are the only content
/// besides the form.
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
  bool _obscurePassword = true;
  String? _formError;
  bool _submitting = false;

  /// Sign-up mode (R-097): the same form creates the account
  /// instead of signing in. False is the sign-in mode the page
  /// always opens in.
  bool _signUpMode = false;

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
    } on SyncAuthException catch (error) {
      setState(() {
        _formError =
            AppStrings.t(_authErrorKey(error.message), widget.locale);
      });
    } on Exception catch (_) {
      setState(() {
        _formError = AppStrings.t(
          _signUpMode ? 'syncSignUpFailed' : 'syncSignInFailed',
          widget.locale,
        );
      });
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  /// Maps the transport's auth failure message to the localized key
  /// the form shows (R-097). The compared strings are the transport's
  /// own mapping (SupabaseTransport._authMessage): the closed-
  /// registration and already-registered cases keep their exact
  /// wording, only translated through AppStrings; everything else is
  /// the generic failure for the current mode. Matching on the
  /// message text follows the pin-recovery precedent, which falls
  /// back to the same wording when the connectivity check cannot
  /// answer.
  String _authErrorKey(String message) {
    final lower = message.toLowerCase();
    if (lower.contains('signup_disabled') ||
        lower.contains('signups not allowed') ||
        lower.contains('sign-ups are closed')) {
      return 'syncSignUpClosed';
    }
    if (lower.contains('already registered') ||
        lower.contains('already exists')) {
      return 'syncSignUpExists';
    }
    return _signUpMode ? 'syncSignUpFailed' : 'syncSignInFailed';
  }

  /// Switches the form between sign-in and sign-up mode (R-097).
  /// A stale error banner never survives the switch; the typed
  /// email and password stay, since both modes use the same fields
  /// and validators.
  void _toggleMode() {
    setState(() {
      _signUpMode = !_signUpMode;
      _formError = null;
    });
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
    final scheme = LocketTheme.colorsOf(context);
    final locale = widget.locale;
    final controller = _controller;
    final configured = controller != null;

    return Scaffold(
      // R-086 F-26: no AppBar title — the PageHeader below is the
      // page title, shown exactly once (R-052, section A). The
      // AppBar itself stays so the back button is still there.
      appBar: AppBar(),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            // U-S18: the form width token (560), not a hardcoded 520.
            constraints: const BoxConstraints(
              maxWidth: LocketLayout.maxFormWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.all(LocketSpacing.pagePadding),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // BOLD (R-093): the page opens with the colour-flooded
                  // hero — on-hero cloud tile, bold title, subtitle — in
                  // place of the plain PageHeader. The title and the
                  // subtitle appear exactly once, in the on-hero ink on
                  // the solid accent flood.
                  LocketGradientHero(
                    child: Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: scheme.onHero,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Icon(
                            Icons.cloud_sync_outlined,
                            size: 28,
                            color: scheme.heroFill,
                          ),
                        ),
                        const SizedBox(width: LocketSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppStrings.t('sync', locale),
                                style: LocketTypography.pageTitle.copyWith(
                                  color: scheme.onHero,
                                ),
                              ),
                              const SizedBox(height: LocketSpacing.xs),
                              Text(
                                AppStrings.t('syncSubtitle', locale),
                                style: LocketTypography.bodyMedium.copyWith(
                                  color: scheme.onHero,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: LocketSpacing.sectionGap),
                  if (!configured) ...[
                    LocketBanner(
                      message:
                          AppStrings.t('syncNotConfigured', locale),
                      severity: LocketSeverity.info,
                    ),
                    // L-8 (UI/UX audit 2026-12-07, D-157): one line
                    // that says what this state IS — a build-time
                    // setting, not something the user can fix from
                    // inside the app — so the near-empty page explains
                    // itself instead of reading as a dead end.
                    const SizedBox(height: LocketSpacing.sm),
                    Text(
                      AppStrings.t('syncNotConfiguredHint', locale),
                      style: LocketTypography.bodySmall.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ] else ...[
                    if (controller.error != null) ...[
                      LocketBanner(
                        // The localized message for the failure. The
                        // raw failure text is shown separately below
                        // as a diagnostic line (R-100), never inside
                        // the banner itself.
                        message: AppStrings.t(
                          controller.errorKey ?? 'syncErrorGeneric',
                          locale,
                        ),
                        severity: LocketSeverity.error,
                        actionLabel: AppStrings.t('syncRetry', locale),
                        onAction: controller.synchronize,
                      ),
                      const SizedBox(height: LocketSpacing.md),
                      // Diagnostic detail (R-100): the real failure
                      // (status code, timeout, or exception type) and
                      // how long the run took, in Latin text so the
                      // owner can report it. Selectable, so it can be
                      // copied into a message. Shown only on failure.
                      if (controller.diagnosticDetail != null)
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: SelectableText(
                            controller.diagnosticDetail!,
                            style: LocketTypography.bodySmall.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      if (controller.diagnosticDetail != null)
                        const SizedBox(height: LocketSpacing.md),
                    ],
                    if (controller.signedIn) ...[
                      _statusCard(scheme, controller, locale),
                    ] else ...[
                      _authForm(scheme, controller, locale),
                    ],
                    const SizedBox(height: LocketSpacing.sectionGap),
                    LocketBanner(
                      message: AppStrings.t('syncPrivacyNote', locale),
                      severity: LocketSeverity.info,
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

  Widget _statusCard(LocketColorScheme scheme, SyncController controller,
      String locale) {
    return LocketCard(
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                // BOLD (R-093): the account identity sits on an accent
                // tile instead of a bare grey icon.
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius:
                        BorderRadius.circular(LocketRadii.medium),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    controller.email != null
                        ? Icons.mark_email_read_outlined
                        : Icons.account_circle_outlined,
                    size: 20,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: LocketSpacing.sm),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: LocketTypography.bodyMedium.copyWith(
                        color: scheme.onSurfaceVariant,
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
                              // U-S11: the email colour is explicit
                              // instead of inherited.
                              style: LocketTypography.bodyLarge.copyWith(
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: LocketSpacing.md),
            Row(
              children: [
                Text(
                  '${AppStrings.t('syncLastSync', locale)}: ',
                  style: LocketTypography.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  _formatLastSync(controller.lastSyncMs),
                  style: LocketTypography.bodyMedium.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            // Last-run counter (R-102): what the last successful run
            // actually sent and received, so a silent no-op sync is
            // visible on the page instead of only through a manual
            // server check. Numbers follow the locale's digits.
            const SizedBox(height: LocketSpacing.sm),
            Row(
              children: [
                Text(
                  '${AppStrings.t('syncSent', locale)}: ',
                  style: LocketTypography.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  formatNumber(controller.lastPushed, locale),
                  style: LocketTypography.bodyMedium.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: LocketSpacing.lg),
                Text(
                  '${AppStrings.t('syncReceived', locale)}: ',
                  style: LocketTypography.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  formatNumber(controller.lastReceived, locale),
                  style: LocketTypography.bodyMedium.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            if (controller.realtimeState != RealtimeState.disconnected) ...[
              const SizedBox(height: LocketSpacing.sm),
              Row(
                children: [
                  Text(
                    '${AppStrings.t('syncRealtime', locale)}: ',
                    style: LocketTypography.bodyMedium.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  // U-N11: every realtime state gets the pill, not
                  // only "connected" — the states that need attention
                  // are the quiet ones. BOLD (R-093): the pill takes
                  // the state's semantic colour (live green, amber
                  // while connecting, red offline) instead of the
                  // neutral Design System pill — the text still
                  // carries the meaning, never the colour alone.
                  _SyncStatusPill(
                    label: _realtimeLabel(controller.realtimeState, locale),
                    state: controller.realtimeState,
                  ),
                ],
              ),
            ],
            const SizedBox(height: LocketSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: LocketPrimaryButton(
                    label: AppStrings.t(
                      controller.syncing ? 'syncRunning' : 'syncNow',
                      locale,
                    ),
                    icon: controller.syncing ? null : Icons.sync,
                    expanded: true,
                    rounded: true,
                    onPressed: controller.syncing
                        ? null
                        : controller.synchronize,
                  ),
                ),
                // U-S11: visible progress while syncing — the button
                // label changing was the only feedback.
                if (controller.syncing) ...[
                  const SizedBox(width: LocketSpacing.md),
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ],
                const SizedBox(width: LocketSpacing.md),
                // U-S11: sign-out is a labelled button, not an
                // icon-only action with only a tooltip.
                LocketSecondaryButton(
                  label: AppStrings.t('syncSignOut', locale),
                  icon: Icons.logout,
                  onPressed:
                      controller.syncing ? null : controller.signOut,
                ),
              ],
            ),
          ],
        ),
    );
  }

  Widget _authForm(LocketColorScheme scheme, SyncController controller,
      String locale) {
    return LocketCard(
      child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // C-S04: Design System inputs instead of raw TextFormFields.
              LocketTextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                enableSuggestions: false,
                // Email addresses are LTR even in the Persian layout.
                textDirection: TextDirection.ltr,
                label: AppStrings.t('syncEmail', locale),
                prefixIcon: const Icon(Icons.alternate_email),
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
              const SizedBox(height: LocketSpacing.md),
              LocketTextField(
                controller: _password,
                obscureText: _obscurePassword,
                label: AppStrings.t('syncPassword', locale),
                prefixIcon: const Icon(Icons.password),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  tooltip: _obscurePassword
                      ? AppStrings.t('showPassword', locale)
                      : AppStrings.t('hidePassword', locale),
                  onPressed: () {
                    setState(() {
                      _obscurePassword = !_obscurePassword;
                    });
                  },
                ),
                validator: (value) {
                  if ((value ?? '').length < 6) {
                    return AppStrings.t('syncPasswordTooShort', locale);
                  }
                  return null;
                },
              ),
              if (_formError != null) ...[
                const SizedBox(height: LocketSpacing.md),
                LocketBanner(
                  message: _formError!,
                  severity: LocketSeverity.error,
                ),
              ],
              const SizedBox(height: LocketSpacing.lg),
              LocketPrimaryButton(
                label: AppStrings.t(
                  _signUpMode ? 'syncSignUp' : 'syncSignIn',
                  locale,
                ),
                expanded: true,
                rounded: true,
                onPressed: _submitting ? null : _submit,
              ),
              const SizedBox(height: LocketSpacing.sm),
              // R-097: the mode toggle. The link text names the
              // other mode, so the button above it always says what
              // the tap will do. L-6 (D-157): the tappable part now
              // LOOKS tappable — the line is rendered in the link
              // token (the accent is reserved for exactly this: links,
              // D-156), instead of a uniform neutral sentence.
              Center(
                child: LocketTextButton(
                  label: AppStrings.t(
                    _signUpMode ? 'syncHaveAccount' : 'syncNoAccount',
                    locale,
                  ),
                  foregroundColor: scheme.link,
                  onPressed: _submitting ? null : _toggleMode,
                ),
              ),
            ],
          ),
        ),
    );
  }
}

/// The realtime status as a vivid pill (BOLD, R-093): the pill takes
/// the state's semantic container — live green, amber while
/// connecting, red offline — with the matching on-container text and
/// dot. The text always states the state; the colour only reinforces
/// it. Every pair clears 4.5:1 in both themes (light 4.58 / 6.19 /
/// 5.11:1, dark 7.62 / 7.97 / 5.59:1).
class _SyncStatusPill extends StatelessWidget {
  const _SyncStatusPill({required this.label, required this.state});

  final String label;
  final RealtimeState state;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final SemanticColors semantic;
    switch (state) {
      case RealtimeState.connected:
        semantic = colors.success;
      case RealtimeState.connecting:
        semantic = colors.warning;
      case RealtimeState.offline:
      case RealtimeState.disconnected:
        semantic = colors.error;
    }
    return Container(
      decoration: BoxDecoration(
        color: semantic.container,
        borderRadius: BorderRadius.circular(LocketRadii.full),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: LocketSpacing.md,
        vertical: LocketSpacing.xs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: semantic.onContainer,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: LocketSpacing.xs),
          Text(
            label,
            style: LocketTypography.labelMedium.copyWith(
              color: semantic.onContainer,
            ),
          ),
        ],
      ),
    );
  }
}
