import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../core/constants.dart';
import '../../../core/privacy/ai_privacy.dart';
import '../../../core/widgets.dart';
import '../../../models/artist.dart';
import '../../../services/ai_service.dart';
import '../../../services/face_detection_service.dart';
import '../data/portfolio_repository.dart';

class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({super.key, required this.repository});
  final PortfolioRepository repository;

  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends State<PortfolioScreen> {
  final _picker = ImagePicker();
  final _ai = AIService();
  final _faces = FaceDetectionService();
  final Map<String, double> _progress = {};
  bool _busy = false;

  Future<void> _chooseSource() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt),
              title: const Text('Take a photo'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
          ],
        ),
      ),
    );
    if (source == null) return;
    await _addPhotos(source);
  }

  Future<void> _addPhotos(ImageSource source) async {
    final consent = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Photo privacy'),
        content: const Text(
          '${AiPrivacy.photoAnalysisNotice}\n\n${AiPrivacy.portfolioStorageNotice}\n\n${AiPrivacy.noPersonalDataNotice}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (consent != true || !mounted) return;
    late final List<XFile> files;
    if (source == ImageSource.gallery) {
      files = await _picker.pickMultiImage(imageQuality: 88, maxWidth: 1800);
    } else {
      final file = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 88,
        maxWidth: 1800,
      );
      files = file == null ? <XFile>[] : <XFile>[file];
    }
    if (files.isEmpty || !mounted) return;
    setState(() => _busy = true);
    for (final file in files) {
      await _uploadOne(file);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _uploadOne(XFile file) async {
    final id = '${DateTime.now().microsecondsSinceEpoch}';
    try {
      final face = await _faces.check(file);
      if (!face.canContinue) throw Exception(face.message);
      if (face.status != FaceCheckStatus.oneFace && mounted) {
        final proceed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Check this photo'),
            content: Text(face.message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Skip'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Continue'),
              ),
            ],
          ),
        );
        if (proceed != true) return;
      }
      final original = await file.readAsBytes();
      final bytes = await FlutterImageCompress.compressWithList(
        original,
        quality: 82,
        minWidth: 1600,
        minHeight: 1600,
      );
      final analysis = await _ai.analyzeImage(Uint8List.fromList(bytes));
      final tags = analysis?['tags'] is List
          ? List<String>.from(analysis!['tags'] as List)
          : <String>[];
      final occasion =
          analysis?['occasions'] is List &&
              (analysis!['occasions'] as List).isNotEmpty
          ? (analysis['occasions'] as List).first.toString()
          : 'Other';
      await widget.repository.upload(
        id: id,
        bytes: Uint8List.fromList(bytes),
        tags: tags,
        occasion: occasion,
        onProgress: (value) {
          if (mounted) setState(() => _progress[id] = value);
        },
      );
      if (mounted) setState(() => _progress.remove(id));
    } catch (_) {
      if (!mounted) return;
      setState(() => _progress.remove(id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Upload failed. You can retry this photo.'),
          action: SnackBarAction(
            label: 'Retry',
            onPressed: () => _uploadOne(file),
          ),
        ),
      );
    }
  }

  Future<void> _delete(PortfolioItem item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete portfolio photo?'),
        content: const Text(
          'This removes the image and updates your style tags.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm == true) await widget.repository.delete(item.id);
  }

  Future<void> _editTags(PortfolioItem item) async {
    final selected = {...item.tags};
    final result = await showDialog<List<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Edit AI tags'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 6,
                children: StyleTags.all
                    .map(
                      (tag) => FilterChip(
                        selected: selected.contains(tag),
                        label: Text(StyleTags.displayName(tag)),
                        onSelected: (value) => setDialogState(
                          () =>
                              value ? selected.add(tag) : selected.remove(tag),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, selected.toList()),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (result != null) {
      await widget.repository.updateTags(
        item.id,
        result,
        occasion: item.occasion,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = context.watch<List<PortfolioItem>>();
    final tags = StyleTags.validateTags(
      items.expand((item) => item.tags).toList(),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('My Portfolio')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : _chooseSource,
        icon: const Icon(Icons.add_a_photo),
        label: const Text('Add photos'),
      ),
      body: _busy && items.isEmpty
          ? const SkeletonList()
          : items.isEmpty
          ? EmptyState(
              icon: Icons.photo_library_outlined,
              title: 'Your portfolio is empty',
              message: 'Add photos of your work to showcase your styles.',
              action: FilledButton.icon(
                onPressed: _chooseSource,
                icon: const Icon(Icons.add),
                label: const Text('Add first photo'),
              ),
            )
          : Column(
              children: [
                if (_progress.isNotEmpty)
                  ..._progress.entries.map(
                    (entry) => LinearProgressIndicator(value: entry.value),
                  ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Wrap(
                      spacing: 8,
                      children: tags
                          .map(
                            (tag) =>
                                Chip(label: Text(StyleTags.displayName(tag))),
                          )
                          .toList(),
                    ),
                  ),
                ),
                Expanded(
                  child: GridView.builder(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 260,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: .75,
                        ),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.network(
                                    item.url,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) =>
                                        const Icon(Icons.broken_image),
                                  ),
                                  Positioned(
                                    top: 4,
                                    right: 4,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton.filled(
                                          onPressed: () => _editTags(item),
                                          icon: const Icon(Icons.edit_outlined),
                                        ),
                                        IconButton.filled(
                                          onPressed: () => _delete(item),
                                          icon: const Icon(
                                            Icons.delete_outline,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Text(
                                '${item.occasion ?? 'Other'}\n${item.tags.map(StyleTags.displayName).join(', ')}',
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
