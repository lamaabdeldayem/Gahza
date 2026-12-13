import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Initializes the isolated Firebase app used only by Firebase AI Logic.
///
/// The default Firebase app remains responsible for authentication, Firestore,
/// Storage, notifications and Cloud Functions. This initializer fails closed
/// when the secondary app is not configured for this Android package.
class AiFirebaseApp {
  AiFirebaseApp._();

  static const name = 'gahzaAiTest';
  static const expectedAndroidPackage = 'com.zaffa.zaffa';

  // Metadata verified from google-services-ai.json for the secondary app.
  static const projectId = 'gahza-ai-test';
  static const messagingSenderId = '932414813247';
  static const appId = '1:932414813247:android:4cf35976c696df8c76348a';
  static const configuredAndroidPackage = 'com.zaffa.zaffa';

  static const _apiKey = String.fromEnvironment('GAHZA_AI_API_KEY');

  static FirebaseApp? _app;
  static Future<FirebaseApp?>? _initialization;

  static Future<FirebaseApp?> initialize() {
    return _initialization ??= _initialize();
  }

  static Future<FirebaseApp?> _initialize() async {
    if (kIsWeb || configuredAndroidPackage != expectedAndroidPackage) {
      _logUnavailable(
        configuredAndroidPackage != expectedAndroidPackage
            ? 'secondary Android app package does not match Zaffa'
            : 'secondary Android app is not configured for web',
      );
      return null;
    }
    if (_apiKey.isEmpty) {
      _logUnavailable('GAHZA_AI_API_KEY was not provided');
      return null;
    }

    try {
      try {
        _app = await Firebase.initializeApp(
          name: name,
          options: const FirebaseOptions(
            apiKey: String.fromEnvironment('GAHZA_AI_API_KEY'),
            appId: appId,
            messagingSenderId: messagingSenderId,
            projectId: projectId,
          ),
        );
      } on FirebaseException catch (error) {
        if (error.code != 'duplicate-app') rethrow;
        _app = Firebase.app(name);
      }

      final appCheck = FirebaseAppCheck.instanceFor(app: _app!);
      await appCheck.activate(
        providerAndroid: kDebugMode
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
      );
      debugPrint('[Gemini] secondary Firebase project=$projectId');
      return _app;
    } catch (error) {
      _logFailure('initialization', error);
      return null;
    }
  }

  static void _logFailure(String phase, Object error) {
    if (kDebugMode) {
      debugPrint(
        '[Gemini] secondary Firebase initialization failed '
        'phase=$phase type=${error.runtimeType} details=${_sanitize(error)}',
      );
    }
  }

  static String _sanitize(Object error) => error
      .toString()
      .replaceAll(RegExp(r'AIza[\w-]{20,}'), '[redacted-api-key]')
      .replaceAll(
        RegExp(r'Bearer\s+\S+', caseSensitive: false),
        'Bearer [redacted]',
      )
      .replaceAll(
        RegExp(r'(token|key|api_key)=([^\s&]+)', caseSensitive: false),
        r'\1=[redacted]',
      )
      .replaceAll(RegExp(r'eyJ[\w-]+\.[\w-]+\.[\w-]+'), '[redacted-token]');

  static void _logUnavailable(String reason) {
    if (kDebugMode) {
      debugPrint('[Gemini] secondary Firebase unavailable: $reason');
    }
  }
}
