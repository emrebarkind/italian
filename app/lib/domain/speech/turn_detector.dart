/// What the hands-free listener should do next.
enum TurnSignal { speechStarted, turnEnded, noSpeech }

/// End-of-turn detection from microphone loudness (dBFS), for hands-free
/// chat. The architecture doc asks not to cut 1-2 second word-search
/// pauses, so a turn ends only after [endSilence] of quiet. Feed it every
/// amplitude sample with the time since listening started.
class TurnDetector {
  TurnDetector({
    this.speechDb = -35,
    this.minSpeech = const Duration(milliseconds: 300),
    this.endSilence = const Duration(milliseconds: 2200),
    this.noSpeechTimeout = const Duration(seconds: 15),
    // A safety net only: long answers are fine (architecture: never cut
    // a learner off mid-sentence).
    this.maxTurn = const Duration(seconds: 60),
  });

  /// Louder than this counts as voice.
  final double speechDb;

  /// Voice must last this long to count as speech (not a cough or click).
  final Duration minSpeech;
  final Duration endSilence;
  final Duration noSpeechTimeout;
  final Duration maxTurn;

  Duration? _loudSince;
  Duration? _quietSince;
  bool speaking = false;
  bool ended = false;

  TurnSignal? feed(double db, Duration at) {
    if (ended) return null;
    final loud = db > speechDb;
    if (!speaking) {
      if (loud) {
        _loudSince ??= at;
        if (at - _loudSince! >= minSpeech) {
          speaking = true;
          _quietSince = null;
          return TurnSignal.speechStarted;
        }
      } else {
        _loudSince = null;
        if (at >= noSpeechTimeout) {
          ended = true;
          return TurnSignal.noSpeech;
        }
      }
      return null;
    }
    if (at >= maxTurn) {
      ended = true;
      return TurnSignal.turnEnded;
    }
    if (loud) {
      _quietSince = null;
    } else {
      _quietSince ??= at;
      if (at - _quietSince! >= endSilence) {
        ended = true;
        return TurnSignal.turnEnded;
      }
    }
    return null;
  }
}
