import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/core/constants.dart';
import 'package:zaffa/features/booking/data/booking_brief.dart';
import 'package:zaffa/features/booking/services/booking_brief_service.dart';
import 'package:zaffa/features/client/booking/booking_draft.dart';
import 'package:zaffa/features/look_matcher/data/look_matcher_models.dart';
import 'package:zaffa/models/artist.dart';
import 'package:zaffa/services/ai_service.dart';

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

  test('look matcher calculates Haversine distance when coordinates exist', () {
    final distance = LookMatcher.distanceKm(
      fromLat: 0,
      fromLng: 0,
      toLat: 0,
      toLng: 1,
    );
    expect(distance, closeTo(111.2, 0.2));
  });

  test('look matcher uses neutral distance when coordinates are missing', () {
    const matcher = LookMatcher();
    final match = matcher
        .rank(
          requestedTags: const ['soft glam'],
          artists: const [
            ArtistProfile(
              uid: 'a',
              displayName: 'A',
              styleTags: ['soft glam'],
              rating: 4,
            ),
          ],
          clientLat: 30,
          clientLng: 31,
        )
        .single;
    expect(match.distanceKm, isNull);
    expect(match.distanceScore, 0.5);
  });

  test('booking brief calculates artist price range per person count', () {
    final prices = BookingBriefService.calculatePriceRange(
      services: const ['makeup', 'hair'],
      artistPrices: const [
        ServicePrice(
          id: 'makeup',
          name: 'Makeup',
          priceMin: 800,
          priceMax: 1000,
          minutes: 60,
        ),
        ServicePrice(
          id: 'hair',
          name: 'Hair',
          priceMin: 600,
          priceMax: 900,
          minutes: 45,
        ),
      ],
      peopleCount: 2,
    );
    expect(prices.min, 2800);
    expect(prices.max, 3800);
    expect(prices.minutes, 105);
  });

  test('AI fallback and brief serialization remain safe', () {
    expect(AIService.fallbackMessage, contains('AI unavailable'));
    const brief = AiBookingBrief(
      tags: ['soft_glam'],
      summary: 'A concise look brief.',
      estimatedDurationMin: 90,
      suggestedMin: 800,
      suggestedMax: 1200,
    );
    expect(brief.toMap()['tags'], ['soft glam']);
  });

  test('booking brief prompt includes preparation and reference look data', () {
    final prompt = BookingBriefService.composePrompt(
      occasion: 'wedding',
      peopleCount: 2,
      services: const ['bridal_makeup'],
      referenceTags: const ['soft glam'],
      notes: 'Natural finish',
      preparationDetails: 'bride: bridal_makeup at 15:00',
      referencePhotoAttached: true,
    );
    expect(prompt, contains('Preparation details: bride: bridal_makeup at 15:00'));
    expect(prompt, contains('Reference look tags: soft glam'));
    expect(prompt, contains('Reference look photo attached: true'));
    expect(prompt, contains('Client notes: Natural finish'));
  });

  test('booking draft preserves Look Matcher reference tags', () {
    final draft = BookingDraft(referenceTags: const ['soft glam']);
    final restored = BookingDraft.fromMap(draft.toMap());
    expect(restored.referenceTags, ['soft glam']);
  });
}
