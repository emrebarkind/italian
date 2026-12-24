import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/data/analytics.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/progress/daily_flow.dart';
import 'package:viaggio/features/notice/notice_screen.dart';
import 'package:viaggio/ui/gatto_stage.dart';

import '../../support/fakes.dart';
import '../../support/recording_analytics.dart';

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;
  late RecordingAnalytics analytics;
  late GoRouter router;

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
    analytics = RecordingAnalytics();
  });

  Future<void> pump(
    WidgetTester t, {
    bool withNotice = true,
    bool withBridge = true,
    String dayId = 'rome-1',
  }) async {
    await repo.markStepDone('rome-1', FlowStep.listen);
    await t.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    router = GoRouter(
      initialLocation: '/day/$dayId/notice',
      routes: [
        GoRoute(
          path: '/day/:dayId/notice',
          builder: (_, s) => NoticeScreen(dayId: s.pathParameters['dayId']!),
        ),
        GoRoute(path: '/course', builder: (_, _) => const Text('at /course')),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(repo),
          analyticsProvider.overrideWithValue(analytics),
          contentRepositoryProvider.overrideWithValue(
            FakeContentRepository(
              withNotice: withNotice,
              withBridge: withBridge,
            ),
          ),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 22, 9)),
        ],
        child: MaterialApp.router(
          theme: buildTheme(RegionPalette.rome),
          routerConfig: router,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  for (final (name, dayId, withNotice) in [
    ('a lesson that does not exist', 'nope', true),
    ('a day with nothing to notice', 'rome-1', false),
  ]) {
    testWidgets('$name leads back to Course', (t) async {
      await pump(t, dayId: dayId, withNotice: withNotice);
      await t.tap(find.text('Back to Course'));
      await t.pumpAndSettle();
      expect(router.state.uri.path, '/course');
    });
  }

  testWidgets('shows the question and story examples; the rule is hidden', (
    t,
  ) async {
    await pump(t);
    expect(find.byKey(const ValueKey('screen-notice')), findsOneWidget);
    expect(
      find.text('How do people in the story say who they are? Find two ways.'),
      findsOneWidget,
    );
    final examples = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('notice-example-'),
    );
    expect(examples, findsWidgets);
    expect(t.widgetList(examples).length, lessThanOrEqualTo(3));
    expect(find.textContaining('"Mi chiamo" and "sono"'), findsNothing);
  });

  testWidgets('Show the rule reveals it; Got it marks the step once', (
    t,
  ) async {
    await pump(t);
    await t.tap(find.text('Show the rule'));
    await t.pumpAndSettle();
    expect(find.textContaining('"Mi chiamo" and "sono"'), findsOneWidget);
    await t.tap(find.text('Got it'));
    await t.pumpAndSettle();
    final day = (await db.doc('users/u1/days/rome-1').get()).data()!;
    expect(day['doneSteps'], ['listen', 'notice']);
    expect(analytics.named('flow_step_complete').single['step'], 'notice');
    expect(find.text('at /course'), findsOneWidget);
  });

  testWidgets('a day finished before Notice existed: Got it logs and stores '
      'nothing', (t) async {
    await repo.completeDay('rome-1', DateTime(2026, 12, 20, 9));
    await pump(t);
    final before = (await db.doc('users/u1/days/rome-1').get()).data();
    await t.tap(find.text('Show the rule'));
    await t.pumpAndSettle();
    await t.tap(find.text('Got it'));
    await t.pumpAndSettle();
    expect(find.text('at /course'), findsOneWidget);
    expect(analytics.named('flow_step_complete'), isEmpty);
    expect((await db.doc('users/u1/days/rome-1').get()).data(), before);
  });

  testWidgets('Gatto says the bridge at the top when the day has one', (
    t,
  ) async {
    await pump(t);
    final bridge = find.byKey(const ValueKey('notice-bridge'));
    expect(bridge, findsOneWidget);
    expect(
      find.descendant(
        of: bridge,
        matching: find.textContaining('In English you say'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: bridge, matching: find.byType(GattoPortrait)),
      findsOneWidget,
    );
    final top = t.getTopLeft(bridge).dy;
    expect(
      top,
      lessThan(
        t
            .getTopLeft(
              find.text(
                'How do people in the story say who they are? Find two ways.',
              ),
            )
            .dy,
      ),
    );
  });

  testWidgets('without a bridge the screen shows no bridge or placeholder', (
    t,
  ) async {
    await pump(t, withBridge: false);
    expect(find.byKey(const ValueKey('notice-bridge')), findsNothing);
    expect(find.byType(GattoPortrait), findsNothing);
    expect(
      find.text('How do people in the story say who they are? Find two ways.'),
      findsOneWidget,
    );
  });

  testWidgets('a day without notice content says so', (t) async {
    await pump(t, withNotice: false);
    expect(find.text('Nothing to notice today.'), findsOneWidget);
  });
}
