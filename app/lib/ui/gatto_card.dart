import 'package:material_ui/material_ui.dart';

import '../app/gatto_colors.dart';

/// A calm surface for one piece of content. No border, no shadow.
class GattoCard extends StatelessWidget {
  const GattoCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(GattoSpace.page),
    this.onStage = false,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  /// For cards that sit on the obsidian stage.
  final bool onStage;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final radius = BorderRadius.circular(GattoRadius.card);
    return Material(
      color: onStage ? Colors.white.withValues(alpha: 0.08) : c.surface,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
