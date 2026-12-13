// lib/repositories/review_repository.dart
//
// Reviews (end of the workflow) and moderation (admin). reviews/{bookingId}:
// one review per completed booking; a Cloud Function recomputes the
// artist's rating, which the artist page shows live.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';

import '../models/booking.dart';
import '../models/review.dart';
import '../services/db.dart';
import '../services/storage_service.dart';

class ReviewRepository {
  ReviewRepository._();

  /// Visible reviews of an artist, newest first.
  static Stream<List<Review>> watchForArtist(String artistId) => Db.reviews
      .where('artistId', isEqualTo: artistId)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((q) => q.docs.map(Review.fromDoc).where((r) => !r.hidden).toList());

  /// Reviews someone reported (admin queue).
  static Stream<List<Review>> watchReported() => Db.reviews
      .where('reported', isEqualTo: true)
      .snapshots()
      .map((q) => q.docs.map(Review.fromDoc).toList()
        ..sort((a, b) => (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0))));

  /// Step 5: the client rates the artist, with optional photos.
  static Future<void> submit({
    required Booking booking,
    required String clientName,
    required int rating,
    required String text,
    required List<XFile> photos,
  }) async {
    final urls = await Future.wait(photos.map(
        (p) => StorageService.upload(p, 'reviews/${booking.id}/${booking.clientId}')));
    await Db.reviews.doc(booking.id).set({
      'bookingId': booking.id,
      'artistId': booking.artistId,
      'clientId': booking.clientId,
      'clientName': clientName,
      'rating': rating,
      'text': text.trim(),
      'photoUrls': urls,
      'occasionType': booking.occasionType,
      'reported': false,
      'hidden': false,
      'createdAt': FieldValue.serverTimestamp(),
    });
    await Db.bookings.doc(booking.id).update({
      'reviewed': true,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> report(String reviewId, String byUid, String reason) =>
      Db.reviews.doc(reviewId).update({
        'reported': true,
        'reportedBy': byUid,
        'reportReason': reason,
      });

  // ------------------------------------------------------------------ admin
  static Future<void> hide(String reviewId) =>
      Db.reviews.doc(reviewId).update({'hidden': true, 'reported': false});

  static Future<void> dismissReport(String reviewId) =>
      Db.reviews.doc(reviewId).update({'reported': false});

  static Future<void> restore(String reviewId) =>
      Db.reviews.doc(reviewId).update({'hidden': false, 'reported': false});
}
