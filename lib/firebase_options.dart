// PLACEHOLDER – this file is replaced when you run:
//
//   flutterfire configure --project=<your-firebase-project-id>
//
// (see SETUP.md, step 4). Until then the app cannot start.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform => throw UnsupportedError(
        'Firebase is not configured yet. Run `flutterfire configure` '
        '(SETUP.md step 4) to generate lib/firebase_options.dart.',
      );
}
