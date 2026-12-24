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
