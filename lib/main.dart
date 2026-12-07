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

Future<void> main() async {
  // The saved locale is read before the first frame, so the app never
  // paints once in English and then flips to the saved language. A
  // missing or unreadable value falls back to English.
  WidgetsFlutterBinding.ensureInitialized();
  final savedLocale = await JsonStore().loadString(_savedLocaleKey);
  final savedThemeMode = await JsonStore().loadString(_savedThemeModeKey);
  // Balance-hide (R-122): restored before the first frame like the
  // locale and the theme, so the first paint never flashes amounts
  // the owner chose to hide.
  await BalanceVisibility.load();
  // FLAG_SECURE (R-130): applied before the first frame when the
  // owner turned it on, so a cold open is never unprotected.
  await FlagSecure.load();
  // Notifications (R-113/R-128, Phase 3): plugin + channels + the
  // app-start reschedule. The reschedule on every start is the
  // reliable post-reboot and post-update fallback (R-128); the
  // workmanager sweep covers the days the app never opens. Windows
  // has no notifications and every call inside is a no-op there.
  await notifications.initialize();
  // R-113 tap routing (Phase 4): taps land on the tab that owns the
  // content, and the Paid / Snooze action buttons reuse the app's
  // own mark-as-paid path (R-126). The queued intents collected
  // while the app was dead are drained after the reschedule, so a
  // Paid tap from a terminated state applies on the next open.
  notifications.setForegroundRouter(
    onNavigateToTab: (index) => AppShell.tabSwitchHook?.call(index),
    markPaid: (dueId) async {
      final due = await DuesStore().markPaid(dueId);
      await notifications.cancelDueReminders(due);
    },
    snooze: (dueId) => notifications.snoozeDue(dueId),
  );
  await notifications.rescheduleAll();
  await notifications.drainPaidActions();
  await registerBackgroundSweep();
  runApp(MyApp(
    initialLocale: savedLocale,
    initialThemeMode: themeModeFromSaved(savedThemeMode),
  ));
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
