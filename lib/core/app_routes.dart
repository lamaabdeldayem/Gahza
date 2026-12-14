// lib/core/app_routes.dart

import '../models/app_user.dart';

class AppRoutes {
  AppRoutes._();

  // Authentication
  static const splash = '/splash';
  static const welcome = '/welcome';
  static const login = '/sign-in';
  static const register = '/sign-up';
  static const chooseRole = '/choose-role';
  static const sessionError = '/session-error';
  static const permissions = '/permissions';

  // Common
  static const editProfile = '/profile/edit';
  static const permissionSettings = '/profile/permissions';

  // Client
  static const clientHome = '/client/discover';
  static const clientBookings = '/client/bookings';
  static const clientChats = '/client/chats';
  static const clientFavorites = '/client/favorites';
  static const clientProfile = '/client/profile';
  static const match = '/match';

  // Artist
  static const artistOnboarding = '/artist/onboarding';
  static const artistRequests = '/artist/requests';
  static const artistCalendar = '/artist/calendar';
  static const artistChats = '/artist/chats';
  static const artistPortfolio = '/artist/portfolio';
  static const artistProfile = '/artist/profile';

  // Admin
  static const adminArtists = '/admin/artists';
  static const adminReviews = '/admin/reviews';
  static const adminProfile = '/admin/profile';

  // Parameterized routes
  static const artistDetails = '/artist/:artistId';
  static const bookingDetails = '/booking/:bookingId';
  static const chatDetails = '/chat/:bookingId';

  // Route names
  static const artistDetailsName = 'artistDetails';
  static const bookingDetailsName = 'bookingDetails';
  static const chatDetailsName = 'chatDetails';
  static const matchName = 'match';

  static const authRoutes = {welcome, login, register};

  static const artistOnlyRoutes = {
    artistOnboarding,
    artistRequests,
    artistCalendar,
    artistChats,
    artistPortfolio,
    artistProfile,
  };

  static String homeFor(UserRole role) {
    return switch (role) {
      UserRole.client => clientHome,
      UserRole.artist => artistRequests,
      UserRole.admin => adminArtists,
    };
  }

  static String artistPath(String artistId) {
    return '/artist/${Uri.encodeComponent(artistId)}';
  }

  static String bookingPath(String bookingId) {
    return '/booking/${Uri.encodeComponent(bookingId)}';
  }

  static String requestReplyPath(String bookingId) {
    return '/artist/request/${Uri.encodeComponent(bookingId)}';
  }

  static String chatPath(String bookingId) {
    return '/chat/${Uri.encodeComponent(bookingId)}';
  }

  static String? signedOutRedirect(String location) {
    return authRoutes.contains(location) ? null : login;
  }

  static bool canAccess(UserRole role, String location) {
    final path = Uri.parse(location).path;

    // Client-only screens (+ reviewing a booking).
    if (path == '/client' ||
        path.startsWith('/client/') ||
        path == match ||
        (path.startsWith('/booking/') && path.endsWith('/review'))) {
      return role == UserRole.client;
    }

    // Artist workspace screens (+ answering a request).
    if (artistOnlyRoutes.contains(path) ||
        path.startsWith('/artist/request/') ||
        (path.startsWith('/booking/') && path.endsWith('/scan'))) {
      return role == UserRole.artist;
    }

    // Admin-only screens.
    if (path == '/admin' || path.startsWith('/admin/')) {
      return role == UserRole.admin;
    }

    // Shared artist details, booking details,
    // chat details and common profile screens.
    //
    // Firestore rules are still responsible for
    // verifying access to individual records.
    return true;
  }
}
