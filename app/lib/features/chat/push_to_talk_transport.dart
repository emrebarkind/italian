import 'dart:async';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import 'chat_transport.dart';

/// One push-to-talk reply from the server (`chatTurn`).
@immutable
class TurnReply {
  const TurnReply({
    this.userText,
    this.replyText,
    this.replyAudio,
    this.ended = false,
    this.correction,
  });

  /// What the learner said; null for the opener, empty when nothing was heard.
  final String? userText;
  final String? replyText;

  /// Gatto's reply as mp3; null when speech failed.
  final Uint8List? replyAudio;

  /// Gatto said goodbye.
  final bool ended;

  /// The live correction for this turn, if the server chose one.
  final LiveCorrection? correction;
}

/// The chat's time is up on the server (`failed-precondition`).
class ChatTimeUp implements Exception {
  const ChatTimeUp();
}

/// Server calls for push-to-talk chat.
abstract class TurnApi {
  /// With no [audio] and no [text], voices the opener.
  Future<TurnReply> turn(
    String sessionId, {
    Uint8List? audio,
    String? format,
    String? text,
  });

  /// Ends the chat; the server then writes the summary.
  Future<void> end(String sessionId);
}

abstract class VoiceRecorder {
  Future<void> start();

  /// The recording as m4a bytes, or null when nothing was recorded.
  Future<Uint8List?> stop();
  Future<void> dispose();
}

abstract class VoicePlayer {
  /// Completes when playback ends (or is stopped).
  Future<void> play(Uint8List mp3);
  Future<void> stop();
  Future<void> dispose();
}

/// Recordings below this many bytes are accidental taps (well under half a
/// second of AAC).
const minRecordingBytes = 2000;

const _notHeard = "Scusa, I didn't catch that. Hold the button and try again.";

/// [ChatTransport] for push-to-talk: the learner holds the mic button
/// (`setMicMuted(false)`) to record and releases it (`setMicMuted(true)`) to
/// send. Each turn goes to the `chatTurn` callable, which transcribes it,
/// gets Gatto's reply and voices it. No live call: provider keys stay on the
/// server.
class PushToTalkTransport implements ChatTransport {
  PushToTalkTransport({
    required this.api,
    required this.recorder,
    required this.player,
  });

  final TurnApi api;
  final VoiceRecorder recorder;
  final VoicePlayer player;

  final _events = StreamController<ChatEvent>.broadcast();
  String? _sessionId;
  bool _closed = false;
  bool _recording = false;
  bool _busy = false;
  bool _ending = false;

  void _emit(ChatEvent e) {
    if (_closed) return;
    _events.add(e);
    if (e is Ended || e is Failed) {
      _closed = true;
      unawaited(_events.close());
      unawaited(_release());
    }
  }

  Future<void> _release() async {
    try {
      if (_recording) await recorder.stop();
      await player.stop();
      await recorder.dispose();
      await player.dispose();
    } catch (_) {}
  }

  @override
  Stream<ChatEvent> start(ChatSessionInfo info) {
    _sessionId = info.sessionId;
    unawaited(_opener(info.sessionId));
    return _events.stream;
  }

  Future<void> _opener(String sessionId) async {
    _busy = true;
    try {
      final r = await api.turn(sessionId);
      if (r.replyText != null) _emit(GattoSpeaking(r.replyText!, null));
      _play(r.replyAudio);
    } catch (_) {
      _emit(const Failed('start'));
    } finally {
      _busy = false;
    }
  }

  void _play(Uint8List? mp3) {
    if (mp3 == null || _closed) return;
    unawaited(player.play(mp3).catchError((_) {}));
  }

  @override
  Future<void> setMicMuted(bool muted) async {
    if (_closed || _ending) return;
    if (!muted) {
      if (_recording || _busy) return;
      _recording = true;
      await player.stop();
      try {
        await recorder.start();
      } catch (_) {
        _recording = false;
      }
      return;
    }
    if (!_recording) return;
    _recording = false;
    final audio = await recorder.stop();
    if (audio == null || audio.length < minRecordingBytes) return;
    await _turn(audio: audio);
  }

  @override
  Future<void> sendText(String text) async {
    final t = text.trim();
    if (t.isEmpty || _closed || _ending || _busy) return;
    await _turn(text: t);
  }

  Future<void> _turn({Uint8List? audio, String? text}) async {
    final sessionId = _sessionId;
    if (sessionId == null) return;
    _busy = true;
    try {
      final r = await api.turn(
        sessionId,
        audio: audio,
        format: audio == null ? null : 'm4a',
        text: text,
      );
      final said = r.userText?.trim() ?? '';
      if (said.isEmpty || r.replyText == null) {
        _emit(const GattoSpeaking(_notHeard, null));
        return;
      }
      _emit(UserTranscript(said));
      if (r.correction != null) _emit(r.correction!);
      _emit(GattoSpeaking(r.replyText!, null));
      if (r.ended) {
        // Let the goodbye finish before closing.
        if (r.replyAudio != null) {
          try {
            await player.play(r.replyAudio!);
          } catch (_) {}
        }
        await end();
      } else {
        _play(r.replyAudio);
      }
    } on ChatTimeUp {
      await end();
    } catch (_) {
      _emit(const Failed('turn'));
    } finally {
      _busy = false;
    }
  }

  @override
  Future<void> end() async {
    final sessionId = _sessionId;
    if (_closed || _ending || sessionId == null) return;
    _ending = true;
    try {
      if (_recording) {
        _recording = false;
        await recorder.stop();
      }
      await player.stop();
      await api.end(sessionId);
    } catch (_) {
      // The summary is best effort; the chat still ends for the learner.
    }
    _emit(Ended(sessionId));
  }
}
