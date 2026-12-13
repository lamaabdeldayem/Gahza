// Unit tests for the booking workflow's pure logic: pricing, look matching,
// search filters, card checks, booking helpers and the REST parsers.
import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/core/artist_filters.dart';
import 'package:zaffa/core/constants.dart';
import 'package:zaffa/core/look_matcher.dart';
import 'package:zaffa/core/payment.dart';
import 'package:zaffa/core/pricing.dart';
import 'package:zaffa/models/artist.dart';
import 'package:zaffa/models/booking.dart';
import 'package:zaffa/services/ai_service.dart';
import 'package:zaffa/services/booking_repo.dart';
import 'package:zaffa/services/route_service.dart';

const _makeup = ArtistService(
    id: 'bridal_makeup', name: 'Bridal makeup', category: ServiceCategory.makeup,
    priceMin: 3000, priceMax: 4500, minutes: 120);
const _hair = ArtistService(
    id: 'updo', name: 'Updo', category: ServiceCategory.hair, priceMin: 800, priceMax: 1000, minutes: 45);

ArtistProfile artist(
  String id, {
  List<String> tags = const [],
  double rating = 0,
  int reviews = 0,
  bool verified = false,
  List<ArtistService> services = const [_makeup, _hair],
  List<String> areas = const ['Maadi'],
  List<String> occasions = const ['wedding'],
  List<String> blocked = const [],
  int photos = 0,
}) =>
    ArtistProfile(
      uid: id,
      displayName: 'Artist $id',
      styleTags: tags,
      rating: rating,
      reviewCount: reviews,
      verified: verified,
      services: services,
      areas: areas,
      occasions: occasions,
      blockedDates: blocked,
      portfolioCount: photos,
    );

const _bride = OccasionPerson(
    name: 'Salma', roleId: 'bride', serviceIds: ['bridal_makeup', 'updo'], time: '12:00');
const _mother = OccasionPerson(name: 'Mama', roleId: 'mother', serviceIds: ['updo'], time: '14:00');

void main() {
  group('Pricing', () {
    test('group estimate sums every person\'s services', () {
      final r = Pricing.estimate(artist('a'), [_bride, _mother]);
      expect(r.min, 3000 + 800 + 800);
      expect(r.max, 4500 + 1000 + 1000);
      expect(r.mid, 5550);
      expect(Pricing.minutes(artist('a'), [_bride, _mother]), 120 + 45 + 45);
    });

    test('services the artist does not offer are ignored', () {
      const p = OccasionPerson(name: 'X', roleId: 'guest', serviceIds: ['lashes'], time: '10:00');
      expect(Pricing.estimate(artist('a'), [p]).isEmpty, isTrue);
    });

    test('travel fee: base fee within 10 km, then per km rounded to 5', () {
      expect(Pricing.travelFee(200, null), 200);
      expect(Pricing.travelFee(200, 8), 200);
      expect(Pricing.travelFee(200, 20), 260); // 200 + 10 km × 6
      expect(Pricing.travelFee(200, 13.4) % 5, 0);
    });

    test('deposit and commission follow the business model', () {
      expect(AppConst.depositRate, 0.20);
      expect(AppConst.commissionRate, 0.12);
      expect(Pricing.deposit(5000), 1000);
      expect(Pricing.commission(5000), 600);
      expect(Pricing.commission(5000) < Pricing.deposit(5000), isTrue);
    });
  });

  group('LookMatcher', () {
    test('ranks by share of matched tags, then verified and rating', () {
      final ranked = LookMatcher.rank(
        ['soft glam', 'nude lip', 'low bun', 'winged liner'],
        [
          artist('one', tags: ['soft glam']),
          artist('three', tags: ['soft glam', 'nude lip', 'low bun', 'red lip']),
          artist('none', tags: ['graphic liner']),
          artist('twoA', tags: ['nude lip', 'low bun'], rating: 4),
          artist('twoB', tags: ['nude lip', 'low bun'], verified: true),
        ],
      );
      expect(ranked.map((m) => m.artist.uid), ['three', 'twoB', 'twoA', 'one']);
      expect(ranked.first.score, 75);
      expect(ranked.first.matched, ['soft glam', 'nude lip', 'low bun']);
    });

    test('no tags, no matches', () {
      expect(LookMatcher.rank([], [artist('a', tags: ['soft glam'])]), isEmpty);
    });
  });

  group('ArtistFilters', () {
    final all = [
      artist('cheap', areas: ['Maadi'], rating: 4.8, reviews: 20, photos: 5),
      artist('pricey', areas: ['Zamalek'], rating: 4.2, verified: true,
          services: const [ArtistService(id: 'bridal_makeup', name: 'B', category: ServiceCategory.makeup,
              priceMin: 9000, priceMax: 12000, minutes: 120)]),
      artist('busy', blocked: ['2026-12-20'], occasions: ['graduation'], tags: ['soft glam']),
      artist('empty', services: const []),
    ];

    test('artists without services are never listed', () {
      expect(const ArtistFilters().apply(all).map((a) => a.uid), isNot(contains('empty')));
    });

    test('each filter narrows the list', () {
      expect(const ArtistFilters(area: 'Zamalek').apply(all).single.uid, 'pricey');
      expect(const ArtistFilters(maxPrice: 1000).apply(all).map((a) => a.uid),
          unorderedEquals(['cheap', 'busy']));
      expect(const ArtistFilters(minRating: 4.5).apply(all).single.uid, 'cheap');
      expect(const ArtistFilters(occasion: 'graduation').apply(all).single.uid, 'busy');
      expect(const ArtistFilters(style: 'soft glam').apply(all).single.uid, 'busy');
      expect(const ArtistFilters(verifiedOnly: true).apply(all).single.uid, 'pricey');
      expect(ArtistFilters(date: DateTime(2026, 12, 20)).apply(all).map((a) => a.uid),
          isNot(contains('busy')));
      expect(const ArtistFilters(query: 'zamal').apply(all).single.uid, 'pricey');
    });

    test('sorting and active count', () {
      expect(const ArtistFilters(sort: ArtistSort.priceHigh).apply(all).first.uid, 'pricey');
      expect(const ArtistFilters().apply(all).first.uid, 'pricey'); // verified first
      const f = ArtistFilters(area: 'Maadi', minRating: 4, verifiedOnly: true);
      expect(f.activeCount, 3);
      expect(f.cleared().activeCount, 0);
      expect(f.copyWith(area: () => null).area, isNull);
    });
  });

  group('Simulated payment', () {
    test('Luhn check', () {
      expect(luhnValid('4242424242424242'), isTrue);
      expect(luhnValid('4242424242424241'), isFalse);
      expect(luhnValid('1234'), isFalse);
    });

    test('expiry must be MM/YY and not in the past', () {
      final now = DateTime(2026, 12, 13);
      expect(expiryValid('12/26', now), isTrue);
      expect(expiryValid('11/26', now), isFalse);
      expect(expiryValid('13/27', now), isFalse);
      expect(expiryValid('0127', now), isFalse);
    });
  });

  group('Booking helpers', () {
    test('QR secret format', () {
      final a = BookingRepo.newQrSecret('abc');
      final b = BookingRepo.newQrSecret('abc');
      expect(a, matches(RegExp(r'^ZAFFA:abc:[A-Z2-9]{12}$')));
      expect(a, isNot(b));
    });

    test('QR hash is lowercase hex SHA-256, as firestore.rules computes it', () {
      expect(BookingRepo.qrHash('abc'),
          'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
      expect(BookingRepo.qrHash(BookingRepo.newQrSecret('x')), hasLength(64));
    });

    test('who acts next, cancel and QR rules', () {
      Booking at(BookingStatus s) => Booking(
            id: 'b', clientId: 'c', artistId: 'a', status: s, occasionType: 'wedding',
            date: DateTime(2026, 12, 20), location: const GeoAddress(address: 'x'), people: const [],
          );
      expect(at(BookingStatus.requested).waitingForArtist, isTrue);
      expect(at(BookingStatus.countered).waitingForArtist, isTrue);
      expect(at(BookingStatus.offered).waitingForClient, isTrue);
      expect(at(BookingStatus.confirmed).clientCanCancel, isTrue);
      expect(at(BookingStatus.onTheWay).clientCanCancel, isFalse);
      expect(at(BookingStatus.onTheWay).showsQr, isTrue);
      expect(at(BookingStatus.arrived).showsQr, isFalse);
    });

    test('a day with a confirmed booking is not available (no double booking)', () {
      const a = ArtistProfile(uid: 'a', displayName: 'A', bookedDates: ['2026-12-20']);
      expect(a.isAvailableOn(DateTime(2026, 12, 20, 15)), isFalse);
      expect(a.isAvailableOn(DateTime(2026, 12, 21)), isTrue);
    });

    test('ETA is computed from when the artist left', () {
      final b = Booking(
        id: 'b', clientId: 'c', artistId: 'a', status: BookingStatus.onTheWay,
        occasionType: 'wedding', date: DateTime(2026, 12, 20), location: const GeoAddress(address: 'x'),
        people: const [], etaMinutes: 25, etaAt: DateTime(2026, 12, 20, 10),
      );
      expect(b.arrivesAt, DateTime(2026, 12, 20, 10, 25));
    });
  });

  group('REST parsers', () {
    test('OSRM route → km and minutes (with Cairo traffic factor)', () {
      final r = RouteService.parseOsrm(
          '{"code":"Ok","routes":[{"distance":12345.6,"duration":1200}]}');
      expect(r.km, 12.3);
      expect(r.minutes, 30);
      expect(r.estimated, isFalse);
      expect(() => RouteService.parseOsrm('{"code":"NoRoute","routes":[]}'), throwsFormatException);
    });

    test('Nominatim address is short and without repeats', () {
      final a = RouteService.parseNominatim(
          '{"display_name":"long","address":{"road":"Road 9","suburb":"Maadi","city":"Cairo","state":"Cairo"}}');
      expect(a, 'Road 9, Maadi, Cairo');
      expect(RouteService.parseNominatim('{"display_name":"Somewhere"}'), 'Somewhere');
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
}
