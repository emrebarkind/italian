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
    int? maxCallSeconds,
    this.voice = true,
  }) : maxCallSeconds = maxCallSeconds ?? 300;

  factory ChatSessionInfo.fromMap(Map<String, dynamic> data) {
    final limit = data['maxCallSeconds'];
    return ChatSessionInfo(
      sessionId: data['sessionId'] as String,
      // Null for push to talk, which needs no live-call token.
      conversationToken: data['conversationToken'] as String? ?? '',
      dynamicVariables: Map<String, Object?>.from(
        data['dynamicVariables'] as Map,
      ),
      maxCallSeconds: limit is int && limit > 0 ? limit : null,
    );
  }

  final String sessionId;
  final String conversationToken;
  final Map<String, Object?> dynamicVariables;
  final int maxCallSeconds;

  /// False when the learner types (mic denied or "Continue by typing").
  final bool voice;

  ChatSessionInfo withVoice(bool voice) => ChatSessionInfo(
    sessionId: sessionId,
    conversationToken: conversationToken,
    dynamicVariables: dynamicVariables,
    maxCallSeconds: maxCallSeconds,
    voice: voice,
  );
}

/// What happens during a conversation, independent of the voice provider.
sealed class ChatEvent {
  const ChatEvent();
}

/// Gatto said [text]. [translationEn] is null when no translation exists.
final class GattoSpeaking extends ChatEvent {
  const GattoSpeaking(this.text, this.translationEn);
  final String text;
  final String? translationEn;
}

/// The learner's final (not tentative) words, spoken or typed.
final class UserTranscript extends ChatEvent {
  const UserTranscript(this.text);
  final String text;
}

/// A live correction of the learner's last line, chosen by the server's
/// decision matrix: `confirm` (meaning unclear), `recast` (the right form,
/// used naturally), `elicit` (today's target: the learner fixes it) or
/// `explain`. [span] is what the learner said.
final class LiveCorrection extends ChatEvent {
  const LiveCorrection({
    required this.action,
    required this.corrected,
    this.span = '',
    this.showRuleCard = false,
  });
  final String action;
  final String corrected;
  final String span;

  /// Highlight today's rule card.
  final bool showRuleCard;

  /// Elicitation never shows the answer: the learner is fixing it.
  String get label => switch (action) {
    'confirm' => 'Did you mean "$corrected"?',
    'elicit' => span.isEmpty ? 'Try that bit again' : 'Try again: "$span"',
    _ => 'Better: "$corrected"',
  };
}

/// Hands-free listening state: [listening] while the mic is open for the
/// learner's turn, [hearing] once their voice was detected. [paused] when
/// nobody spoke for a while: the learner taps to resume.
final class HandsFreeState extends ChatEvent {
  const HandsFreeState({
    required this.listening,
    this.hearing = false,
    this.paused = false,
  });
  final bool listening;
  final bool hearing;
  final bool paused;
}

/// The server's Director decided to end the conversation. Sent with its last
/// line, before the goodbye is played and [Ended] follows. A time-up or the
/// learner hanging up never sends it.
final class DirectorEnded extends ChatEvent {
  const DirectorEnded();
}

/// The conversation is over (learner, Gatto or the server ended it).
final class Ended extends ChatEvent {
  const Ended(this.sessionId);
  final String sessionId;
}

/// The connection failed; the conversation cannot continue on this session.
final class Failed extends ChatEvent {
  const Failed(this.reason);
  final String reason;
}

/// A live conversation with Gatto. The chat screen knows only this
/// interface; swapping the voice provider means a new transport (and server
/// changes), not a new screen.
abstract class ChatTransport {
  /// Connects and returns the conversation's events. Call once per instance.
  Stream<ChatEvent> start(ChatSessionInfo info);

  Future<void> setMicMuted(bool muted);

  /// Hands-free: listen automatically after Gatto speaks and send when the
  /// learner stops talking. No-op for transports that do not support it.
  Future<void> setHandsFree(bool on);

  /// Sends a typed message through the same conversation.
  Future<void> sendText(String text);

  /// Ends the conversation; the stream then emits [Ended].
  Future<void> end();
}
