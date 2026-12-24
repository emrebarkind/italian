import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'providers.dart';
import 'region_palette.dart';
import 'router.dart';
import 'theme.dart';

class GattoApp extends ConsumerStatefulWidget {
  const GattoApp({super.key, this.skipOnboarding = false});

  final bool skipOnboarding;

  @override
  ConsumerState<GattoApp> createState() => _GattoAppState();
}

class _GattoAppState extends ConsumerState<GattoApp> {
  late final GoRouter _router = buildRouter(
    skipOnboarding: widget.skipOnboarding,
    ref: ref,
  );

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Re-run the router redirect when the saved-profile state changes.
    ref.listen(hasProfileProvider, (_, _) => _router.refresh());
    return MaterialApp.router(
      title: 'Gatto',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(RegionPalette.rome),
      darkTheme: buildTheme(RegionPalette.rome, brightness: Brightness.dark),
      // Light only until every screen reads GattoColors instead of AppColors.
      themeMode: ThemeMode.light,
      routerConfig: _router,
    );
  }
}
