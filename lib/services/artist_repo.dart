// lib/services/artist_repo.dart
//
// Artist-side data: the public profile (artists/{uid}) and the portfolio
// (artists/{uid}/portfolio). Streams feed StreamProviders (requirement D);
// writes are checked by firestore.rules (an artist can only edit their own
// doc and never rating / verified).
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';

import '../models/artist.dart';
import 'ai_service.dart';
import 'db.dart';
import 'storage_service.dart';

/// Result of adding a portfolio photo.
class PortfolioUpload {
  const PortfolioUpload({required this.item, this.aiError, this.notALook = false});
  final PortfolioItem item;

  /// Set when the photo was saved but the AI could not tag it.
  final Object? aiError;

  /// The AI saw no makeup / hairstyle in the photo.
  final bool notALook;
}

class ArtistRepo {
  ArtistRepo._();

  // ----------------------------------------------------------------- reads
  static Stream<ArtistProfile> watchProfile(String uid) =>
      Db.artists.doc(uid).snapshots().map(ArtistProfile.fromDoc);

  static Stream<List<PortfolioItem>> watchPortfolio(String uid) => Db.portfolio(uid)
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((q) => q.docs.map(PortfolioItem.fromDoc).toList());

  /// Every artist, for Discover, the look matcher and the admin list.
  /// Small catalogue (one city's freelancers), so filtering happens on the
  /// phone and stays instant as the client changes filters.
  static Stream<List<ArtistProfile>> watchAll() => Db.artists
      .snapshots()
      .map((q) => q.docs.map(ArtistProfile.fromDoc).toList());

  // ------------------------------------------------------------------ admin
  static Future<void> setVerified(String uid, bool verified) => Db.artists.doc(uid).update({
        'verified': verified,
        'verifiedAt': verified ? FieldValue.serverTimestamp() : null,
      });

  // ---------------------------------------------------------------- profile
  static Future<void> saveProfile(ArtistProfile p) =>
      Db.artists.doc(p.uid).update(p.toEditableMap());

  static Future<void> setDayBlocked(String uid, DateTime day, bool blocked) =>
      Db.artists.doc(uid).update({
        'blockedDates': blocked
            ? FieldValue.arrayUnion([ArtistProfile.dayKey(day)])
            : FieldValue.arrayRemove([ArtistProfile.dayKey(day)]),
      });

  // -------------------------------------------------------------- portfolio
  /// Uploads the photo and asks Gemini for style tags at the same time, then
  /// saves the portfolio item. A failed AI call doesn't lose the photo: it is
  /// saved untagged and the artist can add tags by hand.
  static Future<PortfolioUpload> addPortfolioPhoto(String uid, XFile file) async {
    final bytes = await file.readAsBytes();
    final urlFuture = StorageService.upload(file, 'artists/$uid/portfolio');
    LookAnalysis? analysis;
    Object? aiError;
    try {
      analysis = await AiService.tagLook(bytes);
    } catch (e) {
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
  /// first. Clients' look matcher compares against this list.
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
