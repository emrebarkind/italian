import 'package:meta/meta.dart';

/// What a finished game reports back to the game screen.
@immutable
class GameResult {
  const GameResult({required this.introducedWordIds, required this.mistakes});

  /// Every word the game introduced (the day's new words).
  final List<String> introducedWordIds;

  /// Wrong picks per word id; words answered cleanly are absent.
  final Map<String, int> mistakes;
}

/// Share of the introduced words answered without a mistake (reading
/// evidence), or null when the game introduced none.
double? gameAccuracy(GameResult r) {
  final words = r.introducedWordIds.toSet();
  if (words.isEmpty) return null;
  final missed = words.where((id) => (r.mistakes[id] ?? 0) > 0).length;
  return (words.length - missed) / words.length;
}
