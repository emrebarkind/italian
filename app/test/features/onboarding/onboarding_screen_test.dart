import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/app.dart';
import 'package:viaggio/app/providers.dart';
import 'package:viaggio/data/analytics.dart';
import 'package:viaggio/data/review_prompt.dart';
import 'package:viaggio/features/paywall/paywall_service.dart';
import 'package:viaggio/data/user_repository.dart';
import 'package:viaggio/domain/user/user_profile.dart';
import 'package:viaggio/ui/gatto_stage.dart';
import 'package:viaggio/features/onboarding/first_words_scene.dart';
import 'package:viaggio/features/onboarding/level_test.dart';
import 'package:viaggio/features/onboarding/onboarding_script.dart';

import '../../support/fakes.dart';
import '../../support/recording_analytics.dart';
import '../chat/chat_fakes.dart';

Future<void> tapText(WidgetTester t, String text) async {
  final f = find.text(text);
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

/// saveProfile fails for the first [failures] calls.
class _FailingSaveRepo extends UserRepository {
  _FailingSaveRepo(FakeFirebaseFirestore db) : super(firestore: db, uid: 'u1');
  int failures = 1;

  @override
  Future<void> saveOnboarding(UserProfile p) {
    if (failures > 0) {
      failures--;
      return Future.error(Exception('offline'));
    }
    return super.saveOnboarding(p);
  }
}

class _Offers implements PaywallService, ReviewPrompt {
  final calls = <String>[];
  PaywallOutcome outcome = PaywallOutcome.skipped;
  Map<String, Object>? attributes;
  @override
  Future<void> request() async {
    calls.add('review');
  }

  @override
  Future<PaywallOutcome> present(
    String placement,
    Map<String, Object> params,
  ) async {
    calls.add(placement);
    attributes = params;
    return outcome;
  }

  @override
  Future<void> setUserAttributes(Map<String, Object> attributes) async {
    calls.add('attributes');
    userAttributes = attributes;
  }

  Map<String, Object>? userAttributes;
}

void main() {
  late _Offers offers;
  late FakeFirebaseFirestore db;
  late FakeReminderScheduler scheduler;
  late RecordingAnalytics analytics;
  late FakeChatApi chatApi;
  late FakeMicPermission mic;
  setUp(() {
    db = FakeFirebaseFirestore();
    offers = _Offers();
    scheduler = FakeReminderScheduler();
    analytics = RecordingAnalytics();
    chatApi = FakeChatApi();
    mic = FakeMicPermission(granted: true);
  });

  Future<void> pumpApp(
    WidgetTester t, {
    FakeReminderScheduler? sched,
    UserRepository? repo,
    bool micGranted = true,
  }) async {
    if (sched != null) scheduler = sched;
    mic = FakeMicPermission(granted: micGranted);
    await t.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(
            repo ?? UserRepository(firestore: db, uid: 'u1'),
          ),
          reminderSchedulerProvider.overrideWithValue(scheduler),
          analyticsProvider.overrideWithValue(analytics),
          reviewPromptProvider.overrideWithValue(offers),
          paywallServiceProvider.overrideWithValue(offers),
          chatApiProvider.overrideWithValue(chatApi),
          chatTransportFactoryProvider.overrideWithValue(
            () => throw StateError('onboarding must not open a chat'),
          ),
          micPermissionProvider.overrideWithValue(mic),
          nowProvider.overrideWithValue(() => DateTime(2026, 12, 23, 9)),
        ],
        child: const GattoApp(),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets('no saved profile redirects to onboarding', (t) async {
    await pumpApp(t);
    expect(find.byKey(const ValueKey('screen-onboarding')), findsOneWidget);
  });

  testWidgets('saved profile skips onboarding', (t) async {
    await db.collection('users').doc('u1').set({
      'name': 'A',
      'reason': 'food',
      'interests': <String>[],
      'measuredLevel': 'a0',
      'dailyMinutes': 5,
      'reminderTime': '08:00',
      'timezone': 'UTC',
    });
    await pumpApp(t);
    expect(find.byKey(const ValueKey('screen-course')), findsOneWidget);
  });

  testWidgets('one question per screen, asked by Gatto on the stage', (
    t,
  ) async {
    await pumpApp(t);
    expect(find.byType(GattoStage), findsOneWidget);
    expect(find.text(greeting.text), findsOneWidget);
    await t.enterText(find.byType(TextField), 'Emre');
    await tapText(t, 'Send');
    // The last question is gone; only what Gatto says now is on screen.
    expect(find.text(greeting.text), findsNothing);
    expect(find.text(askGoal.text), findsOneWidget);
    expect(find.byType(GattoStage), findsOneWidget);
  });

  List<Object> steps() => [
    for (final e in analytics.named('onboarding_step')) e['step']!,
  ];

  /// Answers the placement grammar questions shown (if any), right or wrong.
  Future<void> answerGrammar(WidgetTester t, {bool right = true}) async {
    while (find.byKey(const ValueKey('grammar-prompt')).evaluate().isNotEmpty) {
      final prompt = t
          .widget<Text>(find.byKey(const ValueKey('grammar-prompt')))
          .data!;
      final item = placementGrammar.firstWhere((g) => g.prompt == prompt);
      final pick = right
          ? item.answer
          : (item.answer + 1) % item.options.length;
      await tapText(t, item.options[pick]);
    }
  }

  Future<void> toReminder(
    WidgetTester t, {
    String self = 'Complete beginner — starting from zero',
    bool knowAll = false,
    void Function()? atMinutes,
  }) async {
    await t.enterText(find.byType(TextField), 'Emre');
    await tapText(t, 'Send');
    await tapText(t, 'Culture and art');
    await tapText(t, 'Food');
    await tapText(t, 'History');
    await tapText(t, 'Done');
    await tapText(t, self);
    if (self != 'Complete beginner — starting from zero') {
      for (final w in levelTestWords) {
        await tapText(t, knowAll && !w.isPseudo ? 'I know it' : 'Not sure');
      }
      await answerGrammar(t);
    }
    atMinutes?.call();
    await tapText(t, '5 min · Casual');
    await tapText(t, '08:00');
  }

  Future<void> playSceneByTapping(WidgetTester t) async {
    for (final turn in firstWordsTurns('Emre')) {
      await tapText(t, turn.phrase);
    }
  }

  /// From the mic priming screen to the Your plan screen.
  Future<void> sceneToPlan(WidgetTester t) async {
    await tapText(t, "Can't talk right now");
    await playSceneByTapping(t);
    await tapText(t, 'Continue'); // win
  }

  testWidgets('onboarding asks exactly the spec questions in order', (t) async {
    await pumpApp(t);
    final travel = RegExp(r'trip|travel|\bcity\b|cities', caseSensitive: false);
    void noTravel() {
      for (final w in t.widgetList<Text>(find.byType(Text))) {
        expect(w.data ?? '', isNot(matches(travel)));
      }
    }

    Future<void> expectAsked(ScriptLine line) async {
      expect(find.text(line.text), findsOneWidget, reason: line.id);
      noTravel();
    }

    await t.enterText(find.byType(TextField), 'Emre');
    await tapText(t, 'Send');
    await expectAsked(askGoal);
    await tapText(t, 'Culture and art');
    await expectAsked(askInterests);
    await tapText(t, 'Art');
    await tapText(t, 'Done');
    await expectAsked(askSelfLevel);
    await tapText(t, 'I know a few words');
    await expectAsked(askLevel);
    for (final w in levelTestWords) {
      await tapText(t, w.isPseudo ? 'Not sure' : 'I know it');
    }
    await expectAsked(askGrammar);
    await answerGrammar(t);
    await expectAsked(askMinutes);
    await tapText(t, '10 min · Regular');
    await expectAsked(askReminder);
    await tapText(t, '19:00');
    await expectAsked(micPriming);
    expect(find.text(startRome.text), findsNothing);
    expect(find.text(skipAhead.text), findsNothing);

    await sceneToPlan(t);
    await tapText(t, 'Continue');
    await tapText(t, 'Not yet');
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['goal'], 'culture_art');
    expect(d['interests'], ['art']);
    expect(d['measuredLevel'], 'b1');
    expect(d['dailyMinutes'], 10);
    expect(d['reminderTime'], '19:00');
  });

  testWidgets('one path: no trip question after the name', (t) async {
    await pumpApp(t);
    await t.enterText(find.byType(TextField), 'Emre');
    await tapText(t, 'Send');
    expect(find.text("I'm going to Italy"), findsNothing);
    expect(find.text(askGoal.text), findsOneWidget);
  });

  testWidgets('full flow: scene, win, plan, review, paywall, Today', (t) async {
    await pumpApp(t);
    await toReminder(
      t,
      self: 'I know a few words',
      knowAll: true,
      atMinutes: () =>
          expect(find.text(levelResult(Cefr.b1).text), findsOneWidget),
    );
    await sceneToPlan(t);
    expect(find.text('Your plan'), findsOneWidget);
    expect(find.text('Starting level: B1'), findsOneWidget);
    await tapText(t, 'Continue'); // Your plan
    expect(find.text('Enjoying Gatto so far?'), findsOneWidget);
    await tapText(t, 'Not yet');
    expect(offers.calls, ['attributes', 'onboarding_win']);
    expect(offers.attributes, {
      'level': 'B1',
      'goal': 'culture_art',
      'daily_minutes': 5,
      'self_level': 'few_words',
      'highlighted_plan': 'annual',
    });
    expect(offers.userAttributes, offers.attributes);
    expect(steps(), [
      'name',
      'goal',
      'interests',
      'selfLevel',
      'level',
      'grammar',
      'minutes',
      'reminder',
      'micPriming',
      'scene',
      'win',
      'plan',
      'reviewAsk',
    ]);
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['goal'], 'culture_art');
    expect(d.containsKey('reason'), isFalse);
    expect(d['interests'], ['food', 'history']);
    expect(d['measuredLevel'], 'b1');
    expect(d['placementLevel'], 'b1');
    expect(d['selfLevel'], 'few_words');
    expect(d['reviewPromptAnswer'], 'not_yet');
    expect(d['highlightedPlan'], 'annual');
    expect(d['onboardingCompletedAt'], isNotNull);
    expect(d['onboardingRoleplayDone'], isTrue);
    for (final key in ['path', 'tripCities', 'tripDate', 'biggestFear']) {
      expect(d.containsKey(key), isFalse, reason: key);
    }
    expect(scheduler.scheduled.first, '08:00');
    expect(find.byKey(const ValueKey('screen-course')), findsOneWidget);
    expect(chatApi.created, isEmpty);
  });

  testWidgets('beginner skips the 30-word test and is A0', (t) async {
    await pumpApp(t);
    await toReminder(
      t,
      atMinutes: () {
        expect(find.byKey(const ValueKey('level-word')), findsNothing);
        expect(find.text(levelResult(Cefr.a0).text), findsOneWidget);
      },
    );
    expect(steps(), isNot(contains('level')));
    await sceneToPlan(t);
    await tapText(t, 'Continue');
    await tapText(t, 'Not yet');
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['measuredLevel'], 'a0');
    expect(d['selfLevel'], 'beginner');
  });

  testWidgets('wrong grammar answers lower the word level by one', (t) async {
    await pumpApp(t);
    await t.enterText(find.byType(TextField), 'Emre');
    await tapText(t, 'Send');
    await tapText(t, 'Culture and art');
    await tapText(t, 'Art');
    await tapText(t, 'Done');
    await tapText(t, 'I know a few words');
    for (final w in levelTestWords) {
      await tapText(t, w.isPseudo ? 'Not sure' : 'I know it');
    }
    expect(find.text(askGrammar.text), findsOneWidget);
    await answerGrammar(t, right: false);
    expect(find.text(levelResult(Cefr.a2).text), findsOneWidget);
  });

  testWidgets('a word level of A0 asks no grammar', (t) async {
    await pumpApp(t);
    await t.enterText(find.byType(TextField), 'Emre');
    await tapText(t, 'Send');
    await tapText(t, 'Culture and art');
    await tapText(t, 'Art');
    await tapText(t, 'Done');
    await tapText(t, 'I know a few words');
    for (final _ in levelTestWords) {
      await tapText(t, 'Not sure');
    }
    expect(find.text(askGrammar.text), findsNothing);
    expect(find.text(levelResult(Cefr.a0).text), findsOneWidget);
    expect(steps(), isNot(contains('grammar')));
  });

  testWidgets('rusty still runs the level test', (t) async {
    await pumpApp(t);
    await t.enterText(find.byType(TextField), 'Emre');
    await tapText(t, 'Send');
    await tapText(t, 'Culture and art');
    await tapText(t, 'Food');
    await tapText(t, 'Done');
    await tapText(t, 'Rusty — studied before');
    expect(find.byKey(const ValueKey('level-word')), findsOneWidget);
  });

  testWidgets('minutes carry commitment labels', (t) async {
    expect(minuteLabel(5), '5 min · Casual');
    expect(minuteLabel(10), '10 min · Regular');
    expect(minuteLabel(15), '15 min · Serious');
  });

  for (final outcome in PaywallOutcome.values) {
    testWidgets('Yes asks for a review, then paywall, then Today ($outcome)', (
      t,
    ) async {
      await pumpApp(t);
      offers.outcome = outcome;
      await toReminder(t);
      await sceneToPlan(t);
      await tapText(t, 'Continue');
      await tapText(t, 'Yes, love it');
      expect(offers.calls, ['review', 'attributes', 'onboarding_win']);
      expect(find.byKey(const ValueKey('screen-course')), findsOneWidget);
      final d = (await db.doc('users/u1').get()).data()!;
      expect(d['reviewPromptAnswer'], 'yes');
    });
  }

  testWidgets('voice scene, then funnel analytics', (t) async {
    await pumpApp(t);
    await toReminder(t);
    expect(mic.requests, 0, reason: 'never ask before the priming screen');
    await tapText(t, 'Turn on microphone');
    expect(mic.requests, 1);
    for (var i = 0; i < firstWordsTurns('Emre').length; i++) {
      await t.tap(find.byKey(const ValueKey('scene-say')));
      await t.pumpAndSettle();
    }
    expect(find.text('You said "Sì, andiamo" — in Italian!'), findsOneWidget);
    await tapText(t, 'Continue');
    await tapText(t, 'Continue');
    await tapText(t, 'Yes, love it');

    final viewed = analytics.named('onboarding_step_viewed');
    expect(
      [for (final v in viewed) v['step_index']],
      [for (var i = 0; i < viewed.length; i++) i],
    );
    expect(viewed.first, {'step': 'name', 'step_index': 0});
    expect(viewed.last['step'], 'reviewAsk');
    expect(
      analytics.named('onboarding_step_completed').length,
      viewed.length - 1,
    );
    expect(analytics.named('onboarding_aha_completed').single, {
      'phrases_count': 3,
      'timed_out': false,
      'used_voice': true,
    });
    expect(analytics.named('review_prompt_shown'), hasLength(1));
    expect(analytics.named('review_prompt_answered').single, {'answer': 'yes'});
    expect(analytics.named('paywall_presented').single, {
      'placement': 'onboarding_win',
      'highlighted_plan': 'annual',
    });
    final done = analytics.named('onboarding_completed').single;
    expect(done.keys, ['duration_sec']);
    // Onboarding sets the profile properties once; Today then adds progress.
    expect(analytics.userProperties.first, {
      'goal': 'culture_art',
      'self_level': 'beginner',
      'daily_minutes': 5,
      'highlighted_plan': 'annual',
    });
  });

  testWidgets('mic denied: the scene falls back to tapping', (t) async {
    await pumpApp(t, micGranted: false);
    await toReminder(t);
    await tapText(t, 'Turn on microphone');
    expect(mic.requests, 1);
    expect(find.byKey(const ValueKey('scene-say')), findsNothing);
    await playSceneByTapping(t);
    expect(find.byKey(const ValueKey('win-continue')), findsOneWidget);
  });

  testWidgets("Can't talk right now: mic never asked", (t) async {
    await pumpApp(t);
    await toReminder(t);
    await sceneToPlan(t);
    expect(mic.requests, 0);
  });

  testWidgets('scene timeout: no review question, straight to paywall', (
    t,
  ) async {
    await pumpApp(t);
    await toReminder(t);
    await tapText(t, "Can't talk right now");
    await t.pump(const Duration(seconds: 61));
    await t.pumpAndSettle();
    await tapText(t, 'Continue'); // win
    await tapText(t, 'Continue'); // Your plan
    expect(find.text('Enjoying Gatto so far?'), findsNothing);
    expect(offers.calls, ['attributes', 'onboarding_win']);
    expect(analytics.named('review_prompt_shown'), isEmpty);
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['onboardingRoleplayDone'], isTrue);
    expect(d['reviewPromptAnswer'], isNull);
  });

  testWidgets('save error: retry saves once, paywall and mic not repeated', (
    t,
  ) async {
    await pumpApp(t, repo: _FailingSaveRepo(db));
    await toReminder(t);
    await tapText(t, 'Turn on microphone');
    for (var i = 0; i < firstWordsTurns('Emre').length; i++) {
      await t.tap(find.byKey(const ValueKey('scene-say')));
      await t.pumpAndSettle();
    }
    await tapText(t, 'Continue');
    await tapText(t, 'Continue');
    await tapText(t, 'Yes, love it');
    expect(find.byKey(const ValueKey('onboarding-save-error')), findsOneWidget);
    expect((await db.doc('users/u1').get()).exists, isFalse);
    expect(analytics.named('onboarding_completed'), isEmpty);

    await tapText(t, 'Try again');
    expect((await db.doc('users/u1').get()).exists, isTrue);
    expect(find.byKey(const ValueKey('screen-course')), findsOneWidget);
    expect(mic.requests, 1);
    expect(offers.calls, ['review', 'attributes', 'onboarding_win']);
    expect(analytics.named('onboarding_completed'), hasLength(1));
  });

  testWidgets('permission denied: no crash, time still saved', (t) async {
    await pumpApp(t, sched: FakeReminderScheduler(grant: false));
    await toReminder(t);
    await sceneToPlan(t);
    await tapText(t, 'Continue');
    await tapText(t, 'Not yet');
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['reminderTime'], '08:00');
    expect(find.byKey(const ValueKey('screen-course')), findsOneWidget);
  });

  testWidgets('scheduler failure: no crash, profile still saved', (t) async {
    await pumpApp(t, sched: FakeReminderScheduler(throws: true));
    await toReminder(t);
    await sceneToPlan(t);
    await tapText(t, 'Continue');
    await tapText(t, 'Not yet');
    expect(find.byKey(const ValueKey('screen-course')), findsOneWidget);
  });

  testWidgets('interests are limited to four', (t) async {
    await pumpApp(t);
    await t.enterText(find.byType(TextField), 'Emre');
    await tapText(t, 'Send');
    await tapText(t, 'Work');
    for (final i in ['Food', 'Art', 'History', 'Music', 'Nature']) {
      await tapText(t, i);
    }
    final chips = t.widgetList<FilterChip>(find.byType(FilterChip));
    expect(chips.where((c) => c.selected), hasLength(4));
  });
}
