// lib/main.dart

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/firebase_environment.dart';
import 'firebase_options.dart';
import 'providers/session_provider.dart';
import 'providers/settings_provider.dart';
import 'services/auth_service.dart';
import 'services/local_store.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (FirebaseEnvironment.useEmulators) return;

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize either local or cloud Firebase.
  await FirebaseEnvironment.initialize();

  if (!FirebaseEnvironment.useEmulators && !kIsWeb) {
    await FirebaseAppCheck.instance.activate(
      providerAndroid: kDebugMode
          ? const AndroidDebugProvider()
          : const AndroidPlayIntegrityProvider(),
    );
  }

  // Cloud Messaging is not part of local emulator testing, and background
  // handling exists on Android/iOS only (not web).
  if (!FirebaseEnvironment.useEmulators && !kIsWeb) {
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  await LocalStore.init();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SettingsProvider()),

        StreamProvider<User?>(
          create: (_) => AuthService.authChanges(),
          initialData: FirebaseAuth.instance.currentUser,
          lazy: false,
          catchError: (_, error) {
            debugPrint('Authentication stream error: $error');

            return FirebaseAuth.instance.currentUser;
          },
        ),

        ChangeNotifierProvider(create: (_) => SessionProvider()),
      ],

      child: const ZaffaApp(),
    ),
  );
}
