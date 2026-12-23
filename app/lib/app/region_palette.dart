import 'dart:ui' show Color;

/// Core brand colors shared by every region.
abstract final class AppColors {
  static const paper = Color(0xFFF6EFE3);
  static const ink = Color(0xFF3B2A20);

  /// Gatto's fur: the brand yellow, taken from the logo.
  static const gattoYellow = Color(0xFFFBD341);

  /// The shaded side of Gatto and the bottom edge of yellow buttons.
  static const gattoYellowDeep = Color(0xFFE0A92B);

  /// A soft wash of [gattoYellow]: speech bubbles and selected rows.
  static const gattoYellowSoft = Color(0xFFFFF3BF);

  /// The near-black of the wordmark and of Gatto's eyes.
  static const gattoInk = Color(0xFF1E1A16);

  /// Gatto's nose; also the "wrong" and error colour.
  static const gattoNose = Color(0xFFDE6B4A);

  /// Text and line art drawn on [gattoYellow].
  static const onGattoYellow = gattoInk;
}

/// Accent colors for one region of Italy.
class RegionPalette {
  const RegionPalette({
    required this.accent,
    required this.accentSoft,
    required this.onAccent,
  });

  final Color accent;
  final Color accentSoft;
  final Color onAccent;

  static const _light = Color(0xFFFFFFFF);
  static const _dark = AppColors.ink;

  /// The Gatto brand, for screens that do not belong to a region.
  static const brand = RegionPalette(
    accent: AppColors.gattoYellow,
    accentSoft: Color(0xFFFCEFB4),
    onAccent: AppColors.onGattoYellow,
  );

  static const rome = RegionPalette(
    accent: Color(0xFFC0583A),
    accentSoft: Color(0xFFF1D5CB),
    onAccent: _light,
  );

  static const _byId = <String, RegionPalette>{
    'rome': rome,
    'tuscany': RegionPalette(
      accent: Color(0xFF6B7B3A),
      accentSoft: Color(0xFFDDE2C6),
      onAccent: _light,
    ),
    'milan': RegionPalette(
      accent: Color(0xFF2F4858),
      accentSoft: Color(0xFFCCD8DF),
      onAccent: _light,
    ),
    'venice': RegionPalette(
      accent: Color(0xFF2E7D9A),
      accentSoft: Color(0xFFCBE3EC),
      onAccent: _light,
    ),
    'naples': RegionPalette(
      accent: Color(0xFFE2B33C),
      accentSoft: Color(0xFFF7E8BE),
      onAccent: _dark,
    ),
    'puglia': RegionPalette(
      accent: Color(0xFFB9A06A),
      accentSoft: Color(0xFFEBE2CB),
      onAccent: _dark,
    ),
    'sicily': RegionPalette(
      accent: Color(0xFFD9822B),
      accentSoft: Color(0xFFF4D9B9),
      onAccent: _dark,
    ),
    'sardinia': RegionPalette(
      accent: Color(0xFF3E8E7E),
      accentSoft: Color(0xFFCDE5DF),
      onAccent: _light,
    ),
  };

  /// Palette for [regionId]; unknown ids fall back to Rome.
  static RegionPalette of(String regionId) => _byId[regionId] ?? rome;
}
