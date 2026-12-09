import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/core/constants.dart';
import 'package:zaffa/features/look_matcher/data/look_matcher_models.dart';
import 'package:zaffa/models/artist.dart';

void main() {
  test('style tags normalize legacy aliases and reject unknown values', () {
    expect(StyleTags.validateTags(['soft_glam', 'unknown', 'SOFT_GLAM']), [
      'soft glam',
    ]);
  });

  test('look matcher ranks tag overlap before neutral distance', () {
    const matcher = LookMatcher();
    final matches = matcher.rank(
      requestedTags: const ['soft glam'],
      artists: const [
        ArtistProfile(
          uid: 'a',
          displayName: 'A',
          styleTags: ['soft glam'],
          rating: 4,
        ),
        ArtistProfile(
          uid: 'b',
          displayName: 'B',
          styleTags: ['full glam'],
          rating: 5,
        ),
      ],
    );
    expect(matches.first.artist.uid, 'a');
    expect(matches.first.percentage, greaterThan(matches.last.percentage));
  });
}
