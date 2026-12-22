import 'package:material_ui/material_ui.dart';

import '../../app/region_palette.dart';

/// Terracotta stamp that pops in when the streak is shown.
class StreakBadge extends StatelessWidget {
  const StreakBadge({super.key, required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: .6, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.elasticOut,
      builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
        decoration: BoxDecoration(
          color: RegionPalette.rome.accent,
          borderRadius: BorderRadius.circular(40),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.local_fire_department,
              color: RegionPalette.rome.onAccent,
            ),
            const SizedBox(width: 8),
            Text(
              '$days-day streak',
              style: text.titleLarge?.copyWith(
                color: RegionPalette.rome.onAccent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
