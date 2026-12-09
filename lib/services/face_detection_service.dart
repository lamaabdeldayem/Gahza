import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image_picker/image_picker.dart';

enum FaceCheckStatus { noFace, oneFace, multipleFaces, invalidImage }

class FaceCheckResult {
  const FaceCheckResult(this.status, this.faceCount);
  final FaceCheckStatus status;
  final int faceCount;
  bool get canContinue => status != FaceCheckStatus.invalidImage;
  String get message => switch (status) {
    FaceCheckStatus.noFace =>
      'No face detected. You can continue for a hairstyle reference.',
    FaceCheckStatus.oneFace => 'One face detected.',
    FaceCheckStatus.multipleFaces =>
      'Multiple faces detected. One face gives the best AI result.',
    FaceCheckStatus.invalidImage =>
      'This image could not be read. Choose another photo.',
  };
}

class FaceDetectionService {
  Future<FaceCheckResult> check(XFile image) async {
    final detector = FaceDetector(
      options: FaceDetectorOptions(
        enableContours: false,
        enableLandmarks: false,
        enableClassification: false,
        enableTracking: false,
        performanceMode: FaceDetectorMode.fast,
      ),
    );
    try {
      final faces = await detector.processImage(
        InputImage.fromFilePath(image.path),
      );
      return FaceCheckResult(
        faces.isEmpty
            ? FaceCheckStatus.noFace
            : faces.length == 1
            ? FaceCheckStatus.oneFace
            : FaceCheckStatus.multipleFaces,
        faces.length,
      );
    } catch (_) {
      return const FaceCheckResult(FaceCheckStatus.invalidImage, 0);
    } finally {
      await detector.close();
    }
  }
}
