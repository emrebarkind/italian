import 'package:material_ui/material_ui.dart';

import 'region_palette.dart';

const _display = 'Fraunces';
const _body = 'Inter';

ThemeData buildTheme(RegionPalette palette) {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: palette.accent,
        brightness: Brightness.light,
      ).copyWith(
        primary: palette.accent,
        onPrimary: palette.onAccent,
        primaryContainer: palette.accentSoft,
        onPrimaryContainer: AppColors.ink,
        surface: AppColors.paper,
        onSurface: AppColors.ink,
      );

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.paper,
    fontFamily: _body,
  );

  return base.copyWith(
    textTheme: base.textTheme
        .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink)
        .copyWith(
          displayLarge: base.textTheme.displayLarge?.copyWith(
            fontFamily: _display,
            color: AppColors.ink,
          ),
          displayMedium: base.textTheme.displayMedium?.copyWith(
            fontFamily: _display,
            color: AppColors.ink,
          ),
          displaySmall: base.textTheme.displaySmall?.copyWith(
            fontFamily: _display,
            color: AppColors.ink,
          ),
          headlineLarge: base.textTheme.headlineLarge?.copyWith(
            fontFamily: _display,
            color: AppColors.ink,
          ),
          headlineMedium: base.textTheme.headlineMedium?.copyWith(
            fontFamily: _display,
            color: AppColors.ink,
          ),
          headlineSmall: base.textTheme.headlineSmall?.copyWith(
            fontFamily: _display,
            color: AppColors.ink,
          ),
          titleLarge: base.textTheme.titleLarge?.copyWith(
            fontFamily: _display,
            color: AppColors.ink,
          ),
        ),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.paper,
      foregroundColor: AppColors.ink,
      elevation: 0,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.paper,
      indicatorColor: palette.accentSoft,
    ),
  );
}
