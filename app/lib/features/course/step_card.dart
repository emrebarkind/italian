import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../domain/progress/daily_flow.dart';

/// One step of a lesson: a round icon and a label. Done steps are giallo
/// with a check and open again; the next one stands out in the text colour
/// (cobalt belongs to the screen's one button); later ones wait.
class StepCard extends StatelessWidget {
  const StepCard({
    super.key,
    required this.step,
    required this.done,
    required this.unlocked,
    required this.onOpen,
    this.labelBeside = false,
  });

  /// A lesson step; the scene ([FlowStep.use]) is not one.
  final FlowStep step;
  final bool done;
  final bool unlocked;
  final VoidCallback onOpen;

  /// Puts the label next to the icon instead of under it.
  final bool labelBeside;

  /// The box the icon sits in, whatever its state.
  static const double nodeSize = 52;

  static const _copy = {
    FlowStep.listen: (
      'Listen',
      "A short story with today's words",
      CupertinoIcons.headphones,
    ),
    FlowStep.notice: (
      'Notice',
      "Spot today's grammar in the story",
      CupertinoIcons.lightbulb,
    ),
    FlowStep.say: (
      'Say',
      'Practise the words and patterns',
      CupertinoIcons.textformat_abc,
    ),
    FlowStep.keep: (
      'Keep',
      'Lock it in with cards',
      CupertinoIcons.rectangle_on_rectangle_angled,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final (title, description, icon) = _copy[step]!;
    final c = GattoColors.of(context);
    final enabled = unlocked || done;
    final next = unlocked && !done;
    final (Color bg, Color fg) = done
        ? (c.accent, c.onAccent)
        : next
        ? (c.text, c.ground)
        : (c.surfaceMuted, c.textMuted);
    final node = SizedBox.square(
      dimension: nodeSize,
      child: Center(
        child: AnimatedContainer(
          duration: GattoMotion.settle,
          curve: Curves.easeOutCubic,
          width: next ? nodeSize : 44,
          height: next ? nodeSize : 44,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Icon(
            done ? CupertinoIcons.check_mark : icon,
            size: next ? 24 : 20,
            color: fg,
          ),
        ),
      ),
    );
    final label = Text(
      title,
      style: TextStyle(
        fontSize: 13,
        fontWeight: next ? FontWeight.w700 : FontWeight.w500,
        color: enabled ? c.text : c.textMuted,
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: '$title. $description${done ? '. Done' : ''}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                onOpen();
              }
            : null,
        child: ExcludeSemantics(
          child: labelBeside
              ? Row(
                  children: [
                    node,
                    const SizedBox(width: GattoSpace.md),
                    Expanded(child: label),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [node, const SizedBox(height: 6), label],
                ),
        ),
      ),
    );
  }
}
