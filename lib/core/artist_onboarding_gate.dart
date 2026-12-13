// lib/core/artist_onboarding_gate.dart

enum ArtistOnboardingStatus { loading, incomplete, completed, error }

class ArtistOnboardingGate {
  ArtistOnboardingGate._();

  static ArtistOnboardingStatus fromProfile(Map<String, dynamic>? data) {
    return data?['onboardingCompleted'] == true
        ? ArtistOnboardingStatus.completed
        : ArtistOnboardingStatus.incomplete;
  }

  static String? redirect({
    required ArtistOnboardingStatus status,
    required String location,
  }) {
    switch (status) {
      case ArtistOnboardingStatus.loading:
        return location == '/splash' ? null : '/splash';

      case ArtistOnboardingStatus.incomplete:
        return location == '/artist/onboarding' ? null : '/artist/onboarding';

      case ArtistOnboardingStatus.completed:
        return null;

      case ArtistOnboardingStatus.error:
        return location == '/session-error' ? null : '/session-error';
    }
  }
}
