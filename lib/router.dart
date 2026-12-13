// lib/router.dart
//
// go_router with role guards (requirement E):
//  * signed-out users only see the auth screens
//  * a new account must pick a role first
//  * clients can't open /artist/* and artists can't open /client/* (and only
//    admins see /admin/*)
//  * only the client reviews (/booking/:id/review), only the artist scans
//    the check-in QR (/booking/:id/scan)
//  * parameter routes: /booking/:id, /booking/:id/chat, /artists/:id,
//    /client/book/:artistId
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import 'features/admin/admin_screens.dart';
import 'features/artist/artist_edit_screen.dart';
import 'features/artist/calendar_screen.dart';
import 'features/artist/portfolio_screen.dart';
import 'features/artist/requests_screen.dart';
import 'features/auth/auth_screens.dart';
import 'features/booking/booking_detail_screen.dart';
import 'features/booking/chat_screen.dart';
import 'features/booking/qr_scan_screen.dart';
import 'features/booking/review_screen.dart';
import 'features/client/artist_detail_screen.dart';
import 'features/client/booking_form_screen.dart';
import 'features/client/client_bookings_screen.dart';
import 'features/client/discover_screen.dart';
import 'features/client/favorites_screen.dart';
import 'features/client/look_match_screen.dart';
import 'features/common/profile_screen.dart';
import 'features/common/shell.dart';
import 'models/app_user.dart';
import 'providers/artist_scope.dart';
import 'providers/scopes.dart';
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
          if (loc.startsWith('/booking/') && loc.endsWith('/review') && role != UserRole.client) {
            return home;
          }
          if (loc.startsWith('/booking/') && loc.endsWith('/scan') && role != UserRole.artist) {
            return home;
          }
          return null;
      }
    },
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
      GoRoute(path: '/sign-up', builder: (_, _) => const SignUpScreen()),
      GoRoute(path: '/choose-role', builder: (_, _) => const ChooseRoleScreen()),
      GoRoute(path: '/profile/edit', builder: (_, _) => const EditProfileScreen()),

      // ------------------------------------------------------------ client
      StatefulShellRoute.indexedStack(
        // ClientScope = StreamProviders for the client's bookings and the
        // artist catalogue, shared by every client tab.
        builder: (context, state, shell) => ClientScope(
          uid: session.uid ?? '',
          child: RoleShell(shell: shell, items: const [
            NavItem(Icons.search_outlined, Icons.search, 'Discover'),
            NavItem(Icons.event_note_outlined, Icons.event_note, 'Bookings'),
            NavItem(Icons.favorite_outline, Icons.favorite, 'Favorites'),
            NavItem(Icons.person_outline, Icons.person, 'Profile'),
          ]),
        ),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/client/discover',
              builder: (_, _) => const DiscoverScreen(),
              routes: [
                GoRoute(path: 'look', builder: (_, _) => const LookMatchScreen()),
              ],
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/client/bookings',
              builder: (_, _) => const ClientBookingsScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/client/favorites',
              builder: (_, _) => const FavoritesScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/client/profile', builder: (_, _) => const ProfileScreen()),
          ]),
        ],
      ),

      // ------------------------------------------------------------ artist
      StatefulShellRoute.indexedStack(
        // ArtistScope = StreamProviders for the artist's live profile and
        // portfolio, shared by every artist tab.
        builder: (context, state, shell) => ArtistScope(
          uid: session.uid ?? '',
          child: RoleShell(shell: shell, items: const [
            NavItem(Icons.inbox_outlined, Icons.inbox, 'Requests'),
            NavItem(Icons.calendar_month_outlined, Icons.calendar_month, 'Calendar'),
            NavItem(Icons.photo_library_outlined, Icons.photo_library, 'Portfolio'),
            NavItem(Icons.person_outline, Icons.person, 'Profile'),
          ]),
        ),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/artist/requests',
              builder: (_, _) => const RequestsScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/artist/calendar',
              builder: (_, _) => const CalendarScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/artist/portfolio',
              builder: (_, _) => const PortfolioScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/artist/profile',
              builder: (_, _) => const ProfileScreen(),
              routes: [
                GoRoute(path: 'edit', builder: (_, _) => const ArtistEditScreen()),
              ],
            ),
          ]),
        ],
      ),

      // ------------------------------------------------------------- admin
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AdminScope(
          uid: session.uid ?? '',
          child: RoleShell(shell: shell, items: const [
            NavItem(Icons.verified_outlined, Icons.verified, 'Artists'),
            NavItem(Icons.flag_outlined, Icons.flag, 'Reports'),
            NavItem(Icons.person_outline, Icons.person, 'Profile'),
          ]),
        ),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/admin/artists',
              builder: (_, _) => const AdminArtistsScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/admin/reviews',
              builder: (_, _) => const AdminReviewsScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(path: '/admin/profile', builder: (_, _) => const ProfileScreen()),
          ]),
        ],
      ),

      // ------------------------------------------------- shared, with params
      GoRoute(
        path: '/artists/:id',
        builder: (_, s) => ArtistDetailScreen(artistId: s.pathParameters['id']!),
      ),
      // Full-screen booking form (client only: guarded by the /client prefix).
      GoRoute(
        path: '/client/book/:artistId',
        builder: (_, s) => BookingFormScreen(artistId: s.pathParameters['artistId']!),
      ),
      GoRoute(
        path: '/booking/:id',
        builder: (_, s) => BookingDetailScreen(bookingId: s.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'chat',
            builder: (_, s) => ChatScreen(bookingId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: 'scan',
            builder: (_, s) => QrScanScreen(bookingId: s.pathParameters['id']!),
          ),
          GoRoute(
            path: 'review',
            builder: (_, s) => ReviewScreen(bookingId: s.pathParameters['id']!),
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
