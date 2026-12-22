import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'providers.dart';
import '../features/onboarding/onboarding_screen.dart';

import '../features/chat/chat_api.dart';
import '../features/chat/chat_screen.dart';
import '../features/chat/chat_summary_screen.dart';
import '../features/games/game_screen.dart';
import '../features/journey/journey_screen.dart';
import '../features/cards/cards_screen.dart';
import '../features/cards/review_session.dart';
import '../features/me/me_screen.dart';
import '../features/me/settings_screen.dart';
import '../features/story/story_screen.dart';
import '../features/today/today_screen.dart';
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
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => AppShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/journey',
                builder: (_, _) => const JourneyScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/today', builder: (_, _) => const TodayScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/cards', builder: (_, _) => const CardsScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [GoRoute(path: '/me', builder: (_, _) => const MeScreen())],
          ),
        ],
      ),
      GoRoute(
        path: '/day/:dayId/story',
        builder: (_, s) => StoryScreen(dayId: s.pathParameters['dayId']!),
      ),
      GoRoute(
        path: '/day/:dayId/game',
        builder: (_, s) => GameScreen(dayId: s.pathParameters['dayId']!),
      ),
      GoRoute(
        path: '/day/:dayId/chat',
        builder: (_, s) => ChatScreen(
          mode: ChatMode.daily,
          dayId: s.pathParameters['dayId'],
          focusWordId: s.uri.queryParameters['focusWordId'],
        ),
      ),
      GoRoute(
        path: '/chat',
        builder: (_, s) => ChatScreen(
          mode: ChatMode.free,
          focusWordId: s.uri.queryParameters['focusWordId'],
        ),
      ),
      GoRoute(
        path: '/chat/summary/:sessionId',
        builder: (_, s) =>
            ChatSummaryScreen(sessionId: s.pathParameters['sessionId']!),
      ),
      GoRoute(
        path: '/review',
        builder: (_, s) => ReviewSession(dayId: s.uri.queryParameters['dayId']),
      ),
      GoRoute(path: '/me/settings', builder: (_, _) => const SettingsScreen()),
    ],
  );
}
