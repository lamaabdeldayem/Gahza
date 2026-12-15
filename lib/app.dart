// lib/app.dart

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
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
  late final SessionProvider _session;

  late final GoRouter _router;

  @override
  void initState() {
    super.initState();

    _session = context.read<SessionProvider>();

    _router = buildRouter(_session);

    unawaited(PushService.init(_router, _session));
  }

  @override
  void dispose() {
    PushService.dispose();

    _router.dispose();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();

    return MaterialApp.router(
      title: 'Gahza',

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

      // Screens read ZColors' neutral tokens, which follow the active theme.
      // Re-key the tree when brightness flips so every screen repaints.
      builder: (context, child) {
        // Dates, prices and numbers follow the app language
        // ("الخميس، ١٧ ديسمبر", "٣٬٥٠٠ ج.م"); see core/l10n.dart.
        Intl.defaultLocale = Localizations.localeOf(context).languageCode;
        final dark = Theme.of(context).brightness == Brightness.dark;
        ZColors.isDark = dark;
        return KeyedSubtree(key: ValueKey(dark), child: child!);
      },

      // No Android "stretch" when a list hits its end.
      scrollBehavior: const _GahzaScrollBehavior(),

      routerConfig: _router,
    );
  }
}

class _GahzaScrollBehavior extends MaterialScrollBehavior {
  const _GahzaScrollBehavior();

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) => child;
}
