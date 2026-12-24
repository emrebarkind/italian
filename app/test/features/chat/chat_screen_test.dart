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

  setUp(() {
    db = FakeFirebaseFirestore();
    repo = UserRepository(firestore: db, uid: 'u1');
    analytics = RecordingAnalytics();
    transport = FakeChatTransport();
    api = FakeChatApi();
  });

  Future<void> pump(
    WidgetTester t, {
    String location = '/day/rome-1/chat',
    bool micGranted = true,
    bool lessonDone = true,
    bool withNotice = false,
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

  GattoMood mood(WidgetTester t) =>
      t.widget<GattoStage>(find.byType(GattoStage)).mood;

  testWidgets("a Rome scene is with Signor Paolo, the unit's character", (
    t,
  ) async {
    await pump(t);
    expect(find.text('With Signor Paolo'), findsOneWidget);
    expect(find.byKey(const ValueKey('chat-scene-art')), findsOneWidget);
    // Gatto is still the one on the stage.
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
    transport.emit(const GattoSpeaking('Buongiorno!', null));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('chat-end')));
    await t.pumpAndSettle();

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

  testWidgets('continuing by typing after a drop then ending marks the step', (
    t,
  ) async {
    await pump(t);
    transport.emit(const Failed('network'));
    await t.pump();
    await t.tap(find.text('Continue by typing'));
    // The banner hides at once, so a second tap cannot start another session.
    await t.pump();
    expect(find.text('Continue by typing'), findsNothing);
    await t.pumpAndSettle();
    expect(transport.started, hasLength(2));
    expect(api.created, hasLength(2));
    await t.tap(find.byKey(const ValueKey('chat-end')));
    await t.pumpAndSettle();
    final days = await repo.watchDays().first;
    expect(days['rome-1']!.doneSteps, contains(FlowStep.use));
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
    transport.emit(const Ended('s1'));
    await t.pumpAndSettle();
    final end = analytics.named('chat_end').single;
    expect(end['mode'], 'daily');
    expect(end['reason'], 'gatto');
    expect(end['seconds'], isA<int>());
    expect(analytics.named('flow_step_complete').single['step'], 'use');
  });
}
