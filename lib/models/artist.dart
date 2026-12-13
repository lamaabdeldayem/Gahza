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
    priceMin: ((m['priceFrom'] ?? m['priceMin']) as num? ?? 0).toDouble(),
    priceMax: ((m['priceMax'] ?? m['priceFrom'] ?? m['priceMin']) as num? ?? 0)
        .toDouble(),
    minutes: ((m['durationMin'] ?? m['minutes']) as num? ?? 60).toInt(),
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'category': category.name,
    'priceMin': priceMin,
    'priceMax': priceMax,
    'minutes': minutes,
    'priceFrom': priceMin,
    'durationMin': minutes,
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
    this.travelRadiusKm = 0,
    this.lat,
    this.lng,
    this.rating = 0,
    this.reviewCount = 0,
    this.verified = false,
    this.blockedDates = const [],
    this.instagram,
    this.reviewSummary,
    this.coverUrl,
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
  final double travelRadiusKm;
  final double? lat;
  final double? lng;
  final double rating;
  final int reviewCount;
  final bool verified;

  /// Days the artist is unavailable, as yyyy-MM-dd.
  final List<String> blockedDates;
  final String? instagram;
  final String? reviewSummary;

  /// Best portfolio photo, shown on Home cards and the profile header.
  final String? coverUrl;

  double get priceFrom => services.isEmpty
      ? 0
      : services.map((s) => s.priceMin).reduce((a, b) => a < b ? a : b);

  bool isAvailableOn(DateTime day) => !blockedDates.contains(dayKey(day));

  /// The public pin: rounded to 2 decimals (about 1 km). The exact pin lives
  /// in artists/{uid}/private/studio (firestore.rules enforce the rounding).
  static GeoPoint publicPin(double lat, double lng) =>
      GeoPoint((lat * 100).roundToDouble() / 100, (lng * 100).roundToDouble() / 100);

  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  factory ArtistProfile.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    final geo = d['baseLocation'] ?? d['location'];
    return ArtistProfile(
      uid: doc.id,
      displayName: (d['displayName'] ?? '') as String,
      bio: (d['bio'] ?? '') as String,
      photoUrl: d['photoUrl'] as String?,
      areas: List<String>.from(d['areas'] ?? const []),
      occasions: List<String>.from(d['occasions'] ?? const []),
      services: ((d['services'] ?? const []) as List)
          .map(
            (e) => ArtistService.fromMap(Map<String, dynamic>.from(e as Map)),
          )
          .toList(),
      styleTags: List<String>.from(d['styleTags'] ?? const []),
      travelFee: (d['travelFee'] as num? ?? 0).toDouble(),
      travelRadiusKm: (d['travelRadiusKm'] as num? ?? 0).toDouble(),
      lat: geo is GeoPoint ? geo.latitude : null,
      lng: geo is GeoPoint ? geo.longitude : null,
      rating: (d['rating'] as num? ?? 0).toDouble(),
      reviewCount: (d['reviewCount'] as num? ?? 0).toInt(),
      verified: (d['verified'] ?? false) as bool,
      blockedDates: List<String>.from(d['blockedDates'] ?? const []),
      instagram: d['instagram'] as String?,
      reviewSummary: (d['aiReviewSummary'] ?? d['reviewSummary']) as String?,
      coverUrl: d['coverUrl'] as String?,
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
    'travelRadiusKm': travelRadiusKm,
    'location': lat == null || lng == null ? null : publicPin(lat!, lng!),
    'baseLocation': lat == null || lng == null ? null : publicPin(lat!, lng!),
    'blockedDates': blockedDates,
    'instagram': instagram,
    'coverUrl': coverUrl,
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
    double? travelRadiusKm,
    double? lat,
    double? lng,
    List<String>? blockedDates,
    String? instagram,
    String? coverUrl,
  }) => ArtistProfile(
    uid: uid,
    displayName: displayName ?? this.displayName,
    bio: bio ?? this.bio,
    photoUrl: photoUrl ?? this.photoUrl,
    areas: areas ?? this.areas,
    occasions: occasions ?? this.occasions,
    services: services ?? this.services,
    styleTags: styleTags ?? this.styleTags,
    travelFee: travelFee ?? this.travelFee,
    travelRadiusKm: travelRadiusKm ?? this.travelRadiusKm,
    lat: lat ?? this.lat,
    lng: lng ?? this.lng,
    rating: rating,
    reviewCount: reviewCount,
    verified: verified,
    blockedDates: blockedDates ?? this.blockedDates,
    instagram: instagram ?? this.instagram,
    reviewSummary: reviewSummary,
    coverUrl: coverUrl ?? this.coverUrl,
  );
}

/// artists/{uid}/portfolio/{id}
class PortfolioItem {
  const PortfolioItem({
    required this.id,
    required this.url,
    this.tags = const [],
    this.storagePath,
    this.occasion,
    this.caption,
    this.createdAt,
  });

  final String id;
  final String url;
  final List<String> tags;
  final String? storagePath;
  final String? occasion;
  final String? caption;
  final DateTime? createdAt;

  factory PortfolioItem.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const {};
    return PortfolioItem(
      id: doc.id,
      url: (d['url'] ?? d['imageUrl'] ?? '') as String,
      tags: StyleTags.validateTags(
        List<String>.from(d['tags'] ?? d['aiTags'] ?? const []),
      ),
      storagePath: d['storagePath'] as String?,
      occasion: d['occasion'] as String?,
      caption: d['caption'] as String?,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate(),
    );
  }

  Map<String, dynamic> toMap() => {
    'url': url,
    'imageUrl': url,
    'storagePath': storagePath,
    'tags': StyleTags.validateTags(tags),
    'aiTags': StyleTags.validateTags(tags),
    'occasion': occasion,
    'caption': caption,
    'createdAt': createdAt == null
        ? FieldValue.serverTimestamp()
        : Timestamp.fromDate(createdAt!),
  };
}
