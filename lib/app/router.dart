import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/providers.dart';
import '../features/applications/apps_screen.dart';
import '../features/dashboard/home_screen.dart';
import '../features/focus/active_session_screen.dart';
import '../features/focus/profile_editor_screen.dart';
import '../features/focus/profiles_screen.dart';
import '../features/focus/session_setup_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/onboarding/permissions_screen.dart';
import '../features/schedules/schedules_screen.dart';
import '../features/settings/legal_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/shell/shell.dart';
import '../features/splash/splash_screen.dart';
import '../features/statistics/stats_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/splash',
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(
        path: '/permissions',
        builder: (_, state) => PermissionsScreen(fromOnboarding: state.uri.queryParameters['first'] == '1'),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [GoRoute(path: '/home', builder: (_, _) => const HomeScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/apps', builder: (_, _) => const AppsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/focus', builder: (_, _) => const ProfilesScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/stats', builder: (_, _) => const StatsScreen())]),
          StatefulShellBranch(routes: [GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen())]),
        ],
      ),
      GoRoute(
        path: '/session',
        pageBuilder: (_, _) => const MaterialPage(fullscreenDialog: true, child: ActiveSessionScreen()),
      ),
      GoRoute(
        path: '/start',
        builder: (_, state) => SessionSetupScreen(profileId: state.uri.queryParameters['profile']),
      ),
      GoRoute(
        path: '/profile/:id',
        builder: (_, state) => ProfileEditorScreen(profileId: state.pathParameters['id']!),
      ),
      GoRoute(path: '/schedules', builder: (_, _) => const SchedulesScreen()),
      GoRoute(path: '/legal/:doc', builder: (_, state) => LegalScreen(doc: state.pathParameters['doc']!)),
    ],
    redirect: (context, state) {
      final onboarded = ref.read(settingsProvider).onboardingCompleted;
      final loc = state.matchedLocation;
      if (!onboarded && loc != '/splash' && loc != '/onboarding' && !loc.startsWith('/permissions') && !loc.startsWith('/legal')) {
        return '/onboarding';
      }
      return null;
    },
  );
});
