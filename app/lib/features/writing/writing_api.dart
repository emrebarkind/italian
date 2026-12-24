import 'package:cloud_functions/cloud_functions.dart';
import 'package:meta/meta.dart';

@immutable
class WritingCorrection {
  const WritingCorrection({
    required this.said,
    required this.better,
    required this.note,
  });
  final String said;
  final String better;
  final String note;
}

/// AI feedback on one weekly writing; each score is 0-4.
@immutable
class WritingFeedback {
  const WritingFeedback({
    required this.corrections,
    required this.rewrite,
    required this.scores,
  });
  final List<WritingCorrection> corrections;
  final String rewrite;
  final ({int task, int grammar, int vocabulary}) scores;

  /// The mean score on a 0..1 scale (writing skill evidence).
  double get score01 =>
      (scores.task + scores.grammar + scores.vocabulary) / 3 / 4;

  static WritingFeedback fromMap(Map<String, dynamic> m) {
    final s = Map<String, dynamic>.from(m['scores'] as Map);
    int n(String k) => (s[k] as num).toInt().clamp(0, 4);
    return WritingFeedback(
      corrections: [
        for (final c in (m['corrections'] as List?) ?? const [])
          WritingCorrection(
            said: (c as Map)['said'] as String,
            better: c['better'] as String,
            note: c['note'] as String? ?? '',
          ),
      ],
      rewrite: m['rewrite'] as String,
      scores: (
        task: n('task'),
        grammar: n('grammar'),
        vocabulary: n('vocabulary'),
      ),
    );
  }
}

/// The `writingFeedback` callable; tests use a fake.
abstract class WritingApi {
  Future<WritingFeedback> submit({
    required String text,
    required String prompt,
    required String cefr,
  });
}

class FirebaseWritingApi implements WritingApi {
  FirebaseWritingApi(this._functions);

  final FirebaseFunctions _functions;

  @override
  Future<WritingFeedback> submit({
    required String text,
    required String prompt,
    required String cefr,
  }) async {
    final res = await _functions.httpsCallable('writingFeedback').call({
      'text': text,
      'prompt': prompt,
      'cefr': cefr,
    });
    return WritingFeedback.fromMap(Map<String, dynamic>.from(res.data as Map));
  }
}
