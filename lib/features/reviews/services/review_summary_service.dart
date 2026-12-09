import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../services/ai_service.dart';

class FirebaseReviewSummaryService {
  FirebaseReviewSummaryService({AIService? ai, FirebaseFirestore? firestore})
    : _ai = ai ?? AIService(),
      _firestore = firestore ?? FirebaseFirestore.instance;
  final AIService _ai;
  final FirebaseFirestore _firestore;

  Future<String> refreshAfterReview({required String artistId}) async {
    final artist = _firestore.collection('artists').doc(artistId);
    final previous = (await artist.get()).data()?['aiReviewSummary'] as String?;
    final snapshot = await _firestore
        .collection('reviews')
        .where('artistId', isEqualTo: artistId)
        .orderBy('createdAt', descending: true)
        .limit(20)
        .get();
    final reviews = snapshot.docs
        .map((doc) => doc.data()['text'])
        .whereType<String>()
        .where((text) => text.trim().isNotEmpty)
        .toList();
    if (reviews.isEmpty) return previous ?? 'No reviews available yet.';
    final summary =
        await _ai.summarizeReviews(reviews.join('\n')) ??
        previous ??
        'Reviews are not available right now.';
    if (summary != previous) {
      await artist.set({'aiReviewSummary': summary}, SetOptions(merge: true));
    }
    return summary;
  }
}
