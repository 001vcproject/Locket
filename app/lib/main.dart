import 'package:material_ui/material_ui.dart';
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;

import 'core/sample_settings.dart';
import 'core/theme.dart';
import 'features/lock.dart';

void main() => runApp(const LocketApp());

class LocketApp extends StatelessWidget {
  const LocketApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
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
      // used to change nothing (audit).
      builder: (context, child) => ValueListenableBuilder<bool>(
        valueListenable: sampleReduceMotion,
        builder: (context, reduce, _) {
          final media = MediaQuery.of(context);
          return MediaQuery(
            data: media.copyWith(
              disableAnimations: media.disableAnimations || reduce,
            ),
            child: child!,
          );
        },
      ),
      home: const PinLockPage(),
    );
  }
}
