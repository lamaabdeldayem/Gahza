// lib/core/look_matcher.dart
//
// AI look matcher, ranking step (requirement F). Gemini turns the client's
// reference photo into style tags (AiService.tagLook); this pure function
// ranks artists by how many of those tags their AI-tagged portfolio shares.
import '../models/artist.dart';

class LookMatch {
  const LookMatch({required this.artist, required this.matched, required this.score});
  final ArtistProfile artist;

  /// The client's tags found in the artist's portfolio.
  final List<String> matched;

  /// 0–100: share of the client's tags the artist has done before.
  final int score;
}

class LookMatcher {
  LookMatcher._();

  /// Artists with at least one shared tag, best first. Ties go to the
  /// verified, better-rated artist with the bigger portfolio.
  static List<LookMatch> rank(List<String> lookTags, List<ArtistProfile> artists) {
    if (lookTags.isEmpty) return const [];
    final wanted = lookTags.toSet();
    final out = <LookMatch>[];
    for (final a in artists) {
      final matched = [for (final t in a.styleTags) if (wanted.contains(t)) t];
      if (matched.isEmpty) continue;
      out.add(LookMatch(
        artist: a,
        matched: matched,
        score: (matched.length * 100 / wanted.length).round(),
      ));
    }
    out.sort((x, y) {
      final c = y.score.compareTo(x.score);
      if (c != 0) return c;
      if (x.artist.verified != y.artist.verified) return x.artist.verified ? -1 : 1;
      final r = y.artist.rating.compareTo(x.artist.rating);
      if (r != 0) return r;
      return y.artist.portfolioCount.compareTo(x.artist.portfolioCount);
    });
    return out;
  }
}
