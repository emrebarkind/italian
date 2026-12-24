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
import 'package:viaggio/features/chat/chat_api.dart';
import 'package:viaggio/features/chat/chat_screen.dart';
import 'package:viaggio/features/chat/chat_transport.dart';
import 'package:viaggio/features/gatto/gatto_mood.dart';
import 'package:viaggio/ui/gatto_stage.dart';

import '../../support/fakes.dart';
import 'chat_fakes.dart';
import '../../support/recording_analytics.dart';

void main() {
  late FakeFirebaseFirestore db;
  late UserRepository repo;
  late RecordingAnalytics analytics;
  late FakeChatTransport transport;
  late FakeChatApi api;
  late DateTime now;

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
    analytics = RecordingAnalytics();
    transport = FakeChatTransport();
    api = FakeChatApi();
    now = DateTime(2026, 12, 24, 12);
  });

  Future<void> pump(
    WidgetTester t, {
    String location = '/day/rome-1/chat',
    bool micGranted = true,
    bool lessonDone = true,
    bool withNotice = false,
    Stream<Map<String, DayProgress>>? progress,
  }) async {
    if (lessonDone) {
      await repo.markStepDone('rome-1', FlowStep.say);
      await repo.markStepDone('rome-1', FlowStep.listen);
      if (withNotice) await repo.markStepDone('rome-1', FlowStep.notice);
      await repo.markStepDone('rome-1', FlowStep.keep);
    }
    await t.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final router = GoRouter(
      initialLocation: location,
      routes: [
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
              Scaffold(body: Text('summary ${s.pathParameters['sessionId']}')),
        ),
        GoRoute(path: '/course', builder: (_, _) => const Text('at /course')),
        GoRoute(path: '/speak', builder: (_, _) => const Text('at /speak')),
      ],
    );
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          userRepositoryProvider.overrideWithValue(repo),
          analyticsProvider.overrideWithValue(analytics),
          nowProvider.overrideWithValue(() => now),
          if (progress != null)
            daysProgressProvider.overrideWith((ref) => progress),
          contentRepositoryProvider.overrideWithValue(
            FakeContentRepository(withNotice: withNotice),
          ),
          chatApiProvider.overrideWithValue(api),
          chatTransportFactoryProvider.overrideWithValue(() => transport),
          micPermissionProvider.overrideWithValue(
            FakeMicPermission(granted: micGranted),
          ),
        ],
        child: MaterialApp.router(
          theme: buildTheme(RegionPalette.rome),
          routerConfig: router,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<Set<String>> doneSteps() async {
    final d = (await db.doc('users/u1/days/rome-1').get()).data() ?? {};
    return {...(d['doneSteps'] as List? ?? const []).cast<String>()};
  }

  /// The server accepts [n] lines from the learner, each with a reply.
  void speak(int n) {
    for (var i = 0; i < n; i++) {
      transport.emit(UserTranscript('Ciao $i'));
      transport.emit(GattoSpeaking('Bene $i', null));
    }
  }

  Future<void> tapKey(WidgetTester t, String key) async {
    await t.tap(find.byKey(ValueKey(key)));
    await t.pumpAndSettle();
    // The screen does not wait for its saves: let them finish, so "nothing
    // was stored" is a real answer.
    for (var i = 0; i < 5; i++) {
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pump();
    }
  }

  Future<void> saveProfile() => db.doc('users/u1').set({
    'name': 'Emre',
    'reason': 'travel',
    'interests': <String>[],
    'measuredLevel': 'a0',
    'dailyMinutes': 10,
    'reminderTime': '08:00',
    'timezone': 'UTC',
    'streak': {'current': 0, 'longest': 0, 'freezes': 1},
  });

  Future<Map<String, dynamic>> streak() async =>
      (await db.doc('users/u1').get()).data()!['streak']
          as Map<String, dynamic>;

  /// Every Rome lesson is finished: there is nothing new to play.
  Future<void> finishRome() async {
    for (var n = 1; n <= 7; n++) {
      await repo.completeDay('rome-$n', DateTime(2026, 12, 10 + n, 20));
    }
  }

  GattoMood mood(WidgetTester t) =>
      t.widget<GattoStage>(find.byType(GattoStage)).mood;

  testWidgets('a Rome scene names no character while Gatto speaks', (t) async {
    await pump(t);
    expect(find.textContaining('Your task:'), findsOneWidget);
    expect(find.textContaining('Paolo'), findsNothing);
    expect(find.byKey(const ValueKey('chat-scene-art')), findsNothing);
    expect(find.byType(GattoStage), findsOneWidget);
  });

  testWidgets("pins today's rule during the chat", (t) async {
    await pump(t, withNotice: true);
    final card = find.byKey(const ValueKey('chat-rule-card'));
    expect(card, findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.textContaining('Mi chiamo')),
      findsOneWidget,
    );
  });

  testWidgets('a live correction shows under the line and lifts the rule', (
    t,
  ) async {
    await pump(t, withNotice: true);
    transport.emit(const UserTranscript('Io volere un caffè'));
    transport.emit(
      const LiveCorrection(
        action: 'confirm',
        corrected: 'Vorrei',
        showRuleCard: true,
      ),
    );
    await t.pump();
    expect(find.text('Did you mean "Vorrei"?'), findsOneWidget);
    final box = t.widget<Container>(
      find.byKey(const ValueKey('chat-rule-card')),
    );
    expect((box.decoration! as BoxDecoration).border!.top.width, 2);
  });

  testWidgets('hands-free is on by default and shows whose turn it is', (
    t,
  ) async {
    await pump(t);
    expect(transport.handsFree, [true]);
    expect(find.text('Hold to speak'), findsNothing);
    expect(find.text('Gatto is talking…'), findsOneWidget);
    transport.emit(const HandsFreeState(listening: true));
    await t.pump();
    expect(find.text('Your turn, speak'), findsOneWidget);
    transport.emit(const HandsFreeState(listening: true, hearing: true));
    await t.pump();
    expect(find.text("I'm listening…"), findsOneWidget);
    transport.emit(const HandsFreeState(listening: false, paused: true));
    await t.pump();
    await t.tap(find.text('Tap to talk'));
    await t.pump();
    expect(transport.handsFree, [true, true]);
  });

  testWidgets('no rule card on a day without a rule', (t) async {
    await pump(t);
    expect(find.byKey(const ValueKey('chat-rule-card')), findsNothing);
  });

  testWidgets('falls back to text when mic permission denied', (t) async {
    await pump(t, micGranted: false);
    expect(find.byKey(const ValueKey('chat-text-field')), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.textContaining('could not'), findsNothing);
    expect(transport.started.single.voice, isFalse);
    expect(find.byTooltip('Microphone is off'), findsOneWidget);
    expect(find.text('Hold to speak'), findsNothing);

    await t.enterText(
      find.byKey(const ValueKey('chat-text-field')),
      'Buongiorno!',
    );
    await t.tap(find.byKey(const ValueKey('chat-send')));
    await t.pump();
    expect(transport.sent, ['Buongiorno!']);
  });

  testWidgets('voice session starts with the server-issued session', (t) async {
    await pump(t);
    expect(api.created.single.mode, 'daily');
    expect(api.created.single.dayId, 'rome-1');
    final info = transport.started.single;
    expect(info.voice, isTrue);
    expect(info.conversationToken, 'tok1');
    expect(info.dynamicVariables['session_id'], 's1');
    expect(find.byKey(const ValueKey('chat-text-field')), findsNothing);
  });

  testWidgets('only unmutes during a hold, including pointer cancellation', (
    t,
  ) async {
    await pump(t);
    await t.tap(find.byKey(const ValueKey('chat-hands-free')));
    await t.pump();
    expect(transport.handsFree, [true, false]);
    expect(transport.micChanges, [true]);
    final mic = find.text('Hold to speak');
    final press = await t.startGesture(t.getCenter(mic));
    await t.pump();
    expect(transport.micChanges, [true, false]);
    await press.up();
    await t.pump();
    expect(transport.micChanges.last, isTrue);
    final retry = await t.startGesture(t.getCenter(mic));
    await retry.cancel();
    await t.pump();
    expect(transport.micChanges, [true, false, true, false, true]);
  });

  testWidgets('counts down only the last 30 seconds and stops once at zero', (
    t,
  ) async {
    api.maxCallSeconds = 32;
    await pump(t);
    expect(transport.started.single.maxCallSeconds, 32);
    expect(find.byKey(const ValueKey('chat-countdown')), findsNothing);
    await t.pump(const Duration(seconds: 2));
    expect(find.text('0:30'), findsOneWidget);
    await t.pump(const Duration(seconds: 29));
    expect(find.text('0:01'), findsOneWidget);
    expect(transport.endCalls, 0);
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(transport.endCalls, 1);
    expect(find.text('summary s1'), findsOneWidget);
    expect(analytics.named('chat_end').single['reason'], 'timeout');
  });

  testWidgets('a typed message also resets the idle timer', (t) async {
    await pump(t, micGranted: false);
    await t.pump(const Duration(seconds: 40));
    await t.enterText(find.byKey(const ValueKey('chat-text-field')), 'Ciao');
    await t.tap(find.byKey(const ValueKey('chat-send')));
    await t.pump(const Duration(seconds: 44));
    expect(transport.endCalls, 0);
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(transport.endCalls, 1);
  });

  testWidgets('only a learner transcript resets the 45 second idle timer', (
    t,
  ) async {
    await pump(t);
    await t.pump(const Duration(seconds: 40));
    transport.emit(const UserTranscript('Ciao'));
    await t.pump(const Duration(seconds: 44));
    transport.emit(const GattoSpeaking('Ciao!', null));
    expect(transport.endCalls, 0);
    await t.pump(const Duration(seconds: 1));
    await t.pumpAndSettle();
    expect(transport.endCalls, 1);
    expect(find.text("Still there? Let's stop here."), findsOneWidget);
    expect(analytics.named('chat_end').single['reason'], 'idle');
    expect(find.text('summary s1'), findsOneWidget);
  });

  testWidgets('a failed connection cancels call timers', (t) async {
    await pump(t);
    transport.emit(const Failed('network'));
    await t.pump(const Duration(minutes: 6));
    expect(transport.endCalls, 0);
    expect(analytics.named('chat_end'), isEmpty);
  });

  testWidgets('Failed shows a "Continue by typing" option', (t) async {
    await pump(t);
    transport.emit(const Failed('network'));
    await t.pump();
    expect(find.text('Continue by typing'), findsOneWidget);

    await t.tap(find.text('Continue by typing'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('chat-text-field')), findsOneWidget);
    expect(transport.started.last.voice, isFalse);
  });

  testWidgets('daily chat marks the step done when the conversation ends', (
    t,
  ) async {
    await pump(t);
    speak(3);
    await t.pump();
    await tapKey(t, 'chat-end');

    final days = await repo.watchDays().first;
    expect(days['rome-1']!.doneSteps, contains(FlowStep.use));
    expect(analytics.named('chat_end').single['reason'], 'user');
    expect(find.text('summary s1'), findsOneWidget);
  });

  testWidgets('free chat does not mark any step done', (t) async {
    await pump(t, location: '/chat?focusWordId=w_grazie', lessonDone: false);
    expect(api.created.single.mode, 'free');
    expect(api.created.single.focusWordId, 'w_grazie');
    transport.emit(const Ended('s1'));
    await t.pumpAndSettle();
    expect(await repo.watchDays().first, isEmpty);
    expect(find.text('summary s1'), findsOneWidget);
  });

  testWidgets('daily chat is locked until the whole lesson is done', (t) async {
    await repo.markStepDone('rome-2', FlowStep.listen);
    await repo.markStepDone('rome-2', FlowStep.say);
    await pump(t, location: '/day/rome-2/chat', lessonDone: false);
    expect(find.byKey(const ValueKey('chat-locked')), findsOneWidget);
    expect(find.text('Finish lesson 2 to meet them.'), findsOneWidget);
    expect(api.created, isEmpty);
    expect(transport.started, isEmpty);
    await t.tap(find.byKey(const ValueKey('chat-to-course')));
    await t.pumpAndSettle();
    expect(find.text('at /course'), findsOneWidget);
  });

  testWidgets('a finished day opens its scene, whatever steps it names', (
    t,
  ) async {
    await repo.completeDay('rome-1', DateTime(2026, 12, 21, 20));
    await pump(t, lessonDone: false, withNotice: true);
    expect(api.created.single.dayId, 'rome-1');
  });

  testWidgets('an old record with only the scene played opens it again', (
    t,
  ) async {
    await repo.markStepDone('rome-1', FlowStep.use);
    await pump(t, lessonDone: false);
    expect(api.created.single.dayId, 'rome-1');
  });

  testWidgets('the back button with no history goes to Speak', (t) async {
    await pump(t);
    await t.tap(find.byKey(const ValueKey('chat-close')));
    await t.pumpAndSettle();
    expect(find.text('at /speak'), findsOneWidget);
    expect(await doneSteps(), isNot(contains('use')));
  });

  testWidgets('free chat limit shows a friendly message', (t) async {
    api.limitReached = true;
    await pump(t, location: '/chat');
    expect(find.byKey(const ValueKey('chat-limit')), findsOneWidget);
    expect(transport.started, isEmpty);
  });

  testWidgets('bubbles: transcript, translate toggle, mood follows events', (
    t,
  ) async {
    await pump(t);
    transport.emit(const GattoSpeaking('Ciao! Come ti chiami?', 'Hi!'));
    await t.pump();
    expect(find.text('Ciao! Come ti chiami?'), findsOneWidget);
    expect(mood(t), GattoMood.talking);
    expect(find.text('Hi!'), findsNothing);
    await t.tap(find.text('Translate'));
    await t.pump();
    expect(find.text('Hi!'), findsOneWidget);
    expect(api.translated, isEmpty); // the transport already had it

    transport.emit(const UserTranscript('Mi chiamo Emre'));
    await t.pump();
    expect(find.text('Mi chiamo Emre'), findsOneWidget);
    expect(mood(t), GattoMood.thinking);

    transport.emit(const GattoSpeaking('Piacere!', null));
    await t.pump();
    await t.pump(const Duration(seconds: 10));
    expect(mood(t), GattoMood.listening);
  });

  testWidgets('Translate shows on every Gatto bubble and fetches once', (
    t,
  ) async {
    await pump(t);
    transport.emit(const GattoSpeaking('Piacere!', null));
    await t.pump();
    await t.tap(find.text('Translate'));
    await t.pumpAndSettle();
    expect(find.text('EN: Piacere!'), findsOneWidget);
    expect(api.translated, ['Piacere!']);

    await t.tap(find.text('Hide translation'));
    await t.pump();
    expect(find.text('EN: Piacere!'), findsNothing);
    await t.tap(find.text('Translate'));
    await t.pump();
    expect(find.text('EN: Piacere!'), findsOneWidget);
    expect(api.translated, hasLength(1)); // cached on the bubble
  });

  testWidgets('a failed translation shows a SnackBar', (t) async {
    api.failTranslate = true;
    await pump(t);
    transport.emit(const GattoSpeaking('Piacere!', null));
    await t.pump();
    await t.tap(find.text('Translate'));
    await t.pump();
    expect(find.text('Translation unavailable right now.'), findsOneWidget);
    expect(find.text('Translate'), findsOneWidget);
  });

  testWidgets('a scene limit says the server line once and offers Gatto', (
    t,
  ) async {
    const line =
        "You've played this a lot today. "
        'Talk with Gatto, or come back tomorrow.';
    api
      ..limitReached = true
      ..limitMessage = line;
    await pump(t);
    final before = await doneSteps();
    expect(find.byKey(const ValueKey('chat-limit')), findsOneWidget);
    expect(find.text(line), findsOneWidget);
    expect(find.textContaining('come back tomorrow'), findsOneWidget);
    expect(find.text('Finish this step'), findsNothing);
    expect(await doneSteps(), before);
    expect(before, isNot(contains('use')));
    expect(analytics.named('flow_step_complete'), isEmpty);

    api.limitReached = false;
    await t.tap(find.byKey(const ValueKey('chat-talk-with-gatto')));
    await t.pumpAndSettle();
    expect(api.created.single.mode, 'free');
  });

  testWidgets('leaving a scene limit goes to Speak, still unplayed', (t) async {
    api.limitReached = true;
    await pump(t);
    await t.tap(find.byKey(const ValueKey('chat-back')));
    await t.pumpAndSettle();
    expect(find.text('at /speak'), findsOneWidget);
    expect(await doneSteps(), isNot(contains('use')));
  });

  testWidgets('the free minute limit suggests the open scenes', (t) async {
    api
      ..limitReached = true
      ..limitMessage = "Today's free chat minutes are used up.";
    await pump(t, location: '/chat');
    expect(
      find.text(
        "Today's free chat minutes are used up. "
        'Your scenes in the neighbourhood are still open.',
      ),
      findsOneWidget,
    );
    await t.tap(find.byKey(const ValueKey('chat-see-scenes')));
    await t.pumpAndSettle();
    expect(find.text('at /speak'), findsOneWidget);
  });

  testWidgets('with no open scene the minute limit does not promise one', (
    t,
  ) async {
    api.limitReached = true;
    await pump(t, location: '/chat', lessonDone: false);
    expect(find.textContaining('neighbourhood'), findsNothing);
    expect(find.textContaining('Come back tomorrow'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-see-scenes')), findsNothing);
  });

  testWidgets('with only played scenes the minute limit leads to no other '
      'limit', (t) async {
    api.limitReached = true;
    await finishRome();
    for (var n = 1; n <= 7; n++) {
      await repo.markStepDone('rome-$n', FlowStep.use);
    }
    await pump(t, location: '/chat', lessonDone: false);
    expect(find.textContaining('neighbourhood'), findsNothing);
    expect(
      find.text(
        "Today's free chat minutes are used up. "
        'Come back tomorrow and we can talk again.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('chat-see-scenes')), findsNothing);
    expect(find.byKey(const ValueKey('chat-to-course')), findsNothing);
    await tapKey(t, 'chat-back');
    expect(find.text('at /speak'), findsOneWidget);
  });

  testWidgets('with a lesson to play the minute limit suggests it', (t) async {
    api.limitReached = true;
    await repo.completeDay('rome-1', DateTime(2026, 12, 20, 20));
    await repo.markStepDone('rome-1', FlowStep.use);
    await pump(t, location: '/chat', lessonDone: false);
    expect(
      find.text(
        "Today's free chat minutes are used up. "
        'Come back tomorrow, or go on with your lesson.',
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('chat-see-scenes')), findsNothing);
    expect(find.byKey(const ValueKey('chat-back')), findsOneWidget);
    await tapKey(t, 'chat-to-course');
    expect(find.text('at /course'), findsOneWidget);
  });

  testWidgets('leaving a chat with no history goes to Speak', (t) async {
    api.limitReached = true;
    await pump(t, location: '/chat', lessonDone: false);
    await t.tap(find.byKey(const ValueKey('chat-back')));
    await t.pumpAndSettle();
    expect(find.text('at /speak'), findsOneWidget);
  });

  testWidgets(
    'Gatto unavailable: clear message and Try again, scene unplayed',
    (t) async {
      api.failCreate = true;
      await pump(t);
      expect(
        find.text(
          "Gatto can't take calls right now \u2014 please try again later or "
          'continue by typing.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('chat-retry')), findsOneWidget);
      expect(find.text('Finish this step'), findsNothing);
      expect(await doneSteps(), isNot(contains('use')));
      expect(analytics.named('flow_step_complete'), isEmpty);

      // Try again works once the server recovers.
      api.failCreate = false;
      await t.tap(find.byKey(const ValueKey('chat-retry')));
      await t.pumpAndSettle();
      expect(transport.started, hasLength(1));
      expect(find.byKey(const ValueKey('chat-end')), findsOneWidget);
    },
  );

  testWidgets('a dropped call with no learner speech does not mark the step', (
    t,
  ) async {
    await pump(t);
    transport.emit(const GattoSpeaking('Ciao!', null));
    transport.emit(const Failed('network'));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('chat-end')));
    await t.pumpAndSettle();
    final days = await repo.watchDays().first;
    expect(days['rome-1']!.doneSteps, isNot(contains(FlowStep.use)));
  });

  testWidgets('lines before and after a drop count as one conversation', (
    t,
  ) async {
    await pump(t);
    speak(2);
    transport.emit(const Failed('network'));
    await t.pump();
    await t.tap(find.text('Continue by typing'));
    // The banner hides at once, so a second tap cannot start another session.
    await t.pump();
    expect(find.text('Continue by typing'), findsNothing);
    await t.pumpAndSettle();
    expect(transport.started, hasLength(2));
    expect(api.created, hasLength(2));
    speak(1);
    await t.tap(find.byKey(const ValueKey('chat-end')));
    await t.pumpAndSettle();
    final days = await repo.watchDays().first;
    expect(days['rome-1']!.doneSteps, contains(FlowStep.use));
  });

  group('continuing after a drop', () {
    Future<void> drop(WidgetTester t) async {
      transport.emit(const Failed('network'));
      await t.pump();
    }

    Future<void> continueByTyping(WidgetTester t) async {
      await t.tap(find.text('Continue by typing'));
      await t.pumpAndSettle();
    }

    testWidgets('names the dropped session, each time the newest', (t) async {
      await pump(t);
      expect(api.continued, [null]);
      speak(1);
      await drop(t);
      await continueByTyping(t);
      speak(1);
      await drop(t);
      await continueByTyping(t);
      expect(api.continued, [null, 's1', 's2']);
    });

    testWidgets('a session dropped before the learner spoke in it: names the '
        'one they last spoke in', (t) async {
      await pump(t);
      speak(1);
      await drop(t);
      await continueByTyping(t);
      await drop(t);
      await continueByTyping(t);
      expect(api.continued, [null, 's1', 's1']);
    });

    testWidgets('still names it when the first try to continue fails', (
      t,
    ) async {
      await pump(t);
      speak(1);
      await drop(t);
      api.failCreate = true;
      await continueByTyping(t);
      expect(find.byKey(const ValueKey('chat-error')), findsOneWidget);
      api.failCreate = false;
      await tapKey(t, 'chat-type');
      expect(api.continued, [null, 's1']);
    });
  });

  Finder hintText(String text) => find.descendant(
    of: find.byKey(const ValueKey('chat-hint-text')),
    matching: find.text(text),
  );

  Future<void> tapHint(WidgetTester t) async {
    await t.tap(find.byKey(const ValueKey('chat-hint')));
    await t.pump();
  }

  testWidgets('the hint fades in on the next phrase not yet said: key word, '
      'start, then the full phrase', (t) async {
    await pump(t);
    transport.emit(const UserTranscript('Buongiorno!'));
    await t.pump();
    await tapHint(t);
    expect(hintText('Key word: chiamo'), findsOneWidget);
    await tapHint(t);
    expect(hintText('Start with: Mi…'), findsOneWidget);
    await tapHint(t);
    expect(hintText('Try saying: Mi chiamo ...'), findsOneWidget);
    await tapHint(t);
    expect(hintText('Try saying: Mi chiamo ...'), findsOneWidget);
  });

  testWidgets('speaking resets the hint to the key word', (t) async {
    await pump(t);
    await tapHint(t);
    await tapHint(t);
    expect(hintText('Starts with: Buong…'), findsOneWidget);
    transport.emit(const UserTranscript('Ciao!'));
    await t.pump();
    await tapHint(t);
    expect(hintText('Starts with: B…'), findsOneWidget);
  });

  testWidgets(
    "the task card counts today's phrases and reveals each once said",
    (t) async {
      await pump(t);
      // Owner: the card shows only a counter, never the phrases up front
      // (that would give away what the fading hint holds back).
      expect(find.text('0/4 phrases used'), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        expect(find.byKey(ValueKey('chat-target-$i')), findsNothing);
      }
      transport.emit(const UserTranscript('Ciao, mi chiamo Emre.'));
      await t.pump();
      expect(find.text('1/4 phrases used'), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-target-tick-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-target-0')), findsNothing);
      transport.emit(const UserTranscript('grazie mille'));
      await t.pump();
      expect(find.text('2/4 phrases used'), findsOneWidget);
      expect(find.byKey(const ValueKey('chat-target-tick-3')), findsOneWidget);
      // The hint skips what was said.
      await tapHint(t);
      expect(hintText('Starts with: B…'), findsOneWidget);
    },
  );

  testWidgets('every phrase said: the hint says bravo', (t) async {
    await pump(t);
    for (final said in ['Buongiorno', 'Mi chiamo Emre', 'Piacere', 'Grazie']) {
      transport.emit(UserTranscript(said));
    }
    await t.pump();
    await tapHint(t);
    expect(
      hintText("You've used all of today's phrases. Bravo!"),
      findsOneWidget,
    );
  });

  testWidgets('long-press a Gatto reply to report it', (t) async {
    await pump(t);
    transport.emit(const GattoSpeaking('Ciao!', null));
    transport.emit(const UserTranscript('Ciao'));
    transport.emit(const GattoSpeaking('Il Colosseo è a Milano.', null));
    await t.pump();
    await t.longPress(find.text('Il Colosseo è a Milano.'));
    await t.pumpAndSettle();
    await t.tap(find.text('Report this reply'));
    await t.pumpAndSettle();
    expect(api.flags.single.sessionId, 's1');
    expect(api.flags.single.messageIndex, 2);
    expect(api.flags.single.text, 'Il Colosseo è a Milano.');
    expect(find.text('Thanks, an editor will review it.'), findsOneWidget);
  });

  testWidgets('reporting a reply logs chat_flag', (t) async {
    await pump(t);
    transport.emit(const GattoSpeaking('Il Colosseo è a Milano.', null));
    await t.pump();
    await t.longPress(find.text('Il Colosseo è a Milano.'));
    await t.pumpAndSettle();
    await t.tap(find.text('Report this reply'));
    await t.pumpAndSettle();
    expect(analytics.named('chat_flag'), hasLength(1));
  });

  testWidgets('ending a daily chat logs chat_end and the chat step', (t) async {
    await pump(t);
    transport.emit(const UserTranscript('Grazie'));
    transport.emit(const DirectorEnded());
    transport.emit(const Ended('s1'));
    await t.pumpAndSettle();
    final end = analytics.named('chat_end').single;
    expect(end['mode'], 'daily');
    expect(end['reason'], 'gatto');
    expect(end['seconds'], isA<int>());
    expect(analytics.named('flow_step_complete').single['step'], 'use');
  });

  group('a scene counts as played', () {
    testWidgets('not after two lines, by any way out', (t) async {
      await pump(t);
      speak(2);
      await tapKey(t, 'chat-end');
      expect(find.text('summary s1'), findsOneWidget);
      expect(await doneSteps(), isNot(contains('use')));
      expect(analytics.named('flow_step_complete'), isEmpty);
    });

    testWidgets('not when leaving by back after two lines', (t) async {
      await pump(t);
      speak(2);
      await tapKey(t, 'chat-close');
      expect(find.text('at /speak'), findsOneWidget);
      expect(await doneSteps(), isNot(contains('use')));
      expect(analytics.named('flow_step_complete'), isEmpty);
    });

    testWidgets('when leaving by back after three lines', (t) async {
      await pump(t);
      speak(3);
      await tapKey(t, 'chat-close');
      expect(find.text('at /speak'), findsOneWidget);
      expect(await doneSteps(), contains('use'));
      expect(analytics.named('flow_step_complete').single['step'], 'use');
    });

    testWidgets('typed lines count once the server accepts them', (t) async {
      await pump(t, micGranted: false);
      for (var i = 0; i < 3; i++) {
        await t.enterText(
          find.byKey(const ValueKey('chat-text-field')),
          'Ciao $i',
        );
        await tapKey(t, 'chat-send');
      }
      expect(transport.sent, hasLength(3));
      // Two were accepted; the third was not heard.
      speak(2);
      transport.emit(const GattoSpeaking("I didn't catch that.", null));
      await t.pump();
      await tapKey(t, 'chat-end');
      expect(await doneSteps(), isNot(contains('use')));
    });

    testWidgets('typed: three accepted lines are enough', (t) async {
      transport.acceptsText = true;
      await pump(t, micGranted: false);
      for (final line in ['Buongiorno', 'Mi chiamo Emre', 'Grazie']) {
        await t.enterText(find.byKey(const ValueKey('chat-text-field')), line);
        await tapKey(t, 'chat-send');
      }
      expect(transport.sent, ['Buongiorno', 'Mi chiamo Emre', 'Grazie']);
      await tapKey(t, 'chat-end');
      expect(await doneSteps(), contains('use'));
    });

    testWidgets('one line, a drop, then End: not played', (t) async {
      await pump(t);
      speak(1);
      transport.emit(const Failed('network'));
      await t.pump();
      await tapKey(t, 'chat-end');
      expect(find.text('summary s1'), findsOneWidget);
      expect(await doneSteps(), isNot(contains('use')));
    });

    testWidgets('three lines, a drop, then End: played', (t) async {
      await pump(t);
      speak(3);
      transport.emit(const Failed('network'));
      await t.pump();
      await tapKey(t, 'chat-end');
      expect(await doneSteps(), contains('use'));
    });

    testWidgets('a time-up needs three lines too', (t) async {
      api.maxCallSeconds = 5;
      await pump(t);
      speak(2);
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(analytics.named('chat_end').single['reason'], 'timeout');
      expect(await doneSteps(), isNot(contains('use')));
    });

    testWidgets('a time-up after three lines: played', (t) async {
      api.maxCallSeconds = 5;
      await pump(t);
      speak(3);
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      expect(await doneSteps(), contains('use'));
    });

    testWidgets('an end the Director did not decide needs three lines', (
      t,
    ) async {
      await pump(t);
      speak(1);
      transport.emit(const Ended('s1'));
      await t.pumpAndSettle();
      expect(await doneSteps(), isNot(contains('use')));
    });

    testWidgets('the Director ended it: leaving during the goodbye counts', (
      t,
    ) async {
      await pump(t);
      speak(1);
      transport.emit(const DirectorEnded());
      await t.pump();
      await tapKey(t, 'chat-close');
      expect(await doneSteps(), contains('use'));
    });

    testWidgets('a replay is not marked or logged again', (t) async {
      await repo.markStepDone('rome-1', FlowStep.use);
      final counting = _FailingRepository(db);
      repo = counting;
      await pump(t, lessonDone: false);
      speak(3);
      await tapKey(t, 'chat-end');
      expect(find.text('summary s1'), findsOneWidget);
      expect(counting.markCalls, 0);
      expect(analytics.named('flow_step_complete'), isEmpty);
    });

    testWidgets('a failed save still opens the summary and the streak', (
      t,
    ) async {
      await saveProfile();
      await finishRome();
      final failing = _FailingRepository(db);
      repo = failing;
      await pump(t, lessonDone: false);
      speak(3);
      await tapKey(t, 'chat-end');
      expect(failing.markCalls, 1);
      expect(find.text('summary s1'), findsOneWidget);
      expect((await streak())['current'], 1);
    });
  });

  group('the streak', () {
    testWidgets('is kept by three lines with Gatto when no lesson waits', (
      t,
    ) async {
      await saveProfile();
      await finishRome();
      await pump(t, location: '/chat', lessonDone: false);
      speak(3);
      await tapKey(t, 'chat-end');
      expect((await streak())['current'], 1);
      expect((await streak())['lastActiveDate'], '2026-12-24');
    });

    testWidgets('is kept by a replayed scene, also when leaving by back', (
      t,
    ) async {
      await saveProfile();
      await finishRome();
      await repo.markStepDone('rome-1', FlowStep.use);
      await pump(t, lessonDone: false);
      speak(3);
      await tapKey(t, 'chat-close');
      expect((await streak())['current'], 1);
    });

    testWidgets('is not kept by two lines', (t) async {
      await saveProfile();
      await finishRome();
      await pump(t, location: '/chat', lessonDone: false);
      speak(2);
      await tapKey(t, 'chat-end');
      expect((await streak())['current'], 0);
    });

    testWidgets('is not kept while a lesson waits', (t) async {
      await saveProfile();
      await pump(t, location: '/chat', lessonDone: false);
      speak(3);
      await tapKey(t, 'chat-end');
      expect(find.text('summary s1'), findsOneWidget);
      expect((await streak())['current'], 0);
    });

    for (final (name, progress) in [
      ('loading', const Stream<Map<String, DayProgress>>.empty()),
      ('failed', Stream<Map<String, DayProgress>>.error(Exception('offline'))),
    ]) {
      testWidgets('is not guessed while progress is $name', (t) async {
        await saveProfile();
        await finishRome();
        await pump(t, location: '/chat', lessonDone: false, progress: progress);
        speak(3);
        await tapKey(t, 'chat-end');
        expect(find.text('summary s1'), findsOneWidget);
        expect((await streak())['current'], 0);
      });
    }

    testWidgets('a talk across midnight counts for the day it ended', (
      t,
    ) async {
      await saveProfile();
      await finishRome();
      now = DateTime(2026, 12, 24, 23, 58);
      await pump(t, location: '/chat', lessonDone: false);
      speak(3);
      now = DateTime(2026, 12, 25, 0, 3);
      await tapKey(t, 'chat-end');
      expect((await streak())['current'], 1);
      expect((await streak())['lastActiveDate'], '2026-12-25');
    });

    testWidgets('a lesson that opened at midnight is a lesson to play', (
      t,
    ) async {
      await saveProfile();
      now = DateTime(2026, 12, 24, 23, 58);
      await repo.completeDay('rome-1', DateTime(2026, 12, 24, 20));
      await pump(t, location: '/chat', lessonDone: false);
      speak(3);
      now = DateTime(2026, 12, 25, 0, 3);
      await tapKey(t, 'chat-end');
      expect((await streak())['current'], 0);
    });
  });
}

/// Counts `markStepDone` calls and fails each one.
class _FailingRepository extends UserRepository {
  _FailingRepository(FakeFirebaseFirestore db)
    : super(firestore: db, uid: 'u1');

  int markCalls = 0;

  @override
  Future<void> markStepDone(String dayId, FlowStep step) async {
    markCalls++;
    throw Exception('offline');
  }
}
