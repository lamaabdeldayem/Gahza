// lib/features/common/photo_picker.dart
//
// Camera or gallery (requirement G). Returns null if the user cancels.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:geolocator/geolocator.dart' show Geolocator;
import 'package:image_picker/image_picker.dart';

import 'dart:io';

import '../../core/l10n.dart';
import '../../core/widgets.dart';
import '../../services/storage_service.dart';

Future<XFile?> pickPhoto(BuildContext context, {double maxWidth = 1600}) async {
  // The web has no separate camera option: the browser's file dialog
  // already offers the camera on phones.
  final source = kIsWeb ? ImageSource.gallery : await showModalBottomSheet<ImageSource>(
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
  if (source == null || !context.mounted) return null;
  return pickPhotoFrom(context, source, maxWidth: maxWidth);
}

/// Camera or gallery without the chooser sheet, with friendly errors.
Future<XFile?> pickPhotoFrom(BuildContext context, ImageSource source, {double maxWidth = 1600}) async {
  try {
    return await StorageService.pick(source, maxWidth: maxWidth);
  } on PlatformException catch (e) {
    if (!context.mounted) return null;
    // No camera on this device (e.g. the iOS simulator): use the gallery.
    if (source == ImageSource.camera && e.code == 'no_available_camera') {
      showSnack(context, context.trRead(
        "This device has no camera, so let's pick from your gallery.",
        'الجهاز ده مفيهوش كاميرا، هنختار من المعرض.',
      ));
      return _pickQuietly(ImageSource.gallery, maxWidth);
    }
    // Camera or photos switched off for Gahza: only Settings can turn it on.
    if (e.code == 'camera_access_denied' || e.code == 'photo_access_denied') {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(context.trRead(
            'Gahza needs permission for this. You can allow it in Settings.',
            'جاهزة محتاجة إذن للحاجة دي. تقدري تسمحي بيها من الإعدادات.',
          )),
          action: SnackBarAction(
            label: context.trRead('Settings', 'الإعدادات'),
            onPressed: () => Geolocator.openAppSettings(),
          ),
        ));
      return null;
    }
    _couldNotOpen(context, source);
    return null;
  } catch (_) {
    if (context.mounted) _couldNotOpen(context, source);
    return null;
  }
}

Future<XFile?> _pickQuietly(ImageSource source, double maxWidth) async {
  try {
    return await StorageService.pick(source, maxWidth: maxWidth);
  } catch (_) {
    return null;
  }
}

void _couldNotOpen(BuildContext context, ImageSource source) {
  showSnack(
    context,
    context.trRead('Could not open the ${source == ImageSource.camera ? 'camera' : 'gallery'}',
        'مقدرناش نفتح ${source == ImageSource.camera ? 'الكاميرا' : 'المعرض'}'),
    error: true,
  );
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
