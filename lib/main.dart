import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:material_ui/material_ui.dart';

import 'app_shell.dart';
import 'core/l10n/app_strings.dart';
import 'core/storage/local_store.dart';
import 'core/utils/balance_visibility.dart';
import 'core/security/flag_secure.dart';
import 'core/sync/supabase_transport.dart';
import 'core/sync/sync_controller.dart';
import 'core/design_system/design_system.dart';
import 'features/daftarche/secret_vault.dart';
import 'features/notifications/background.dart';
import 'features/notifications/notification_service.dart' as notifications;
import 'features/reminders/dues.dart';

/// SharedPreferences key for the saved locale choice (R-055). The
/// language toggle writes here so a cold start restores the last
/// choice instead of falling back to English.
const String _savedLocaleKey = 'locale';

/// SharedPreferences key for the saved theme choice (R-061). The
/// theme switch in Settings writes here so a cold start restores the
/// last choice instead of following the system theme.
const String _savedThemeModeKey = 'themeMode';

/// The theme choice saved under [_savedThemeModeKey]: 'dark', 'light',
/// or anything else (including a missing value) meaning "follow the
/// system theme", which is the behaviour before the switch existed.
ThemeMode themeModeFromSaved(String? saved) {
  if (saved == 'dark') {
    return ThemeMode.dark;
  }
  if (saved == 'light') {
    return ThemeMode.light;
  }
  return ThemeMode.system;
}

/// The value stored for a [ThemeMode] choice: 'dark' or 'light'.
/// ThemeMode.system is never stored; it is the absence of a choice.
String themeModeToSaved(ThemeMode mode) {
  // U-S3: 'system' round-trips instead of collapsing to 'light', so
  // "follow system theme" survives a restart.
  return switch (mode) {
    ThemeMode.dark => 'dark',
    ThemeMode.light => 'light',
    ThemeMode.system => 'system',
  };
}

/// The longest one first-frame read may take before the app paints
/// without it (R-143, D-161). The JsonStore vault read is bounded at
/// two seconds already; this is the outer bound for every other
/// platform call on the path to the first frame.
const Duration firstFrameStepTimeout = Duration(seconds: 3);

/// Runs one piece of startup work so that it can never keep the app
/// from painting (R-143, D-161): a throw or a hang longer than
/// [timeout] yields [fallback] instead. A step that finishes late
/// still finishes; only the wait for it is abandoned.
Future<T> guardedStartupStep<T>(
  String name,
  Future<T> Function() step, {
  required T fallback,
  Duration timeout = firstFrameStepTimeout,
}) async {
  try {
    return await step().timeout(timeout);
  } catch (error) {
    debugPrint('Locket startup: "$name" skipped: $error');
    return fallback;
  }
}

/// One piece of startup work that runs after the first frame
/// (R-143, D-161).
class StartupStep {
  const StartupStep(this.name, this.run);

  final String name;
  final Future<void> Function() run;
}

/// Runs [steps] one after another, in order, after the first frame.
/// A step that throws is logged and skipped; the next step still
/// runs. There is no timeout here on purpose: the order matters (the
/// reschedule must not race the Paid-action drain) and the UI is
/// already on screen, so a slow step only delays its own effect.
Future<void> runDeferredStartup(List<StartupStep> steps) async {
  for (final step in steps) {
    try {
      await step.run();
    } catch (error) {
      debugPrint('Locket startup: "${step.name}" failed: $error');
    }
  }
}

/// The notification start-up work (R-113/R-128), deferred until the
/// first frame is on screen (R-143, D-161). Same order as before:
/// plugin + channels, tap routing, the app-start reschedule (the
/// post-reboot and post-update fallback, R-128), the queued Paid
/// actions from a terminated state, then the workmanager sweep that
/// covers the days the app never opens. Windows has no
/// notifications and every call inside is a no-op there.
List<StartupStep> notificationStartupSteps() {
  return [
    StartupStep('notifications.initialize', notifications.initialize),
    StartupStep('notifications.setForegroundRouter', () async {
      notifications.setForegroundRouter(
        onNavigateToTab: (index) => AppShell.tabSwitchHook?.call(index),
        markPaid: (dueId) async {
          final due = await DuesStore().markPaid(dueId);
          await notifications.cancelDueReminders(due);
        },
        snooze: (dueId) => notifications.snoozeDue(dueId),
      );
    }),
    StartupStep(
      'notifications.rescheduleAll',
      () => notifications.rescheduleAll(),
    ),
    StartupStep(
      'notifications.drainPaidActions',
      () => notifications.drainPaidActions(),
    ),
    StartupStep('registerBackgroundSweep', registerBackgroundSweep),
  ];
}

Future<void> main() => startLocket();

/// The launch path (R-143, D-161). Only the state the first frame
/// needs is awaited before runApp, and every read is bounded by
/// [guardedStartupStep]: the saved locale and theme (R-055/R-061, so
/// the app never paints once in English or the wrong theme), the
/// balance-hide choice (R-122) and FLAG_SECURE (R-130). Everything
/// else runs after the first frame through [runDeferredStartup].
/// No startup failure or hang can leave the window black again.
///
/// The parameters exist for the regression tests; production passes
/// none of them.
@visibleForTesting
Future<void> startLocket({
  Future<String?> Function(String key)? readString,
  Future<void> Function()? loadBalanceVisibility,
  Future<void> Function()? loadFlagSecure,
  List<StartupStep>? deferredSteps,
  Duration stepTimeout = firstFrameStepTimeout,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final read = readString ?? (key) => JsonStore().loadString(key);
  final savedLocale = await guardedStartupStep<String?>(
    'load locale',
    () => read(_savedLocaleKey),
    fallback: null,
    timeout: stepTimeout,
  );
  final savedThemeMode = await guardedStartupStep<String?>(
    'load theme',
    () => read(_savedThemeModeKey),
    fallback: null,
    timeout: stepTimeout,
  );
  // A late finish still updates the notifiers, so a slow read only
  // delays hiding the amounts or securing the window, never loses it.
  await guardedStartupStep<void>(
    'load balance visibility',
    loadBalanceVisibility ?? BalanceVisibility.load,
    fallback: null,
    timeout: stepTimeout,
  );
  await guardedStartupStep<void>(
    'load FLAG_SECURE',
    loadFlagSecure ?? FlagSecure.load,
    fallback: null,
    timeout: stepTimeout,
  );
  runApp(MyApp(
    initialLocale: savedLocale,
    initialThemeMode: themeModeFromSaved(savedThemeMode),
  ));
  await guardedStartupStep<void>(
    'first frame',
    () => WidgetsBinding.instance.endOfFrame,
    fallback: null,
    timeout: stepTimeout,
  );
  await runDeferredStartup(deferredSteps ?? notificationStartupSteps());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.initialLocale, this.initialThemeMode});

  /// Locale restored before the first frame, or null when nothing was
  /// saved yet; the state defaults to English then.
  final String? initialLocale;

  /// Theme restored before the first frame, or null when nothing was
  /// saved yet; the state defaults to following the system theme then.
  final ThemeMode? initialThemeMode;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  late String _locale;
  late ThemeMode _themeMode;
  final JsonStore _store = JsonStore();

  /// The sync controller exists only when the build carries a Supabase
  /// configuration (--dart-define). Without it the app works fully
  /// offline and the sync page explains the situation (R-026).
  SyncController? _syncController;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialLocale;
    _locale = initial == 'fa' || initial == 'en' ? initial! : 'en';
    _themeMode = widget.initialThemeMode ?? ThemeMode.system;
    final config = SyncConfig.fromEnvironment();
    if (config.isConfigured) {
      final transport = SupabaseSyncTransport(config: config);
      _syncController = SyncController(
        transport: transport,
        backend: JsonStore(),
        realtimeSource: transport.realtimeSource,
        // The real secret vault (R-070): without it the engine could
        // not sync Authenticator secrets or Notebook secret values.
        vault: SecureSecretVault(),
      );
      // First sign-in state check plus one initial sync; failures are
      // shown in the sync page, never as a crash.
      _syncController!.initialize();
    }
  }

  @override
  void dispose() {
    _syncController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // U-S14: clamp the system text scale (0.8x–1.3x). At 200% the
      // segmented labels, navigation labels, keypad digits and list
      // rows had no overflow protection and could clip.
      builder: (context, child) => MediaQuery.withClampedTextScaling(
        minScaleFactor: 0.8,
        maxScaleFactor: 1.3,
        child: child!,
      ),
      title: AppStrings.t('appTitle', _locale),
      theme: LocketTheme.lightTheme,
      darkTheme: LocketTheme.darkTheme,
      themeMode: _themeMode,
      locale: Locale(_locale),
      supportedLocales: const [
        Locale('en'),
        Locale('fa'),
      ],
      localeResolutionCallback: (locale, supportedLocales) {
        if (locale != null) {
          for (final supported in supportedLocales) {
            if (supported.languageCode == locale.languageCode) {
              return supported;
            }
          }
        }
        return const Locale('en');
      },
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: AppShell(
        locale: _locale,
        onLocaleChanged: (locale) {
          setState(() {
            _locale = locale;
          });
          // Best effort: a failed write only means the next cold start
          // falls back to English; the in-memory locale is unaffected.
          _store.saveString(_savedLocaleKey, locale);
        },
        themeMode: _themeMode,
        onThemeModeChanged: (mode) {
          setState(() {
            _themeMode = mode;
          });
          // Best effort, same as the locale above: a failed write
          // only means the next cold start follows the system theme.
          _store.saveString(_savedThemeModeKey, themeModeToSaved(mode));
        },
        syncController: _syncController,
      ),
    );
  }
}
