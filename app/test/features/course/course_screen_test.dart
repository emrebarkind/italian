import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/gatto_colors.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/analytics.dart';
import 'package:viaggio/data/content_repository.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/assessment/unit_exam.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';
import 'package:viaggio/features/course/course_screen.dart';
import 'package:viaggio/features/course/step_card.dart';
import 'package:viaggio/features/games/game_screen.dart';
import 'package:viaggio/features/games/pattern_voice.dart';
import 'package:viaggio/ui/gatto_button.dart';
import 'package:viaggio/ui/gatto_state_view.dart';

import '../../support/exam_fixture.dart';
import '../../support/fakes.dart';
import '../../support/recording_analytics.dart';

const _themes = [
  'Ciao, Roma!',
  'Al bar',
  "Al mercato con un'amica",
  'In piazza',
  'Guarda!',
  'A tavola',
  'La passeggiata',
];
const _goals = [
  'Say hello and give your name',
  'Ask for something politely',
  'Say what you bought and what it cost',
  'Say what there is in the square',
  'Point at things and name them',
  'Order food and say you like it',
  'Suggest a walk and say goodbye',
];
const _sample = LessonPattern(
  italian: 'Vorrei un caffè, per favore.',
  english: "I'd like a coffee, please.",
);

/// Seven stops; [goals] false is the live content before goals are written.
List<CourseStop> _stops({
  bool goals = true,
  LessonPattern? sample = _sample,
  bool hasNotice = true,
  bool hasScene = true,
  Set<int> notReady = const {},
}) => [
  for (var n = 1; n <= 7; n++)
    CourseStop(
      number: n,
      theme: _themes[n - 1],
      goalEn: goals ? _goals[n - 1] : null,
      sample: sample,
      hasNotice: hasNotice,
      lessonReady: !notReady.contains(n),
      hasScene: hasScene,
    ),
];

/// Progress and profile streams that never answer.
class _SilentRepo extends UserRepository {
  _SilentRepo(FakeFirebaseFirestore db) : super(firestore: db, uid: 'u1');

  @override
  Stream<Map<String, DayProgress>> watchDays() =>
      StreamController<Map<String, DayProgress>>().stream;
}

/// The unit exam cannot be fetched while [offline].
class _ExamOffline extends FakeContentRepository {
  _ExamOffline() : super(stops: _stops(), exam: exam);
  bool offline = true;

  @override
  Future<UnitExam> unitExam(String regionId) => offline
      ? Future.error(const ContentUnavailable('offline'))
      : super.unitExam(regionId);
}

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;
  late RecordingAnalytics analytics;
  late GoRouter router;
  final now = DateTime(2026, 12, 22, 9);

  // Real glyph widths: the test font is far wider than Inter.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final (family, asset) in [
      ('Inter', 'assets/fonts/Inter.ttf'),
      (gattoDisplayFont, 'assets/fonts/PlusJakartaSans.ttf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(asset))).load();
    }
  });

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
    analytics = RecordingAnalytics();
  });

  Future<void> saveProfile({int streak = 0}) =>
      db.collection('users').doc('u1').set({
        'name': 'Emre',
        'reason': 'travel',
        'interests': <String>[],
        'measuredLevel': 'a0',
        'dailyMinutes': 10,
        'reminderTime': '08:00',
        'timezone': 'UTC',
        'streak': {'current': streak, 'longest': streak, 'freezes': 1},
      });

  /// Finishes stops 1 to [last], the last one yesterday.
  Future<void> finish(int last) async {
    for (var n = 1; n <= last; n++) {
      await repo.completeDay('rome-$n', DateTime(2026, 12, 21 - last + n, 20));
    }
  }

  Future<void> passRomeExam() => db.doc('users/u1/exams/rome').set({
    'scores': {'listening': .8, 'reading': .8, 'speaking': .8, 'writing': .8},
    'passed': true,
  });

  Future<void> pump(
    WidgetTester t, {
    FakeContentRepository? content,
    DateTime Function()? clock,
    Size size = const Size(430, 2000),
    double textScale = 1,
    UserRepository? users,
    bool settles = true,
    bool realGame = false,
  }) async {
    await t.binding.setSurfaceSize(size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    Widget at(GoRouterState s) => Text('at ${s.uri}');
    router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const CourseScreen()),
        if (realGame)
          GoRoute(
            path: '/day/:dayId/game',
            builder: (_, s) => GameScreen(dayId: s.pathParameters['dayId']!),
          ),
        for (final path in [
          '/day/:dayId/:step',
          '/review',
          '/me',
          '/speak',
          '/writing',
          '/unit/:unitId/exam',
          '/level/:level/exam',
        ])
          GoRoute(path: path, builder: (_, s) => at(s)),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(users ?? repo),
          analyticsProvider.overrideWithValue(analytics),
          contentRepositoryProvider.overrideWithValue(
            content ?? FakeContentRepository(stops: _stops()),
          ),
          nowProvider.overrideWithValue(clock ?? () => now),
          patternVoiceFactoryProvider.overrideWithValue(() => null),
        ],
        child: MaterialApp.router(
          theme: buildTheme(RegionPalette.rome),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    if (settles) {
      await t.pumpAndSettle();
    } else {
      await t.pump(const Duration(seconds: 1));
    }
  }

  String location() => router.state.uri.toString();
  Finder key(String k) => find.byKey(ValueKey(k));
  Finder stop(int n) => key('stop-rome-$n');
  Finder step(String name) => key('lesson-step-$name');
  Finder inStop(int n, Finder f) => find.descendant(of: stop(n), matching: f);
  String ctaLabel(WidgetTester t) =>
      t.widget<GattoButton>(key('course-cta')).label;
  Future<void> tap(WidgetTester t, Finder f) async {
    await t.tap(f);
    await t.pumpAndSettle();
  }

  /// Every button painted in cobalt.
  Iterable<GattoButton> cobalt(WidgetTester t) => t
      .widgetList<GattoButton>(find.byType(GattoButton))
      .where((b) => b.kind == GattoButtonKind.action);

  group('path', () {
    testWidgets('a new learner: stop 1 is open, all seven goals are listed', (
      t,
    ) async {
      await saveProfile();
      await pump(t);
      expect(find.text('Rome · A0'), findsOneWidget);
      expect(find.text('1 / 7'), findsOneWidget);
      for (var n = 1; n <= 7; n++) {
        expect(inStop(n, find.text('$n')), findsOneWidget);
        expect(inStop(n, find.text(_themes[n - 1])), findsOneWidget);
        expect(inStop(n, find.text(_goals[n - 1])), findsOneWidget);
      }
      expect(
        inStop(1, find.text('You\'ll say: "Vorrei un caffè, per favore."')),
        findsOneWidget,
      );
      expect(find.textContaining("You'll say"), findsOneWidget);
      final steps = t.widgetList<StepCard>(find.byType(StepCard));
      expect(steps.map((s) => s.step), [
        FlowStep.listen,
        FlowStep.notice,
        FlowStep.say,
        FlowStep.keep,
      ]);
      expect(cobalt(t).single.key, const ValueKey('course-cta'));
      // Nothing else is painted in cobalt either, the step nodes included.
      final painted = t
          .widgetList<DecoratedBox>(find.byType(DecoratedBox))
          .map((b) => b.decoration)
          .whereType<BoxDecoration>()
          .where((d) => d.color == GattoColors.light.action);
      expect(painted, hasLength(1));
      expect(ctaLabel(t), 'Start lesson');
      expect(find.text('Today'), findsNothing);
      expect(inStop(1, find.text('TODAY')), findsOneWidget);
      expect(find.text('TODAY'), findsOneWidget);
      await tap(t, key('course-cta'));
      expect(location(), '/day/rome-1/story');
    });

    testWidgets('a lesson without notice content has three steps', (t) async {
      await saveProfile();
      await pump(
        t,
        content: FakeContentRepository(stops: _stops(hasNotice: false)),
      );
      expect(find.byType(StepCard), findsNWidgets(3));
      expect(step('notice'), findsNothing);
    });

    testWidgets('no goal and no sample leave no empty lines', (t) async {
      await saveProfile();
      await pump(
        t,
        content: FakeContentRepository(
          stops: _stops(goals: false, sample: null),
        ),
      );
      expect(find.textContaining("You'll say"), findsNothing);
      expect(find.textContaining('null'), findsNothing);
      // A locked stop is its number and its theme, nothing else.
      final texts = t.widgetList<Text>(inStop(3, find.byType(Text)));
      expect(texts.map((x) => x.data), ['3', _themes[2]]);
    });

    testWidgets('the path comes from one query, not one per stop', (t) async {
      await saveProfile();
      final content = FakeContentRepository(stops: _stops());
      await pump(t, content: content);
      expect(content.courseCalls, 1);
      expect(content.dayCalls, 0);
    });

    testWidgets('stop 1 done, stop 2 started: 2 / 7 and Continue', (t) async {
      await saveProfile();
      await finish(1);
      await repo.startDay('rome-2');
      await repo.markStepDone('rome-2', FlowStep.listen);
      await pump(t);
      expect(find.text('2 / 7'), findsOneWidget);
      expect(ctaLabel(t), 'Continue');
      expect(inStop(2, find.byType(StepCard)), findsNWidgets(4));
      await tap(t, key('course-cta'));
      expect(location(), '/day/rome-2/notice');
    });

    testWidgets('opens scrolled to stop 6', (t) async {
      await saveProfile();
      await finish(5);
      await pump(t, size: const Size(375, 667));
      final screen = t.getRect(key('screen-course'));
      final header = t.getRect(key('open-profile'));
      final path = t.getRect(find.byType(SingleChildScrollView));
      expect(path.top, greaterThan(header.bottom));
      expect(t.getRect(stop(6)).top, inInclusiveRange(path.top + 16, 300));
      expect(t.getRect(key('course-cta')).bottom, lessThan(screen.bottom));
      expect(t.getRect(stop(4)).bottom, lessThan(path.top));
      expect(
        t
            .state<ScrollableState>(find.byType(Scrollable).first)
            .position
            .isScrollingNotifier
            .value,
        isFalse,
      );
    });

    testWidgets('after Say the button goes to Keep, scene played or not', (
      t,
    ) async {
      await saveProfile();
      for (final s in [
        FlowStep.listen,
        FlowStep.notice,
        FlowStep.say,
        FlowStep.use,
      ]) {
        await repo.markStepDone('rome-1', s);
      }
      await pump(t);
      await tap(t, key('course-cta'));
      expect(location(), '/review?dayId=rome-1');
    });

    testWidgets('every step done but the day not closed: Keep closes it', (
      t,
    ) async {
      await saveProfile();
      for (final s in lessonSteps(hasNotice: true)) {
        await repo.markStepDone('rome-1', s);
      }
      await pump(t);
      expect(ctaLabel(t), 'Continue');
      await tap(t, key('course-cta'));
      expect(location(), '/review?dayId=rome-1');
    });

    testWidgets('a missing scene does not block the lesson', (t) async {
      await saveProfile();
      await pump(
        t,
        content: FakeContentRepository(stops: _stops(hasScene: false)),
      );
      expect(ctaLabel(t), 'Start lesson');
    });
  });

  group("today's lesson finished", () {
    testWidgets('Go to Speak, and Tomorrow on the next stop', (t) async {
      await saveProfile();
      await repo.completeDay('rome-1', DateTime(2026, 12, 22, 8));
      await pump(t);
      expect(find.text('1 / 7'), findsOneWidget);
      expect(inStop(2, find.text('Tomorrow')), findsOneWidget);
      expect(find.text('Tomorrow'), findsOneWidget);
      expect(find.text('TODAY'), findsNothing);
      expect(inStop(1, key('course-cta')), findsOneWidget);
      expect(cobalt(t), hasLength(1));
      expect(ctaLabel(t), 'Go to Speak');
      await tap(t, key('course-cta'));
      expect(location(), '/speak');
    });

    testWidgets('left open past midnight: the next stop opens by itself', (
      t,
    ) async {
      await saveProfile();
      await repo.completeDay('rome-1', DateTime(2026, 12, 22, 8));
      var clock = DateTime(2026, 12, 22, 23, 59, 50);
      await pump(t, clock: () => clock);
      expect(find.text('Tomorrow'), findsOneWidget);

      clock = DateTime(2026, 12, 23, 0, 0, 5);
      await t.pump(const Duration(seconds: 15));
      await t.pumpAndSettle();
      expect(find.text('Tomorrow'), findsNothing);
      expect(find.text('2 / 7'), findsOneWidget);
      expect(inStop(2, key('course-cta')), findsOneWidget);
    });

    testWidgets('resuming the app on a new day opens the next stop', (t) async {
      await saveProfile();
      await repo.completeDay('rome-1', DateTime(2026, 12, 22, 8));
      var clock = DateTime(2026, 12, 22, 21);
      await pump(t, clock: () => clock);
      expect(find.text('Tomorrow'), findsOneWidget);

      // Backgrounded overnight: the midnight timer may not have fired.
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      clock = DateTime(2026, 12, 23, 7);
      for (final s in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
      await t.pumpAndSettle();
      expect(find.text('2 / 7'), findsOneWidget);
    });
  });

  group('tapping a stop', () {
    testWidgets('a finished stop opens its steps, and they play again', (
      t,
    ) async {
      await saveProfile();
      for (final s in lessonSteps(hasNotice: true)) {
        await repo.markStepDone('rome-1', s);
      }
      await finish(1);
      await pump(t);
      expect(inStop(1, find.byType(StepCard)), findsNothing);
      await tap(t, find.text(_themes[0]));
      expect(inStop(1, find.byType(StepCard)), findsNWidgets(4));
      // Still one button, on the stop to play.
      expect(inStop(2, key('course-cta')), findsOneWidget);
      await tap(t, inStop(1, step('say')));
      expect(location(), '/day/rome-1/game');
      expect(analytics.named('flow_step_start'), isEmpty);
      final day = (await db.doc('users/u1/days/rome-1').get()).data()!;
      expect(day.containsKey('startedAt'), isFalse);
    });

    for (final finished in [true, false]) {
      testWidgets('Say plays again on a ${finished ? 'finished' : 'started'} '
          'stop, in the real game', (t) async {
        await saveProfile();
        for (final s in [FlowStep.listen, FlowStep.notice, FlowStep.say]) {
          await repo.markStepDone('rome-1', s);
        }
        if (finished) await finish(1);
        final day = await FakeContentRepository().day('rome', 1);
        await pump(
          t,
          realGame: true,
          content: FakeContentRepository(
            stops: _stops(),
            gameOverride: WordMatchGame(
              items: (day.game! as WordMatchGame).items,
              listenRound: false,
            ),
          ),
        );
        if (finished) await tap(t, find.text(_themes[0]));
        await tap(t, inStop(1, step('say')));
        for (final w in day.words) {
          await tap(t, key('match-image-${w.id}'));
          await tap(t, key('match-word-${w.id}'));
        }
        expect(key('game-result'), findsOneWidget);
        expect(analytics.named('flow_step_start'), isEmpty);
        expect(analytics.named('flow_step_complete'), isEmpty);
      });
    }

    testWidgets('a finished stop from before some steps existed plays all', (
      t,
    ) async {
      await saveProfile();
      await finish(1); // completed, with no steps stored
      await pump(t);
      await tap(t, find.text(_themes[0]));
      await tap(t, inStop(1, step('keep')));
      expect(location(), '/review?dayId=rome-1');
      expect(analytics.named('flow_step_start'), isEmpty);
      final day = (await db.doc('users/u1/days/rome-1').get()).data()!;
      expect(day.containsKey('startedAt'), isFalse);
    });

    testWidgets('a second tap closes a finished stop', (t) async {
      await saveProfile();
      await finish(1);
      await pump(t);
      await tap(t, find.text(_themes[0]));
      await tap(t, find.text(_themes[0]));
      expect(inStop(1, find.byType(StepCard)), findsNothing);
    });

    testWidgets('a locked stop: Gatto says which stop comes first', (t) async {
      await saveProfile();
      await finish(1);
      await pump(t);
      await tap(t, find.text(_themes[2]));
      expect(inStop(3, find.text('Finish stop 2 first.')), findsOneWidget);
      expect(location(), '/');
    });

    testWidgets("tomorrow's stop: Gatto says it opens tomorrow", (t) async {
      await saveProfile();
      await repo.completeDay('rome-1', DateTime(2026, 12, 22, 8));
      await pump(t);
      await tap(t, find.text(_themes[1]));
      expect(inStop(2, find.text('This one opens tomorrow.')), findsOneWidget);
    });

    testWidgets('the answer of the last stop on screen scrolls into view', (
      t,
    ) async {
      await saveProfile();
      await pump(t, size: const Size(375, 667));
      final onScreen = [
        for (var n = 2; n <= 7; n++)
          if (t.getRect(find.text(_themes[n - 1])).bottom < 667) n,
      ].last;
      await tap(t, find.text(_themes[onScreen - 1]));
      final said = find.text('Finish stop ${onScreen - 1} first.');
      expect(t.getRect(said).bottom, lessThanOrEqualTo(667));
    });
  });

  group('steps', () {
    testWidgets('only the next step is open; later ones wait', (t) async {
      await saveProfile();
      await pump(t);
      await tap(t, step('say'));
      expect(location(), '/');
      await tap(t, step('listen'));
      expect(location(), '/day/rome-1/story');
    });

    testWidgets('each step opens its own screen', (t) async {
      await saveProfile();
      const paths = {
        FlowStep.listen: '/day/rome-1/story',
        FlowStep.notice: '/day/rome-1/notice',
        FlowStep.say: '/day/rome-1/game',
        FlowStep.keep: '/review?dayId=rome-1',
      };
      await pump(t);
      for (final MapEntry(key: s, value: path) in paths.entries) {
        await tap(t, step(s.name));
        expect(location(), path);
        await repo.markStepDone('rome-1', s);
        router.go('/');
        await t.pumpAndSettle();
      }
    });

    testWidgets('startDay runs once, on the first open only', (t) async {
      await saveProfile();
      await pump(t);
      await tap(t, step('listen'));
      var data = (await db.doc('users/u1/days/rome-1').get()).data()!;
      expect(data['startedAt'], isNotNull);

      // The day has progress: opening a step must not rewrite startedAt.
      await db.doc('users/u1/days/rome-1').set({'startedAt': 'sentinel'});
      await repo.markStepDone('rome-1', FlowStep.listen);
      router.go('/');
      await t.pumpAndSettle();
      await tap(t, step('notice'));
      data = (await db.doc('users/u1/days/rome-1').get()).data()!;
      expect(data['startedAt'], 'sentinel');
    });

    testWidgets('opening a step logs flow_step_start', (t) async {
      await saveProfile();
      await pump(t);
      await tap(t, step('listen'));
      expect(analytics.named('flow_step_start'), [
        {'day': 'rome-1', 'step': 'listen'},
      ]);
    });

    testWidgets('reopening a finished step logs no new flow_step_start', (
      t,
    ) async {
      await saveProfile();
      await repo.markStepDone('rome-1', FlowStep.listen);
      await pump(t);
      await tap(t, step('listen'));
      expect(location(), '/day/rome-1/story');
      expect(analytics.named('flow_step_start'), isEmpty);
    });
  });

  group('exams', () {
    testWidgets('locked until the seven lessons are done', (t) async {
      await saveProfile();
      await pump(
        t,
        content: FakeContentRepository(stops: _stops(), exam: exam),
      );
      expect(key('exam-entry-locked'), findsOneWidget);
      expect(find.text('After all seven lessons'), findsOneWidget);
      expect(key('exam-entry'), findsNothing);
    });

    testWidgets('seven lessons done, no scene played: the exam opens', (
      t,
    ) async {
      await saveProfile();
      await finish(7);
      await pump(
        t,
        content: FakeContentRepository(stops: _stops(), exam: exam),
      );
      expect(find.text('7 / 7'), findsOneWidget);
      expect(find.text('Take the Rome exam'), findsOneWidget);
      expect(
        t.getTopLeft(key('level-exam-entry-locked')).dy,
        greaterThan(t.getTopLeft(key('exam-entry')).dy),
      );
      expect(cobalt(t).single.label, 'Go to Speak');
      await tap(t, key('exam-entry'));
      expect(location(), '/unit/rome/exam');
    });

    testWidgets('lessons done but no approved exam: coming soon', (t) async {
      await saveProfile();
      await finish(7);
      await pump(t);
      expect(key('exam-entry-soon'), findsOneWidget);
    });

    testWidgets('an exam that did not load can be tried again', (t) async {
      await saveProfile();
      await finish(7);
      final content = _ExamOffline();
      await pump(t, content: content);
      expect(key('exam-entry'), findsNothing);
      content.offline = false;
      await tap(t, key('exam-entry-retry'));
      expect(key('exam-entry'), findsOneWidget);
    });

    testWidgets('a passed Rome exam says so and opens the A0 level exam', (
      t,
    ) async {
      await saveProfile();
      await finish(7);
      await pump(
        t,
        content: FakeContentRepository(stops: _stops(), exam: exam),
      );
      expect(key('level-exam-entry-locked'), findsOneWidget);
      await passRomeExam();
      await t.pumpAndSettle();
      expect(find.text('Rome exam passed'), findsOneWidget);
      expect(find.text('A0 level exam'), findsOneWidget);
      await tap(t, key('level-exam-entry'));
      expect(location(), '/level/a0/exam');
    });

    testWidgets('one Next row closes the path', (t) async {
      await saveProfile();
      await pump(t);
      expect(find.text('Next: Tuscany'), findsOneWidget);
      expect(find.text('Coming soon'), findsOneWidget);
      expect(
        t.getTopLeft(find.text('Next: Tuscany')).dy,
        greaterThan(t.getTopLeft(key('level-exam-entry-locked')).dy),
      );
      for (final other in ['Milan', 'Venice', 'Naples', 'Sardinia']) {
        expect(find.textContaining(other), findsNothing);
      }
    });
  });

  group('not ready, loading and errors', () {
    testWidgets('a lesson that is not ready: Gatto says so, no button', (
      t,
    ) async {
      await saveProfile();
      await pump(
        t,
        content: FakeContentRepository(stops: _stops(notReady: {1})),
      );
      expect(
        inStop(1, find.text("This lesson isn't ready yet.")),
        findsOneWidget,
      );
      expect(key('course-cta'), findsNothing);
      expect(find.byType(StepCard), findsNothing);
      expect((await db.collection('users/u1/days').get()).docs, isEmpty);
    });

    testWidgets('a stop that is not approved keeps its place on the path', (
      t,
    ) async {
      await saveProfile();
      await finish(1);
      await pump(
        t,
        content: FakeContentRepository(
          stops: _stops().where((s) => s.number != 2).toList(),
        ),
      );
      expect(inStop(2, find.text('Lesson 2')), findsOneWidget);
      expect(
        inStop(2, find.text("This lesson isn't ready yet.")),
        findsOneWidget,
      );
      expect(key('course-cta'), findsNothing);
    });

    testWidgets('content error: Try again loads the path', (t) async {
      await saveProfile();
      final content = FakeContentRepository(stops: _stops(), failDay: true);
      await pump(t, content: content);
      expect(find.byType(GattoStateView), findsOneWidget);
      expect(key('open-profile'), findsOneWidget);
      content.failDay = false;
      await tap(t, find.text('Try again'));
      expect(content.courseCalls, 2);
      expect(stop(1), findsOneWidget);
    });

    testWidgets('no approved lesson at all is not a connection problem', (
      t,
    ) async {
      await saveProfile();
      await pump(t, content: FakeContentRepository(stops: const []));
      expect(find.byType(GattoStateView), findsOneWidget);
      expect(find.textContaining('connection'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('progress error: Try again, and the profile still opens', (
      t,
    ) async {
      await saveProfile();
      final flaky = FlakyUserRepository(db, dayFailures: 1 << 20);
      await pump(t, users: flaky);
      expect(find.byType(GattoStateView), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(stop(1), findsNothing);
      await tap(t, key('open-profile'));
      expect(location(), '/me');
      router.go('/');
      await t.pumpAndSettle();
      flaky.dayFailures = 0;
      await tap(t, find.text('Try again'));
      expect(stop(1), findsOneWidget);
    });

    testWidgets('loading: Gatto hosts it and the profile opens', (t) async {
      await saveProfile();
      // The loading bar never settles.
      await pump(t, users: _SilentRepo(db), settles: false);
      expect(find.byType(GattoStateView), findsOneWidget);
      expect(find.text('Rome · A0'), findsOneWidget);
      await t.tap(key('open-profile'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(location(), '/me');
    });
  });

  group('header and writing', () {
    double bar(WidgetTester t) => t
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
        .value!;

    for (final (done, count, label) in [
      (0, '1 / 7', 'Stop 1 of 7, no lessons finished yet'),
      (1, '2 / 7', 'Stop 2 of 7, 1 lesson finished'),
      (6, '7 / 7', 'Stop 7 of 7, 6 lessons finished'),
      (7, '7 / 7', 'Stop 7 of 7, 7 lessons finished'),
    ]) {
      testWidgets('$done lessons done: $count, and the bar shows $done of 7', (
        t,
      ) async {
        final handle = t.ensureSemantics();
        await saveProfile();
        await finish(done);
        await pump(t);
        expect(find.text(count), findsOneWidget);
        expect(bar(t), closeTo(done / 7, 1e-9));
        expect(find.bySemanticsLabel(label), findsOneWidget);
        handle.dispose();
      });
    }

    testWidgets('the profile button is 44 pt, named, and opens Me', (t) async {
      final semantics = t.ensureSemantics();
      await saveProfile(streak: 3);
      await pump(t);
      final button = key('open-profile');
      expect(t.getSize(button), const Size(44, 44));
      expect(find.bySemanticsLabel('Profile'), findsOneWidget);
      await tap(t, button);
      expect(location(), '/me');
      semantics.dispose();
    });

    testWidgets('the streak shows once there is one', (t) async {
      final semantics = t.ensureSemantics();
      await saveProfile(streak: 4);
      await pump(t);
      expect(find.bySemanticsLabel('4-day streak'), findsOneWidget);
      await saveProfile();
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('streak')), findsNothing);
      semantics.dispose();
    });

    testWidgets('weekly writing, when due, is a quiet button under the stop', (
      t,
    ) async {
      await saveProfile();
      await pump(t);
      final entry = key('weekly-writing-entry');
      expect(t.widget<GattoButton>(entry).kind, GattoButtonKind.quiet);
      expect(
        t.getTopLeft(entry).dy,
        greaterThan(t.getTopLeft(key('course-cta')).dy),
      );
      expect(
        t.getTopLeft(entry).dy,
        lessThan(t.getTopLeft(find.text(_themes[1])).dy),
      );
      await tap(t, entry);
      expect(location(), '/writing');
    });

    testWidgets('no weekly writing within a week of the last one', (t) async {
      await saveProfile();
      await repo.recordWriting(DateTime(2026, 12, 18, 20));
      await pump(t);
      expect(key('weekly-writing-entry'), findsNothing);
    });

    testWidgets("weekly writing also shows when today's lesson is done", (
      t,
    ) async {
      await saveProfile();
      await repo.completeDay('rome-1', DateTime(2026, 12, 22, 8));
      await pump(t);
      expect(key('weekly-writing-entry'), findsOneWidget);
    });
  });

  group('accessibility', () {
    testWidgets('each stop says its number, theme and state', (t) async {
      final semantics = t.ensureSemantics();
      await saveProfile();
      await finish(1);
      await pump(t);
      for (final label in [
        'Stop 1, Ciao, Roma!, done',
        'Stop 2, Al bar, today',
        "Stop 3, Al mercato con un'amica, locked",
      ]) {
        expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
      }
      expect(find.bySemanticsLabel(RegExp('TODAY')), findsNothing);
      // The goal is read too, as its own line.
      expect(find.bySemanticsLabel(_goals[2]), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a stop answers a screen reader tap', (t) async {
      final semantics = t.ensureSemantics();
      await saveProfile();
      await pump(t);
      t.semantics.tap(find.semantics.byLabel('Stop 2, Al bar, locked'));
      await t.pumpAndSettle();
      expect(find.text('Finish stop 1 first.'), findsOneWidget);
      semantics.dispose();
    });

    for (final done in [0, 1, 7]) {
      testWidgets('320 pt at text size 1.6 does not overflow, $done done', (
        t,
      ) async {
        await saveProfile(streak: 128);
        await finish(done);
        await pump(
          t,
          size: const Size(320, 568),
          textScale: 1.6,
          content: FakeContentRepository(stops: _stops(), exam: exam),
        );
        expect(t.takeException(), isNull);
        final answers = done == 0 ? _themes[2] : _themes[0];
        if (done < 7) {
          await t.ensureVisible(find.text(answers));
          await tap(t, find.text(answers));
        }
        await t.ensureVisible(find.text('Next: Tuscany'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      });
    }
  });
}
