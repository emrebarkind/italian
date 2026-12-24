import 'dart:async';

import 'package:viaggio/features/chat/chat_api.dart';
import 'package:viaggio/features/chat/chat_transport.dart';

/// A transport driven by the test: push events with [emit]. Synchronous, so
/// a single `pump()` after [emit] shows the result.
class FakeChatTransport implements ChatTransport {
  final _events = StreamController<ChatEvent>.broadcast(sync: true);
  final started = <ChatSessionInfo>[];
  final sent = <String>[];

  /// Answers every typed line like a server that accepts it.
  bool acceptsText = false;
  final micChanges = <bool>[];
  int endCalls = 0;

  void emit(ChatEvent e) => _events.add(e);
  final handsFree = <bool>[];

  @override
  Future<void> setHandsFree(bool on) async => handsFree.add(on);

  @override
  Stream<ChatEvent> start(ChatSessionInfo info) {
    started.add(info);
    micChanges.add(true);
    return _events.stream;
  }

  @override
  Future<void> setMicMuted(bool muted) async => micChanges.add(muted);

  @override
  Future<void> sendText(String text) async {
    sent.add(text);
    if (!acceptsText) return;
    emit(UserTranscript(text));
    emit(const GattoSpeaking('Bene!', null));
  }

  @override
  Future<void> end() async {
    endCalls++;
    _events.add(Ended(started.last.sessionId));
  }
}

class FakeChatApi implements ChatApi {
  FakeChatApi({this.limitReached = false});

  bool limitReached;
  int? maxCallSeconds;
  String? limitMessage;

  /// While true, createSession fails like `unavailable` (e.g. no
  /// conversation id from ElevenLabs).
  bool failCreate = false;
  bool failTranslate = false;
  final translated = <String>[];
  final created = <({String mode, String? dayId, String? focusWordId})>[];

  /// The `continuesSessionId` of every created session.
  final continued = <String?>[];
  final flags = <({String sessionId, int messageIndex, String text})>[];
  final sessions = <String, StreamController<ChatSessionDoc?>>{};
  int _n = 0;

  StreamController<ChatSessionDoc?> session(String id) => sessions.putIfAbsent(
    id,
    () => StreamController<ChatSessionDoc?>.broadcast(sync: true),
  );

  @override
  Future<ChatSessionInfo> createSession({
    required ChatMode mode,
    String? dayId,
    String? focusWordId,
    String? continuesSessionId,
  }) async {
    if (limitReached) throw ChatLimitReached(limitMessage);
    if (failCreate) throw Exception('unavailable');
    created.add((mode: mode.name, dayId: dayId, focusWordId: focusWordId));
    continued.add(continuesSessionId);
    _n++;
    return ChatSessionInfo(
      sessionId: 's$_n',
      conversationToken: 'tok$_n',
      maxCallSeconds: maxCallSeconds,
      dynamicVariables: {'user_id': 'u1', 'session_id': 's$_n'},
    );
  }

  @override
  Future<void> flagMessage({
    required String sessionId,
    required int messageIndex,
    required String text,
    String? note,
  }) async =>
      flags.add((sessionId: sessionId, messageIndex: messageIndex, text: text));

  @override
  Future<String> translateLine({
    required String sessionId,
    required String text,
  }) async {
    translated.add(text);
    if (failTranslate) throw Exception('unavailable');
    return 'EN: $text';
  }

  @override
  Stream<ChatSessionDoc?> watchSession(String sessionId) =>
      session(sessionId).stream;
}

class FakeMicPermission implements MicPermission {
  FakeMicPermission({required this.granted});
  final bool granted;
  int requests = 0;

  @override
  Future<bool> request() async {
    requests++;
    return granted;
  }
}
