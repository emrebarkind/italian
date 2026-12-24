import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/cards/pattern_card_id.dart';
import '../chat/push_to_talk_io.dart';
import 'pattern_voice.dart';

/// [PatternVoice] over Firebase: the `voicePattern` callable (an approved
/// pattern, voiced once through the server's TTS cache) for the model, and
/// `transcribeSpeech` for the learner. Recordings are deleted as soon as
/// they stop (see [RecordVoiceRecorder.stop]) and never stored.
class FirebasePatternVoice implements PatternVoice {
  FirebasePatternVoice(this._functions);

  final FirebaseFunctions _functions;
  final _player = AudioPlayer();
  final _recorder = RecordVoiceRecorder();

  /// Model mp3s already fetched this app run, by pattern text.
  static final _voiced = <String, Future<Uint8List>>{};

  Future<Uint8List> _fetch(String text) async {
    final res = await _functions
        .httpsCallable(
          'voicePattern',
          options: HttpsCallableOptions(timeout: const Duration(seconds: 30)),
        )
        .call({'text': text});
    return base64Decode((res.data as Map)['audioBase64'] as String);
  }

  @override
  Future<void> play(String text, {String? audioUrl}) async {
    await _player.stop();
    if (audioUrl != null) {
      await _player.setUrl(audioUrl);
    } else {
      final pending = _voiced[text] ??= _fetch(text);
      final Uint8List mp3;
      try {
        mp3 = await pending;
      } catch (_) {
        // Let a later play try again.
        if (identical(_voiced[text], pending)) _voiced.remove(text);
        rethrow;
      }
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/gatto_pattern_${sha1Hex(text).substring(0, 16)}.mp3',
      );
      if (!file.existsSync()) await file.writeAsBytes(mp3, flush: true);
      await _player.setFilePath(file.path);
    }
    await _player.play();
  }

  @override
  Future<void> stopPlaying() => _player.stop();

  @override
  Future<void> startListening() => _recorder.start();

  @override
  Stream<double> loudness() => _recorder.amplitude();

  @override
  Future<String?> stopListening() async {
    try {
      final audio = await _recorder.stop();
      if (audio == null || audio.length < 2000) return '';
      final res = await _functions
          .httpsCallable(
            'transcribeSpeech',
            options: HttpsCallableOptions(timeout: const Duration(seconds: 30)),
          )
          .call({'audioBase64': base64Encode(audio), 'format': 'm4a'});
      return (res.data as Map)['text'] as String? ?? '';
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> cancelListening() async {
    // The bytes are dropped here; the temp file is already deleted.
    await _recorder.stop();
  }

  @override
  Future<void> dispose() async {
    await _player.dispose();
    await _recorder.dispose();
  }
}
