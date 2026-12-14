// lib/repositories/artist_repository.dart
//
// Reads artist data from Firestore as live streams (requirement C + D).
// Screens never call Firestore directly: they use this class.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:image_picker/image_picker.dart';

import '../models/artist.dart';
import '../models/review.dart';
import '../services/ai_service.dart';
import '../services/db.dart';
import '../services/storage_service.dart';

/// Result of adding a portfolio photo.
class PortfolioUpload {
  const PortfolioUpload({required this.item, this.aiError, this.notALook = false});
  final PortfolioItem item;

  /// Set when the photo was saved but the AI could not tag it.
  final Object? aiError;

  /// The AI saw no makeup / hairstyle in the photo.
  final bool notALook;
}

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

  /// Every artist, including ones still setting up (admin verification list).
  static Stream<List<ArtistProfile>> watchAllArtists() => Db.artists
      .snapshots()
      .map((snap) => snap.docs.map(ArtistProfile.fromDoc).toList());

  /// Admin only (enforced by firestore.rules): the ✓ badge clients filter on.
  static Future<void> setVerified(String artistId, bool verified) =>
      Db.artists.doc(artistId).update({
        'verified': verified,
        'verifiedAt': verified ? FieldValue.serverTimestamp() : null,
      });

  // -------------------------------------------------------------- portfolio
  /// Portfolio auto-tagging (AI, core): uploads the photo and asks Gemini for
  /// style tags at the same time, then saves the portfolio item. A failed AI
  /// call doesn't lose the photo: it is saved untagged and the artist can add
  /// tags by hand.
  static Future<PortfolioUpload> addPortfolioPhoto(String uid, XFile file) async {
    final bytes = await file.readAsBytes();
    final urlFuture = StorageService.upload(file, 'artists/$uid/portfolio');
    LookAnalysis? analysis;
    Object? aiError;
    try {
      analysis = await AiService.tagLook(bytes, mimeType: file.mimeType ?? 'image/jpeg');
    } catch (e) {
      debugPrint('Portfolio tagging failed: $e');
      aiError = e;
    }
    final url = await urlFuture;
    final tags = analysis?.tags ?? const <String>[];
    final ref = Db.portfolio(uid).doc();
    await ref.set({
      'url': url,
      'tags': tags,
      'caption': analysis?.description,
      'aiTagged': analysis != null,
      'createdAt': FieldValue.serverTimestamp(),
    });
    await _refreshStyleTags(uid);
    return PortfolioUpload(
      item: PortfolioItem(id: ref.id, url: url, tags: tags, caption: analysis?.description),
      aiError: aiError,
      notALook: analysis != null && !analysis.isLook,
    );
  }

  static Future<void> setPhotoTags(String uid, String photoId, List<String> tags) async {
    await Db.portfolio(uid).doc(photoId).update({'tags': tags});
    await _refreshStyleTags(uid);
  }

  static Future<void> deletePhoto(String uid, PortfolioItem item) async {
    await Db.portfolio(uid).doc(item.id).delete();
    await StorageService.deleteByUrl(item.url);
    await _refreshStyleTags(uid);
  }

  /// artists/{uid}.styleTags = every tag used in the portfolio, most used
  /// first; the client's look matcher compares against it. Also keeps the
  /// cover photo (shown on Discover cards) set to the newest photo.
  static Future<void> _refreshStyleTags(String uid) async {
    final snap = await Db.portfolio(uid).get();
    final counts = <String, int>{};
    for (final d in snap.docs) {
      for (final t in List<String>.from(d.data()['tags'] ?? const [])) {
        counts[t] = (counts[t] ?? 0) + 1;
      }
    }
    final tags = counts.keys.toList()..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    await Db.artists.doc(uid).update({
      'styleTags': tags,
      'tagCounts': counts,
      'portfolioCount': snap.size,
      'coverUrl': snap.docs.isEmpty ? null : _newest(snap.docs),
    });
  }

  static String? _newest(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    docs.sort((a, b) {
      final ta = a.data()['createdAt'] as Timestamp?;
      final tb = b.data()['createdAt'] as Timestamp?;
      if (ta == null) return -1; // just written, timestamp still pending
      if (tb == null) return 1;
      return tb.compareTo(ta);
    });
    return docs.first.data()['url'] as String?;
  }
}
