import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../app/region_palette.dart';
import '../../domain/progress/daily_flow.dart';

/// One step of the day, as a node on today's path: a round icon and a
/// label. Done steps turn giallo with a check, the next one is cobalt,
/// locked ones are faded. Finished steps are not opened again.
class StepCard extends StatelessWidget {
  const StepCard({
    super.key,
    required this.step,
    required this.palette,
    required this.done,
    required this.unlocked,
    required this.onOpen,
    this.subtitle,
  });

  final FlowStep step;

  /// Kept for callers; regions no longer recolour the interface.
  final RegionPalette palette;
  final bool done;
  final bool unlocked;
  final VoidCallback onOpen;

  /// Overrides the default subtitle, e.g. to name the day's game type.
  final String? subtitle;

  static const copy = {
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
    FlowStep.use: ('Use', 'Talk it through with Gatto', CupertinoIcons.mic),
    FlowStep.keep: (
      'Keep',
      'Lock it in with cards',
      CupertinoIcons.rectangle_on_rectangle_angled,
    ),
  };

  /// The line that describes this step under today's path.
  String get description => subtitle ?? copy[step]!.$2;

  @override
  Widget build(BuildContext context) {
    final (title, _, icon) = copy[step]!;
    final c = GattoColors.of(context);
    final enabled = unlocked && !done;
    final (Color bg, Color fg) = done
        ? (c.accent, c.onAccent)
        : enabled
        ? (c.action, c.onAction)
        : (c.surface, c.textMuted);
    return Semantics(
      button: true,
      enabled: enabled,
      label: '$title. $description',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                onOpen();
              }
            : null,
        child: ExcludeSemantics(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: GattoMotion.settle,
                // No overshoot here: it would push the margin below zero.
                curve: Curves.easeOutCubic,
                width: enabled ? 52 : 44,
                height: enabled ? 52 : 44,
                margin: EdgeInsets.symmetric(vertical: enabled ? 0 : 4),
                decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                child: Icon(
                  done ? CupertinoIcons.check_mark : icon,
                  size: enabled ? 24 : 20,
                  color: fg,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: enabled ? FontWeight.w700 : FontWeight.w500,
                  color: unlocked ? c.text : c.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
