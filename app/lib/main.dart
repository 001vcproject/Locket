import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;

import 'core/sample_settings.dart';
import 'core/theme.dart';
import 'features/lock.dart';
import 'ui/components.dart';

void main() => runApp(const LocketApp());

class _EscapeIntent extends Intent {
  const _EscapeIntent();
}

class LocketApp extends StatefulWidget {
  const LocketApp({super.key});

  @override
  State<LocketApp> createState() => _LocketAppState();
}

class _LocketAppState extends State<LocketApp> {
  // Instance key, not static: a static key kept the old Navigator
  // stack alive when the app widget was replaced (audit harness).
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Locket',
      debugShowCheckedModeBanner: false,
      theme: locketTheme(),
      themeMode: ThemeMode.light, // Light only, no switcher (R-004).
      locale: const Locale('fa', 'IR'),
      supportedLocales: const [Locale('fa', 'IR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      // Reduce motion (Settings, design system 6.2): the toggle
      // used to change nothing (audit). System accessible
      // navigation counts as reduced motion too (6.2); it was
      // ignored, so animations ran for screen-reader users (audit).
      builder: (context, child) => ValueListenableBuilder<bool>(
        valueListenable: sampleReduceMotion,
        builder: (context, reduce, _) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              disableAnimations:
                  media.disableAnimations ||
                  media.accessibleNavigation ||
                  reduce,
            ),
            // Esc goes back on Windows (design system 10); pushed
            // pages ignored it, only sheets closed (audit). A sheet
            // still handles Esc itself first (its own shortcut is
            // closer), so this pops the page under it only when no
            // sheet is open. On the shell maybePop respects the
            // tab PopScope instead of leaving the app.
            child: Shortcuts(
              shortcuts: const {
                SingleActivator(LogicalKeyboardKey.escape): _EscapeIntent(),
              },
              child: Actions(
                actions: {
                  _EscapeIntent: CallbackAction<_EscapeIntent>(
                    onInvoke: (_) {
                      _navigatorKey.currentState?.maybePop();
                      return null;
                    },
                  ),
                },
                child: AmbientBackground(child: child!),
              ),
            ),
          );
        },
      ),
      home: const PinLockPage(),
    );
  }
}
