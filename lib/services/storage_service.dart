// lib/services/storage_service.dart

import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;

class StorageService {
  StorageService._();

  static final _picker = ImagePicker();

  static const int maxAvatarBytes = 5 * 1024 * 1024;

  // ==========================================
  // PICK IMAGE FROM CAMERA OR GALLERY
  // ==========================================

  static Future<XFile?> pick(ImageSource source, {double maxWidth = 1600}) =>
      _picker.pickImage(source: source, maxWidth: maxWidth, imageQuality: 82);

  // ==========================================
  // GENERAL IMAGE UPLOAD
  // Keep this method for other team members.
  // ==========================================

  static Future<String> upload(XFile file, String folder) async {
    final originalBytes = await file.readAsBytes();

    if (originalBytes.isEmpty) {
      throw ArgumentError('Please select a valid image.');
    }

    final decoded = img.decodeImage(originalBytes);

    if (decoded == null) {
      throw ArgumentError('Unsupported image format.');
    }

    var image = img.bakeOrientation(decoded);

    // Preserve more detail for portfolio
    // and reference images than for avatars.
    if (image.width > 1600 || image.height > 1600) {
      if (image.width >= image.height) {
        image = img.copyResize(image, width: 1600);
      } else {
        image = img.copyResize(image, height: 1600);
      }
    }

    var bytes = img.encodeJpg(image, quality: 85);

    if (bytes.length >= maxAvatarBytes) {
      bytes = img.encodeJpg(image, quality: 65);
    }

    if (bytes.length >= maxAvatarBytes) {
      throw ArgumentError('Image must be smaller than 5 MB.');
    }

    final name = '${DateTime.now().millisecondsSinceEpoch}.jpg';

    final ref = FirebaseStorage.instance.ref('$folder/$name');

    await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));

    return ref.getDownloadURL();
  }

  // ==========================================
  // PREPARE AND COMPRESS PROFILE IMAGE
  // Can be tested without Firebase.
  // ==========================================

  static Uint8List prepareAvatar(Uint8List originalBytes) {
    // Reject empty image data.
    if (originalBytes.isEmpty) {
      throw ArgumentError('Please select a supported image.');
    }

    // Decode the original image.
    final decoded = img.decodeImage(originalBytes);

    if (decoded == null) {
      throw ArgumentError('Please select a supported image.');
    }

    // Correct image orientation.
    var image = img.bakeOrientation(decoded);

    // Resize to a maximum of 800 x 800 pixels
    // while maintaining the original aspect ratio.
    if (image.width > 800 || image.height > 800) {
      if (image.width >= image.height) {
        image = img.copyResize(image, width: 800);
      } else {
        image = img.copyResize(image, height: 800);
      }
    }

    // Convert the image to compressed JPEG.
    final compressedBytes = img.encodeJpg(image, quality: 80);

    // Check the maximum allowed file size.
    if (compressedBytes.length >= maxAvatarBytes) {
      throw ArgumentError('Profile picture must be smaller than 5 MB.');
    }

    return compressedBytes;
  }

  // ==========================================
  // UPLOAD PROFILE PICTURE
  // ==========================================

  static Future<String> uploadAvatar(
    XFile file,
    String uid, {
    void Function(double progress)? onProgress,
  }) async {
    if (uid.isEmpty) {
      throw ArgumentError('Invalid user account.');
    }

    // Read the selected image.
    final originalBytes = await file.readAsBytes();

    // Prepare and compress the image.
    final compressedBytes = prepareAvatar(originalBytes);

    // Required Firebase Storage path.
    final ref = FirebaseStorage.instance.ref('users/$uid/avatar.jpg');

    // Start the upload.
    final uploadTask = ref.putData(
      compressedBytes,
      SettableMetadata(contentType: 'image/jpeg'),
    );

    // Monitor upload progress.
    final subscription = uploadTask.snapshotEvents.listen(
      (snapshot) {
        if (snapshot.totalBytes > 0) {
          final progress = snapshot.bytesTransferred / snapshot.totalBytes;

          onProgress?.call(progress.clamp(0.0, 1.0).toDouble());
        }
      },
      onError: (Object _) {
        // Errors are handled by awaiting uploadTask.
      },
    );

    try {
      await uploadTask;

      final url = await ref.getDownloadURL();

      onProgress?.call(1.0);

      return url;
    } finally {
      await subscription.cancel();
    }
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
