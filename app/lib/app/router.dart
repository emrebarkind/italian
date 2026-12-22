import 'package:go_router/go_router.dart';

import '../features/placeholder/placeholder_screen.dart';
import '../features/shell/app_shell.dart';

GoRouter buildRouter({required bool skipOnboarding}) {
  return GoRouter(
    initialLocation: skipOnboarding ? '/today' : '/onboarding',
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (_, _) =>
            const PlaceholderScreen(title: 'Onboarding', keyName: 'onboarding'),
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
