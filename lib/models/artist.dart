// lib/models/artist.dart
import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/constants.dart';

/// One service on an artist's menu, e.g. "Bridal makeup 3000–4500 EGP".
class ArtistService {
  const ArtistService({
    required this.id,
    required this.name,
    required this.category,
    required this.priceMin,
    required this.priceMax,
    required this.minutes,
  });

  final String id;
  final String name;
  final ServiceCategory category;
  final double priceMin;
  final double priceMax;
  final int minutes;

  factory ArtistService.fromMap(Map<String, dynamic> m) => ArtistService(
        id: (m['id'] ?? '') as String,
        name: (m['name'] ?? '') as String,
        category: ServiceCategory.values.firstWhere(
          (c) => c.name == m['category'],
          orElse: () => ServiceCategory.makeup,
        ),
        priceMin: (m['priceMin'] as num? ?? 0).toDouble(),
        priceMax: (m['priceMax'] as num? ?? 0).toDouble(),
        minutes: (m['minutes'] as num? ?? 60).toInt(),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'category': category.name,
        'priceMin': priceMin,
        'priceMax': priceMax,
        'minutes': minutes,
      };
}

/// artists/{uid} – the public profile clients browse.
class ArtistProfile {
  const ArtistProfile({
    required this.uid,
    required this.displayName,
    this.bio = '',
    this.photoUrl,
    this.areas = const [],
    this.occasions = const [],
    this.services = const [],
    this.styleTags = const [],
    this.travelFee = 0,
    this.lat,
    this.lng,
    this.rating = 0,
    this.reviewCount = 0,
    this.verified = false,
    this.blockedDates = const [],
    this.bookedDates = const [],
    this.instagram,
    this.reviewSummary,
    this.coverUrl,
    this.portfolioCount = 0,
  });

  final String uid;
  final String displayName;
  final String bio;
  final String? photoUrl;
  final List<String> areas;
  final List<String> occasions;
  final List<ArtistService> services;

  /// Union of the AI tags of the portfolio photos (look matcher index).
  final List<String> styleTags;
  final double travelFee;
  final double? lat;
  final double? lng;
  final double rating;
  final int reviewCount;
  final bool verified;

  /// Days the artist is unavailable, as yyyy-MM-dd.
  final List<String> blockedDates;

  /// Days with a confirmed booking, yyyy-MM-dd. Written only by a Cloud
  /// Function (no double bookings); the artist can't edit it.
  final List<String> bookedDates;
  final String? instagram;
  final String? reviewSummary;

  /// Newest portfolio photo, shown on the artist card.
  final String? coverUrl;
  final int portfolioCount;

  double get priceFrom => services.isEmpty
      ? 0
      : services.map((s) => s.priceMin).reduce((a, b) => a < b ? a : b);

  bool isAvailableOn(DateTime day) {
    final k = dayKey(day);
    return !blockedDates.contains(k) && !bookedDates.contains(k);
  }

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  factory ArtistProfile.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    final geo = d['location'];
    return ArtistProfile(
      uid: doc.id,
      displayName: (d['displayName'] ?? '') as String,
      bio: (d['bio'] ?? '') as String,
      photoUrl: d['photoUrl'] as String?,
      areas: List<String>.from(d['areas'] ?? const []),
      occasions: List<String>.from(d['occasions'] ?? const []),
      services: ((d['services'] ?? const []) as List)
          .map((e) => ArtistService.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList(),
      styleTags: List<String>.from(d['styleTags'] ?? const []),
      travelFee: (d['travelFee'] as num? ?? 0).toDouble(),
      lat: geo is GeoPoint ? geo.latitude : null,
      lng: geo is GeoPoint ? geo.longitude : null,
      rating: (d['rating'] as num? ?? 0).toDouble(),
      reviewCount: (d['reviewCount'] as num? ?? 0).toInt(),
      verified: (d['verified'] ?? false) as bool,
      blockedDates: List<String>.from(d['blockedDates'] ?? const []),
      bookedDates: List<String>.from(d['bookedDates'] ?? const []),
      instagram: d['instagram'] as String?,
      reviewSummary: d['reviewSummary'] as String?,
      coverUrl: d['coverUrl'] as String?,
      portfolioCount: (d['portfolioCount'] as num? ?? 0).toInt(),
    );
  }

  /// Fields the artist may edit (never rating / verified).
  Map<String, dynamic> toEditableMap() => {
        'displayName': displayName,
        'bio': bio,
        'photoUrl': photoUrl,
        'areas': areas,
        'occasions': occasions,
        'services': services.map((s) => s.toMap()).toList(),
        'styleTags': styleTags,
        'travelFee': travelFee,
        'location': lat == null || lng == null ? null : GeoPoint(lat!, lng!),
        'blockedDates': blockedDates,
        'instagram': instagram,
      };

  ArtistProfile copyWith({
    String? displayName,
    String? bio,
    String? photoUrl,
    List<String>? areas,
    List<String>? occasions,
    List<ArtistService>? services,
    List<String>? styleTags,
    double? travelFee,
    double? lat,
    double? lng,
    List<String>? blockedDates,
    String? instagram,
  }) =>
      ArtistProfile(
        uid: uid,
        displayName: displayName ?? this.displayName,
        bio: bio ?? this.bio,
        photoUrl: photoUrl ?? this.photoUrl,
        areas: areas ?? this.areas,
        occasions: occasions ?? this.occasions,
        services: services ?? this.services,
        styleTags: styleTags ?? this.styleTags,
        travelFee: travelFee ?? this.travelFee,
        lat: lat ?? this.lat,
        lng: lng ?? this.lng,
        rating: rating,
        reviewCount: reviewCount,
        verified: verified,
        blockedDates: blockedDates ?? this.blockedDates,
        bookedDates: bookedDates,
        instagram: instagram ?? this.instagram,
        reviewSummary: reviewSummary,
        coverUrl: coverUrl,
        portfolioCount: portfolioCount,
      );
}

/// artists/{uid}/portfolio/{id}
class PortfolioItem {
  const PortfolioItem({
    required this.id,
    required this.url,
    this.tags = const [],
    this.caption,
    this.createdAt,
  });

  final String id;
  final String url;
  final List<String> tags;
  final String? caption;
  final DateTime? createdAt;

  factory PortfolioItem.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return PortfolioItem(
      id: doc.id,
      url: (d['url'] ?? '') as String,
      tags: List<String>.from(d['tags'] ?? const []),
      caption: d['caption'] as String?,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}
