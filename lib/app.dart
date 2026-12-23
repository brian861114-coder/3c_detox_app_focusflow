import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'providers/block_list_provider.dart';
import 'providers/focus_provider.dart';
import 'providers/language_provider.dart';
import 'providers/lock_provider.dart';
import 'providers/music_provider.dart';
import 'providers/schedule_provider.dart';
import 'screens/app_shell.dart';
import 'theme/app_theme.dart';
import 'widgets/blocking_coordinator.dart';
import 'widgets/clock_guard.dart';

/// App state plus the app itself.
class FocusFlowRoot extends StatelessWidget {
  const FocusFlowRoot({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => LanguageProvider()),
        ChangeNotifierProvider(create: (_) => ScheduleProvider()),
        ChangeNotifierProvider(create: (_) => BlockListProvider()),
        ChangeNotifierProvider(create: (_) => MusicProvider()),
        ChangeNotifierProvider(create: (_) => LockProvider()),
        ChangeNotifierProvider(
          create: (context) => FocusProvider(blockLists: context.read(), music: context.read()),
        ),
      ],
      child: const BlockingCoordinator(child: FocusFlowApp()),
    );
  }
}

class FocusFlowApp extends StatelessWidget {
  const FocusFlowApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'focus_on',
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      locale: context.select((LanguageProvider p) => p.locale),
      supportedLocales: const [
        Locale('en'),
        Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant', countryCode: 'TW'),
        Locale('ja'),
      ],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (_, child) => ClockGuard(child: child!),
      home: const AppShell(),
    );
  }
}
