import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'providers.dart';
import 'region_palette.dart';
import 'router.dart';
import 'theme.dart';

class ViaggioApp extends ConsumerStatefulWidget {
  const ViaggioApp({super.key, this.skipOnboarding = false});

  final bool skipOnboarding;

  @override
  ConsumerState<ViaggioApp> createState() => _ViaggioAppState();
}

class _ViaggioAppState extends ConsumerState<ViaggioApp> {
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
      title: 'Viaggio',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(RegionPalette.rome),
      routerConfig: _router,
    );
  }
}
