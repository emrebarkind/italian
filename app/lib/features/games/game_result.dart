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
