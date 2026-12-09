import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../../../core/constants.dart';
import '../../../models/artist.dart';
import '../../../services/db.dart';

class PortfolioRepository {
  PortfolioRepository({
    required this.artistId,
    FirebaseFirestore? firestore,
    FirebaseStorage? storage,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _storage = storage ?? FirebaseStorage.instance;

  final String artistId;
  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;

  CollectionReference<Map<String, dynamic>> get _collection =>
      _firestore.collection('artists').doc(artistId).collection('portfolio');

  Stream<List<PortfolioItem>> watchItems() => _collection
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((snapshot) => snapshot.docs.map(PortfolioItem.fromDoc).toList());

  Future<PortfolioItem> upload({
    required String id,
    required Uint8List bytes,
    required List<String> tags,
    required String occasion,
    ValueChanged<double>? onProgress,
    int maxAttempts = 2,
  }) async {
    final path = 'artists/$artistId/portfolio/$id.jpg';
    Object? lastError;
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      try {
        final ref = _storage.ref(path);
        final task = ref.putData(
          bytes,
          SettableMetadata(contentType: 'image/jpeg'),
        );
        await for (final event in task.snapshotEvents) {
          onProgress?.call(
            event.totalBytes == 0
                ? 0
                : event.bytesTransferred / event.totalBytes,
          );
        }
        final item = PortfolioItem(
          id: id,
          url: await ref.getDownloadURL(),
          storagePath: path,
          tags: StyleTags.validateTags(tags),
          occasion: occasion,
          createdAt: DateTime.now(),
        );
        await _collection.doc(id).set(item.toMap());
        await synchronizeStyleTags();
        return item;
      } catch (error) {
        lastError = error;
        if (attempt < maxAttempts) {
          await Future<void>.delayed(const Duration(milliseconds: 400));
        }
      }
    }
    throw Exception('Portfolio upload failed: $lastError');
  }

  Future<void> delete(String id) async {
    final ref = _collection.doc(id);
    final doc = await ref.get();
    final path = doc.data()?['storagePath'] as String?;
    if (path != null && path.isNotEmpty) {
      try {
        await _storage.ref(path).delete();
      } on FirebaseException catch (error) {
        if (error.code != 'object-not-found') rethrow;
      }
    }
    await ref.delete();
    await synchronizeStyleTags();
  }

  Future<void> updateTags(
    String id,
    List<String> tags, {
    String? occasion,
  }) async {
    final validated = StyleTags.validateTags(tags);
    final data = <String, dynamic>{'tags': validated, 'aiTags': validated};
    if (occasion != null) data['occasion'] = occasion;
    await _collection.doc(id).update(data);
    await synchronizeStyleTags();
  }

  Future<void> synchronizeStyleTags() async {
    final snapshot = await _collection.get();
    final tags = StyleTags.validateTags(
      snapshot.docs.expand((doc) {
        final data = doc.data();
        return ((data['tags'] ?? data['aiTags']) as List? ?? const [])
            .whereType<String>();
      }).toList(),
    );
    await Db.artists.doc(artistId).set({
      'styleTags': tags,
    }, SetOptions(merge: true));
  }
}
