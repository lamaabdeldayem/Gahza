// lib/models/review.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// reviews/{bookingId} – one review per completed booking.
class Review {
  const Review({
    required this.id,
    required this.bookingId,
    required this.artistId,
    required this.clientId,
    required this.clientName,
    required this.rating,
    this.text = '',
    this.photoUrls = const [],
    this.occasionType,
    this.reported = false,
    this.hidden = false,
    this.reportReason,
    this.createdAt,
  });

  final String id;
  final String bookingId;
  final String artistId;
  final String clientId;
  final String clientName;
  final int rating;
  final String text;
  final List<String> photoUrls;
  final String? occasionType;
  final bool reported;
  final bool hidden;
  final String? reportReason;
  final DateTime? createdAt;

  factory Review.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return Review(
      id: doc.id,
      bookingId: (d['bookingId'] ?? doc.id) as String,
      artistId: (d['artistId'] ?? '') as String,
      clientId: (d['clientId'] ?? '') as String,
      clientName: (d['clientName'] ?? '') as String,
      rating: (d['rating'] as num? ?? 0).toInt(),
      text: (d['text'] ?? '') as String,
      photoUrls: List<String>.from(d['photoUrls'] ?? const []),
      occasionType: d['occasionType'] as String?,
      reported: (d['reported'] ?? false) as bool,
      hidden: (d['hidden'] ?? false) as bool,
      reportReason: d['reportReason'] as String?,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
