// lib/providers/favorites_provider.dart
//
// Favourite artists, cached in Hive (requirement I) so the Favorites tab
// opens instantly and works offline. Each entry is a small card snapshot;
// it is refreshed whenever the client opens that artist's page.
import 'package:flutter/foundation.dart';

import '../models/artist.dart';
import '../services/local_store.dart';

class FavoriteArtist {
  const FavoriteArtist({
    required this.uid,
    required this.name,
    this.photoUrl,
    this.coverUrl,
    this.rating = 0,
    this.reviewCount = 0,
    this.priceFrom = 0,
    this.verified = false,
  });

  final String uid;
  final String name;
  final String? photoUrl;
  final String? coverUrl;
  final double rating;
  final int reviewCount;
  final double priceFrom;
  final bool verified;

  factory FavoriteArtist.of(ArtistProfile a) => FavoriteArtist(
        uid: a.uid,
        name: a.displayName,
        photoUrl: a.photoUrl,
        coverUrl: a.coverUrl,
        rating: a.rating,
        reviewCount: a.reviewCount,
        priceFrom: a.priceFrom,
        verified: a.verified,
      );

  factory FavoriteArtist.fromMap(String uid, Map<dynamic, dynamic> m) => FavoriteArtist(
        uid: uid,
        name: (m['name'] ?? '') as String,
        photoUrl: m['photoUrl'] as String?,
        coverUrl: m['coverUrl'] as String?,
        rating: (m['rating'] as num? ?? 0).toDouble(),
        reviewCount: (m['reviewCount'] as num? ?? 0).toInt(),
        priceFrom: (m['priceFrom'] as num? ?? 0).toDouble(),
        verified: (m['verified'] ?? false) as bool,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'photoUrl': photoUrl,
        'coverUrl': coverUrl,
        'rating': rating,
        'reviewCount': reviewCount,
        'priceFrom': priceFrom,
        'verified': verified,
      };
}

class FavoritesProvider extends ChangeNotifier {
  final _box = LocalStore.favorites;

  List<FavoriteArtist> get all => [
        for (final k in _box.keys)
          FavoriteArtist.fromMap(k as String, _box.get(k) as Map<dynamic, dynamic>),
      ]..sort((a, b) => a.name.compareTo(b.name));

  bool contains(String uid) => _box.containsKey(uid);

  Future<void> toggle(ArtistProfile a) async {
    if (contains(a.uid)) {
      await _box.delete(a.uid);
    } else {
      await _box.put(a.uid, FavoriteArtist.of(a).toMap());
    }
    notifyListeners();
  }

  Future<void> remove(String uid) async {
    await _box.delete(uid);
    notifyListeners();
  }

  /// Keeps the cached card up to date when fresh data arrives.
  void refresh(ArtistProfile a) {
    if (contains(a.uid)) _box.put(a.uid, FavoriteArtist.of(a).toMap());
  }
}
