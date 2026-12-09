import '../../../core/constants.dart';
import '../../../models/artist.dart';

class ArtistMatch {
  const ArtistMatch({
    required this.artist,
    required this.score,
    required this.tagScore,
    required this.ratingScore,
    required this.distanceScore,
  });
  final ArtistProfile artist;
  final double score;
  final double tagScore;
  final double ratingScore;
  final double distanceScore;
  int get percentage => (score * 100).round().clamp(0, 100);
}

class LookMatcher {
  const LookMatcher();

  List<ArtistMatch> rank({
    required List<String> requestedTags,
    required List<ArtistProfile> artists,
  }) {
    final wanted = StyleTags.validateTags(requestedTags).toSet();
    return artists.map((artist) {
      final offered = StyleTags.validateTags(artist.styleTags).toSet();
      final union = {...wanted, ...offered};
      final tag = union.isEmpty
          ? 0.0
          : wanted.intersection(offered).length / union.length;
      final rating = (artist.rating / 5).clamp(0.0, 1.0);
      final distance = 0.5;
      return ArtistMatch(
        artist: artist,
        score: tag * .6 + rating * .25 + distance * .15,
        tagScore: tag,
        ratingScore: rating,
        distanceScore: distance,
      );
    }).toList()..sort((a, b) => b.score.compareTo(a.score));
  }
}
