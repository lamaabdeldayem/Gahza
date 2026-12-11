import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:zaffa/services/storage_service.dart';

void main() {
  Uint8List createImage(int width, int height) {
    final image = img.Image(width: width, height: height);

    return img.encodePng(image);
  }

  group('Avatar image processing', () {
    test('converts PNG images to JPEG', () {
      final original = createImage(300, 300);

      final result = StorageService.prepareAvatar(original);

      expect(img.decodeJpg(result), isNotNull);
    });

    test('resizes large landscape images', () {
      final original = createImage(1600, 800);

      final result = StorageService.prepareAvatar(original);

      final decoded = img.decodeJpg(result)!;

      expect(decoded.width, 800);
      expect(decoded.height, 400);
    });

    test('resizes large portrait images', () {
      final original = createImage(800, 1600);

      final result = StorageService.prepareAvatar(original);

      final decoded = img.decodeJpg(result)!;

      expect(decoded.width, 400);
      expect(decoded.height, 800);
    });

    test('resizes large square images', () {
      final original = createImage(1200, 1200);

      final result = StorageService.prepareAvatar(original);

      final decoded = img.decodeJpg(result)!;

      expect(decoded.width, 800);
      expect(decoded.height, 800);
    });

    test('does not enlarge small images', () {
      final original = createImage(300, 200);

      final result = StorageService.prepareAvatar(original);

      final decoded = img.decodeJpg(result)!;

      expect(decoded.width, 300);
      expect(decoded.height, 200);
    });

    test('compressed image is smaller than 5 MB', () {
      final original = createImage(1600, 1600);

      final result = StorageService.prepareAvatar(original);

      expect(result.length, lessThan(StorageService.maxAvatarBytes));
    });

    test('rejects invalid image data', () {
      final invalid = Uint8List.fromList([1, 2, 3, 4, 5]);

      expect(() => StorageService.prepareAvatar(invalid), throwsArgumentError);
    });

    test('rejects empty image data', () {
      expect(
        () => StorageService.prepareAvatar(Uint8List(0)),
        throwsArgumentError,
      );
    });
  });
}
