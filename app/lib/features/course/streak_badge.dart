import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';

/// The streak as a small giallo pill that springs in.
class StreakBadge extends StatelessWidget {
  const StreakBadge({super.key, required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    return Semantics(
      label: '$days-day streak',
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: .6, end: 1),
        duration: GattoMotion.settle,
        curve: GattoMotion.spring,
        builder: (_, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: c.accent,
            borderRadius: BorderRadius.circular(GattoRadius.control),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(CupertinoIcons.flame_fill, size: 16, color: c.onAccent),
              const SizedBox(width: GattoSpace.xs),
              Text(
                '$days',
                style: TextStyle(
                  fontFamily: gattoDisplayFont,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: c.onAccent,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
