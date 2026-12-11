// lib/services/storage_service.dart
//
// Firebase Storage uploads for profile, portfolio, reference, review and
// chat photos. Uploads the bytes (not a File) so it works on Android and web.
import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';

class StorageService {
  StorageService._();

  static final _picker = ImagePicker();

  /// Opens camera or gallery; returns null if the user cancels.
  static Future<XFile?> pick(ImageSource source, {double maxWidth = 1600}) =>
      _picker.pickImage(source: source, maxWidth: maxWidth, imageQuality: 82);

  /// Uploads [file] to `folder/<timestamp>.jpg` and returns its download URL.
  static Future<String> upload(XFile file, String folder) async {
    final name = '${DateTime.now().millisecondsSinceEpoch}.jpg';
    final ref = FirebaseStorage.instance.ref('$folder/$name');
    await ref.putData(
      await file.readAsBytes(),
      SettableMetadata(contentType: 'image/jpeg'),
    );
    return ref.getDownloadURL();
  }
}
