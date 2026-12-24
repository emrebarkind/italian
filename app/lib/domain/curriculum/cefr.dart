/// CEFR levels Gatto teaches and measures, A0 (complete beginner) to B2.
enum Cefr {
  a0,
  a1,
  a2,
  b1,
  b2;

  /// 'A0', 'A1', ...
  String get label => name.toUpperCase();
}

/// The level of a learner at [current] once they pass the [passed] level
/// exam: the one above it (B2 is the highest), and never lower than
/// [current]. Stored form (`a1`); an unknown [current] counts as A0.
String levelAfterPassing(Cefr passed, String current) {
  final now = Cefr.values.asNameMap()[current.toLowerCase()] ?? Cefr.a0;
  final next = passed == Cefr.values.last
      ? passed
      : Cefr.values[passed.index + 1];
  return (next.index > now.index ? next : now).name;
}
