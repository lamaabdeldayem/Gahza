import 'package:cloud_firestore/cloud_firestore.dart';

class FirebaseReviewSummaryService {
  FirebaseReviewSummaryService({FirebaseFirestore? firestore})
    : _firestore = firestore ?? FirebaseFirestore.instance;
  final FirebaseFirestore _firestore;

  /// Reads the summary persisted by the trusted review Cloud Function.
  /// Clients intentionally do not generate or write artist summaries because
  /// the artist document rules protect this field from client-side writes.
  Future<String> refreshAfterReview({required String artistId}) async {
    final artist = _firestore.collection('artists').doc(artistId);
    final data = (await artist.get()).data();
    final previous =
        (data?['aiReviewSummary'] ?? data?['reviewSummary']) as String?;
    return previous ?? 'Review summary is being generated after submission.';
  }
}
