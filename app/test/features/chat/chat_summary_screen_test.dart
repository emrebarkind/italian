import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/features/chat/chat_api.dart';
import 'package:viaggio/features/chat/chat_summary_screen.dart';
import 'package:viaggio/features/gatto/gatto_avatar.dart';

import 'chat_fakes.dart';

void main() {
  late FakeChatApi api;

  setUp(() => api = FakeChatApi());

  Future<void> pump(WidgetTester t, {UserRepository? repo}) async {
    final router = GoRouter(
      initialLocation: '/chat/summary/s1',
      routes: [
        GoRoute(
          path: '/chat/summary/:sessionId',
          builder: (_, s) =>
              ChatSummaryScreen(sessionId: s.pathParameters['sessionId']!),
        ),
        GoRoute(path: '/speak', builder: (_, _) => const Text('at /speak')),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          chatApiProvider.overrideWithValue(api),
          if (repo != null) userRepositoryProvider.overrideWithValue(repo),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 24, 9)),
        ],
        child: MaterialApp.router(
          theme: buildTheme(RegionPalette.rome),
          routerConfig: router,
        ),
      ),
    );
    await t.pump();
  }

  for (final (score, mood) in [
    (80, GattoMood.happy),
    (79, GattoMood.idle),
    (50, GattoMood.idle),
    (49, GattoMood.thinking),
    (0, GattoMood.thinking),
  ]) {
    testWidgets('shows conversation score $score with $mood and phrases', (
      t,
    ) async {
      await pump(t);
      api
          .session('s1')
          .add(
            ChatSessionDoc.fromMap({
              'status': 'ended',
              'summary': {
                'score': score,
                'scoreReason': 'Keep practising!',
                'savedPhrases': ['Per favore', 'Il conto'],
              },
            }),
          );
      await t.pump();
      expect(t.widget<GattoAvatar>(find.byType(GattoAvatar)).mood, mood);
      // No general score number: the task line is feedback only.
      expect(find.text('Conversation score'), findsNothing);
      expect(find.text('$score'), findsNothing);
      expect(find.byKey(const ValueKey('summary-task')), findsOneWidget);
      expect(find.text('Keep practising!'), findsOneWidget);
      await t.scrollUntilVisible(find.text('Il conto'), 120);
      expect(find.byKey(const ValueKey('summary-phrases')), findsOneWidget);
      expect(find.text('Phrases to keep'), findsOneWidget);
      expect(find.text('Il conto'), findsOneWidget);
    });
  }

  testWidgets('waits for the summary, then shows words and corrections', (
    t,
  ) async {
    await pump(t);
    expect(find.text('Gatto is writing your summary…'), findsOneWidget);

    api.session('s1').add(const ChatSessionDoc(status: 'started'));
    await t.pump();
    expect(find.text('Gatto is writing your summary…'), findsOneWidget);

    api
        .session('s1')
        .add(
          const ChatSessionDoc(
            status: 'ended',
            summaryWritten: true,
            summary: ChatSummary(
              usedWords: [
                UsedWord(id: 'w_grazie', italian: 'grazie', english: 'thanks'),
              ],
              corrections: [
                Correction(said: 'Io chiamo Emre', better: 'Mi chiamo Emre'),
              ],
            ),
          ),
        );
    await t.pump();
    expect(find.text('grazie'), findsOneWidget);
    expect(find.byKey(const ValueKey('summary-task')), findsNothing);
    expect(find.byKey(const ValueKey('summary-phrases')), findsNothing);
    expect(find.byKey(const ValueKey('summary-correction-0')), findsOneWidget);
    expect(find.text('You said'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_forward), findsOneWidget);
    expect(find.text('More natural'), findsOneWidget);
    expect(find.text('Io chiamo Emre'), findsOneWidget);
    expect(find.text('Mi chiamo Emre'), findsOneWidget);

    await t.tap(find.text('Continue'));
    await t.pumpAndSettle();
    expect(find.text('at /speak'), findsOneWidget);
  });

  testWidgets('Continue returns to the screen the chat was opened from', (
    t,
  ) async {
    for (final origin in ['/story', '/speak']) {
      final router = GoRouter(
        initialLocation: origin,
        routes: [
          GoRoute(path: '/story', builder: (_, _) => const Text('at /story')),
          GoRoute(path: '/speak', builder: (_, _) => const Text('at /speak')),
          GoRoute(path: '/chat', builder: (_, _) => const Text('at /chat')),
          GoRoute(
            path: '/chat/summary/:sessionId',
            builder: (_, s) =>
                ChatSummaryScreen(sessionId: s.pathParameters['sessionId']!),
          ),
        ],
      );
      await t.pumpWidget(
        ProviderScope(
          key: ValueKey(origin),
          overrides: [chatApiProvider.overrideWithValue(api)],
          child: MaterialApp.router(
            theme: buildTheme(RegionPalette.rome),
            routerConfig: router,
          ),
        ),
      );
      unawaited(router.push('/chat'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      unawaited(router.pushReplacement('/chat/summary/s1'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('Continue'));
      await t.pumpAndSettle();
      expect(find.text('at $origin'), findsOneWidget);
      expect(router.canPop(), isFalse);
    }
  });

  testWidgets('times out after ~20 s with a Continue button', (t) async {
    await pump(t);
    await t.pump(const Duration(seconds: 21));
    expect(find.byKey(const ValueKey('summary-timeout')), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('a session without a summary says so', (t) async {
    await pump(t);
    api
        .session('s1')
        .add(const ChatSessionDoc(status: 'empty', summaryWritten: true));
    await t.pump();
    expect(find.byKey(const ValueKey('summary-none')), findsOneWidget);
  });

  testWidgets('the primary error shows as "Did you mean …?" with its reason', (
    t,
  ) async {
    await pump(t);
    api
        .session('s1')
        .add(
          ChatSessionDoc.fromMap({
            'status': 'ended',
            'summary': {
              'score': 70,
              'scoreReason': 'Good try!',
              'corrections': [
                {'said': 'la conta', 'better': 'il conto'},
              ],
              'primaryError': {
                'span': 'la conta',
                'corrected': 'il conto',
                'didYouMean': 'Vorrei il conto?',
                'reasonEn': 'The bill is "il conto".',
              },
            },
          }),
        );
    await t.pump();
    final card = find.byKey(const ValueKey('summary-did-you-mean'));
    await t.scrollUntilVisible(card, 120);
    expect(find.text('Did you mean "Vorrei il conto?"'), findsOneWidget);
    expect(find.text('The bill is "il conto".'), findsOneWidget);
    expect(find.text('You said: la conta'), findsOneWidget);
  });

  testWidgets('no primary error, no did-you-mean card', (t) async {
    await pump(t);
    api
        .session('s1')
        .add(
          ChatSessionDoc.fromMap({
            'status': 'ended',
            'summary': {'score': 95, 'scoreReason': 'Bravo!'},
          }),
        );
    await t.pump();
    expect(find.byKey(const ValueKey('summary-did-you-mean')), findsNothing);
  });

  testWidgets('a scored summary is speaking evidence (score / 100)', (t) async {
    final db = FakeFirebaseFirestore();
    await pump(
      t,
      repo: UserRepository(firestore: db, uid: 'u1'),
    );
    api
        .session('s1')
        .add(
          ChatSessionDoc.fromMap({
            'status': 'ended',
            'summary': {'score': 80, 'scoreReason': 'Bravo!'},
          }),
        );
    await t.pump();
    await t.pump();
    final ev = (await db.collection('users/u1/skills').get()).docs.single;
    expect(ev.data(), containsPair('skill', 'speaking'));
    expect(ev.data(), containsPair('score', 0.8));
    expect(ev.data(), containsPair('source', 'chat:s1'));
  });

  testWidgets('never says Bravissimo next to a "Did you mean" card', (t) async {
    await pump(t);
    api
        .session('s1')
        .add(
          const ChatSessionDoc(
            status: 'ended',
            summaryWritten: true,
            summary: ChatSummary(
              usedWords: [],
              corrections: [],
              primaryError: PrimaryError(
                span: 'Io volere',
                corrected: 'Vorrei',
                didYouMean: 'Vorrei un caffè?',
                reasonEn: 'Use the conjugated form.',
              ),
            ),
          ),
        );
    await t.pump();
    expect(find.byKey(const ValueKey('summary-did-you-mean')), findsOneWidget);
    expect(find.text('No corrections. Bravissimo!'), findsNothing);
  });
}
