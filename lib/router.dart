// lib/router.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/app_routes.dart';
import 'core/artist_onboarding_gate.dart';
import 'core/l10n.dart';
import 'core/theme.dart';
import 'core/widgets.dart';

import 'features/artist/artist_calendar_screen.dart';
import 'features/artist/artist_onboarding_screen.dart';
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
import 'features/client/nearby_map_screen.dart';
import 'features/common/permissions_screen.dart';
import 'features/common/profile_screen.dart';
import 'features/common/session_error_screen.dart';
import 'features/common/shell.dart';
import 'features/booking/screens/booking_brief_screen.dart';
import 'features/reviews/services/review_summary_screen.dart';
import 'screens/gemini_test_screen.dart';
import 'screens/part3_dashboard.dart';
import 'features/look_matcher/screens/look_matcher_screen.dart';
import 'features/portfolio/data/portfolio_repository.dart';
import 'features/portfolio/providers/portfolio_providers.dart';
import 'features/portfolio/screens/portfolio_screen.dart';

import 'models/app_user.dart';
import 'providers/session_provider.dart';

// Preserve existing helper for compatibility.
String homeFor(UserRole role) => AppRoutes.homeFor(role);

GoRouter buildRouter(SessionProvider session) {
  return GoRouter(
    initialLocation: AppRoutes.splash,
    refreshListenable: session,
    debugLogDiagnostics: false,

    // ==========================================
    // AUTHENTICATION AND ROLE GUARDS
    // ==========================================
    redirect: (context, state) {
      final loc = state.uri.path;

      // Keep registration open until it finishes.
      if (session.isRegistering) {
        return loc == AppRoutes.register ? null : AppRoutes.register;
      }

      // Keep role selection open during profile creation.
      if (session.isCompletingProfile) {
        return loc == AppRoutes.chooseRole ? null : AppRoutes.chooseRole;
      }

      switch (session.status) {
        case SessionStatus.loading:
          return loc == AppRoutes.splash ? null : AppRoutes.splash;

        case SessionStatus.signedOut:
          // Normal application startup.
          if (loc == AppRoutes.splash) {
            return AppRoutes.welcome;
          }

          // Protected routes require login.
          return AppRoutes.signedOutRedirect(loc);

        case SessionStatus.needsProfile:
          return loc == AppRoutes.chooseRole ? null : AppRoutes.chooseRole;

        case SessionStatus.error:
          return loc == AppRoutes.sessionError ? null : AppRoutes.sessionError;

        case SessionStatus.ready:
          final role = session.role!;
          final home = AppRoutes.homeFor(role);

          // Explain permissions once per device before anything asks for them.
          if (!PermissionsPrimer.seen) {
            return loc == AppRoutes.permissions ? null : AppRoutes.permissions;
          }

          // Mandatory artist onboarding.
          if (role == UserRole.artist) {
            final onboardingStatus = session.artistOnboardingStatus;

            final onboardingRedirect = ArtistOnboardingGate.redirect(
              status: onboardingStatus,
              location: loc,
            );

            if (onboardingRedirect != null) {
              return onboardingRedirect;
            }

            // Stay on the correct waiting,
            // onboarding or error screen.
            if (onboardingStatus != ArtistOnboardingStatus.completed) {
              return null;
            }
          }

          // Authenticated users should not remain
          // on authentication or startup screens.
          if (loc == AppRoutes.splash ||
              loc == AppRoutes.chooseRole ||
              loc == AppRoutes.permissions ||
              loc == AppRoutes.sessionError ||
              AppRoutes.authRoutes.contains(loc)) {
            return home;
          }

          // Protect role-specific pages.
          if (!AppRoutes.canAccess(role, loc)) {
            return home;
          }

          return null;
      }
    },

    routes: [
      // ==========================================
      // STARTUP AND SESSION RECOVERY
      // ==========================================

      GoRoute(
        path: AppRoutes.splash,
        name: 'splash',
        builder: (_, _) => const SplashScreen(),
      ),

      GoRoute(
        path: AppRoutes.permissions,
        name: 'permissions',
        builder: (_, _) => const PermissionsScreen(),
      ),

      GoRoute(
        path: AppRoutes.sessionError,
        name: 'sessionError',
        builder: (_, _) => SessionErrorScreen(session: session),
      ),

      // ==========================================
      // AUTHENTICATION
      // ==========================================
      GoRoute(
        path: AppRoutes.welcome,
        name: 'welcome',
        builder: (_, _) => const WelcomeScreen(),
      ),

      GoRoute(
        path: AppRoutes.login,
        name: 'login',
        builder: (_, state) =>
            SignInScreen(initialEmail: state.uri.queryParameters['email']),
      ),

      GoRoute(
        path: AppRoutes.register,
        name: 'register',
        // /sign-up?role=client|artist comes from Welcome, where the role was
        // already picked, so the sign-up form doesn't ask again.
        builder: (_, state) {
          final role = state.uri.queryParameters['role'];
          return SignUpScreen(
            initialRole: role == 'artist' ? UserRole.artist : UserRole.client,
            roleChosen: role == 'artist' || role == 'client',
          );
        },
      ),

      GoRoute(
        path: AppRoutes.chooseRole,
        name: 'chooseRole',
        builder: (_, _) => const ChooseRoleScreen(),
      ),

      GoRoute(
        path: AppRoutes.editProfile,
        name: 'editProfile',
        builder: (_, _) => const EditProfileScreen(),
      ),

      GoRoute(
        path: AppRoutes.artistOnboarding,
        name: 'artistOnboarding',
        builder: (_, _) => const ArtistOnboardingScreen(),
      ),

      // ==========================================
      // CLIENT NAVIGATION
      //
      // Home | Match | Bookings | Chats | Profile
      // ==========================================
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => RoleShell(
          shell: shell,
          items: [
            const NavItem(Icons.home_outlined, Icons.home, 'Home'),
            const NavItem(
              Icons.auto_awesome_outlined,
              Icons.auto_awesome,
              'Match',
            ),
            const NavItem(
              Icons.event_note_outlined,
              Icons.event_note,
              'Bookings',
            ),
            NavItem(
              Icons.chat_bubble_outline,
              Icons.chat_bubble,
              'Chats',
              null,
              (icon) => ChatsBadge(child: icon),
            ),
            const NavItem(Icons.person_outline, Icons.person, 'Profile'),
          ],
        ),

        branches: [
          // TAB 1 — HOME
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.clientHome,
                name: 'clientHome',
                builder: (_, _) => const DiscoverScreen(),
              ),
            ],
          ),

          // TAB 2 — MATCH
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.match,
                name: AppRoutes.matchName,
                builder: (_, _) => const LookMatcherScreen(),
              ),
            ],
          ),

          // TAB 3 — BOOKINGS
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.clientBookings,
                name: 'clientBookings',
                builder: (_, _) => const MyBookingsScreen(),
              ),
            ],
          ),

          // TAB 4 — CHATS
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.clientChats,
                name: 'clientChats',
                builder: (_, _) => const ChatsScreen(),
              ),
            ],
          ),

          // TAB 5 — PROFILE
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.clientProfile,
                name: 'clientProfile',
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),

      // Preserve existing client routes.
      GoRoute(path: '/client/home', redirect: (_, _) => AppRoutes.clientHome),

      GoRoute(path: '/client/match', redirect: (_, _) => AppRoutes.match),

      // Map of artists near the client (client-only: starts with /client/).
      GoRoute(
        path: '/client/nearby',
        builder: (_, _) => const NearbyMapScreen(),
      ),

      GoRoute(
        path: AppRoutes.clientFavorites,
        name: 'clientFavorites',
        builder: (_, _) => const FavoritesScreen(),
      ),

      // "Build your occasion" (design 05). Starts with /client/, so only
      // clients can open it.
      GoRoute(
        path: '/client/book/:artistId',
        builder: (_, state) {
          final encoded = state.uri.queryParameters['referenceTags'] ?? '';
          final tags = encoded
              .split(',')
              .map(Uri.decodeComponent)
              .where((tag) => tag.trim().isNotEmpty)
              .toList();
          return BookingRequestScreen(
            artistId: state.pathParameters['artistId']!,
            initialReferenceTags: tags,
          );
        },
      ),

      // Temporary Part 3 test access; production workflows use the routes
      // above and the booking/review integrations below.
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

      // ==========================================
      // ARTIST NAVIGATION
      //
      // Requests | Calendar | Chats |
      // Portfolio | Profile
      // ==========================================
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => RoleShell(
          shell: shell,
          items: [
            NavItem(
              Icons.inbox_outlined,
              Icons.inbox,
              'Requests',
              null,
              (icon) => NewRequestsBadge(child: icon),
            ),
            const NavItem(
              Icons.calendar_month_outlined,
              Icons.calendar_month,
              'Calendar',
            ),
            NavItem(
              Icons.chat_bubble_outline,
              Icons.chat_bubble,
              'Chats',
              null,
              (icon) => ChatsBadge(child: icon),
            ),
            const NavItem(
              Icons.photo_library_outlined,
              Icons.photo_library,
              'Portfolio',
            ),
            const NavItem(Icons.person_outline, Icons.person, 'Profile'),
          ],
        ),

        branches: [
          // TAB 1 — REQUESTS
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.artistRequests,
                name: 'artistRequests',
                builder: (_, _) => const ArtistRequestsScreen(),
              ),
            ],
          ),

          // TAB 2 — CALENDAR
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.artistCalendar,
                name: 'artistCalendar',
                builder: (_, _) => const ArtistCalendarScreen(),
              ),
            ],
          ),

          // TAB 3 — CHATS
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.artistChats,
                name: 'artistChats',
                builder: (_, _) => const ChatsScreen(),
              ),
            ],
          ),

          // TAB 4 — PORTFOLIO
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.artistPortfolio,
                name: 'artistPortfolio',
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

          // TAB 5 — PROFILE
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.artistProfile,
                name: 'artistProfile',
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),

      // ==========================================
      // ADMIN NAVIGATION
      // ==========================================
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
                path: AppRoutes.adminArtists,
                name: 'adminArtists',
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
                path: AppRoutes.adminReviews,
                name: 'adminReviews',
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
                path: AppRoutes.adminProfile,
                name: 'adminProfile',
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),

      // ==========================================
      // SHARED PARAMETERIZED ROUTES
      // ==========================================

      // Artist details.
      //
      // Keep this AFTER the fixed artist routes,
      // otherwise "requests", "calendar", etc.
      // could be interpreted as artist IDs.
      GoRoute(
        path: AppRoutes.artistDetails,
        name: AppRoutes.artistDetailsName,
        builder: (_, state) =>
            ArtistProfileScreen(artistId: state.pathParameters['artistId']!),
      ),

      // Artist answers a request (design 07). Artist-only (AppRoutes.canAccess).
      GoRoute(
        path: '/artist/request/:bookingId',
        builder: (_, state) =>
            RequestReplyScreen(bookingId: state.pathParameters['bookingId']!),
      ),

      // Booking details.
      GoRoute(
        path: '/booking/test',
        builder: (_, _) => const BookingBriefScreen(),
      ),
      GoRoute(
        path: AppRoutes.bookingDetails,
        name: AppRoutes.bookingDetailsName,
        builder: (_, state) =>
            BookingDetailsScreen(bookingId: state.pathParameters['bookingId']!),
        routes: [
          GoRoute(
            path: 'review',
            // Part 4: ratings & reviews.
            builder: (_, _) => const ComingSoon(
              title: 'Leave a review',
              icon: Icons.star_rounded,
            ),
          ),
        ],
      ),

      // Booking conversation.
      GoRoute(
        path: AppRoutes.chatDetails,
        name: AppRoutes.chatDetailsName,
        builder: (_, state) =>
            ChatScreen(bookingId: state.pathParameters['bookingId']!),
      ),

      // ==========================================
      // LEGACY ROUTE COMPATIBILITY
      // ==========================================

      // Previous artist details route.
      GoRoute(
        path: '/artists/:id',
        redirect: (_, state) =>
            AppRoutes.artistPath(state.pathParameters['id']!),
      ),

      // Previous nested chat route.
      GoRoute(
        path: '/booking/:id/chat',
        redirect: (_, state) => AppRoutes.chatPath(state.pathParameters['id']!),
      ),
    ],

    // ==========================================
    // UNKNOWN ROUTES
    // ==========================================
    errorBuilder: (context, state) => Scaffold(
      backgroundColor: ZColors.porcelain,
      appBar: AppBar(),
      body: EmptyState(
        icon: Icons.explore_off_outlined,
        title: context.tr('Page not found', 'الصفحة مش موجودة'),
        message: state.uri.path,
        action: FilledButton(
          onPressed: () {
            final role = session.role;
            context.go(
              role == null ? AppRoutes.login : AppRoutes.homeFor(role),
            );
          },
          child: Text(context.tr('Go back home', 'ارجعي للرئيسية')),
        ),
      ),
    ),
  );
}
