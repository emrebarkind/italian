import 'dart:async';

import 'package:elevenlabs_agents/elevenlabs_agents.dart';

import 'chat_transport.dart';

/// [ChatTransport] over ElevenLabs Agents (WebRTC via LiveKit), using the
/// conversation token our server fetched for the private `gatto` agent.
///
/// Mapping (elevenlabs_agents 0.6.1):
/// - `onMessage(source: ai)` -> [GattoSpeaking] (no translation: the agent
///   only returns what it says)
/// - `onUserTranscript` / `onMessage(source: user)` (final) ->
///   [UserTranscript]; typed text is echoed as a [UserTranscript] when sent
/// - `onDisconnect(reason: 'user')` -> [Ended] (our `end()` or Gatto's
///   `end_call` tool, which the SDK turns into `endSession()`); any other
///   reason or a failed start -> [Failed]
///
/// It never sends [DirectorEnded]: the SDK reports Gatto's hang-up and ours
/// alike.
class ElevenLabsTransport implements ChatTransport {
  ElevenLabsTransport({
    ConversationClient Function(ConversationCallbacks)? client,
  }) : _clientFactory = client ?? ((cb) => ConversationClient(callbacks: cb));

  final ConversationClient Function(ConversationCallbacks) _clientFactory;
  final _events = StreamController<ChatEvent>.broadcast();
  ConversationClient? _client;
  String? _sessionId;
  bool _closed = false;
  bool _muted = true;
  Future<void> _micUpdate = Future.value();
  String? _lastUserText;

  void _emit(ChatEvent e) {
    if (_closed) return;
    _events.add(e);
    if (e is Ended || e is Failed) {
      _closed = true;
      unawaited(_events.close());
      final c = _client;
      _client = null;
      // Dispose after the SDK's own callback returns.
      if (c != null) scheduleMicrotask(c.dispose);
    }
  }

  /// The SDK reports final user speech as `user_transcript` and/or
  /// `user_transcription`; typed text is echoed locally. Drop repeats.
  void _user(String text) {
    final t = text.trim();
    if (t.isEmpty || t == _lastUserText) return;
    _lastUserText = t;
    _emit(UserTranscript(t));
  }

  @override
  Stream<ChatEvent> start(ChatSessionInfo info) {
    _sessionId = info.sessionId;
    final client = _client = _clientFactory(
      ConversationCallbacks(
        onMessage: ({required message, required source}) {
          if (source == Role.ai) {
            if (message.trim().isNotEmpty) {
              _emit(GattoSpeaking(message, null));
            }
          } else {
            _user(message);
          }
        },
        onUserTranscript: ({required transcript, required eventId}) =>
            _user(transcript),
        onDisconnect: (details) => _emit(
          details.reason == 'user'
              ? Ended(info.sessionId)
              : Failed(details.reason),
        ),
      ),
    );
    _micUpdate = _connect(client, info);
    return _events.stream;
  }

  Future<void> _connect(ConversationClient client, ChatSessionInfo info) async {
    try {
      await client.startSession(
        conversationToken: info.conversationToken,
        userId: info.dynamicVariables['user_id'] as String?,
        dynamicVariables: info.dynamicVariables,
        overrides: info.voice
            ? null
            : ConversationOverrides(
                conversation: ConversationSettingsOverrides(textOnly: true),
              ),
      );
      await _applyMute(true);
    } catch (e) {
      _emit(Failed('$e'));
    }
  }

  Future<void> _applyMute(bool muted) async {
    final client = _client;
    if (client == null) return;
    try {
      await client.setMicMuted(muted);
      if (!_closed && muted && !client.isMuted) {
        _emit(const Failed('Microphone could not be muted.'));
      }
    } catch (error) {
      _emit(Failed('$error'));
    }
  }

  @override
  Future<void> setMicMuted(bool muted) {
    _muted = muted;
    return _micUpdate = _micUpdate.then((_) async {
      if (muted == _muted) await _applyMute(muted);
    });
  }

  @override
  Future<void> sendText(String text) async {
    final client = _client;
    if (client == null || client.status != ConversationStatus.connected) return;
    try {
      client.sendUserMessage(text);
      _user(text);
    } catch (e) {
      _emit(Failed('$e'));
    }
  }

  /// The live call already listens continuously.
  @override
  Future<void> setHandsFree(bool on) async {}

  @override
  Future<void> end() async {
    _muted = true;
    final client = _client;
    if (client == null) {
      if (_sessionId != null) _emit(Ended(_sessionId!));
      return;
    }
    try {
      await client.endSession();
    } catch (_) {
      // Hanging up must not fail; the call is over either way.
    }
    // endSession reports a 'user' disconnect; make sure we end even if not.
    if (_sessionId != null) _emit(Ended(_sessionId!));
  }
}
