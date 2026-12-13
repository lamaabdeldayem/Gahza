// Unit tests for the features added on top of main: the AI look matcher's
// ranking, the AI booking brief formatter, the QR check-in code check and
// the Nominatim (REST) address parser.
import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/core/look_matcher.dart';
import 'package:zaffa/features/booking/qr_scan_screen.dart';
import 'package:zaffa/models/artist.dart';
import 'package:zaffa/services/address_service.dart';
import 'package:zaffa/services/ai_service.dart';

ArtistProfile artist(
  String id, {
  List<String> tags = const [],
  double rating = 0,
  int reviews = 0,
  bool verified = false,
}) =>
    ArtistProfile(
      uid: id,
      displayName: 'Artist $id',
      styleTags: tags,
      rating: rating,
      reviewCount: reviews,
      verified: verified,
    );

void main() {
  group('LookMatcher', () {
    test('ranks by share of matched tags, then verified, rating, reviews', () {
      final ranked = LookMatcher.rank(
        ['soft glam', 'nude lip', 'low bun', 'winged liner'],
        [
          artist('one', tags: ['soft glam']),
          artist('three', tags: ['soft glam', 'nude lip', 'low bun', 'red lip']),
          artist('none', tags: ['graphic liner']),
          artist('twoA', tags: ['nude lip', 'low bun'], rating: 4),
          artist('twoB', tags: ['nude lip', 'low bun'], verified: true),
          artist('twoC', tags: ['nude lip', 'low bun'], rating: 4, reviews: 9),
        ],
      );
      expect(ranked.map((m) => m.artist.uid), ['three', 'twoB', 'twoC', 'twoA', 'one']);
      expect(ranked.first.score, 75);
      expect(ranked.first.matched, ['soft glam', 'nude lip', 'low bun']);
    });

    test('no tags, no matches', () {
      expect(LookMatcher.rank([], [artist('a', tags: ['soft glam'])]), isEmpty);
    });
  });

  group('QR check-in code', () {
    test('scanned or typed in groups, any case', () {
      expect(checkInCodeMatches('ABCD2345EFGH6789', 'ABCD2345EFGH6789'), isTrue);
      expect(checkInCodeMatches('abcd 2345 efgh-6789', 'ABCD2345EFGH6789'), isTrue);
    });

    test('wrong or empty codes fail', () {
      expect(checkInCodeMatches('ABCD2345EFGH6780', 'ABCD2345EFGH6789'), isFalse);
      expect(checkInCodeMatches('', ''), isFalse);
    });
  });

  group('AI booking brief', () {
    test('formats the JSON into readable lines', () {
      final text = AiService.formatBrief(
        '{"look":"Soft glam, nude lip","hair":"Low bun","timeline":"Bride 12:00, mother 14:00",'
        '"minutes":210,"priceMin":4500,"priceMax":6000,"tips":"Bring a veil pin"}',
      );
      expect(text, contains('Look: Soft glam, nude lip'));
      expect(text, contains('About 210 min'));
      expect(text, contains('EGP 4500–6000'));
      expect(text.split('\n'), hasLength(6));
    });

    test('empty answers throw', () {
      expect(() => AiService.formatBrief(''), throwsFormatException);
      expect(() => AiService.formatBrief('{}'), throwsFormatException);
    });
  });

  group('Nominatim address', () {
    test('short address without repeats', () {
      const body = '{"display_name":"long","address":{"house_number":"12","road":"Road 9",'
          '"suburb":"Maadi","city":"Cairo","state":"Cairo"}}';
      expect(AddressService.parseNominatim(body), '12, Road 9, Maadi, Cairo');
    });

    test('falls back to display_name', () {
      expect(AddressService.parseNominatim('{"display_name":"Somewhere"}'), 'Somewhere');
    });
  });
}
