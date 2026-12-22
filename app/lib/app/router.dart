import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'providers.dart';
import '../features/onboarding/onboarding_screen.dart';

import '../features/placeholder/placeholder_screen.dart';
import '../features/shell/app_shell.dart';

GoRouter buildRouter({required bool skipOnboarding, required WidgetRef ref}) {
  return GoRouter(
    initialLocation: skipOnboarding ? '/today' : '/onboarding',
    redirect: (_, state) {
      if (skipOnboarding) return null;
      final hasProfile = ref.read(hasProfileProvider).value;
      if (hasProfile == null) return null;
      final onboarding = state.matchedLocation == '/onboarding';
      if (!hasProfile && !onboarding) return '/onboarding';
      if (hasProfile && onboarding) return '/today';
      return null;
    },
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (_, _) => const OnboardingScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/journey',
              builder: (_, _) => const PlaceholderScreen(title: 'Journey'),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/today',
              builder: (_, _) => const PlaceholderScreen(title: 'Today'),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/cards',
              builder: (_, _) => const PlaceholderScreen(title: 'Cards'),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/me',
              builder: (_, _) => const PlaceholderScreen(title: 'Me'),
            ),
          ]),
        ],
      ),
      GoRoute(
        path: '/day/:dayId/story',
        builder: (_, s) => PlaceholderScreen(
            title: 'Story ${s.pathParameters['dayId']}', keyName: 'story'),
      ),
      GoRoute(
        path: '/day/:dayId/game',
        builder: (_, s) => PlaceholderScreen(
            title: 'Game ${s.pathParameters['dayId']}', keyName: 'game'),
      ),
      GoRoute(
        path: '/day/:dayId/chat',
        builder: (_, s) => PlaceholderScreen(
            title: 'Chat ${s.pathParameters['dayId']}', keyName: 'chat'),
      ),
      GoRoute(
        path: '/review',
        builder: (_, _) => const PlaceholderScreen(title: 'Review'),
      ),
    ],
  );
}
