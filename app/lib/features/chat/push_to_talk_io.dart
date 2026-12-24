import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'chat_transport.dart';
import 'push_to_talk_transport.dart';

/// [TurnApi] over the `chatTurn` and `endChat` callables. Gatto's replies
/// come back as text first; the audio streams from [speakTurnUrl] with the
/// learner's ID token, so playback starts as soon as the first bytes arrive.
class FirebaseTurnApi implements TurnApi {
  FirebaseTurnApi(this._functions, {this.speakTurnUrl, this.idToken});

  final FirebaseFunctions _functions;

  /// The `speakTurn` HTTPS function; null keeps audio inside the turn reply.
  final Uri? speakTurnUrl;
  final Future<String?> Function()? idToken;

  Future<AudioStream?> _stream(String sessionId, Object? gattoTurn) async {
    final url = speakTurnUrl;
    final token = await idToken?.call();
    if (url == null || token == null || gattoTurn is! int) return null;
    return AudioStream(
      url.replace(
        queryParameters: {'sessionId': sessionId, 'turn': '$gattoTurn'},
      ),
      {'Authorization': 'Bearer $token'},
    );
  }

  @override
  Future<TurnReply> turn(
    String sessionId, {
    Uint8List? audio,
    String? format,
    String? text,
  }) async {
    try {
      final res = await _functions
          .httpsCallable(
            'chatTurn',
            options: HttpsCallableOptions(timeout: const Duration(seconds: 70)),
          )
          .call({
            'sessionId': sessionId,
            if (speakTurnUrl != null) 'voice': 'stream',
            if (audio != null) 'audioBase64': base64Encode(audio),
            'format': ?format,
            'text': ?text,
          });
      final m = Map<String, dynamic>.from(res.data as Map);
      final b64 = m['replyAudioBase64'];
      return TurnReply(
        userText: m['userText'] as String?,
        replyText: m['replyText'] as String?,
        replyAudio: b64 is String && b64.isNotEmpty ? base64Decode(b64) : null,
        ended: m['ended'] == true,
        correction: _correction(m['correction']),
        turn: m['turn'] is int ? m['turn'] as int : null,
        stream: await _stream(sessionId, m['gattoTurn']),
      );
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'failed-precondition') throw const ChatTimeUp();
      rethrow;
    }
  }

  static LiveCorrection? _correction(Object? raw) {
    if (raw is! Map) return null;
    final action = raw['action'];
    final corrected = raw['corrected'];
    if (action is! String || corrected is! String || corrected.isEmpty) {
      return null;
    }
    return LiveCorrection(
      action: action,
      corrected: corrected,
      span: raw['span'] is String ? raw['span'] as String : '',
      showRuleCard: raw['showRuleCard'] == true,
    );
  }

  @override
  Future<void> scorePronunciation(
    String sessionId,
    int turn,
    Uint8List audio,
  ) => _functions
      .httpsCallable(
        'scoreTurnPronunciation',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 120)),
      )
      .call({
        'sessionId': sessionId,
        'turn': turn,
        'audioBase64': base64Encode(audio),
        'format': 'm4a',
      });

  @override
  Future<void> end(String sessionId) => _functions
      .httpsCallable(
        'endChat',
        options: HttpsCallableOptions(timeout: const Duration(seconds: 120)),
      )
      .call({'sessionId': sessionId});
}

/// Records mono AAC (m4a) to a temp file; speech needs no more than 16 kHz.
class RecordVoiceRecorder implements VoiceRecorder {
  final _recorder = AudioRecorder();

  @override
  Future<void> start() async {
    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}/gatto_turn_${DateTime.now().microsecondsSinceEpoch}.m4a';
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 48000,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: path,
    );
  }

  @override
  Future<Uint8List?> stop() async {
    final path = await _recorder.stop();
    if (path == null) return null;
    final file = File(path);
    if (!file.existsSync()) return null;
    final bytes = await file.readAsBytes();
    unawaited(file.delete().then((_) {}, onError: (_) {}));
    return bytes;
  }

  @override
  Stream<double> amplitude() => _recorder
      .onAmplitudeChanged(const Duration(milliseconds: 100))
      .map((a) => a.current);

  @override
  Future<void> dispose() => _recorder.dispose();
}

/// Plays Gatto's mp3 replies through a temp file (one file per player).
class JustAudioVoicePlayer implements VoicePlayer {
  final _player = AudioPlayer();
  File? _file;

  @override
  Future<void> play(Uint8List mp3) async {
    final file = _file ??= File(
      '${(await getTemporaryDirectory()).path}/'
      'gatto_reply_${DateTime.now().microsecondsSinceEpoch}.mp3',
    );
    await _player.stop();
    await file.writeAsBytes(mp3, flush: true);
    await _player.setFilePath(file.path);
    await _player.play();
  }

  @override
  Future<void> playStream(AudioStream stream) async {
    await _player.stop();
    await _player.setAudioSource(
      AudioSource.uri(stream.uri, headers: stream.headers),
    );
    await _player.play();
  }

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() async {
    await _player.dispose();
    final file = _file;
    if (file != null && file.existsSync()) await file.delete();
  }
}
