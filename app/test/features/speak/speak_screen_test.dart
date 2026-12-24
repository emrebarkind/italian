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
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';
import 'package:viaggio/features/speak/speak_screen.dart';
import 'package:viaggio/ui/gatto_button.dart';
import 'package:viaggio/ui/gatto_stage.dart';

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

List<CourseStop> _stops({Set<int> withoutScene = const {}}) => [
  for (var n = 1; n <= 7; n++)
    CourseStop(
      number: n,
      theme: _themes[n - 1],
      hasNotice: true,
      lessonReady: true,
      hasScene: !withoutScene.contains(n),
    ),
];

/// Progress that never answers.
class _SilentRepo extends UserRepository {
  _SilentRepo(FakeFirebaseFirestore db) : super(firestore: db, uid: 'u1');

  @override
  Stream<Map<String, DayProgress>> watchDays() =>
      StreamController<Map<String, DayProgress>>().stream;
}

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;
  late RecordingAnalytics analytics;
  late GoRouter router;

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

  Future<void> saveProfile({String name = 'Sam'}) => db.doc('users/u1').set({
    'name': name,
    'interests': <String>[],
    'measuredLevel': 'a0',
    'dailyMinutes': 10,
    'reminderTime': '08:00',
    'timezone': 'UTC',
  });

  Future<void> finish(int n, {bool played = false}) async {
    await repo.markStepDone('rome-$n', FlowStep.keep);
    await repo.completeDay('rome-$n', DateTime(2026, 12, 10 + n));
    if (played) await repo.markStepDone('rome-$n', FlowStep.use);
  }

  Future<void> pump(
    WidgetTester t, {
    FakeContentRepository? content,
    UserRepository? users,
    Size size = const Size(375, 1400),
    double textScale = 1,
    double statusBar = 0,
  }) async {
    await t.binding.setSurfaceSize(size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const SpeakScreen()),
        for (final path in ['/chat', '/day/:dayId/chat', '/course'])
          GoRoute(path: path, builder: (_, s) => Text('at ${s.uri}')),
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
        ],
        child: MaterialApp.router(
          theme: buildTheme(RegionPalette.rome),
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
              padding: EdgeInsets.only(top: statusBar),
            ),
            child: child!,
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Finder key(String k) => find.byKey(ValueKey(k));
  Finder scene(int n) => key('scene-rome-$n');
  Finder inScene(int n, String text) =>
      find.descendant(of: scene(n), matching: find.text(text));
  final anyScene = find.byWidgetPredicate(
    (w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('scene-rome-'),
  );

  /// The stop numbers of the rows, from top to bottom.
  List<int> order(WidgetTester t) {
    final rows =
        [
          for (var n = 1; n <= 7; n++)
            if (scene(n).evaluate().isNotEmpty) n,
        ]..sort(
          (a, b) =>
              t.getTopLeft(scene(a)).dy.compareTo(t.getTopLeft(scene(b)).dy),
        );
    return rows;
  }

  Future<void> tap(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  void expectOneCobalt(WidgetTester t) {
    final painted = t
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((b) => b.decoration)
        .whereType<BoxDecoration>()
        .where((d) => d.color == GattoColors.light.action);
    expect(painted, hasLength(1));
    expect(
      t
          .widgetList<GattoButton>(find.byType(GattoButton))
          .where((b) => b.kind == GattoButtonKind.action)
          .single
          .key,
      const ValueKey('talk-with-gatto'),
    );
  }

  Future<void> expectCanTalk(WidgetTester t) async {
    await tap(t, key('talk-with-gatto'));
    expect(find.text('at /chat'), findsOneWidget);
  }

  testWidgets('a learner with no lessons can talk with Gatto at once', (
    t,
  ) async {
    await saveProfile();
    await pump(t);
    expect(key('screen-speak'), findsOneWidget);
    expect(find.byType(GattoStage), findsOneWidget);
    expect(find.text('Ciao Sam! Shall we talk?'), findsOneWidget);
    expect(find.text('In the neighbourhood'), findsOneWidget);
    expect(order(t), [1, 2, 3, 4, 5, 6, 7]);
    expect(find.text('New'), findsNothing);
    expectOneCobalt(t);
    await expectCanTalk(t);
  });

  testWidgets('a missing or blank name leaves a plain greeting', (t) async {
    await pump(t);
    expect(find.text('Ciao! Shall we talk?'), findsOneWidget);
    await saveProfile(name: ' ');
    await t.pumpAndSettle();
    expect(find.text('Ciao! Shall we talk?'), findsOneWidget);
  });

  testWidgets('fresh scenes come first, then played, then locked', (t) async {
    await saveProfile();
    await finish(1, played: true);
    await finish(2);
    await finish(3);
    await pump(
      t,
      content: FakeContentRepository(stops: _stops(withoutScene: {6})),
    );
    expect(order(t), [3, 2, 1, 4, 5, 7]);
    expect(inScene(2, 'Al bar'), findsOneWidget);
    expect(inScene(2, 'New'), findsOneWidget);
    expect(inScene(1, 'Play again'), findsOneWidget);
    expect(inScene(4, 'After lesson 4'), findsOneWidget);
    expect(find.text('New'), findsNWidgets(2));
    final badge = t.widget<Container>(
      find
          .ancestor(of: inScene(2, 'New'), matching: find.byType(Container))
          .first,
    );
    expect(
      (badge.decoration! as BoxDecoration).color,
      GattoColors.light.accent,
    );
    expectOneCobalt(t);
  });

  testWidgets('an open scene opens its chat; a first play is timed', (t) async {
    await finish(1, played: true);
    await finish(2);
    await pump(t);
    await tap(t, scene(2));
    expect(find.text('at /day/rome-2/chat'), findsOneWidget);
    expect(
      analytics.named('flow_step_start').single,
      containsPair('step', 'use'),
    );
    router.pop();
    await t.pumpAndSettle();
    await tap(t, scene(1));
    expect(find.text('at /day/rome-1/chat'), findsOneWidget);
    expect(analytics.named('flow_step_start'), hasLength(1));
  });

  testWidgets('a locked scene: Gatto suggests the lesson and leads to Course', (
    t,
  ) async {
    await pump(t);
    expect(key('scene-to-course'), findsNothing);
    await tap(t, scene(3));
    expect(router.state.uri.path, '/');
    expect(
      find.text("Let's do lesson 3 first. Then this one opens."),
      findsOneWidget,
    );
    expect(
      t.widget<GattoButton>(key('scene-to-course')).kind,
      GattoButtonKind.quiet,
    );
    expectOneCobalt(t);
    // One suggestion at a time; a second tap closes it.
    await tap(t, scene(4));
    expect(key('scene-to-course'), findsOneWidget);
    await tap(t, scene(4));
    expect(key('scene-to-course'), findsNothing);
    await tap(t, scene(3));
    await tap(t, key('scene-to-course'));
    expect(find.text('at /course'), findsOneWidget);
  });

  testWidgets('the suggestion under the last row opens into view', (t) async {
    await pump(t, size: const Size(375, 667));
    await tap(t, scene(7));
    expect(t.getBottomLeft(key('scene-to-course')).dy, lessThanOrEqualTo(667));
  });

  testWidgets('the status bar keeps a dark backdrop once the stage is gone', (
    t,
  ) async {
    await pump(t, size: const Size(375, 667), statusBar: 47);
    expect(key('status-backdrop'), findsNothing);
    await tap(t, scene(7));
    expect(key('status-backdrop'), findsOneWidget);
  });

  testWidgets('finishing the lesson while Speak is open unlocks the scene', (
    t,
  ) async {
    await pump(t);
    await tap(t, scene(1));
    await finish(1);
    await t.pumpAndSettle();
    expect(inScene(1, 'New'), findsOneWidget);
    expect(key('scene-to-course'), findsNothing);
  });

  testWidgets('a failed course query only affects the scene list', (t) async {
    final content = FakeContentRepository(stops: _stops(), failDay: true);
    await pump(t, content: content);
    expect(anyScene, findsNothing);
    expect(
      t.widget<GattoButton>(key('scenes-retry')).kind,
      GattoButtonKind.quiet,
    );
    expect(find.text('Try again'), findsOneWidget);
    expectOneCobalt(t);
    content.failDay = false;
    await tap(t, key('scenes-retry'));
    expect(anyScene, findsNWidgets(7));
    expect(key('scenes-retry'), findsNothing);
    content.failDay = true;
    await expectCanTalk(t);
  });

  testWidgets('Gatto can talk while the course has failed', (t) async {
    await pump(t, content: FakeContentRepository(failDay: true));
    await expectCanTalk(t);
  });

  testWidgets('Gatto can talk while progress is loading', (t) async {
    await pump(t, users: _SilentRepo(db));
    expect(key('scenes-loading'), findsOneWidget);
    expect(anyScene, findsNothing);
    await expectCanTalk(t);
  });

  testWidgets('failed progress: a quiet retry, and Gatto can still talk', (
    t,
  ) async {
    final flaky = FlakyUserRepository(db, dayFailures: 1 << 20);
    await pump(t, users: flaky);
    // Riverpod retries on its own for a while before it gives up.
    await t.pump(const Duration(minutes: 2));
    for (var i = 0; i < 20 && key('scenes-retry').evaluate().isEmpty; i++) {
      await t.pump(const Duration(seconds: 10));
    }
    expect(key('scenes-retry'), findsOneWidget);
    flaky.dayFailures = 0;
    await tap(t, key('scenes-retry'));
    expect(anyScene, findsNWidgets(7));
    await expectCanTalk(t);
  });

  for (final (name, content) in [
    (
      'no stop has a scene',
      FakeContentRepository(stops: _stops(withoutScene: {1, 2, 3, 4, 5, 6, 7})),
    ),
    ('nothing is approved', FakeContentRepository(stops: [])),
  ]) {
    testWidgets('$name: the section is absent', (t) async {
      await pump(t, content: content);
      expect(find.text('In the neighbourhood'), findsNothing);
      expect(key('scenes-retry'), findsNothing);
      expect(key('scenes-loading'), findsNothing);
      await expectCanTalk(t);
    });
  }

  testWidgets('each row is one labelled button of at least 44 pt', (t) async {
    final semantics = t.ensureSemantics();
    await finish(1, played: true);
    await finish(2);
    await pump(t);
    for (final (n, label) in [
      (1, 'Ciao, Roma!, play again'),
      (2, 'Al bar, new'),
      (3, "Al mercato con un'amica, locked, after lesson 3"),
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget);
      expect(
        t.getSemantics(find.bySemanticsLabel(label)),
        isSemantics(isButton: true, hasTapAction: true, label: label),
      );
      expect(t.getSize(scene(n)).height, greaterThanOrEqualTo(44));
    }
    semantics.dispose();
  });

  testWidgets('holds at 320 pt with text at 1.6 and scrolls to the end', (
    t,
  ) async {
    await saveProfile(name: 'Massimiliano Alessandro');
    await finish(1, played: true);
    await finish(2);
    await pump(t, size: const Size(320, 568), textScale: 1.6);
    expect(t.takeException(), isNull);
    // The way to talk is on the first screen, whole.
    expect(t.getBottomLeft(key('talk-with-gatto')).dy, lessThanOrEqualTo(568));
    await tap(t, scene(7));
    expect(key('scene-to-course'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
