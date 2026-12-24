import 'package:material_ui/material_ui.dart';

import '../../app/region_palette.dart';

/// A unit stamp, earned by finishing a unit; greyed out until earned.
class RegionStamp extends StatelessWidget {
  const RegionStamp({
    super.key,
    required this.regionId,
    required this.label,
    required this.earned,
    this.size = 96,
  });

  final String regionId;
  final String label;
  final bool earned;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = earned
        ? RegionPalette.of(regionId).accent
        : Theme.of(context).disabledColor;
    final text = Theme.of(context).textTheme;
    return Semantics(
      label: earned ? '$label stamp earned' : '$label stamp locked',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Transform.rotate(
            key: ValueKey(
              earned ? '$regionId-stamp' : 'stamp-locked-$regionId',
            ),
            angle: earned ? -0.12 : 0,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 4),
              ),
              alignment: Alignment.center,
              child: Icon(
                earned ? Icons.verified : Icons.lock_outline,
                color: color,
                size: size * .45,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(label, style: text.labelLarge?.copyWith(color: color)),
        ],
      ),
    );
  }
}
