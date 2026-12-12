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
import 'package:provider/provider.dart';

import 'features/auth/auth_screens.dart';
import 'features/common/profile_screen.dart';
import 'features/common/shell.dart';
import 'features/portfolio/data/portfolio_repository.dart';
import 'features/portfolio/providers/portfolio_providers.dart';
import 'features/portfolio/screens/portfolio_screen.dart';
import 'features/look_matcher/screens/look_matcher_screen.dart';
import 'features/look_matcher/screens/artist_detail_screen.dart';
import 'features/booking/screens/booking_brief_screen.dart';
import 'features/reviews/services/review_summary_screen.dart';
import 'models/app_user.dart';
import 'providers/session_provider.dart';
import 'screens/gemini_test_screen.dart';
import 'screens/part3_dashboard.dart';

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

      // Do not redirect before registration finishes.
      if (session.isRegistering) {
        return loc == '/sign-up' ? null : '/sign-up';
      }

      // Keep the role selection screen open
      // until profile creation finishes.
      if (session.isCompletingProfile) {
        return loc == '/choose-role' ? null : '/choose-role';
      }

      switch (session.status) {
        case SessionStatus.loading:
          return loc == '/splash' ? null : '/splash';

        case SessionStatus.signedOut:
          return _authRoutes.contains(loc) ? null : '/welcome';

        case SessionStatus.needsProfile:
          return loc == '/choose-role' ? null : '/choose-role';

        case SessionStatus.error:
          return loc == '/session-error' ? null : '/session-error';

        case SessionStatus.ready:
          final role = session.role!;
          final home = homeFor(role);
          if (loc == '/splash' ||
              loc == '/choose-role' ||
              loc == '/session-error' ||
              _authRoutes.contains(loc)) {
            return home;
          }

          // Client route guard.
          if (loc.startsWith('/client') && role != UserRole.client) {
            return home;
          }

          // Artist route guard.
          if (loc.startsWith('/artist/') && role != UserRole.artist) {
            return home;
          }

          // Admin route guard.
          if (loc.startsWith('/admin') && role != UserRole.admin) {
            return home;
          }
          return null;
      }
    },

    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),

      GoRoute(
        path: '/session-error',
        builder: (context, state) => Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.cloud_off_outlined, size: 72),

                    const SizedBox(height: 24),

                    Text(
                      'Unable to load your account',
                      style: Theme.of(context).textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 12),

                    Text(
                      session.errorMessage ??
                          'Please check your connection '
                              'and try again.',
                      textAlign: TextAlign.center,
                    ),

                    const SizedBox(height: 24),

                    FilledButton.icon(
                      onPressed: session.retrySession,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Try again'),
                    ),

                    const SizedBox(height: 12),

                    OutlinedButton.icon(
                      onPressed: () async {
                        try {
                          await session.signOut();
                        } catch (_) {
                          if (!context.mounted) return;

                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Unable to sign out. '
                                'Please try again.',
                              ),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.logout),
                      label: const Text('Sign out'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),

      GoRoute(path: '/welcome', builder: (_, _) => const WelcomeScreen()),
      GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
      GoRoute(path: '/sign-up', builder: (_, _) => const SignUpScreen()),
      GoRoute(
        path: '/choose-role',
        builder: (_, _) => const ChooseRoleScreen(),
      ),
      GoRoute(
        path: '/profile/edit',
        builder: (_, _) => const EditProfileScreen(),
      ),

      // ------------------------------------------------------------ client
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => RoleShell(
          shell: shell,
          items: const [
            NavItem(Icons.search_outlined, Icons.search, 'Discover'),
            NavItem(Icons.event_note_outlined, Icons.event_note, 'Bookings'),
            NavItem(Icons.favorite_outline, Icons.favorite, 'Favorites'),
            NavItem(Icons.person_outline, Icons.person, 'Profile'),
          ],
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/client/discover',
                builder: (_, _) => const ComingSoon(
                  title: 'Discover artists',
                  icon: Icons.search,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/client/bookings',
                builder: (_, _) => const ComingSoon(
                  title: 'My bookings',
                  icon: Icons.event_note,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/client/favorites',
                builder: (_, _) =>
                    const ComingSoon(title: 'Favorites', icon: Icons.favorite),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/client/profile',
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),

      // ------------------------------------------------------------ artist
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => RoleShell(
          shell: shell,
          items: const [
            NavItem(Icons.inbox_outlined, Icons.inbox, 'Requests'),
            NavItem(
              Icons.calendar_month_outlined,
              Icons.calendar_month,
              'Calendar',
            ),
            NavItem(
              Icons.photo_library_outlined,
              Icons.photo_library,
              'Portfolio',
            ),
            NavItem(Icons.person_outline, Icons.person, 'Profile'),
          ],
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/artist/requests',
                builder: (_, _) =>
                    const ComingSoon(title: 'Requests', icon: Icons.inbox),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/artist/calendar',
                builder: (_, _) => const ComingSoon(
                  title: 'Calendar',
                  icon: Icons.calendar_month,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/artist/portfolio',
                builder: (context, _) {
                  final uid = context.read<SessionProvider>().uid;
                  if (uid == null) {
                    return const ComingSoon(
                      title: 'Portfolio',
                      icon: Icons.photo_library,
                    );
                  }
                  final repository = PortfolioRepository(artistId: uid);
                  return portfolioStreamProvider(
                    repository: repository,
                    child: PortfolioScreen(repository: repository),
                  );
                },
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/artist/profile',
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),

      // ------------------------------------------------------------- admin
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => RoleShell(
          shell: shell,
          items: const [
            NavItem(Icons.verified_outlined, Icons.verified, 'Artists'),
            NavItem(Icons.flag_outlined, Icons.flag, 'Reports'),
            NavItem(Icons.person_outline, Icons.person, 'Profile'),
          ],
        ),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/artists',
                builder: (_, _) => const ComingSoon(
                  title: 'Verify artists',
                  icon: Icons.verified,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/reviews',
                builder: (_, _) => const ComingSoon(
                  title: 'Reported reviews',
                  icon: Icons.flag,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/admin/profile',
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),

      // ------------------------------------------------- shared, with params
      GoRoute(
        path: '/artists/:id',
        builder: (_, s) =>
            ArtistDetailScreen(artistId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/client/look-matcher',
        builder: (_, _) => const LookMatcherScreen(),
      ),
      GoRoute(
        path: '/booking/test',
        builder: (_, _) => const BookingBriefScreen(),
      ),
      GoRoute(
        path: '/booking/:id',
        builder: (_, s) =>
            BookingBriefScreen(bookingId: s.pathParameters['id']),
        routes: [
          GoRoute(
            path: 'chat',
            builder: (_, s) =>
                ComingSoon(title: 'Chat ${s.pathParameters['id']}'),
          ),
        ],
      ),
      GoRoute(path: '/part3-test', builder: (_, _) => const Part3Dashboard()),
      GoRoute(
        path: '/part3/review-summary',
        builder: (_, state) => ReviewSummaryScreen(
          artistId: state.uri.queryParameters['artistId'],
        ),
      ),
      GoRoute(
        path: '/part3/gemini-test',
        builder: (_, _) => const GeminiTestScreen(),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(),
      body: Center(child: Text('Page not found: ${state.uri}')),
    ),
  );
}
