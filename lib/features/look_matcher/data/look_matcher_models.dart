import 'dart:math' as math;

import '../../../core/constants.dart';
import '../../../models/artist.dart';

class ArtistMatch {
  const ArtistMatch({
    required this.artist,
    required this.score,
    required this.tagScore,
    required this.ratingScore,
    required this.distanceScore,
    required this.distanceKm,
  });
  final ArtistProfile artist;
  final double score;
  final double tagScore;
  final double ratingScore;
  final double distanceScore;
  final double? distanceKm;
  int get percentage => (score * 100).round().clamp(0, 100);
}

class LookMatcher {
  const LookMatcher();

  static const maxDistanceKm = 50.0;

  /// Returns the great-circle distance between two coordinates in kilometres.
  /// Invalid or incomplete coordinates return null so callers can use the
  /// neutral distance score required by the ranking formula.
  static double? distanceKm({
    required double? fromLat,
    required double? fromLng,
    required double? toLat,
    required double? toLng,
  }) {
    if (fromLat == null ||
        fromLng == null ||
        toLat == null ||
        toLng == null ||
        fromLat < -90 ||
        fromLat > 90 ||
        toLat < -90 ||
        toLat > 90 ||
        fromLng < -180 ||
        fromLng > 180 ||
        toLng < -180 ||
        toLng > 180) {
      return null;
    }
    final lat1 = _radians(fromLat);
    final lat2 = _radians(toLat);
    final deltaLat = _radians(toLat - fromLat);
    final deltaLng = _radians(toLng - fromLng);
    final haversine =
        math.pow(math.sin(deltaLat / 2), 2) +
        math.cos(lat1) * math.cos(lat2) * math.pow(math.sin(deltaLng / 2), 2);
    final centralAngle =
        2 * math.atan2(math.sqrt(haversine), math.sqrt(1 - haversine));
    return 6371.0 * centralAngle;
  }

  static double _radians(double degrees) => degrees * math.pi / 180;

  List<ArtistMatch> rank({
    required List<String> requestedTags,
    required List<ArtistProfile> artists,
    double? clientLat,
    double? clientLng,
  }) {
    final wanted = StyleTags.validateTags(requestedTags).toSet();
    return artists.map((artist) {
      final offered = StyleTags.validateTags(artist.styleTags).toSet();
      final union = {...wanted, ...offered};
      final tag = union.isEmpty
          ? 0.0
          : wanted.intersection(offered).length / union.length;
      final rating = (artist.rating / 5).clamp(0.0, 1.0);
      final km = distanceKm(
        fromLat: clientLat,
        fromLng: clientLng,
        toLat: artist.lat,
        toLng: artist.lng,
      );
      final distance = km == null
          ? 0.5
          : (1 - km / maxDistanceKm).clamp(0.0, 1.0);
      return ArtistMatch(
        artist: artist,
        score: tag * .6 + rating * .25 + distance * .15,
        tagScore: tag,
        ratingScore: rating,
        distanceScore: distance,
        distanceKm: km,
      );
    }).toList()..sort((a, b) => b.score.compareTo(a.score));
  }
}
