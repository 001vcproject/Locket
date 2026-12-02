import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:material_ui/material_ui.dart';

import 'app_shell.dart';
import 'core/l10n/app_strings.dart';
import 'core/storage/local_store.dart';
import 'core/sync/supabase_transport.dart';
import 'core/sync/sync_controller.dart';
import 'core/theme/app_theme.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  String _locale = 'en';

  /// The sync controller exists only when the build carries a Supabase
  /// configuration (--dart-define). Without it the app works fully
  /// offline and the sync page explains the situation (R-026).
  SyncController? _syncController;

  @override
  void initState() {
    super.initState();
    final config = SyncConfig.fromEnvironment();
    if (config.isConfigured) {
      final transport = SupabaseSyncTransport(config: config);
      _syncController = SyncController(
        transport: transport,
        backend: JsonStore(),
        realtimeSource: transport.realtimeSource,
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
      title: AppStrings.t('appTitle', _locale),
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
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
        },
        syncController: _syncController,
      ),
    );
  }
}
