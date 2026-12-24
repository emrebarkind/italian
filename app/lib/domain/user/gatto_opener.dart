/// The line Gatto opens the day with (spec §5): a recent mistake to try
/// again, else today's grammar, else a plain hello.
String gattoOpener({
  required String name,
  ({String said, String better})? lastMistake,
  String? todayGrammar,
}) {
  if (lastMistake != null) {
    return 'Ciao $name! Last time you said "${lastMistake.said}". '
        'Let\'s try "${lastMistake.better}" again today.';
  }
  if (todayGrammar != null && todayGrammar.trim().isNotEmpty) {
    return 'Ciao $name! Today we look at ${todayGrammar.trim()}.';
  }
  return 'Ciao $name! Pronto?';
}
