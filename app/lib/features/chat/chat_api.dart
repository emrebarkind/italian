import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:meta/meta.dart';
import 'package:permission_handler/permission_handler.dart';

import 'chat_transport.dart';

/// `daily`: the day's scripted scene (never capped). `free`: open chat,
/// capped per day on the free plan.
enum ChatMode { daily, free }

/// A daily limit was reached (`resource-exhausted`): free-chat minutes, or
/// too many replays of the day's scene. [message] is the server's
/// learner-facing text, when given.
class ChatLimitReached implements Exception {
  const ChatLimitReached([this.message]);
  final String? message;
}

@immutable
class UsedWord {
  const UsedWord({
    required this.id,
    required this.italian,
    required this.english,
  });
  final String id;
  final String italian;
  final String english;
}

@immutable
class Correction {
  const Correction({required this.said, required this.better, this.wordId});
  final String said;
  final String better;
  final String? wordId;
}

/// The evaluator's one error worth raising: shown as "Did you mean …?".
@immutable
class PrimaryError {
  const PrimaryError({
    required this.span,
    required this.corrected,
    required this.didYouMean,
    required this.reasonEn,
  });
  final String span;
  final String corrected;
  final String didYouMean;
  final String reasonEn;

  /// Null unless every field is a non-empty string.
  static PrimaryError? fromMap(Object? raw) {
    if (raw is! Map) return null;
    String? field(String k) {
      final v = raw[k];
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    final span = field('span');
    final corrected = field('corrected');
    final didYouMean = field('didYouMean');
    final reasonEn = field('reasonEn');
    if (span == null ||
        corrected == null ||
        didYouMean == null ||
        reasonEn == null) {
      return null;
    }
    return PrimaryError(
      span: span,
      corrected: corrected,
      didYouMean: didYouMean,
      reasonEn: reasonEn,
    );
  }
}

/// The server-written summary of one conversation.
@immutable
class ChatSummary {
  const ChatSummary({
    required this.usedWords,
    required this.corrections,
    this.score,
    this.scoreReason,
    this.savedPhrases = const [],
    this.primaryError,
  });
  final int? score;
  final String? scoreReason;
  final List<String> savedPhrases;
  final List<UsedWord> usedWords;
  final List<Correction> corrections;
  final PrimaryError? primaryError;
}

/// `users/{uid}/chatSessions/{id}` as the client sees it.
@immutable
class ChatSessionDoc {
  const ChatSessionDoc({
    required this.status,
    this.summaryWritten = false,
    this.summary,
  });

  /// `started`, `ended` or `empty`.
  final String status;

  /// True once the server has finished: [summary] is then final, and null
  /// means there is no summary (empty conversation or summary failure).
  final bool summaryWritten;
  final ChatSummary? summary;

  factory ChatSessionDoc.fromMap(Map<String, dynamic> m) {
    final s = m['summary'] as Map<String, dynamic>?;
    final score = s?['score'];
    final reason = s?['scoreReason'];
    final phrases = s?['savedPhrases'];
    return ChatSessionDoc(
      status: m['status'] as String? ?? 'started',
      summaryWritten: m.containsKey('summary'),
      summary: s == null
          ? null
          : ChatSummary(
              primaryError: PrimaryError.fromMap(s['primaryError']),
              score: score is int && score >= 0 && score <= 100 ? score : null,
              scoreReason: reason is String ? reason.trim() : null,
              savedPhrases: [
                if (phrases is List)
                  for (final phrase in phrases.whereType<String>())
                    if (phrase.trim().isNotEmpty) phrase.trim(),
              ],
              usedWords: [
                for (final w in (s['usedWords'] as List?) ?? const [])
                  UsedWord(
                    id: w['id'] as String,
                    italian: w['italian'] as String,
                    english: w['english'] as String? ?? '',
                  ),
              ],
              corrections: [
                for (final c in (s['corrections'] as List?) ?? const [])
                  Correction(
                    said: c['said'] as String,
                    better: c['better'] as String,
                    wordId: c['wordId'] as String?,
                  ),
              ],
            ),
    );
  }
}

/// Server calls for chat. The real one uses Cloud Functions callables and
/// reads the session document; tests use a fake.
abstract class ChatApi {
  /// Throws [ChatLimitReached] when a daily limit is reached.
  /// [continuesSessionId] names the dropped session this one goes on from,
  /// so the server counts both as one attempt at a scene.
  Future<ChatSessionInfo> createSession({
    required ChatMode mode,
    String? dayId,
    String? focusWordId,
    String? continuesSessionId,
  });

  /// Reports one of Gatto's replies for editor review. [messageIndex] is the
  /// bubble's position in the conversation; [text] is what was shown.
  Future<void> flagMessage({
    required String sessionId,
    required int messageIndex,
    required String text,
    String? note,
  });

  /// English translation of one of Gatto's lines (cached server-side).
  Future<String> translateLine({
    required String sessionId,
    required String text,
  });

  /// Emits null while the document does not exist.
  Stream<ChatSessionDoc?> watchSession(String sessionId);
}

class FirebaseChatApi implements ChatApi {
  FirebaseChatApi({
    required this._functions,
    required this._db,
    required this.uid,
  });

  final FirebaseFunctions _functions;
  final FirebaseFirestore _db;
  final String uid;

  @override
  Future<ChatSessionInfo> createSession({
    required ChatMode mode,
    String? dayId,
    String? focusWordId,
    String? continuesSessionId,
  }) async {
    try {
      final res = await _functions.httpsCallable('createChatSession').call({
        'mode': mode.name,
        'transport': 'push_to_talk',
        'dayId': ?dayId,
        'focusWordId': ?focusWordId,
        'continuesSessionId': ?continuesSessionId,
      });
      return ChatSessionInfo.fromMap(
        Map<String, dynamic>.from(res.data as Map),
      );
    } on FirebaseFunctionsException catch (e) {
      if (e.code == 'resource-exhausted') throw ChatLimitReached(e.message);
      rethrow;
    }
  }

  @override
  Future<void> flagMessage({
    required String sessionId,
    required int messageIndex,
    required String text,
    String? note,
  }) => _functions.httpsCallable('flagMessage').call({
    'sessionId': sessionId,
    'messageIndex': messageIndex,
    'text': text,
    'note': ?note,
  });

  @override
  Future<String> translateLine({
    required String sessionId,
    required String text,
  }) async {
    final res = await _functions.httpsCallable('translateLine').call({
      'sessionId': sessionId,
      'text': text,
    });
    return (res.data as Map)['translationEn'] as String;
  }

  @override
  Stream<ChatSessionDoc?> watchSession(String sessionId) => _db
      .collection('users')
      .doc(uid)
      .collection('chatSessions')
      .doc(sessionId)
      .snapshots()
      .map((s) => s.exists ? ChatSessionDoc.fromMap(s.data()!) : null);
}

/// Microphone permission, behind an interface so tests need no plugin.
abstract class MicPermission {
  /// Asks if needed; true when the microphone may be used.
  Future<bool> request();
}

class PermissionHandlerMic implements MicPermission {
  const PermissionHandlerMic();

  @override
  Future<bool> request() async {
    try {
      return (await Permission.microphone.request()).isGranted;
    } catch (_) {
      return false;
    }
  }
}
