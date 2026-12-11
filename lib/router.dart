// lib/router.dart
//
// go_router with role guards (requirement E):
//  * signed-out users only see the auth screens
//  * a new account must pick a role first
//  * clients can't open /artist/* and artists can't open /client/* (and only
//    admins see /admin/*)
//  * parameter routes: /booking/:id, /booking/:id/chat, /artists/:id ...
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'features/artist/artist_calendar_screen.dart';
import 'features/artist/artist_requests_screen.dart';
import 'features/artist/request_reply_screen.dart';
import 'features/auth/auth_screens.dart';
import 'features/booking/booking_details_screen.dart';
import 'features/chat/chat_screen.dart';
import 'features/chat/chats_screen.dart';
import 'features/client/artist_profile_screen.dart';
import 'features/client/booking/booking_request_screen.dart';
import 'features/client/bookings/my_bookings_screen.dart';
import 'features/client/discover_screen.dart';
import 'features/client/favorites_screen.dart';
import 'features/common/profile_screen.dart';
import 'features/common/shell.dart';
import 'models/app_user.dart';
import 'providers/session_provider.dart';

String homeFor(UserRole role) => switch (role) {
      UserRole.client => '/client/discover',
      UserRole.artist => '/artist/requests',
      UserRole.admin => '/admin/artists',
    };

const _authRoutes = {'/welcome', '/sign-in', '/sign-up'};

GoRouter buildRouter(SessionProvider session) {
  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: session,
    debugLogDiagnostics: false,
    redirect: (context, state) {
      final loc = state.matchedLocation;
      switch (session.status) {
        case SessionStatus.loading:
          return loc == '/splash' ? null : '/splash';
        case SessionStatus.signedOut:
          return _authRoutes.contains(loc) ? null : '/welcome';
        case SessionStatus.needsProfile:
          return loc == '/choose-role' ? null : '/choose-role';
        case SessionStatus.ready:
          final role = session.role!;
          final home = homeFor(role);
          if (loc == '/splash' || loc == '/choose-role' || _authRoutes.contains(loc)) {
            return home;
          }
          // role guards
          if (loc.startsWith('/client') && role != UserRole.client) return home;
          if (loc.startsWith('/artist/') && role != UserRole.artist) return home;
          if (loc.startsWith('/admin') && role != UserRole.admin) return home;
          return null;
      }
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
      GoRoute(
        path: '/sign-up',
        // /sign-up?role=artist preselects "I'm an artist" (from Welcome).
        builder: (_, s) => SignUpScreen(
          initialRole: s.uri.queryParameters['role'] == 'artist' ? UserRole.artist : UserRole.client,
        ),
      ),
      GoRoute(path: '/choose-role', builder: (_, _) => const ChooseRoleScreen()),
      GoRoute(path: '/profile/edit', builder: (_, _) => const EditProfileScreen()),

      // ------------------------------------------------------------ client
      // Bottom bar from the Gahza design: Home · Match · Bookings · Chats · Profile.
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => RoleShell(shell: shell, items: [
          const NavItem(Icons.home_outlined, Icons.home_rounded, 'Home'),
          const NavItem(Icons.auto_awesome_outlined, Icons.auto_awesome, 'Match'),
          const NavItem(Icons.calendar_month_outlined, Icons.calendar_month, 'Bookings'),
          NavItem(Icons.chat_bubble_outline, Icons.chat_bubble, 'Chats', badge: (icon) => ChatsBadge(child: icon)),
          const NavItem(Icons.person_outline, Icons.person, 'Profile'),
        ]),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/client/discover', builder: (_, _) => const DiscoverScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/client/match',
              // Part 3 (Dana): AI look matcher.
              builder: (_, _) => const ComingSoon(title: 'AI look matcher', icon: Icons.auto_awesome),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/client/bookings', builder: (_, _) => const MyBookingsScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/client/chats',
              builder: (_, _) => const ChatsScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/client/profile', builder: (_, _) => const ProfileScreen()),
          ]),
        ],
      ),
      // Opened from the heart on Home (not a tab in the design).
      GoRoute(path: '/client/favorites', builder: (_, _) => const FavoritesScreen()),

      // ------------------------------------------------------------ artist
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => RoleShell(shell: shell, items: [
          NavItem(Icons.inbox_outlined, Icons.inbox, 'Requests', badge: (icon) => NewRequestsBadge(child: icon)),
          const NavItem(Icons.calendar_month_outlined, Icons.calendar_month, 'Calendar'),
          const NavItem(Icons.photo_library_outlined, Icons.photo_library, 'Portfolio'),
          const NavItem(Icons.person_outline, Icons.person, 'Profile'),
        ]),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/artist/requests', builder: (_, _) => const ArtistRequestsScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/artist/calendar', builder: (_, _) => const ArtistCalendarScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/artist/portfolio',
              builder: (_, _) => const ComingSoon(title: 'Portfolio', icon: Icons.photo_library),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/artist/profile', builder: (_, _) => const ProfileScreen()),
          ]),
        ],
      ),

      // ------------------------------------------------------------- admin
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => RoleShell(shell: shell, items: const [
          NavItem(Icons.verified_outlined, Icons.verified, 'Artists'),
          NavItem(Icons.flag_outlined, Icons.flag, 'Reports'),
          NavItem(Icons.person_outline, Icons.person, 'Profile'),
        ]),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/admin/artists',
              builder: (_, _) => const ComingSoon(title: 'Verify artists', icon: Icons.verified),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/admin/reviews',
              builder: (_, _) => const ComingSoon(title: 'Reported reviews', icon: Icons.flag),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/admin/profile', builder: (_, _) => const ProfileScreen()),
          ]),
        ],
      ),

      // Artist's chats list (from the chat icon on Requests). Artist-only.
      GoRoute(path: '/artist/chats', builder: (_, _) => const ChatsScreen()),

      // Artist answers a request (design 07). Starts with /artist/, so only
      // artists can open it (guard above). Full screen, no bottom bar.
      GoRoute(
        path: '/artist/request/:id',
        builder: (_, s) => RequestReplyScreen(bookingId: s.pathParameters['id']!),
      ),

      // ------------------------------------------------- shared, with params
      GoRoute(
        path: '/artists/:id',
        builder: (_, s) => ArtistProfileScreen(artistId: s.pathParameters['id']!),
      ),
      // "Build your occasion" (design 05). Starts with /client, so only
      // clients can open it (guard above).
      GoRoute(
        path: '/client/book/:artistId',
        builder: (_, s) => BookingRequestScreen(artistId: s.pathParameters['artistId']!),
      ),
      // Booking details / live status (design 06), for client and artist.
      // Push notifications open this route.
      GoRoute(
        path: '/booking/:id',
        builder: (_, s) => BookingDetailsScreen(bookingId: s.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'chat',
            builder: (_, s) => ChatScreen(bookingId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: 'review',
            // Part 4 (Lama): ratings & reviews.
            builder: (_, s) => const ComingSoon(title: 'Leave a review', icon: Icons.star_rounded),
          ),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(),
      body: Center(child: Text('Page not found: ${state.uri}')),
    ),
  );
}
