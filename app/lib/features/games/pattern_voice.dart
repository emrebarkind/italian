import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Gatto's voice and ears for lesson patterns: the Say step's speaking
/// ladder, the chunk review and the day win.
///
/// Learner audio is never kept: a recording lives only until
/// [stopListening] (sent once to `transcribeSpeech`, then deleted) or
/// [cancelListening] (deleted, never sent).
abstract class PatternVoice {
  /// Plays the model of [text]: [audioUrl] when a recording says exactly
  /// that, else the server's cached voicing of the approved pattern.
  /// Completes when playback ends; throws when no audio is available.
  Future<void> play(String text, {String? audioUrl});

  Future<void> stopPlaying();

  /// Opens the microphone (playback keeps going, for shadowing).
  Future<void> startListening();

  /// Loudness samples (dBFS) while listening, about every 100 ms.
  Stream<double> loudness();

  /// What the learner said, or null when listening or transcription failed.
  Future<String?> stopListening();

  /// Stops listening and throws the recording away unheard.
  Future<void> cancelListening();

  Future<void> dispose();
}

/// Creates the pattern voice. Null (no audio, no listening: the ladder
/// falls back to reading, typing and self-report) unless app/bootstrap.dart
/// provides the real one.
final patternVoiceFactoryProvider = Provider<PatternVoice? Function()>(
  (ref) =>
      () => null,
);
