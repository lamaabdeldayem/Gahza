import 'package:flutter_test/flutter_test.dart';

import 'package:zaffa/core/app_routes.dart';
import 'package:zaffa/models/app_user.dart';

void main() {
  group('Role home routes', () {
    test('client opens client home', () {
      expect(AppRoutes.homeFor(UserRole.client), '/client/discover');
    });

    test('artist opens requests', () {
      expect(AppRoutes.homeFor(UserRole.artist), '/artist/requests');
    });

    test('admin opens artist verification', () {
      expect(AppRoutes.homeFor(UserRole.admin), '/admin/artists');
    });
  });

  group('Signed-out route guards', () {
    test('signed-out user can open login', () {
      expect(AppRoutes.signedOutRedirect('/sign-in'), isNull);
    });

    test('signed-out user can register', () {
      expect(AppRoutes.signedOutRedirect('/sign-up'), isNull);
    });

    test('signed-out user can view welcome', () {
      expect(AppRoutes.signedOutRedirect('/welcome'), isNull);
    });

    test('signed-out user cannot open client home', () {
      expect(AppRoutes.signedOutRedirect('/client/discover'), '/sign-in');
    });

    test('signed-out user cannot open artist requests', () {
      expect(AppRoutes.signedOutRedirect('/artist/requests'), '/sign-in');
    });

    test('signed-out user cannot open booking details', () {
      expect(AppRoutes.signedOutRedirect('/booking/test123'), '/sign-in');
    });

    test('signed-out user cannot open chat details', () {
      expect(AppRoutes.signedOutRedirect('/chat/test123'), '/sign-in');
    });

    test('signed-out user cannot open matching', () {
      expect(AppRoutes.signedOutRedirect('/match'), '/sign-in');
    });
  });

  group('Client route permissions', () {
    test('client can open client home', () {
      expect(
        AppRoutes.canAccess(UserRole.client, AppRoutes.clientHome),
        isTrue,
      );
    });

    test('client can open AI matching', () {
      expect(AppRoutes.canAccess(UserRole.client, AppRoutes.match), isTrue);
    });

    test('client cannot open artist workspace', () {
      for (final route in AppRoutes.artistOnlyRoutes) {
        expect(
          AppRoutes.canAccess(UserRole.client, route),
          isFalse,
          reason: route,
        );
      }
    });

    test('client cannot open admin dashboard', () {
      expect(
        AppRoutes.canAccess(UserRole.client, AppRoutes.adminArtists),
        isFalse,
      );
    });

    test('client can view an artist profile', () {
      expect(AppRoutes.canAccess(UserRole.client, '/artist/artist123'), isTrue);
    });
  });

  group('Artist route permissions', () {
    test('artist can access all artist workspace pages', () {
      for (final route in AppRoutes.artistOnlyRoutes) {
        expect(
          AppRoutes.canAccess(UserRole.artist, route),
          isTrue,
          reason: route,
        );
      }
    });

    test('artist cannot access client home', () {
      expect(
        AppRoutes.canAccess(UserRole.artist, AppRoutes.clientHome),
        isFalse,
      );
    });

    test('artist cannot access AI matching', () {
      expect(AppRoutes.canAccess(UserRole.artist, AppRoutes.match), isFalse);
    });

    test('artist cannot access admin dashboard', () {
      expect(
        AppRoutes.canAccess(UserRole.artist, AppRoutes.adminArtists),
        isFalse,
      );
    });
  });

  group('Admin route permissions', () {
    test('admin can access admin workspace', () {
      for (final route in [
        AppRoutes.adminArtists,
        AppRoutes.adminReviews,
        AppRoutes.adminProfile,
      ]) {
        expect(AppRoutes.canAccess(UserRole.admin, route), isTrue);
      }
    });

    test('admin cannot open artist workspace', () {
      expect(
        AppRoutes.canAccess(UserRole.admin, AppRoutes.artistRequests),
        isFalse,
      );
    });

    test('admin cannot open client workspace', () {
      expect(
        AppRoutes.canAccess(UserRole.admin, AppRoutes.clientHome),
        isFalse,
      );
    });
  });

  group('Shared routes', () {
    test('roles can navigate to booking details', () {
      for (final role in UserRole.values) {
        expect(AppRoutes.canAccess(role, '/booking/booking123'), isTrue);
      }
    });

    test('roles can navigate to chat details', () {
      for (final role in UserRole.values) {
        expect(AppRoutes.canAccess(role, '/chat/booking123'), isTrue);
      }
    });

    test('roles can edit their own profile', () {
      for (final role in UserRole.values) {
        expect(AppRoutes.canAccess(role, AppRoutes.editProfile), isTrue);
      }
    });

    test('role guard handles query parameters', () {
      expect(
        AppRoutes.canAccess(UserRole.client, '/artist/requests?filter=new'),
        isFalse,
      );
    });
  });

  group('Parameterized route generation', () {
    test('generates artist details path', () {
      expect(AppRoutes.artistPath('artist123'), '/artist/artist123');
    });

    test('generates booking details path', () {
      expect(AppRoutes.bookingPath('booking123'), '/booking/booking123');
    });

    test('generates chat details path', () {
      expect(AppRoutes.chatPath('booking123'), '/chat/booking123');
    });

    test('encodes special characters in IDs', () {
      expect(AppRoutes.artistPath('artist 123'), '/artist/artist%20123');
    });
  });
}
