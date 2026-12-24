import 'dart:async';
import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../../domain/speech/turn_detector.dart';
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
    this.turn,
    this.stream,
  });

  /// What the learner said; null for the opener, empty when nothing was heard.
  final String? userText;
  final String? replyText;

  /// Gatto's reply as mp3; null when speech failed.
  final Uint8List? replyAudio;

  /// The server's Director ended the chat; [replyText] is the goodbye.
  final bool ended;

  /// The live correction for this turn, if the server chose one.
  final LiveCorrection? correction;

  /// Index of the learner's turn, for pronunciation scoring.
  final int? turn;

  /// Gatto's reply as a streamed mp3 (played as the first bytes arrive),
  /// when the server returned text only.
  final AudioStream? stream;

  bool get hasVoice => replyAudio != null || stream != null;
}

/// A streamed audio URL and the headers it needs (the learner's ID token).
@immutable
class AudioStream {
  const AudioStream(this.uri, [this.headers = const {}]);
  final Uri uri;
  final Map<String, String> headers;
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

  /// Pronunciation of one turn. The audio is scored in memory on the server
  /// and never stored (v1 privacy rule). Best effort.
  Future<void> scorePronunciation(String sessionId, int turn, Uint8List audio);
}

abstract class VoiceRecorder {
  Future<void> start();

  /// The recording as m4a bytes, or null when nothing was recorded.
  Future<Uint8List?> stop();

  /// Loudness samples (dBFS) while recording, about every 100 ms.
  Stream<double> amplitude();
  Future<void> dispose();
}

abstract class VoicePlayer {
  /// Completes when playback ends (or is stopped).
  Future<void> play(Uint8List mp3);

  /// Plays a streamed mp3; completes when playback ends (or is stopped).
  Future<void> playStream(AudioStream stream);
  Future<void> stop();
  Future<void> dispose();
}

/// Recordings below this many bytes are accidental taps (well under half a
/// second of AAC).
const minRecordingBytes = 2000;

const _notHeard = "Scusa, I didn't catch that. Say it again?";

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
    TurnDetector Function()? detector,
    Duration Function()? clock,
  }) : _newDetector = detector ?? TurnDetector.new,
       _clock = clock ?? _stopwatchClock();

  static Duration Function() _stopwatchClock() {
    final w = Stopwatch()..start();
    return () => w.elapsed;
  }

  final TurnDetector Function() _newDetector;
  final Duration Function() _clock;
  bool _handsFree = false;
  StreamSubscription<double>? _ampSub;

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
    await _stopAuto();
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
      _busy = false;
      _play(r);
    } catch (_) {
      _emit(const Failed('start'));
    } finally {
      _busy = false;
    }
  }

  /// Plays Gatto's line; in hands-free mode the mic opens when it ends.
  void _play(TurnReply r) {
    if (_closed) return;
    final done = _voice(r).catchError((_) {});
    unawaited(done.then((_) => _listenIfHandsFree()));
  }

  /// Gatto's voice for [r]: the bytes, or the stream, or nothing.
  Future<void> _voice(TurnReply r) {
    if (r.replyAudio != null) return player.play(r.replyAudio!);
    if (r.stream != null) return player.playStream(r.stream!);
    return Future<void>.value();
  }

  @override
  Future<void> setHandsFree(bool on) async {
    _handsFree = on;
    if (on) {
      await _listenIfHandsFree();
    } else {
      await _stopAuto(discard: true);
      _emit(const HandsFreeState(listening: false));
    }
  }

  Future<void> _listenIfHandsFree() async {
    if (!_handsFree || _closed || _ending || _busy || _recording) return;
    _recording = true;
    try {
      await recorder.start();
    } catch (_) {
      _recording = false;
      return;
    }
    final detector = _newDetector();
    final startedAt = _clock();
    _emit(const HandsFreeState(listening: true));
    _ampSub = recorder.amplitude().listen((db) {
      switch (detector.feed(db, _clock() - startedAt)) {
        case TurnSignal.speechStarted:
          _emit(const HandsFreeState(listening: true, hearing: true));
        case TurnSignal.turnEnded:
          unawaited(_finishAutoTurn());
        case TurnSignal.noSpeech:
          unawaited(
            _stopAuto(discard: true).then(
              (_) =>
                  _emit(const HandsFreeState(listening: false, paused: true)),
            ),
          );
        case null:
          break;
      }
    });
  }

  Future<void> _finishAutoTurn() async {
    final audio = await _stopAuto();
    _emit(const HandsFreeState(listening: false));
    if (audio == null || audio.length < minRecordingBytes) {
      await _listenIfHandsFree();
      return;
    }
    await _turn(audio: audio);
  }

  /// Stops automatic listening; returns the recording unless [discard].
  Future<Uint8List?> _stopAuto({bool discard = false}) async {
    final sub = _ampSub;
    if (sub == null) return null;
    _ampSub = null;
    await sub.cancel();
    if (!_recording) return null;
    _recording = false;
    final audio = await recorder.stop();
    return discard ? null : audio;
  }

  @override
  Future<void> setMicMuted(bool muted) async {
    if (_closed || _ending) return;
    if (!muted) {
      // A press always wins over hands-free listening.
      await _stopAuto(discard: true);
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
    await _stopAuto(discard: true);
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
        _busy = false;
        unawaited(_listenIfHandsFree());
        return;
      }
      _emit(UserTranscript(said));
      if (audio != null && r.turn != null) {
        unawaited(
          api.scorePronunciation(sessionId, r.turn!, audio).catchError((_) {}),
        );
      }
      if (r.correction != null) _emit(r.correction!);
      _emit(GattoSpeaking(r.replyText!, null));
      if (r.ended) {
        _emit(const DirectorEnded());
        // Let the goodbye finish before closing.
        try {
          await _voice(r);
        } catch (_) {}
        await end();
      } else {
        _busy = false;
        _play(r);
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
    } catch (_) {}
    // The server writes the summary first and then scores pronunciation,
    // which can take a while: the summary screen watches the session, so
    // the learner does not wait for the whole call.
    unawaited(api.end(sessionId).catchError((_) {}));
    _emit(Ended(sessionId));
  }
}
