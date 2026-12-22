import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'region_palette.dart';
import 'router.dart';
import 'theme.dart';

class ViaggioApp extends StatefulWidget {
  const ViaggioApp({super.key, this.skipOnboarding = false});

  final bool skipOnboarding;

  @override
  State<ViaggioApp> createState() => _ViaggioAppState();
}

class _ViaggioAppState extends State<ViaggioApp> {
  late final GoRouter _router =
      buildRouter(skipOnboarding: widget.skipOnboarding);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Viaggio',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(RegionPalette.rome),
      routerConfig: _router,
    );
  }
}
