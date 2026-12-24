import 'dart:async';

import 'package:viaggio/features/games/pattern_voice.dart';

/// Records every call. [heard] scripts what [stopListening] returns, in
/// order (null: transcription failed); when empty it returns null.
class FakePatternVoice implements PatternVoice {
  FakePatternVoice({List<String?>? heard}) : heard = heard ?? [];

  final List<String?> heard;
  final calls = <String>[];
  final loud = StreamController<double>.broadcast();
  bool failPlay = false;

  /// Texts sent to the server for transcription (scored answers only).
  int get transcribed => calls.where((c) => c == 'heard').length;

  @override
  Future<void> play(String text, {String? audioUrl}) async {
    calls.add(audioUrl == null ? 'play:$text' : 'play:$text@$audioUrl');
    if (failPlay) throw Exception('no audio');
  }

  @override
  Future<void> stopPlaying() async => calls.add('stop');

  @override
  Future<void> startListening() async => calls.add('listen');

  @override
  Stream<double> loudness() => loud.stream;

  @override
  Future<String?> stopListening() async {
    calls.add('heard');
    return heard.isEmpty ? null : heard.removeAt(0);
  }

  @override
  Future<void> cancelListening() async => calls.add('discard');

  @override
  Future<void> dispose() async => calls.add('dispose');
}
