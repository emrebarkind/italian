import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'providers.dart';
import '../features/onboarding/onboarding_screen.dart';

import '../features/chat/chat_api.dart';
import '../features/chat/chat_screen.dart';
import '../features/chat/chat_summary_screen.dart';
import '../features/course/course_screen.dart';
import '../features/exam/level_exam_screen.dart';
import '../features/exam/unit_exam_screen.dart';
import '../features/games/game_screen.dart';
import '../features/cards/cards_screen.dart';
import '../features/cards/review_session.dart';
import '../features/me/me_screen.dart';
import '../features/me/settings_screen.dart';
import '../features/notice/notice_screen.dart';
import '../features/speak/speak_screen.dart';
import '../features/story/story_screen.dart';
import '../features/writing/writing_screen.dart';
import '../features/shell/app_shell.dart';
import '../features/shell/daily_upkeep.dart';
import '../features/shell/start_screen.dart';

GoRouter buildRouter({required bool skipOnboarding, required WidgetRef ref}) {
  return GoRouter(
    initialLocation: skipOnboarding ? '/course' : '/start',
    redirect: (_, state) {
      if (skipOnboarding) return null;
      final hasProfile = ref.read(hasProfileProvider).value;
      final location = state.matchedLocation;
      // Unknown (loading, or a load error): wait on /start. An error must
      // never be read as "no profile", which would restart onboarding.
      if (hasProfile == null) return location == '/start' ? null : '/start';
      if (location == '/start') return hasProfile ? '/course' : '/onboarding';
      final onboarding = location == '/onboarding';
      if (!hasProfile && !onboarding) return '/onboarding';
      if (hasProfile && onboarding) return '/course';
      return null;
    },
    routes: [
      GoRoute(path: '/start', builder: (_, _) => const StartScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) =>
            DailyUpkeep(child: AppShell(navigationShell: shell)),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/course', builder: (_, _) => const CourseScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/speak', builder: (_, _) => const SpeakScreen()),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/keep', builder: (_, _) => const CardsScreen()),
            ],
          ),
        ],
      ),
      // Old paths, from before the Course, Speak and Keep tabs.
      GoRoute(path: '/today', redirect: (_, _) => '/course'),
      GoRoute(path: '/journey', redirect: (_, _) => '/course'),
      GoRoute(path: '/cards', redirect: (_, _) => '/keep'),
      GoRoute(
        path: '/day/:dayId/story',
        builder: (_, s) => StoryScreen(dayId: s.pathParameters['dayId']!),
      ),
      GoRoute(
        path: '/day/:dayId/notice',
        builder: (_, s) => NoticeScreen(dayId: s.pathParameters['dayId']!),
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
      GoRoute(
        path: '/unit/:unitId/exam',
        builder: (_, s) => UnitExamScreen(unitId: s.pathParameters['unitId']!),
      ),
      GoRoute(
        path: '/level/:level/exam',
        builder: (_, s) => LevelExamScreen(level: s.pathParameters['level']!),
      ),
      GoRoute(path: '/writing', builder: (_, _) => const WritingScreen()),
      GoRoute(path: '/me', builder: (_, _) => const MeScreen()),
      GoRoute(path: '/me/settings', builder: (_, _) => const SettingsScreen()),
    ],
  );
}
