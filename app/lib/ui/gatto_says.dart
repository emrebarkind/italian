import 'package:material_ui/material_ui.dart';

import '../app/gatto_colors.dart';
import 'gatto_bubble.dart';
import 'gatto_stage.dart';

/// Gatto's word inside a list: a small portrait and a bubble. Screen readers
/// hear it as it appears.
class GattoSays extends StatelessWidget {
  const GattoSays(this.line, {super.key, this.portrait = true});

  final String line;

  /// False where Gatto is already beside the bubble.
  final bool portrait;

  @override
  Widget build(BuildContext context) {
    final bubble = Semantics(
      container: true,
      liveRegion: true,
      child: GattoBubble.text(line, fontSize: 15),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        if (portrait) ...[
          const GattoPortrait(size: 36),
          const SizedBox(width: GattoSpace.sm),
        ],
        Flexible(child: bubble),
      ],
    );
  }
}
