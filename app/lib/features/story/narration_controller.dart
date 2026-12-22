import 'dart:async';

import 'package:just_audio/just_audio.dart';

import '../../domain/content/models.dart';

/// The slice of an audio player the story screen needs. Tests fake it so no
/// platform channel is touched.
abstract class NarrationPlayer {
  Stream<Duration> get positionStream;
  Stream<bool> get playingStream;
  Future<void> load(String url);
  Future<void> play();
  Future<void> pause();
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

const List<double> narrationSpeeds = [0.75, 1.0];

/// Plays the story narration and reports which sentence is being read.
class NarrationController {
  NarrationController({
    required this._player,
    required String text,
    required this._alignment,
  }) : _starts = sentenceStarts(text) {
    final alignment = _alignment;
    _times = alignment == null || alignment.isEmpty
        ? const []
        : [for (final s in _starts) _timeForOffset(s)];
  }

  final NarrationPlayer _player;
  final List<AlignmentPoint>? _alignment;
  final List<int> _starts;
  late final List<double> _times;
  double _speed = 1.0;
  String? _loadedUrl;

  double get speed => _speed;

  Stream<bool> get playing => _player.playingStream;

  /// Index of the sentence being read; emits only on change. Empty when the
  /// story has no alignment.
  Stream<int> get currentSentenceIndex => _times.isEmpty
      ? const Stream<int>.empty()
      : _player.positionStream.map(sentenceIndexAt).distinct();

  /// Sentence being read at [position]: the last one that has started.
  int sentenceIndexAt(Duration position) {
    final sec = position.inMicroseconds / Duration.microsecondsPerSecond;
    var index = 0;
    for (var i = 0; i < _times.length; i++) {
      if (_times[i] <= sec) index = i;
    }
    return index;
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

  Future<void> play(String url) async {
    if (_loadedUrl != url) {
      await _player.load(url);
      _loadedUrl = url;
      await _player.setSpeed(_speed);
    }
    await _player.play();
  }

  Future<void> pause() => _player.pause();

  Future<void> setSpeed(double speed) {
    if (!narrationSpeeds.contains(speed)) {
      throw ArgumentError.value(speed, 'speed', 'must be 0.75 or 1.0');
    }
    _speed = speed;
    return _player.setSpeed(speed);
  }

  Future<void> dispose() => _player.dispose();
}
