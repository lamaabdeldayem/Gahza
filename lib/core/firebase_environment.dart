// lib/core/firebase_environment.dart

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../firebase_options.dart';

class FirebaseEnvironment {
  FirebaseEnvironment._();

  static const bool useEmulators = bool.fromEnvironment(
    'USE_FIREBASE_EMULATORS',
    defaultValue: false,
  );

  static const String demoProjectId = 'demo-zaffa';

  /// Firestore emulator port; change with
  /// --dart-define=FIRESTORE_EMULATOR_PORT=8085 when 8080 is taken.
  static const int firestorePort = int.fromEnvironment('FIRESTORE_EMULATOR_PORT', defaultValue: 8080);

  static String get emulatorHost {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return '10.0.2.2';
    }

    return '127.0.0.1';
  }

  static Future<void> initialize() async {
    if (useEmulators) {
      if (kReleaseMode) {
        throw StateError(
          'Firebase emulator mode is not allowed in release builds.',
        );
      }

      await Firebase.initializeApp(demoProjectId: demoProjectId);

      await FirebaseAuth.instance.useAuthEmulator(emulatorHost, 9099);

      FirebaseFirestore.instance.useFirestoreEmulator(emulatorHost, firestorePort);

      FirebaseFirestore.instance.settings = const Settings(
        persistenceEnabled: false,
        sslEnabled: false,
      );

      await FirebaseStorage.instance.useStorageEmulator(emulatorHost, 9199);

      debugPrint('====================================');
      debugPrint('ZAFFA: LOCAL FIREBASE MODE');
      debugPrint('Project: $demoProjectId');
      debugPrint('Host: $emulatorHost');
      debugPrint('Auth: 9099');
      debugPrint('Firestore: $firestorePort');
      debugPrint('Storage: 9199');
      debugPrint('====================================');
    } else {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );

      await _activateAppCheck();

      debugPrint('====================================');
      debugPrint('ZAFFA: CLOUD FIREBASE MODE');
      debugPrint('Project: ${Firebase.app().options.projectId}');
      debugPrint('====================================');
    }
  }

  /// Debug token registered in Firebase Console → App Check → Manage debug
  /// tokens. Pass it with --dart-define=APPCHECK_DEBUG_TOKEN=... (never commit
  /// it). Without it, the SDK prints a new token to the console/Logcat that
  /// has to be registered.
  static const String _appCheckDebugToken = String.fromEnvironment('APPCHECK_DEBUG_TOKEN');

  /// App Check (from Part 3): Firebase AI Logic only answers apps that prove
  /// they are the real Zaffa app. Debug builds use a debug token; release
  /// Android builds use Play Integrity. The web build is only for testing,
  /// so it uses the debug provider too.
  static Future<void> _activateAppCheck() async {
    final token = _appCheckDebugToken.isEmpty ? null : _appCheckDebugToken;
    try {
      if (kIsWeb) {
        // Nothing enforces App Check yet; without a registered debug token
        // the web SDK only fills the console with failed token fetches.
        if (!kDebugMode || token == null) return;
        await FirebaseAppCheck.instance.activate(
          providerWeb: WebDebugProvider(debugToken: token),
        );
      } else {
        await FirebaseAppCheck.instance.activate(
          providerAndroid: kDebugMode
              ? AndroidDebugProvider(debugToken: token)
              : const AndroidPlayIntegrityProvider(),
          providerApple: kDebugMode
              ? AppleDebugProvider(debugToken: token)
              : const AppleDeviceCheckProvider(),
        );
      }
    } catch (e) {
      // The rest of the app works without App Check; only AI calls fail.
      debugPrint('App Check activation failed: $e');
    }
  }
}
