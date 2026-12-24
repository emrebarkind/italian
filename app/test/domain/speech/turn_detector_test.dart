import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/domain/speech/turn_detector.dart';

void main() {
  const speech = -20.0;
  const quiet = -60.0;

  TurnSignal? feedFor(TurnDetector d, double db, int fromMs, int toMs) {
    TurnSignal? last;
    for (var t = fromMs; t <= toMs; t += 100) {
      final s = d.feed(db, Duration(milliseconds: t));
      if (s != null) last = s;
    }
    return last;
  }

  test('speech then a long silence ends the turn', () {
    final d = TurnDetector();
    expect(feedFor(d, speech, 0, 1000), TurnSignal.speechStarted);
    expect(feedFor(d, quiet, 1100, 2900), isNull);
    expect(feedFor(d, quiet, 3000, 3400), TurnSignal.turnEnded);
  });

  test('a 1-2 second thinking pause does not end the turn', () {
    final d = TurnDetector();
    feedFor(d, speech, 0, 800);
    expect(feedFor(d, quiet, 900, 2600), isNull);
    expect(feedFor(d, speech, 2700, 3200), isNull);
    expect(d.ended, isFalse);
  });

  test('no speech at all times out', () {
    final d = TurnDetector();
    expect(feedFor(d, quiet, 0, 14000), isNull);
    expect(feedFor(d, quiet, 14100, 15100), TurnSignal.noSpeech);
  });

  test('a turn is cut at the maximum length', () {
    final d = TurnDetector();
    expect(feedFor(d, speech, 0, 60100), TurnSignal.turnEnded);
  });

  test('a single loud blip is not speech', () {
    final d = TurnDetector();
    expect(d.feed(speech, Duration.zero), isNull);
    expect(feedFor(d, quiet, 100, 1000), isNull);
    expect(d.speaking, isFalse);
  });
}
