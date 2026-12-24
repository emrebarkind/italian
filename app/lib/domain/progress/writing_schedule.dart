/// Days between weekly writings.
const int writingIntervalDays = 7;

/// Fewest and most sentences a weekly writing may have (the server checks
/// the same).
const int minWritingSentences = 3;
const int maxWritingSentences = 5;

/// Longest weekly writing, in characters (the server checks the same).
const int maxWritingChars = 600;

/// Whether the weekly writing is due: never written, or at least seven
/// calendar days since the last one. Compares local calendar dates (UTC
/// midnights), so hours and DST changes never shift the count.
bool isWritingDue(DateTime? lastWritingLocal, DateTime todayLocal) {
  if (lastWritingLocal == null) return true;
  DateTime day(DateTime d) => DateTime.utc(d.year, d.month, d.day);
  final days = day(todayLocal).difference(day(lastWritingLocal)).inDays;
  return days >= writingIntervalDays;
}

/// Sentences: runs of text ended by `.`, `!`, `?` or `…` (or the end).
/// Mirrors `countSentences` in functions/src/writing/writingFeedback.ts.
int countSentences(String text) =>
    text.split(RegExp(r'[.!?…]+')).where((s) => s.trim().isNotEmpty).length;
