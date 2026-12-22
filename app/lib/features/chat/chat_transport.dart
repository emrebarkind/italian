import 'package:meta/meta.dart';

/// Everything a transport needs to join a server-created chat session.
/// [dynamicVariables] come from `createChatSession` and must be passed to the
/// provider unchanged: they carry `user_id` and `session_id`, which bind the
/// post-call webhook to this session.
@immutable
class ChatSessionInfo {
  const ChatSessionInfo({
    required this.sessionId,
    required this.conversationToken,
    required this.dynamicVariables,
    this.voice = true,
  });

  final String sessionId;
  final String conversationToken;
  final Map<String, Object?> dynamicVariables;

  /// False when the learner types (mic denied or "Continue by typing").
  final bool voice;

  ChatSessionInfo withVoice(bool voice) => ChatSessionInfo(
    sessionId: sessionId,
    conversationToken: conversationToken,
    dynamicVariables: dynamicVariables,
    voice: voice,
  );
}

/// What happens during a conversation, independent of the voice provider.
sealed class ChatEvent {
  const ChatEvent();
}

/// Giulia said [text]. [translationEn] is null when no translation exists.
final class GiuliaSpeaking extends ChatEvent {
  const GiuliaSpeaking(this.text, this.translationEn);
  final String text;
  final String? translationEn;
}

/// The learner's final (not tentative) words, spoken or typed.
final class UserTranscript extends ChatEvent {
  const UserTranscript(this.text);
  final String text;
}

/// The conversation is over (learner, Giulia or the server ended it).
final class Ended extends ChatEvent {
  const Ended(this.sessionId);
  final String sessionId;
}

/// The connection failed; the conversation cannot continue on this session.
final class Failed extends ChatEvent {
  const Failed(this.reason);
  final String reason;
}

/// A live conversation with Giulia. The chat screen knows only this
/// interface; swapping the voice provider means a new transport (and server
/// changes), not a new screen.
abstract class ChatTransport {
  /// Connects and returns the conversation's events. Call once per instance.
  Stream<ChatEvent> start(ChatSessionInfo info);

  /// Sends a typed message through the same conversation.
  Future<void> sendText(String text);

  /// Ends the conversation; the stream then emits [Ended].
  Future<void> end();
}
