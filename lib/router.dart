// lib/router.dart

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'core/app_routes.dart';
import 'core/artist_onboarding_gate.dart';

import 'features/artist/artist_onboarding_screen.dart';
import 'features/auth/auth_screens.dart';
import 'features/common/profile_screen.dart';
import 'features/common/shell.dart';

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
        path: AppRoutes.sessionError,
        name: 'sessionError',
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
        builder: (_, _) => const SignInScreen(),
      ),

      GoRoute(
        path: AppRoutes.register,
        name: 'register',
        builder: (_, _) => const SignUpScreen(),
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
          items: const [
            NavItem(Icons.home_outlined, Icons.home, 'Home'),
            NavItem(Icons.auto_awesome_outlined, Icons.auto_awesome, 'Match'),
            NavItem(Icons.event_note_outlined, Icons.event_note, 'Bookings'),
            NavItem(Icons.chat_bubble_outline, Icons.chat_bubble, 'Chats'),
            NavItem(Icons.person_outline, Icons.person, 'Profile'),
          ],
        ),

        branches: [
          // TAB 1 — HOME
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.clientHome,
                name: 'clientHome',
                builder: (_, _) => const ComingSoon(
                  title: 'Discover artists',
                  icon: Icons.home,
                ),
              ),
            ],
          ),

          // TAB 2 — MATCH
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.match,
                name: AppRoutes.matchName,
                builder: (_, _) => const ComingSoon(
                  title: 'AI artist matching',
                  icon: Icons.auto_awesome,
                ),
              ),
            ],
          ),

          // TAB 3 — BOOKINGS
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.clientBookings,
                name: 'clientBookings',
                builder: (_, _) => const ComingSoon(
                  title: 'My bookings',
                  icon: Icons.event_note,
                ),
              ),
            ],
          ),

          // TAB 4 — CHATS
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.clientChats,
                name: 'clientChats',
                builder: (_, _) => const ComingSoon(
                  title: 'My conversations',
                  icon: Icons.chat_bubble,
                ),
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

      GoRoute(
        path: AppRoutes.clientFavorites,
        name: 'clientFavorites',
        builder: (_, _) =>
            const ComingSoon(title: 'Favorites', icon: Icons.favorite),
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
          items: const [
            NavItem(Icons.inbox_outlined, Icons.inbox, 'Requests'),
            NavItem(
              Icons.calendar_month_outlined,
              Icons.calendar_month,
              'Calendar',
            ),
            NavItem(Icons.chat_bubble_outline, Icons.chat_bubble, 'Chats'),
            NavItem(
              Icons.photo_library_outlined,
              Icons.photo_library,
              'Portfolio',
            ),
            NavItem(Icons.person_outline, Icons.person, 'Profile'),
          ],
        ),

        branches: [
          // TAB 1 — REQUESTS
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.artistRequests,
                name: 'artistRequests',
                builder: (_, _) =>
                    const ComingSoon(title: 'Requests', icon: Icons.inbox),
              ),
            ],
          ),

          // TAB 2 — CALENDAR
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.artistCalendar,
                name: 'artistCalendar',
                builder: (_, _) => const ComingSoon(
                  title: 'Calendar',
                  icon: Icons.calendar_month,
                ),
              ),
            ],
          ),

          // TAB 3 — CHATS
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.artistChats,
                name: 'artistChats',
                builder: (_, _) => const ComingSoon(
                  title: 'Artist conversations',
                  icon: Icons.chat_bubble,
                ),
              ),
            ],
          ),

          // TAB 4 — PORTFOLIO
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.artistPortfolio,
                name: 'artistPortfolio',
                builder: (_, _) => const ComingSoon(
                  title: 'Portfolio',
                  icon: Icons.photo_library,
                ),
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
        builder: (_, state) => ComingSoon(
          title: 'Artist ${state.pathParameters['artistId']}',
          icon: Icons.person,
        ),
      ),

      // Booking details.
      GoRoute(
        path: AppRoutes.bookingDetails,
        name: AppRoutes.bookingDetailsName,
        builder: (_, state) => ComingSoon(
          title: 'Booking ${state.pathParameters['bookingId']}',
          icon: Icons.event_note,
        ),
      ),

      // Booking conversation.
      GoRoute(
        path: AppRoutes.chatDetails,
        name: AppRoutes.chatDetailsName,
        builder: (_, state) => ComingSoon(
          title: 'Chat ${state.pathParameters['bookingId']}',
          icon: Icons.chat_bubble,
        ),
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
      appBar: AppBar(title: const Text('Page not found')),

      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 64),

              const SizedBox(height: 16),

              Text(
                'Page not found: ${state.uri.path}',
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 24),

              FilledButton.icon(
                onPressed: () {
                  final role = session.role;

                  context.go(
                    role == null ? AppRoutes.login : AppRoutes.homeFor(role),
                  );
                },
                icon: const Icon(Icons.home),
                label: const Text('Go back home'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
