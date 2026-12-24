import 'package:flutter_test/flutter_test.dart';
import 'package:viaggio/features/chat/chat_api.dart';
import 'package:viaggio/features/chat/chat_transport.dart';

void main() {
  test('reads the callable limit and keeps it when switching to text', () {
    const data = {
      'sessionId': 's1',
      'conversationToken': 'token',
      'dynamicVariables': {},
    };
    expect(ChatSessionInfo.fromMap(data).maxCallSeconds, 300);
    final info = ChatSessionInfo.fromMap({...data, 'maxCallSeconds': 180});
    expect(info.withVoice(false).maxCallSeconds, 180);
  });

  test('push-to-talk sessions come without a live-call token', () {
    final info = ChatSessionInfo.fromMap({
      'sessionId': 's1',
      'conversationToken': null,
      'dynamicVariables': {},
    });
    expect(info.conversationToken, '');
  });

  test('reads feedback without breaking legacy or malformed summaries', () {
    ChatSummary parse(Map<String, dynamic> summary) =>
        ChatSessionDoc.fromMap({'status': 'ended', 'summary': summary})
            .summary!;
    final scored = parse({
      'score': 95,
      'scoreReason': 'Great job!',
      'savedPhrases': [' Ciao ', 42, '', 'Grazie'],
    });
    expect(scored.score, 95);
    expect(scored.scoreReason, 'Great job!');
    expect(scored.savedPhrases, ['Ciao', 'Grazie']);
    for (final data in [
      <String, dynamic>{},
      {'score': '95', 'scoreReason': 3, 'savedPhrases': false},
      {'score': 101},
    ]) {
      final legacy = parse(data);
      expect(legacy.score, isNull);
      expect(legacy.scoreReason, isNull);
      expect(legacy.savedPhrases, isEmpty);
    }
  });

  test('reads the primary error; incomplete ones read as none', () {
    ChatSummary parse(Map<String, dynamic> summary) =>
        ChatSessionDoc.fromMap({'status': 'ended', 'summary': summary})
            .summary!;
    final s = parse({
      'primaryError': {
        'span': 'la conta',
        'corrected': 'il conto',
        'didYouMean': 'Vorrei il conto?',
        'reasonEn': 'The bill is "il conto".',
      },
    });
    expect(s.primaryError?.didYouMean, 'Vorrei il conto?');
    expect(s.primaryError?.span, 'la conta');
    expect(s.primaryError?.reasonEn, 'The bill is "il conto".');
    expect(parse({}).primaryError, isNull);
    expect(
      parse({
        'primaryError': {'span': 'x'},
      }).primaryError,
      isNull,
    );
    expect(parse({'primaryError': null}).primaryError, isNull);
  });
}
