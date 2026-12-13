import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';

import '../../../core/privacy/ai_privacy.dart';
import '../../../models/artist.dart';
import '../../../providers/session_provider.dart';
import '../../../services/ai_service.dart';
import '../../../services/db.dart';
import '../../../services/face_detection_service.dart';
import '../data/look_matcher_models.dart';

class LookMatcherScreen extends StatefulWidget {
  const LookMatcherScreen({super.key});
  @override
  State<LookMatcherScreen> createState() => _LookMatcherScreenState();
}

class _LookMatcherScreenState extends State<LookMatcherScreen> {
  final _picker = ImagePicker();
  final _faces = FaceDetectionService();
  final _ai = AIService();
  final _matcher = const LookMatcher();
  List<ArtistMatch> _matches = [];
  List<String> _referenceTags = [];
  Uint8List? _image;
  String? _description;
  List<String> _occasions = [];
  int? _duration;
  bool _busy = false;
  String? _error;

  Future<void> _choose() async {
    final consent = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reference photo privacy'),
        content: const Text(
          '${AiPrivacy.lookMatcherNotice}\n\n${AiPrivacy.noPersonalDataNotice}',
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
    final file = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 88,
      maxWidth: 1800,
    );
    if (file == null || !mounted) return;
    final face = await _faces.check(file);
    if (!mounted) return;
    if (!face.canContinue) {
      setState(() => _error = face.message);
      return;
    }
    if (face.status != FaceCheckStatus.oneFace) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Check the reference photo'),
          content: Text(face.message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Choose another'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (!mounted || proceed != true) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final bytes = await file.readAsBytes();
      final result = await _ai.analyzeImage(Uint8List.fromList(bytes));
      final tags = result?['tags'] is List
          ? List<String>.from(result!['tags'] as List)
          : <String>[];
      final artists = await Db.artists.get();
      final profiles = artists.docs.map(ArtistProfile.fromDoc).toList();
      if (!mounted) return;
      final user = context.read<SessionProvider>().user;
      final clientLocation = await _readClientLocation(user?.uid);
      if (!mounted) return;
      setState(() {
        _image = bytes;
        _description = result?['description'] as String?;
        _occasions = result?['occasions'] is List
            ? List<String>.from(result!['occasions'] as List)
            : [];
        _duration = result?['estimatedDurationMin'] as int?;
        _matches = _matcher.rank(
          requestedTags: tags,
          artists: profiles,
          clientLat: clientLocation.lat,
          clientLng: clientLocation.lng,
        );
        _referenceTags = tags;
        _error = result == null ? AIService.fallbackMessage : null;
      });
    } catch (error) {
      if (mounted) setState(() => _error = AIService.fallbackMessage);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<({double? lat, double? lng})> _readClientLocation(String? uid) async {
    if (uid == null) return (lat: null, lng: null);

    try {
      final data = (await Db.users.doc(uid).get()).data();
      final location = data?['location'] ?? data?['baseLocation'];
      if (location is GeoPoint) {
        return (lat: location.latitude, lng: location.longitude);
      }
      if (location is Map) {
        return (
          lat: (location['lat'] as num?)?.toDouble(),
          lng: (location['lng'] as num?)?.toDouble(),
        );
      }
    } catch (_) {
      // Missing permissions or location data leave distance neutral.
    }
    return (lat: null, lng: null);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('AI Look Matcher')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Upload a reference look to rank artists by tag overlap, rating, and distance.',
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy ? null : _choose,
          icon: const Icon(Icons.photo_library_outlined),
          label: const Text('Choose reference photo'),
        ),
        if (_busy)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (_image != null) ...[
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.memory(_image!, height: 220, fit: BoxFit.cover),
          ),
          if (_description != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_description!),
            ),
          if (_occasions.isNotEmpty)
            Text('Suitable occasions: ${_occasions.join(', ')}'),
          if (_duration != null)
            Text('Estimated preparation: $_duration minutes'),
          const SizedBox(height: 16),
          if (_matches.isEmpty)
            const Text('No artist matches are available yet.'),
          ..._matches.map(
            (match) => Card(
              child: ListTile(
                title: Text(match.artist.displayName),
                subtitle: Text(
                  '${match.percentage}% match · ${match.artist.rating.toStringAsFixed(1)} rating',
                ),
                trailing: match.artist.verified
                    ? const Icon(Icons.verified)
                    : null,
                onTap: () {
                  final query = _referenceTags.isEmpty
                      ? ''
                      : '?referenceTags=${Uri.encodeQueryComponent(_referenceTags.join(','))}';
                  context.push(
                    '/artist/${Uri.encodeComponent(match.artist.uid)}$query',
                  );
                },
              ),
            ),
          ),
        ],
      ],
    ),
  );
}
