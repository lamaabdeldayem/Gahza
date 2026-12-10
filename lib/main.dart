// lib/main.dart

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'firebase_options.dart';
import 'providers/session_provider.dart';
import 'providers/settings_provider.dart';
import 'services/auth_service.dart';
import 'services/local_store.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await FirebaseAppCheck.instance.activate(
    // Register the debug token from Android logs in Firebase Console while
    // testing; release builds use Play Integrity instead.
    providerAndroid: kDebugMode
        ? const AndroidDebugProvider()
        : const AndroidPlayIntegrityProvider(),
  );
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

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
