import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/features/chat/chat_transport.dart';
import 'package:viaggio/features/chat/push_to_talk_transport.dart';

class FakeTurnApi implements TurnApi {
  final calls = <Map<String, Object?>>[];
  final ended = <String>[];
  final replies = <Object>[];

  @override
  Future<TurnReply> turn(
    String sessionId, {
    Uint8List? audio,
    String? format,
    String? text,
  }) async {
    calls.add({
      'sessionId': sessionId,
      'audio': audio,
      'format': format,
      'text': text,
    });
    final r = replies.removeAt(0);
    if (r is Exception) throw r;
    return r as TurnReply;
  }

  @override
  Future<void> end(String sessionId) async => ended.add(sessionId);

  final scored = <(String, int, Uint8List)>[];
  @override
  Future<void> scorePronunciation(
    String sessionId,
    int turn,
    Uint8List audio,
  ) async => scored.add((sessionId, turn, audio));
}

class FakeRecorder implements VoiceRecorder {
  bool recording = false;
  Uint8List? next = Uint8List.fromList(List.filled(4000, 1));
  @override
  Future<void> start() async {
    recording = true;
    starts++;
  }

  @override
  Future<Uint8List?> stop() async {
    recording = false;
    return next;
  }

  final amp = StreamController<double>.broadcast(sync: true);
  int starts = 0;

  @override
  Stream<double> amplitude() => amp.stream;

  @override
  Future<void> dispose() async {}
}

class FakePlayer implements VoicePlayer {
  final played = <Uint8List>[];
  int stops = 0;
  @override
  Future<void> play(Uint8List mp3) async => played.add(mp3);
  final streamed = <AudioStream>[];
  @override
  Future<void> playStream(AudioStream stream) async => streamed.add(stream);

  @override
  Future<void> stop() async => stops++;
  @override
  Future<void> dispose() async {}
}

const info = ChatSessionInfo(
  sessionId: 's1',
  conversationToken: '',
  dynamicVariables: {},
);

void main() {
  late FakeTurnApi api;
  late FakeRecorder recorder;
  late FakePlayer player;
  late PushToTalkTransport transport;
  late List<ChatEvent> events;

  final audio = Uint8List.fromList([1, 2, 3]);

  setUp(() {
    api = FakeTurnApi();
    recorder = FakeRecorder();
    player = FakePlayer();
    transport = PushToTalkTransport(
      api: api,
      recorder: recorder,
      player: player,
    );
    events = [];
  });

  Future<void> begin() async {
    api.replies.add(TurnReply(replyText: 'Ciao!', replyAudio: audio));
    transport.start(info).listen(events.add);
    await pumpEventQueue();
  }

  test('start voices the opener', () async {
    await begin();
    expect(api.calls.single, {
      'sessionId': 's1',
      'audio': null,
      'format': null,
      'text': null,
    });
    expect(
      events.single,
      isA<GattoSpeaking>().having((e) => e.text, 'text', 'Ciao!'),
    );
    expect(player.played.single, audio);
  });

  test('hold records, release sends the audio and plays the reply', () async {
    await begin();
    api.replies.add(
      TurnReply(
        userText: 'Un caffè',
        replyText: 'Perfetto!',
        replyAudio: audio,
      ),
    );
    await transport.setMicMuted(false);
    expect(recorder.recording, isTrue);
    expect(player.stops, 1);
    await transport.setMicMuted(true);
    await pumpEventQueue();
    expect(api.calls.last['format'], 'm4a');
    expect(api.calls.last['audio'], recorder.next);
    expect(events.whereType<UserTranscript>().single.text, 'Un caffè');
    expect(
      events.last,
      isA<GattoSpeaking>().having((e) => e.text, 'text', 'Perfetto!'),
    );
    expect(player.played, hasLength(2));
  });

  test(
    'a spoken turn is sent for pronunciation scoring after the reply',
    () async {
      await begin();
      api.replies.add(
        const TurnReply(userText: 'Ciao', replyText: 'Ciao!', turn: 1),
      );
      await transport.setMicMuted(false);
      await transport.setMicMuted(true);
      await pumpEventQueue();
      expect(api.scored.single.$1, 's1');
      expect(api.scored.single.$2, 1);
      expect(api.scored.single.$3, recorder.next);
    },
  );

  test('typed turns are not scored for pronunciation', () async {
    await begin();
    api.replies.add(
      const TurnReply(userText: 'Ciao', replyText: 'Ciao!', turn: 1),
    );
    await transport.sendText('Ciao');
    await pumpEventQueue();
    expect(api.scored, isEmpty);
  });

  test('elicitation labels never give the answer', () {
    expect(
      const LiveCorrection(
        action: 'elicit',
        corrected: 'io sono',
        span: 'io è',
      ).label,
      'Try again: "io è"',
    );
  });

  test('a streamed reply plays from its URL with the token', () async {
    await begin();
    final s = AudioStream(Uri.parse('https://x/speakTurn?turn=2'), const {
      'Authorization': 'Bearer t',
    });
    api.replies.add(TurnReply(userText: 'Ciao', replyText: 'Ciao!', stream: s));
    await transport.sendText('Ciao');
    await pumpEventQueue();
    expect(player.streamed.single, s);
    expect(events.last, isA<GattoSpeaking>());
  });

  test('a very short press sends nothing', () async {
    await begin();
    recorder.next = Uint8List(10);
    await transport.setMicMuted(false);
    await transport.setMicMuted(true);
    expect(api.calls, hasLength(1));
  });

  test(
    'nothing heard: Gatto asks to try again, nothing is sent as the learner',
    () async {
      await begin();
      api.replies.add(const TurnReply(userText: ''));
      await transport.setMicMuted(false);
      await transport.setMicMuted(true);
      await pumpEventQueue();
      expect(events.whereType<UserTranscript>(), isEmpty);
      expect((events.last as GattoSpeaking).text, contains("didn't catch"));
    },
  );

  test(
    'a live correction comes between the learner line and the reply',
    () async {
      await begin();
      api.replies.add(
        const TurnReply(
          userText: 'Io volere',
          replyText: 'Certo!',
          correction: LiveCorrection(action: 'recast', corrected: 'Vorrei'),
        ),
      );
      await transport.sendText('Io volere');
      await pumpEventQueue();
      expect(events.sublist(1).map((e) => e.runtimeType), [
        UserTranscript,
        LiveCorrection,
        GattoSpeaking,
      ]);
      expect((events[2] as LiveCorrection).label, 'Better: "Vorrei"');
    },
  );

  group('hands-free', () {
    late Duration now;
    setUp(() {
      now = Duration.zero;
      transport = PushToTalkTransport(
        api: api,
        recorder: recorder,
        player: player,
        clock: () => now,
      );
    });

    void say(double db, int ms) {
      for (var i = 0; i < ms ~/ 100; i++) {
        now += const Duration(milliseconds: 100);
        recorder.amp.add(db);
      }
    }

    test(
      'listens after Gatto speaks and sends when the learner stops',
      () async {
        await begin();
        await transport.setHandsFree(true);
        await pumpEventQueue();
        expect(recorder.recording, isTrue);
        api.replies.add(
          TurnReply(userText: 'Ciao', replyText: 'Ciao!', replyAudio: audio),
        );
        say(-20, 800);
        await pumpEventQueue();
        expect(events.whereType<HandsFreeState>().last.hearing, isTrue);
        say(-60, 2400);
        await pumpEventQueue();
        expect(api.calls.last['format'], 'm4a');
        expect(events.whereType<UserTranscript>().single.text, 'Ciao');
        // After the reply plays, it listens again.
        expect(recorder.starts, 2);
      },
    );

    test('nobody speaks: it pauses until the learner taps', () async {
      await begin();
      await transport.setHandsFree(true);
      await pumpEventQueue();
      say(-60, 15200);
      await pumpEventQueue();
      expect(recorder.recording, isFalse);
      expect(events.whereType<HandsFreeState>().last.paused, isTrue);
      expect(api.calls, hasLength(1));
    });

    test('turning it off stops listening without sending', () async {
      await begin();
      await transport.setHandsFree(true);
      await pumpEventQueue();
      await transport.setHandsFree(false);
      expect(recorder.recording, isFalse);
      expect(api.calls, hasLength(1));
    });
  });

  test('typed text goes through the same turn', () async {
    await begin();
    api.replies.add(const TurnReply(userText: 'Ciao', replyText: 'Ciao!'));
    await transport.sendText('Ciao');
    await pumpEventQueue();
    expect(api.calls.last['text'], 'Ciao');
    expect(events.whereType<UserTranscript>().single.text, 'Ciao');
  });

  test('Gatto saying goodbye ends the chat on the server', () async {
    await begin();
    api.replies.add(
      const TurnReply(userText: 'Grazie', replyText: 'A presto!', ended: true),
    );
    await transport.sendText('Grazie');
    await pumpEventQueue();
    expect(api.ended, ['s1']);
    expect(events.sublist(1).map((e) => e.runtimeType), [
      UserTranscript,
      GattoSpeaking,
      DirectorEnded,
      Ended,
    ]);
  });

  test('end() ends once and emits Ended', () async {
    await begin();
    await transport.end();
    await transport.end();
    expect(api.ended, ['s1']);
    expect(events.whereType<Ended>(), hasLength(1));
    expect(events.whereType<DirectorEnded>(), isEmpty);
  });

  test('time up on the server ends the chat', () async {
    await begin();
    api.replies.add(const ChatTimeUp());
    await transport.sendText('Ciao');
    await pumpEventQueue();
    expect(api.ended, ['s1']);
    expect(events.last, isA<Ended>());
    // The line was refused, and time, not the Director, ended the chat.
    expect(events.whereType<UserTranscript>(), isEmpty);
    expect(events.whereType<DirectorEnded>(), isEmpty);
  });

  test('a failed turn fails the chat', () async {
    await begin();
    api.replies.add(Exception('offline'));
    await transport.sendText('Ciao');
    await pumpEventQueue();
    expect(events.last, isA<Failed>());
  });

  test('a failed opener fails the chat', () async {
    api.replies.add(Exception('offline'));
    transport.start(info).listen(events.add);
    await pumpEventQueue();
    expect(events.single, isA<Failed>());
  });
}
