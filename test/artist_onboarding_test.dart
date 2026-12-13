import 'package:flutter_test/flutter_test.dart';
import 'package:zaffa/core/artist_onboarding_gate.dart';
import 'package:zaffa/core/constants.dart';
import 'package:zaffa/models/artist.dart';

void main() {
  group('Artist onboarding status', () {
    test('missing artist document requires onboarding', () {
      expect(
        ArtistOnboardingGate.fromProfile(null),
        ArtistOnboardingStatus.incomplete,
      );
    });

    test('missing completion field requires onboarding', () {
      expect(
        ArtistOnboardingGate.fromProfile({}),
        ArtistOnboardingStatus.incomplete,
      );
    });

    test('false completion requires onboarding', () {
      expect(
        ArtistOnboardingGate.fromProfile({'onboardingCompleted': false}),
        ArtistOnboardingStatus.incomplete,
      );
    });

    test('true completion skips onboarding', () {
      expect(
        ArtistOnboardingGate.fromProfile({'onboardingCompleted': true}),
        ArtistOnboardingStatus.completed,
      );
    });

    test('invalid completion value requires onboarding', () {
      expect(
        ArtistOnboardingGate.fromProfile({'onboardingCompleted': 'true'}),
        ArtistOnboardingStatus.incomplete,
      );
    });
  });

  group('Artist onboarding navigation', () {
    test('loading redirects to splash', () {
      expect(
        ArtistOnboardingGate.redirect(
          status: ArtistOnboardingStatus.loading,
          location: '/artist/requests',
        ),
        '/splash',
      );
    });

    test('loading does not repeatedly redirect splash', () {
      expect(
        ArtistOnboardingGate.redirect(
          status: ArtistOnboardingStatus.loading,
          location: '/splash',
        ),
        isNull,
      );
    });

    test('incomplete artist is redirected to onboarding', () {
      expect(
        ArtistOnboardingGate.redirect(
          status: ArtistOnboardingStatus.incomplete,
          location: '/artist/requests',
        ),
        '/artist/onboarding',
      );
    });

    test('incomplete artist can remain on onboarding', () {
      expect(
        ArtistOnboardingGate.redirect(
          status: ArtistOnboardingStatus.incomplete,
          location: '/artist/onboarding',
        ),
        isNull,
      );
    });

    test('completed artist can access the dashboard', () {
      expect(
        ArtistOnboardingGate.redirect(
          status: ArtistOnboardingStatus.completed,
          location: '/artist/requests',
        ),
        isNull,
      );
    });

    test('completed artist can edit professional profile', () {
      expect(
        ArtistOnboardingGate.redirect(
          status: ArtistOnboardingStatus.completed,
          location: '/artist/onboarding',
        ),
        isNull,
      );
    });

    test('onboarding error redirects to recovery screen', () {
      expect(
        ArtistOnboardingGate.redirect(
          status: ArtistOnboardingStatus.error,
          location: '/artist/requests',
        ),
        '/session-error',
      );
    });

    test('error screen does not cause a redirect loop', () {
      expect(
        ArtistOnboardingGate.redirect(
          status: ArtistOnboardingStatus.error,
          location: '/session-error',
        ),
        isNull,
      );
    });
  });

  group('Artist model compatibility', () {
    test('reads existing service field names', () {
      final service = ArtistService.fromMap({
        'id': 'bridal_makeup',
        'name': 'Bridal makeup',
        'category': 'makeup',
        'priceMin': 3000,
        'priceMax': 4500,
        'minutes': 120,
      });

      expect(service.priceMin, 3000);
      expect(service.priceMax, 4500);
      expect(service.minutes, 120);
    });

    test('reads required M2 service field names', () {
      final service = ArtistService.fromMap({
        'id': 'bridal_makeup',
        'name': 'Bridal makeup',
        'category': 'makeup',
        'priceFrom': 3000,
        'durationMin': 120,
      });

      expect(service.priceMin, 3000);
      expect(service.minutes, 120);
    });

    test('writes both service field formats', () {
      const service = ArtistService(
        id: 'bridal_makeup',
        name: 'Bridal makeup',
        category: ServiceCategory.makeup,
        priceMin: 3000,
        priceMax: 4500,
        minutes: 120,
      );

      final data = service.toMap();

      expect(data['priceMin'], 3000);
      expect(data['priceFrom'], 3000);
      expect(data['minutes'], 120);
      expect(data['durationMin'], 120);
    });

    test('artist travel radius can be updated', () {
      const artist = ArtistProfile(
        uid: 'test-artist',
        displayName: 'Test Studio',
        travelRadiusKm: 20,
      );

      final updated = artist.copyWith(travelRadiusKm: 35);

      expect(artist.travelRadiusKm, 20);
      expect(updated.travelRadiusKm, 35);
      expect(updated.displayName, 'Test Studio');
    });
  });
}
