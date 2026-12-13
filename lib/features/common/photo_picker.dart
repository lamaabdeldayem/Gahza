// lib/features/common/photo_picker.dart
//
// Camera or gallery (requirement G). Returns null if the user cancels.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'dart:io';

import '../../core/l10n.dart';
import '../../core/widgets.dart';
import '../../services/storage_service.dart';

Future<XFile?> pickPhoto(BuildContext context, {double maxWidth = 1600}) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: Text(ctx.tr('Take a photo', 'صوّري')),
            onTap: () => Navigator.pop(ctx, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(ctx.tr('Choose from gallery', 'اختاري من المعرض')),
            onTap: () => Navigator.pop(ctx, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );
  if (source == null) return null;
  try {
    return await StorageService.pick(source, maxWidth: maxWidth);
  } catch (e) {
    if (context.mounted) {
      showSnack(
        context,
        context.trRead('Could not open the ${source == ImageSource.camera ? 'camera' : 'gallery'}',
            'مقدرناش نفتح ${source == ImageSource.camera ? 'الكاميرا' : 'المعرض'}'),
        error: true,
      );
    }
    return null;
  }
}

/// Full-screen zoomable photo.
void openPhoto(BuildContext context, String url, {String? caption}) {
  Navigator.of(context).push(MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: caption == null ? null : Text(caption, style: const TextStyle(color: Colors.white, fontSize: 14)),
      ),
      body: InteractiveViewer(
        minScale: 1,
        maxScale: 5,
        child: Center(child: Image.network(url, fit: BoxFit.contain)),
      ),
    ),
  ));
}

/// Preview of a photo the user just picked. On the web image_picker gives a
/// blob: URL instead of a file path.
class PickedImage extends StatelessWidget {
  const PickedImage(this.path, {super.key, this.width, this.height, this.fit = BoxFit.cover});
  final String path;
  final double? width;
  final double? height;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => kIsWeb
      ? Image.network(path, width: width, height: height, fit: fit)
      : Image.file(File(path), width: width, height: height, fit: fit);
}
