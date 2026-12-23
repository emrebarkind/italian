import 'package:elevenlabs_agents/elevenlabs_agents.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/features/chat/chat_transport.dart';
import 'package:viaggio/features/chat/elevenlabs_transport.dart';

class _Client extends Fake implements ConversationClient {
  final calls = <String>[];
  bool ignoreMute = false;
  @override
  bool isMuted = false;

  @override
  Future<void> startSession({
    String? agentId,
    String? conversationToken,
    String? userId,
    String? environment,
    ConversationOverrides? overrides,
    Map<String, dynamic>? customLlmExtraBody,
    Map<String, dynamic>? dynamicVariables,
  }) async => calls.add('start');

  @override
  Future<void> setMicMuted(bool muted) async {
    calls.add('mute:$muted');
    if (!ignoreMute) isMuted = muted;
  }

  @override
  Future<void> endSession() async => calls.add('end');

  @override
  void dispose() {}
}

void main() {
  const info = ChatSessionInfo(
    sessionId: 's1',
    conversationToken: 'token',
    dynamicVariables: {},
  );

  test('fails closed if the provider silently fails to mute', () async {
    final client = _Client()..ignoreMute = true;
    final transport = ElevenLabsTransport(client: (_) => client);
    final events = <ChatEvent>[];
    transport.start(info).listen(events.add);
    await Future<void>.delayed(Duration.zero);
    expect(events, [isA<Failed>()]);
  });

  test('a hold released before startup never opens the mic', () async {
    final client = _Client();
    final transport = ElevenLabsTransport(client: (_) => client);
    transport.start(info);
    await Future.wait([
      transport.setMicMuted(false),
      transport.setMicMuted(true),
    ]);
    expect(client.calls, isNot(contains('mute:false')));
    await transport.end();
  });

  test('mutes immediately after starting voice, then forwards holds', () async {
    final client = _Client();
    final transport = ElevenLabsTransport(client: (_) => client);
    transport.start(info);
    await Future<void>.delayed(Duration.zero);
    expect(client.calls, ['start', 'mute:true']);
    await transport.setMicMuted(false);
    await transport.setMicMuted(true);
    await transport.end();
    expect(client.calls, [
      'start',
      'mute:true',
      'mute:false',
      'mute:true',
      'end',
    ]);
  });
}
