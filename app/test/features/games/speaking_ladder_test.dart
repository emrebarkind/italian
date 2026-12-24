import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:viaggio/app/region_palette.dart';
import 'package:viaggio/app/theme.dart';
import 'package:viaggio/domain/content/models.dart';
import 'package:viaggio/domain/speech/speaking_ladder.dart';
import 'package:viaggio/features/games/speaking_ladder.dart';

import '../../support/fake_pattern_voice.dart';

const _piacere = LessonPattern(
  italian: 'Piacere!',
  english: 'Nice to meet you!',
);
const _caffe = LessonPattern(
  italian: 'Vorrei un caffè.',
  english: 'I would like a coffee.',
  variant: LessonPattern(
    italian: 'Vorrei un cornetto.',
    english: 'I would like a croissant.',
  ),
);

void main() {
  late List<SpeakingTally> done;
  late int micAsks;

  Future<void> pump(
    WidgetTester t, {
    List<LessonPattern> patterns = const [_piacere],
    FakePatternVoice? voice,
    bool mic = true,
  }) async {
    done = [];
    micAsks = 0;
    await t.binding.setSurfaceSize(const Size(430, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(RegionPalette.rome),
        home: Scaffold(
          body: SpeakingLadder(
            patterns: patterns,
            voice: voice,
            requestMic: () async {
              micAsks++;
              return mic;
            },
            onDone: done.add,
          ),
        ),
      ),
    );
    await t.pump();
  }

  Finder key(String k) => find.byKey(ValueKey(k));

  Future<void> next(WidgetTester t) async {
    await t.tap(key('ladder-next'));
    await t.pump();
  }

  /// Waits out the anticipate countdown.
  Future<void> countdown(WidgetTester t) async {
    await t.pump(anticipateCountdown);
    await t.pump();
  }

  Future<void> say(WidgetTester t) async {
    await t.tap(key('ladder-hold'));
    await t.pump();
    await t.pump();
  }

  testWidgets('listen: the model plays, the Italian hides behind Show text', (
    t,
  ) async {
    final voice = FakePatternVoice();
    await pump(t, voice: voice);
    expect(find.text('Listen'), findsOneWidget);
    expect(voice.calls, ['play:Piacere!']);
    expect(find.text('Piacere!'), findsNothing);
    expect(find.text('Nice to meet you!'), findsOneWidget);
    await t.tap(key('ladder-show-text'));
    await t.pump();
    expect(find.text('Piacere!'), findsOneWidget);
    await t.tap(key('ladder-play'));
    await t.pump();
    expect(voice.calls.last, 'play:Piacere!');
  });

  testWidgets('the ladder climbs listen, shadow, anticipate, make it yours, '
      'then reports the scored answers', (t) async {
    final voice = FakePatternVoice(heard: ['piacere', 'Piacere!']);
    await pump(t, voice: voice);
    expect(find.text('Listen'), findsOneWidget);
    await next(t);

    // Shadow: speak along with the model; nothing is sent or kept.
    expect(find.text('Shadow'), findsOneWidget);
    expect(find.text('Piacere!'), findsOneWidget);
    voice.calls.clear();
    await t.tap(key('ladder-speak-along'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(voice.calls, ['listen', 'play:Piacere!', 'discard']);
    expect(voice.transcribed, 0);
    expect(micAsks, 1);
    await next(t);

    // Anticipate: English cue, countdown, speak, then the reveal.
    expect(find.text('Anticipate'), findsOneWidget);
    expect(find.text('Nice to meet you!'), findsOneWidget);
    expect(find.text('Piacere!'), findsNothing);
    expect(key('ladder-countdown'), findsOneWidget);
    await countdown(t);
    voice.calls.clear();
    await say(t);
    expect(find.text('Got it'), findsOneWidget);
    expect(find.text('Piacere!'), findsOneWidget);
    expect(voice.calls, ['listen', 'heard', 'play:Piacere!']);
    await next(t);

    // Make it yours: no variant, so the same cue with the text kept hidden.
    expect(find.text('Make it yours'), findsOneWidget);
    await countdown(t);
    await say(t);
    expect(find.text('Got it'), findsOneWidget);
    expect(find.text('Piacere!'), findsNothing);
    expect(key('ladder-show-text'), findsOneWidget);
    expect(done, isEmpty);
    await next(t);

    expect(done.single.scored, 2);
    expect(done.single.score, 1.0);
  });

  testWidgets('the countdown ring runs 2.5 s before the mic opens', (t) async {
    await pump(t, voice: FakePatternVoice());
    await next(t);
    await next(t);
    expect(key('ladder-countdown'), findsOneWidget);
    expect(key('ladder-hold'), findsNothing);
    await t.pump(const Duration(milliseconds: 2400));
    expect(key('ladder-countdown'), findsOneWidget);
    expect(key('ladder-hold'), findsNothing);
    await t.pump(const Duration(milliseconds: 100));
    await t.pump();
    expect(key('ladder-countdown'), findsNothing);
    expect(key('ladder-hold'), findsOneWidget);
  });

  testWidgets('a miss says "Close! Listen once more." and allows a retry', (
    t,
  ) async {
    final voice = FakePatternVoice(heard: ['ciao', 'piacere']);
    await pump(t, voice: voice);
    await next(t);
    await next(t);
    await countdown(t);
    await say(t);
    expect(find.text('Close! Listen once more.'), findsOneWidget);
    expect(find.text('Piacere!'), findsOneWidget);
    expect(voice.calls.last, 'play:Piacere!');
    await t.tap(key('ladder-retry'));
    await t.pump();
    await say(t);
    expect(find.text('Got it'), findsOneWidget);
  });

  testWidgets('a grammar mistake is not accepted, and the learner sees the '
      'words that were heard', (t) async {
    final voice = FakePatternVoice(heard: ['Io volere un caffè']);
    await pump(t, voice: voice, patterns: const [_caffe]);
    await next(t);
    await next(t);
    await countdown(t);
    await say(t);
    expect(find.text('Got it'), findsNothing);
    expect(find.text('Close! Listen once more.'), findsOneWidget);
    expect(find.text('I heard: “Io volere un caffè”'), findsOneWidget);
    expect(key('ladder-retry'), findsOneWidget);
    await t.tap(key('ladder-retry'));
    await t.pump();
    expect(key('ladder-heard'), findsNothing);
  });

  testWidgets('make it yours asks for the variant when there is one', (
    t,
  ) async {
    final voice = FakePatternVoice(
      heard: ['vorrei un caffè', 'vorrei un cornetto'],
    );
    await pump(t, voice: voice, patterns: const [_caffe]);
    await next(t);
    await next(t);
    await countdown(t);
    await say(t);
    await next(t);
    expect(find.text('I would like a croissant.'), findsOneWidget);
    await countdown(t);
    await say(t);
    expect(find.text('Got it'), findsOneWidget);
    expect(find.text('Vorrei un cornetto.'), findsOneWidget);
    expect(voice.calls.last, 'play:Vorrei un cornetto.');
  });

  testWidgets('mic denied: the speaking rungs are typed and still finish', (
    t,
  ) async {
    await pump(t, voice: FakePatternVoice(), mic: false);
    await next(t);
    await t.tap(key('ladder-speak-along'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await next(t);
    await countdown(t);
    expect(key('ladder-hold'), findsNothing);
    await t.enterText(key('ladder-input'), 'piacere');
    await t.tap(key('ladder-check'));
    await t.pump();
    expect(find.text('Piacere!'), findsOneWidget);
    await next(t);
    await countdown(t);
    await t.enterText(key('ladder-input'), 'ciao');
    await t.tap(key('ladder-check'));
    await t.pump();
    expect(key('ladder-typed-wrong'), findsOneWidget);
    await next(t);
    expect(done.single.score, isNull);
  });

  testWidgets('a failed transcription falls back to self-report', (t) async {
    final voice = FakePatternVoice(heard: [null]);
    await pump(t, voice: voice);
    await next(t);
    await next(t);
    await countdown(t);
    await say(t);
    expect(find.text('Got it'), findsNothing);
    expect(find.text('Close! Listen once more.'), findsNothing);
    expect(key('ladder-self-report'), findsOneWidget);
    expect(find.text('Piacere!'), findsOneWidget);
    await next(t);
    expect(find.text('Make it yours'), findsOneWidget);
  });

  testWidgets('Type instead switches to typing for the rest of the ladder', (
    t,
  ) async {
    await pump(t, voice: FakePatternVoice());
    await next(t);
    await next(t);
    await t.tap(key('ladder-type-instead'));
    await t.pump();
    expect(key('ladder-input'), findsOneWidget);
    await t.enterText(key('ladder-input'), 'Piacere');
    await t.tap(key('ladder-check'));
    await t.pump();
    await next(t);
    await countdown(t);
    expect(key('ladder-input'), findsOneWidget);
  });

  testWidgets('no voice at all: text is shown, answers are self-reported', (
    t,
  ) async {
    await pump(t);
    expect(find.text('Piacere!'), findsOneWidget);
    await next(t);
    await next(t);
    await countdown(t);
    await t.tap(key('ladder-reveal'));
    await t.pump();
    expect(find.text('Piacere!'), findsOneWidget);
    await next(t);
    await countdown(t);
    await t.tap(key('ladder-reveal'));
    await t.pump();
    await next(t);
    expect(done.single.scored, 0);
  });

  testWidgets('audio that fails to play reveals the text', (t) async {
    await pump(t, voice: FakePatternVoice()..failPlay = true);
    await t.pump();
    expect(find.text('Piacere!'), findsOneWidget);
  });
}
