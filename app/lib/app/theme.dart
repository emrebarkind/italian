import 'package:material_ui/material_ui.dart';

import 'gatto_colors.dart';
import 'region_palette.dart';

const _display = gattoDisplayFont;
const _body = 'Inter';

/// The Gatto theme. Every colour comes from [GattoColors]; dark mode is the
/// same theme built from the dark tokens.
///
/// [palette] is kept for callers that still pass a region; regions no
/// longer recolour the interface, so it is ignored.
ThemeData buildTheme(
  RegionPalette palette, {
  Brightness brightness = Brightness.light,
}) {
  final c = brightness == Brightness.dark
      ? GattoColors.dark
      : GattoColors.light;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: c.action,
        brightness: brightness,
      ).copyWith(
        primary: c.action,
        onPrimary: c.onAction,
        primaryContainer: c.surface,
        onPrimaryContainer: c.text,
        secondary: c.accent,
        onSecondary: c.onAccent,
        secondaryContainer: c.accent,
        onSecondaryContainer: c.onAccent,
        surface: c.ground,
        onSurface: c.text,
        onSurfaceVariant: c.textMuted,
        surfaceContainerLow: c.surface,
        surfaceContainer: c.surface,
        surfaceContainerHigh: c.surfaceMuted,
        surfaceContainerHighest: c.surfaceMuted,
        outline: c.line,
        outlineVariant: c.line,
        error: c.danger,
      );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.ground,
    fontFamily: _body,
    extensions: [c],
  );

  TextStyle? display(TextStyle? s, FontWeight w, double tracking) =>
      s?.copyWith(
        fontFamily: _display,
        fontWeight: w,
        letterSpacing: tracking,
        color: c.text,
      );
  final t = base.textTheme.apply(bodyColor: c.text, displayColor: c.text);
  final text = t.copyWith(
    displayLarge: display(t.displayLarge, FontWeight.w800, -1.5),
    displayMedium: display(t.displayMedium, FontWeight.w800, -1.2),
    displaySmall: display(t.displaySmall, FontWeight.w800, -1),
    headlineLarge: display(t.headlineLarge, FontWeight.w800, -0.8),
    headlineMedium: display(t.headlineMedium, FontWeight.w800, -0.6),
    headlineSmall: display(t.headlineSmall, FontWeight.w700, -0.4),
    titleLarge: display(t.titleLarge, FontWeight.w700, -0.3),
    titleMedium: display(t.titleMedium, FontWeight.w700, -0.1),
    bodyLarge: t.bodyLarge?.copyWith(fontSize: 17, height: 1.4),
    bodyMedium: t.bodyMedium?.copyWith(fontSize: 15, height: 1.4),
    bodySmall: t.bodySmall?.copyWith(fontSize: 13, color: c.textMuted),
  );

  const label = TextStyle(
    fontFamily: _display,
    fontSize: 17,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.1,
  );
  final shape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(GattoRadius.control),
  );
  const minSize = Size(64, 54);

  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarTheme(
      backgroundColor: c.ground,
      foregroundColor: c.text,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: text.titleMedium?.copyWith(fontSize: 17),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: c.action,
        foregroundColor: c.onAction,
        disabledBackgroundColor: c.surfaceMuted,
        disabledForegroundColor: c.textMuted,
        minimumSize: minSize,
        shape: shape,
        textStyle: label,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: c.text,
        backgroundColor: c.surface,
        minimumSize: minSize,
        shape: shape,
        side: BorderSide.none,
        textStyle: label,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: c.action,
        minimumSize: const Size(44, 44),
        textStyle: label.copyWith(fontSize: 16),
      ),
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(GattoRadius.card),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: c.surface,
      selectedColor: c.accent,
      side: BorderSide.none,
      shape: const StadiumBorder(),
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      labelStyle: TextStyle(
        fontFamily: _body,
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: c.text,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(GattoRadius.control),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(GattoRadius.control),
        borderSide: BorderSide(color: c.action, width: 2),
      ),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.accent,
      linearTrackColor: c.surfaceMuted,
      circularTrackColor: c.surfaceMuted,
    ),
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    listTileTheme: ListTileThemeData(iconColor: c.textMuted),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.ground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(GattoRadius.card),
        ),
      ),
    ),
  );
}
