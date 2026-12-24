import 'dart:async';
import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:just_audio/just_audio.dart';

import '../chat/push_to_talk_io.dart';
import 'first_words_scene.dart';

/// Gatto's recorded scene lines (OpenRouter MAI-Voice, it-IT-Luca), one per
/// turn of [firstWordsTurns].
const sceneLineAssets = [
  'assets/gatto/voice/scene_1.mp3',
  'assets/gatto/voice/scene_2.mp3',
  'assets/gatto/voice/scene_3.mp3',
];

/// [SceneVoice] that plays bundled lines and transcribes the learner with
/// the `transcribeSpeech` callable.
class RecordSceneVoice implements SceneVoice {
  RecordSceneVoice(this._functions);

  final FirebaseFunctions _functions;
  final _player = AudioPlayer();
  final _recorder = RecordVoiceRecorder();

  @override
  Future<void> playLine(int index) async {
    if (index < 0 || index >= sceneLineAssets.length) return;
    await _player.setAsset(sceneLineAssets[index]);
    await _player.play();
  }

  @override
  Future<void> startListening() async {
    await _player.stop();
    await _recorder.start();
  }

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
  Future<void> dispose() async {
    await _player.dispose();
    await _recorder.dispose();
  }
}
