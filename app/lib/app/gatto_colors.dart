import 'package:material_ui/material_ui.dart';

/// Gatto's semantic colour tokens. Screens read roles, never hex values, so
/// light and dark are one token swap.
///
/// Roles: a clean neutral ground, one owned accent (Giallo, for Gatto's
/// world and progress), one action colour (Cobalt, for the single thing to
/// tap), and the Obsidian stage where Gatto and the characters live.
@immutable
class GattoColors extends ThemeExtension<GattoColors> {
  const GattoColors({
    required this.ground,
    required this.surface,
    required this.surfaceMuted,
    required this.text,
    required this.textMuted,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.action,
    required this.onAction,
    required this.stage,
    required this.onStage,
    required this.onStageMuted,
    required this.success,
    required this.danger,
  });

  /// Page background.
  final Color ground;

  /// Cards and rows on [ground].
  final Color surface;

  /// Tracks, wells, pressed rows.
  final Color surfaceMuted;
  final Color text;
  final Color textMuted;
  final Color line;

  /// Giallo: Gatto's colour. Progress, streaks, highlights. Never a CTA.
  final Color accent;
  final Color onAccent;

  /// Cobalt: the one primary action on a screen.
  final Color action;
  final Color onAction;

  /// Obsidian: the stage behind Gatto and the characters, in both modes.
  final Color stage;
  final Color onStage;
  final Color onStageMuted;

  /// Feedback only.
  final Color success;
  final Color danger;

  static const giallo = Color(0xFFFFD60A);
  static const obsidian = Color(0xFF101C23);

  static const light = GattoColors(
    ground: Color(0xFFFFFFFF),
    surface: Color(0xFFF4F5F7),
    surfaceMuted: Color(0xFFE9ECEF),
    text: obsidian,
    textMuted: Color(0xFF5C6770),
    line: Color(0xFFE3E6EA),
    accent: giallo,
    onAccent: obsidian,
    action: Color(0xFF1F4BE0),
    onAction: Color(0xFFFFFFFF),
    stage: obsidian,
    onStage: Color(0xFFFFFFFF),
    onStageMuted: Color(0xFFA9B4BC),
    success: Color(0xFF1F8A4C),
    danger: Color(0xFFD7372B),
  );

  static const dark = GattoColors(
    ground: Color(0xFF0A1217),
    surface: Color(0xFF17232B),
    surfaceMuted: Color(0xFF203039),
    text: Color(0xFFF4F6F8),
    textMuted: Color(0xFF9AA7B0),
    line: Color(0xFF27353E),
    accent: giallo,
    onAccent: obsidian,
    action: Color(0xFF3D66F5),
    onAction: Color(0xFFFFFFFF),
    stage: obsidian,
    onStage: Color(0xFFFFFFFF),
    onStageMuted: Color(0xFFA9B4BC),
    success: Color(0xFF35B36B),
    danger: Color(0xFFFF6B5E),
  );

  /// The tokens for [context]; light when no theme provides them.
  static GattoColors of(BuildContext context) =>
      Theme.of(context).extension<GattoColors>() ?? light;

  @override
  GattoColors copyWith() => this;

  @override
  GattoColors lerp(GattoColors? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return GattoColors(
      ground: c(ground, other.ground),
      surface: c(surface, other.surface),
      surfaceMuted: c(surfaceMuted, other.surfaceMuted),
      text: c(text, other.text),
      textMuted: c(textMuted, other.textMuted),
      line: c(line, other.line),
      accent: c(accent, other.accent),
      onAccent: c(onAccent, other.onAccent),
      action: c(action, other.action),
      onAction: c(onAction, other.onAction),
      stage: c(stage, other.stage),
      onStage: c(onStage, other.onStage),
      onStageMuted: c(onStageMuted, other.onStageMuted),
      success: c(success, other.success),
      danger: c(danger, other.danger),
    );
  }
}

/// One spacing scale (steps of 4) and one radius scale.
abstract final class GattoSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const page = 20.0;
}

abstract final class GattoRadius {
  static const control = 18.0;
  static const card = 24.0;
  static const stage = 36.0;
}

/// Looping motion (breathing, voice dots). Widget tests switch it off so
/// `pumpAndSettle` can finish; one-shot springs always run.
abstract final class GattoMotion {
  static bool loops = true;
  static const spring = Curves.easeOutBack;
  static const quick = Duration(milliseconds: 220);
  static const settle = Duration(milliseconds: 420);
}

/// The display face. Body text is Inter (the theme default).
const gattoDisplayFont = 'PlusJakartaSans';
