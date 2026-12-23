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
import 'package:viaggio/features/gatto/gatto_avatar.dart';
import 'package:viaggio/features/onboarding/cafe_roleplay.dart';
import 'package:viaggio/features/onboarding/level_test.dart';
import 'package:viaggio/features/onboarding/onboarding_kit.dart';
import 'package:viaggio/features/onboarding/onboarding_script.dart';

import '../../support/fakes.dart';
import '../../support/recording_analytics.dart';
import '../chat/chat_fakes.dart';

/// Types the learner's name and taps the Continue it enables.
Future<void> enterName(WidgetTester t, String name) async {
  await t.enterText(find.byType(EditableText), name);
  await t.pump();
  await tapText(t, 'Continue');
}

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
  late List<({DateTime first, DateTime last})> datePickerCalls;
  DateTime? pickedTripDate;
  setUp(() {
    db = FakeFirebaseFirestore();
    offers = _Offers();
    scheduler = FakeReminderScheduler();
    analytics = RecordingAnalytics();
    chatApi = FakeChatApi();
    mic = FakeMicPermission(granted: true);
    datePickerCalls = [];
    pickedTripDate = DateTime(2027, 1, 16);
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
          tripDatePickerProvider.overrideWithValue((context, first, last) {
            datePickerCalls.add((first: first, last: last));
            return Future.value(pickedTripDate);
          }),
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
    expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
  });

  testWidgets('one animated Gatto per question screen, with progress', (
    t,
  ) async {
    await pumpApp(t);
    await enterName(t, 'Emre');
    final avatars = t.widgetList<GattoAvatar>(find.byType(GattoAvatar));
    expect(avatars, hasLength(1));
    expect(avatars.single.animate, isTrue);
    expect(find.text(nicePlan('Emre').text), findsOneWidget);
    expect(find.text(askPath.text), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding-progress')), findsOneWidget);
  });

  List<Object> steps() => [
    for (final e in analytics.named('onboarding_step')) e['step']!,
  ];

  Future<void> generalToReminder(
    WidgetTester t, {
    String self = 'Complete beginner',
    bool knowAll = false,
    String minutes = '5 min',
    String reminder = '08:00',
    void Function()? atMinutes,
  }) async {
    await enterName(t, 'Emre');
    await tapText(t, 'I just love Italian');
    await tapText(t, 'Travel');
    await tapText(t, 'Food');
    await tapText(t, 'Art');
    await tapText(t, 'Done');
    await tapText(t, self);
    if (self != 'Complete beginner') {
      for (final w in levelTestWords) {
        await tapText(t, knowAll && !w.isPseudo ? 'I know it' : 'Not sure');
      }
    }
    atMinutes?.call();
    await tapText(t, minutes);
    await tapText(t, reminder);
  }

  Future<void> tripToReminder(WidgetTester t, {bool booked = true}) async {
    await enterName(t, 'Ada');
    await tapText(t, "I'm going to Italy");
    await tapText(t, 'Rome');
    await tapText(t, 'Amalfi Coast');
    await tapText(t, 'Done');
    await tapText(t, booked ? 'Pick a date' : 'Not booked yet');
    await tapText(t, 'Sounding rude');
    await tapText(t, 'Complete beginner');
    await tapText(t, '5 min');
    await tapText(t, '08:00');
  }

  Future<void> playCafeByTapping(WidgetTester t) async {
    for (final turn in cafeTurns) {
      await tapText(t, turn.phrase);
    }
  }

  /// From the mic priming screen to the review question (or the paywall when
  /// the café timed out).
  Future<void> cafeToReadiness(WidgetTester t) async {
    await tapText(t, "Can't talk right now");
    await playCafeByTapping(t);
    await tapText(t, 'Continue'); // win
  }

  testWidgets('general path: café, win, plan, review, paywall, Today', (
    t,
  ) async {
    await pumpApp(t);
    await generalToReminder(
      t,
      self: 'I know a few words',
      knowAll: true,
      atMinutes: () =>
          expect(find.text(levelResult(Cefr.b1).text), findsOneWidget),
    );
    expect(find.text('We start in Rome.'), findsOneWidget);
    expect(find.textContaining('Further regions'), findsOneWidget);
    await cafeToReadiness(t);
    expect(find.text('Your Italian plan · 5 min/day'), findsOneWidget);
    await tapText(t, 'Continue'); // readiness
    expect(find.text('Enjoying Gatto so far?'), findsOneWidget);
    await tapText(t, 'Not yet');
    expect(offers.calls, ['attributes', 'onboarding_win']);
    expect(offers.attributes!['highlighted_plan'], 'annual');
    expect(offers.userAttributes, offers.attributes);
    expect(steps(), [
      'name',
      'path',
      'reason',
      'interests',
      'selfLevel',
      'level',
      'minutes',
      'reminder',
      'micPriming',
      'cafe',
      'win',
      'readiness',
      'reviewAsk',
    ]);
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['path'], 'general');
    expect(d['reason'], 'travel');
    expect(d['interests'], ['food', 'art']);
    expect(d['measuredLevel'], 'b1');
    expect(d['selfLevel'], 'few_words');
    expect(d['dailyMinutes'], 5);
    expect(d['reminderTime'], '08:00');
    expect(d['timezone'], 'Europe/Rome');
    expect(d['reviewPromptAnswer'], 'not_yet');
    expect(d['highlightedPlan'], 'annual');
    expect(d['onboardingCompletedAt'], isNotNull);
    expect(d['onboardingRoleplayDone'], isTrue);
    expect(scheduler.scheduled.first, '08:00');
    expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
  });

  testWidgets('beginner skips the 30-word test and is A0', (t) async {
    await pumpApp(t);
    await generalToReminder(
      t,
      atMinutes: () {
        expect(find.byKey(const ValueKey('level-word')), findsNothing);
        expect(find.text(levelResult(Cefr.a0).text), findsOneWidget);
      },
    );
    expect(find.textContaining('Further regions'), findsNothing);
    expect(steps(), isNot(contains('level')));
    await cafeToReadiness(t);
    await tapText(t, 'Continue');
    await tapText(t, 'Not yet');
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['measuredLevel'], 'a0');
    expect(d['selfLevel'], 'beginner');
  });

  testWidgets('few words still runs the level test', (t) async {
    await pumpApp(t);
    await enterName(t, 'Emre');
    await tapText(t, 'I just love Italian');
    await tapText(t, 'Travel');
    await tapText(t, 'Food');
    await tapText(t, 'Done');
    await tapText(t, 'Rusty');
    expect(find.byKey(const ValueKey('level-word')), findsOneWidget);
  });

  testWidgets('minutes carry commitment labels', (t) async {
    expect(minuteLabel(5), '5 min · Casual');
    expect(minuteLabel(10), '10 min · Regular');
    expect(minuteLabel(15), '15 min · Serious');
  });

  for (final outcome in PaywallOutcome.values) {
    testWidgets('trip: Yes asks for a review, then paywall, then Today '
        '($outcome)', (tester) async {
      await pumpApp(tester);
      offers.outcome = outcome;
      await tripToReminder(tester);
      await tapText(tester, "Let's practise");
      await cafeToReadiness(tester);
      expect(
        find.text(
          'Your Rome & Amalfi Coast readiness plan: 24 days · 5 min/day',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Focus: polite phrases that always sound friendly.'),
        findsOneWidget,
      );
      expect(offers.calls, isEmpty);
      await tapText(tester, 'Continue');
      await tapText(tester, 'Yes, love it');
      expect(offers.calls, ['review', 'attributes', 'onboarding_win']);
      expect(offers.attributes, {
        'learning_path': 'trip',
        'trip_cities': 'rome,amalfi',
        'days_until_trip': 24,
        'biggest_fear': 'being_rude',
        'level': 'A0',
        'daily_minutes': 5,
        'primary_fear': 'being_rude',
        'self_level': 'beginner',
        'trip_city_primary': 'rome',
        'highlighted_plan': 'trip_pass',
      });
      expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
      final d = (await db.doc('users/u1').get()).data()!;
      expect(d['reviewPromptAnswer'], 'yes');
      expect(d['highlightedPlan'], 'trip_pass');
    });
  }

  testWidgets('Not yet never shows the native review', (t) async {
    await pumpApp(t);
    await tripToReminder(t);
    await tapText(t, "Let's practise");
    await cafeToReadiness(t);
    await tapText(t, 'Continue');
    await tapText(t, 'Not yet');
    expect(offers.calls, ['attributes', 'onboarding_win']);
  });

  testWidgets('trip path: full order, offline, saved fields', (t) async {
    await pumpApp(t);
    await tripToReminder(t);
    expect(datePickerCalls.single.first, DateTime(2026, 12, 23));
    expect(datePickerCalls.single.last, DateTime(2027, 12, 23));
    expect(find.text('16 Jan 2027'), findsOneWidget);
    expect(
      find.text(
        'Your 24-day Rome & Amalfi Coast plan is ready: '
        '12 missions, 6 roleplays.',
      ),
      findsOneWidget,
    );
    expect(mic.requests, 0, reason: 'never ask before the priming screen');
    await tapText(t, "Let's practise");
    await tapText(t, 'Turn on microphone');
    expect(mic.requests, 1);
    for (var i = 0; i < cafeTurns.length; i++) {
      await t.tap(find.byKey(const ValueKey('cafe-say')));
      await t.pumpAndSettle();
    }
    expect(
      find.text('You said "Il conto, per favore" — in Italian!'),
      findsOneWidget,
    );
    await tapText(t, 'Continue');
    await tapText(t, 'Continue');
    await tapText(t, 'Yes, love it');
    expect(steps(), [
      'name',
      'path',
      'cities',
      'tripDate',
      'fear',
      'selfLevel',
      'minutes',
      'reminder',
      'plan',
      'micPriming',
      'cafe',
      'win',
      'readiness',
      'reviewAsk',
    ]);
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['path'], 'trip');
    expect(d['reason'], 'travel');
    expect(d['interests'], isEmpty);
    expect(d['tripCities'], ['rome', 'amalfi']);
    expect(d['tripDate'], '2027-01-16');
    expect(d['biggestFear'], 'being_rude');
    expect(d['onboardingRoleplayDone'], isTrue);
    expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
    expect(chatApi.created, isEmpty);
    expect(chatApi.translated, isEmpty);
  });

  testWidgets('funnel analytics: indexed steps, aha, review, paywall, done', (
    t,
  ) async {
    await pumpApp(t);
    await tripToReminder(t);
    await tapText(t, "Let's practise");
    await cafeToReadiness(t);
    await tapText(t, 'Continue');
    await tapText(t, 'Yes, love it');

    final viewed = analytics.named('onboarding_step_viewed');
    expect(
      [for (final v in viewed) v['step_index']],
      [for (var i = 0; i < viewed.length; i++) i],
    );
    expect(viewed.first, {'step': 'name', 'step_index': 0, 'path': 'unknown'});
    expect(viewed.last['step'], 'reviewAsk');
    expect(viewed.last['path'], 'trip');
    final completed = analytics.named('onboarding_step_completed');
    expect(completed.length, viewed.length - 1);
    expect(completed.first['step'], 'name');
    expect(analytics.named('onboarding_aha_completed').single, {
      'phrases_count': 3,
      'timed_out': false,
      'used_voice': false,
    });
    expect(analytics.named('review_prompt_shown'), hasLength(1));
    expect(analytics.named('review_prompt_answered').single, {'answer': 'yes'});
    expect(analytics.named('paywall_presented').single, {
      'placement': 'onboarding_win',
      'highlighted_plan': 'trip_pass',
    });
    final done = analytics.named('onboarding_completed').single;
    expect(done['path'], 'trip');
    expect(done['duration_sec'], isA<int>());
    expect(analytics.userProperties.single, {
      'learning_path': 'trip',
      'primary_fear': 'being_rude',
      'self_level': 'beginner',
      'trip_city_primary': 'rome',
      'daily_minutes': 5,
      'highlighted_plan': 'trip_pass',
    });
  });

  testWidgets('trip path: Not booked yet saves no date', (t) async {
    await pumpApp(t);
    await tripToReminder(t, booked: false);
    expect(datePickerCalls, isEmpty);
    expect(
      find.text('Your Rome & Amalfi Coast starter plan is ready.'),
      findsOneWidget,
    );
    await tapText(t, "Let's practise");
    await cafeToReadiness(t);
    expect(
      find.text('Your Rome & Amalfi Coast readiness plan · 5 min/day'),
      findsOneWidget,
    );
    await tapText(t, 'Continue');
    await tapText(t, 'Not yet');
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d.containsKey('tripDate'), isTrue);
    expect(d['tripDate'], isNull);
  });

  testWidgets('a cancelled date picker keeps asking for the date', (t) async {
    pickedTripDate = null;
    await pumpApp(t);
    await enterName(t, 'Ada');
    await tapText(t, "I'm going to Italy");
    await tapText(t, 'Rome');
    await tapText(t, 'Done');
    await tapText(t, 'Pick a date');
    expect(find.text('Not booked yet'), findsOneWidget);
    expect(steps().last, 'tripDate');
  });

  testWidgets('cities need at least one pick', (t) async {
    await pumpApp(t);
    await enterName(t, 'Ada');
    await tapText(t, "I'm going to Italy");
    final done = t.widget<OnboardingButton>(
      find.widgetWithText(OnboardingButton, 'Done'),
    );
    expect(done.onPressed, isNull);
  });

  testWidgets('mic denied: the café falls back to tapping', (t) async {
    await pumpApp(t, micGranted: false);
    await tripToReminder(t);
    await tapText(t, "Let's practise");
    await tapText(t, 'Turn on microphone');
    expect(mic.requests, 1);
    expect(find.byKey(const ValueKey('cafe-say')), findsNothing);
    await playCafeByTapping(t);
    expect(find.byKey(const ValueKey('win-continue')), findsOneWidget);
  });

  testWidgets("Can't talk right now: mic never asked", (t) async {
    await pumpApp(t);
    await generalToReminder(t);
    await cafeToReadiness(t);
    expect(mic.requests, 0);
  });

  testWidgets('café timeout: no review question, straight to paywall', (
    t,
  ) async {
    await pumpApp(t);
    await tripToReminder(t);
    await tapText(t, "Let's practise");
    await tapText(t, "Can't talk right now");
    await t.pump(const Duration(seconds: 61));
    await t.pumpAndSettle();
    await tapText(t, 'Continue'); // win
    await tapText(t, 'Continue'); // readiness
    expect(find.text('Enjoying Gatto so far?'), findsNothing);
    expect(offers.calls, ['attributes', 'onboarding_win']);
    expect(analytics.named('review_prompt_shown'), isEmpty);
    expect(
      analytics.named('onboarding_aha_completed').single['timed_out'],
      true,
    );
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['onboardingRoleplayDone'], isTrue);
    expect(d['reviewPromptAnswer'], isNull);
  });

  testWidgets('save error: retry saves once, paywall and mic not repeated', (
    t,
  ) async {
    await pumpApp(t, repo: _FailingSaveRepo(db));
    await tripToReminder(t);
    await tapText(t, "Let's practise");
    await tapText(t, 'Turn on microphone');
    for (var i = 0; i < cafeTurns.length; i++) {
      await t.tap(find.byKey(const ValueKey('cafe-say')));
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
    expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
    expect(mic.requests, 1);
    expect(offers.calls, ['review', 'attributes', 'onboarding_win']);
    expect(analytics.named('onboarding_completed'), hasLength(1));
  });

  testWidgets('permission denied: no crash, time still saved', (t) async {
    await pumpApp(t, sched: FakeReminderScheduler(grant: false));
    await generalToReminder(t);
    await cafeToReadiness(t);
    await tapText(t, 'Continue');
    await tapText(t, 'Not yet');
    final d = (await db.doc('users/u1').get()).data()!;
    expect(d['reminderTime'], '08:00');
    expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
  });

  testWidgets('scheduler failure: no crash, profile still saved', (t) async {
    await pumpApp(t, sched: FakeReminderScheduler(throws: true));
    await generalToReminder(t);
    await cafeToReadiness(t);
    await tapText(t, 'Continue');
    await tapText(t, 'Not yet');
    expect(find.byKey(const ValueKey('screen-today')), findsOneWidget);
  });

  testWidgets('interests are limited to four', (t) async {
    await pumpApp(t);
    await enterName(t, 'Emre');
    await tapText(t, 'I just love Italian');
    await tapText(t, 'Travel');
    for (final i in ['Food', 'Art', 'History', 'Music', 'Nature']) {
      await tapText(t, i);
    }
    final cards = t.widgetList<ChoiceCard>(find.byType(ChoiceCard));
    expect(cards.where((c) => c.selected), hasLength(4));
    expect(find.text('4 of 4 selected'), findsOneWidget);
  });

  testWidgets('name Continue waits for a name', (t) async {
    await pumpApp(t);
    OnboardingButton cta() => t.widget<OnboardingButton>(
      find.widgetWithText(OnboardingButton, 'Continue'),
    );
    expect(cta().onPressed, isNull);
    await t.enterText(find.byType(EditableText), 'Emre');
    await t.pump();
    expect(cta().onPressed, isNotNull);
  });

  testWidgets('multi-select shows how many are picked', (t) async {
    await pumpApp(t);
    await enterName(t, 'Ada');
    await tapText(t, "I'm going to Italy");
    expect(find.text('Pick at least one'), findsOneWidget);
    await tapText(t, 'Rome');
    await tapText(t, 'Amalfi Coast');
    expect(find.text('2 selected'), findsOneWidget);
  });

  testWidgets('a quick double tap on the plan Continue advances once', (
    t,
  ) async {
    await pumpApp(t);
    await tripToReminder(t);
    await tapText(t, "Let's practise");
    await cafeToReadiness(t);
    final cta = find.byKey(const ValueKey('readiness-continue'));
    await t.tap(cta);
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(cta, warnIfMissed: false);
    await t.pumpAndSettle();
    expect(find.text('Enjoying Gatto so far?'), findsOneWidget);
    expect(analytics.named('review_prompt_shown'), hasLength(1));
    expect(steps().where((s) => s == 'reviewAsk'), hasLength(1));
  });
}
