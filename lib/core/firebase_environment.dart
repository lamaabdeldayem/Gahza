// lib/core/firebase_environment.dart

import 'package:cloud_firestore/cloud_firestore.dart';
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

      FirebaseFirestore.instance.useFirestoreEmulator(emulatorHost, 8080);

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
      debugPrint('Firestore: 8080');
      debugPrint('Storage: 9199');
      debugPrint('====================================');
    } else {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );

      debugPrint('====================================');
      debugPrint('ZAFFA: CLOUD FIREBASE MODE');
      debugPrint('Project: ${Firebase.app().options.projectId}');
      debugPrint('====================================');
    }
  }
}
