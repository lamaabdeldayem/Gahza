// lib/services/storage_service.dart
//
// Firebase Storage uploads for profile, portfolio, reference, review and
// chat photos.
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
    // putData works on phones and on the web (putFile needs dart:io).
    await ref.putData(
      await file.readAsBytes(),
      SettableMetadata(contentType: 'image/jpeg'),
    );
    return ref.getDownloadURL();
  }

  /// Deletes a file by its download URL; ignores files that are already gone.
  static Future<void> deleteByUrl(String url) async {
    try {
      await FirebaseStorage.instance.refFromURL(url).delete();
    } on FirebaseException catch (e) {
      if (e.code != 'object-not-found') rethrow;
    }
  }
}
