// lib/app.dart
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/theme.dart';
import 'providers/session_provider.dart';
import 'providers/settings_provider.dart';
import 'router.dart';
import 'services/push_service.dart';

class ZaffaApp extends StatefulWidget {
  const ZaffaApp({super.key});

  @override
  State<ZaffaApp> createState() => _ZaffaAppState();
}

class _ZaffaAppState extends State<ZaffaApp> {
  late final GoRouter _router = buildRouter(context.read<SessionProvider>());

  @override
  void initState() {
    super.initState();
    PushService.init(_router);
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    return MaterialApp.router(
      title: 'Zaffa',
      debugShowCheckedModeBanner: false,
      theme: ZTheme.light(),
      darkTheme: ZTheme.dark(),
      themeMode: settings.themeMode,
      locale: settings.locale,
      supportedLocales: const [Locale('en'), Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: _router,
    );
  }
}
