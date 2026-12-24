import 'dart:async';

import 'package:just_audio/just_audio.dart';

import '../../domain/content/models.dart';
import '../../domain/content/story_reading.dart';

/// The slice of an audio player the story screen needs. Tests fake it so no
/// platform channel is touched.
abstract class NarrationPlayer {
  Stream<Duration> get positionStream;
  Stream<bool> get playingStream;
  Future<void> load(String url);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);
  Future<void> dispose();
}

class JustAudioNarrationPlayer implements NarrationPlayer {
  final AudioPlayer _player = AudioPlayer();

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  /// False once playback has finished, so the UI shows Play again.
  @override
  Stream<bool> get playingStream => _player.playerStateStream
      .map((s) => s.playing && s.processingState != ProcessingState.completed)
      .distinct();

  @override
  Future<void> load(String url) => _player.setUrl(url);

  @override
  Future<void> play() async {
    if (_player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
    }
    await _player.play();
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Future<void> dispose() => _player.dispose();
}

/// Character offsets where each sentence starts. Sentences end at `.`, `!`
/// or `?`; the next one starts at the first non-space character after it.
List<int> sentenceStarts(String text) {
  final starts = <int>[];
  var atStart = true;
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    final isSpace = ch.trim().isEmpty;
    if (atStart && !isSpace) {
      starts.add(i);
      atStart = false;
    }
    if (ch == '.' || ch == '!' || ch == '?') atStart = true;
  }
  return starts;
}

/// Speeds the learner can pick. just_audio keeps the pitch natural.
const List<double> narrationSpeeds = [0.75, 0.85, 1.0];

/// The speed after [speed] when the control is tapped: 1 -> 0.75 -> 0.85 -> 1.
double nextNarrationSpeed(double speed) => switch (speed) {
  1.0 => 0.75,
  0.75 => 0.85,
  _ => 1.0,
};

/// Plays the story narration and reports which sentence and which word are
/// being read.
class NarrationController {
  NarrationController({
    required this._player,
    required String text,
    required this._alignment,
  }) : _starts = sentenceStarts(text) {
    final alignment = _alignment;
    final aligned = alignment != null && alignment.isNotEmpty;
    _times = aligned ? [for (final s in _starts) _timeForOffset(s)] : const [];
    _wordTimes = aligned
        ? [for (final w in storyTokens(text)) _timeForOffset(w.start)]
        : const [];
    if (aligned) {
      _positionSub = _player.positionStream.listen((p) => _position = p);
    }
  }

  final NarrationPlayer _player;
  final List<AlignmentPoint>? _alignment;
  final List<int> _starts;
  late final List<double> _times;
  late final List<double> _wordTimes;
  StreamSubscription<Duration>? _positionSub;
  Duration _position = Duration.zero;
  double _speed = 1.0;
  String? _loadedUrl;

  double get speed => _speed;

  /// The story has timings, so it can highlight and seek by sentence.
  bool get hasAlignment => _times.isNotEmpty;

  Stream<bool> get playing => _player.playingStream;

  /// Index of the sentence being read; emits only on change. Empty when the
  /// story has no alignment.
  Stream<int> get currentSentenceIndex => _times.isEmpty
      ? const Stream<int>.empty()
      : _player.positionStream.map(sentenceIndexAt).distinct();

  /// Index (in [storyTokens]) of the word being read; emits only on change.
  /// Empty when the story has no alignment.
  Stream<int> get currentWordIndex => _wordTimes.isEmpty
      ? const Stream<int>.empty()
      : _player.positionStream.map(wordIndexAt).distinct();

  /// Sentence being read at [position]: the last one that has started.
  int sentenceIndexAt(Duration position) => _lastStarted(_times, position);

  /// Word being read at [position]: the last one that has started.
  int wordIndexAt(Duration position) => _lastStarted(_wordTimes, position);

  static int _lastStarted(List<double> times, Duration position) {
    final sec = position.inMicroseconds / Duration.microsecondsPerSecond;
    var index = 0;
    for (var i = 0; i < times.length; i++) {
      if (times[i] <= sec) index = i;
    }
    return index;
  }

  /// Where sentence [index] starts in the audio; null without alignment.
  Duration? sentenceStart(int index) {
    if (index < 0 || index >= _times.length) return null;
    return Duration(
      microseconds: (_times[index] * Duration.microsecondsPerSecond).round(),
    );
  }

  /// Linear interpolation between the aligned chunks around [offset].
  double _timeForOffset(int offset) {
    final points = _alignment!;
    var before = points.first;
    AlignmentPoint? after;
    for (final p in points) {
      if (p.charStart <= offset) {
        before = p;
      } else {
        after = p;
        break;
      }
    }
    if (after == null) return before.startSec;
    final span = after.charStart - before.charStart;
    final t = (offset - before.charStart) / span;
    return before.startSec + t * (after.startSec - before.startSec);
  }

  Future<void> _ensureLoaded(String url) async {
    if (_loadedUrl != url) {
      await _player.load(url);
      _loadedUrl = url;
      await _player.setSpeed(_speed);
    }
  }

  Future<void> play(String url) async {
    await _ensureLoaded(url);
    await _player.play();
  }

  /// Plays from the start of sentence [index]. Does nothing without
  /// alignment.
  Future<void> playFromSentence(int index, String url) async {
    final at = sentenceStart(index);
    if (at == null) return;
    await _ensureLoaded(url);
    await _player.seek(at);
    await _player.play();
  }

  /// Plays the sentence being read again, from its start.
  Future<void> replaySentence(String url) =>
      playFromSentence(sentenceIndexAt(_position), url);

  Future<void> pause() => _player.pause();

  Future<void> setSpeed(double speed) {
    if (!narrationSpeeds.contains(speed)) {
      throw ArgumentError.value(speed, 'speed', 'must be 0.75, 0.85 or 1.0');
    }
    _speed = speed;
    return _player.setSpeed(speed);
  }

  /// Moves to the next speed and returns it.
  Future<double> cycleSpeed() async {
    await setSpeed(nextNarrationSpeed(_speed));
    return _speed;
  }

  Future<void> dispose() async {
    await _positionSub?.cancel();
    await _player.dispose();
  }
}
