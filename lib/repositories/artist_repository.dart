// lib/repositories/artist_repository.dart
//
// Reads artist data from Firestore as live streams (requirement C + D).
// Screens never call Firestore directly: they use this class.
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/artist.dart';
import '../models/review.dart';
import '../services/db.dart';

class ArtistRepository {
  ArtistRepository._();

  /// All artists who finished their profile (at least one service),
  /// best rated first. Updates live when an artist edits her profile.
  static Stream<List<ArtistProfile>> watchArtists() => Db.artists
      .orderBy('rating', descending: true)
      .snapshots()
      .map((snap) => snap.docs
          .map(ArtistProfile.fromDoc)
          .where((a) => a.services.isNotEmpty)
          .toList());

  /// One artist, or null if the document doesn't exist.
  static Stream<ArtistProfile?> watchArtist(String artistId) => Db.artists
      .doc(artistId)
      .snapshots()
      .map((doc) => doc.exists ? ArtistProfile.fromDoc(doc) : null);

  /// Portfolio photos, newest first.
  static Stream<List<PortfolioItem>> watchPortfolio(String artistId) => Db.portfolio(artistId)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((snap) => snap.docs.map(PortfolioItem.fromDoc).toList());

  /// Latest visible reviews (uses the artistId + createdAt index).
  static Stream<List<Review>> watchReviews(String artistId, {int limit = 10}) => Db.reviews
      .where('artistId', isEqualTo: artistId)
      .orderBy('createdAt', descending: true)
      .limit(limit)
      .snapshots()
      .map((snap) => snap.docs.map(Review.fromDoc).where((r) => !r.hidden).toList());

  /// Availability (Part 2): blocks or frees one day on the artist's calendar.
  /// Blocked days are greyed out in the client's date picker.
  static Future<void> setDayBlocked(String artistId, DateTime day, bool blocked) =>
      Db.artists.doc(artistId).update({
        'blockedDates': blocked
            ? FieldValue.arrayUnion([ArtistProfile.dayKey(day)])
            : FieldValue.arrayRemove([ArtistProfile.dayKey(day)]),
      });
}
