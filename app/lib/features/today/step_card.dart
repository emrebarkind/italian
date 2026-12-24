import 'package:material_ui/material_ui.dart';

import '../../app/region_palette.dart';
import '../../domain/progress/daily_flow.dart';

/// One of the steps of the day. Locked steps are faded; finished ones
/// show a check and are not opened again.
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
  final RegionPalette palette;
  final bool done;
  final bool unlocked;
  final VoidCallback onOpen;

  /// Overrides the default subtitle, e.g. to name the day's game type.
  final String? subtitle;

  static const _copy = {
    FlowStep.listen: (
      'Listen',
      "A short story with today's words",
      Icons.headphones_outlined,
    ),
    FlowStep.notice: (
      'Notice',
      "Spot today's grammar in the story",
      Icons.lightbulb_outline,
    ),
    FlowStep.say: (
      'Say',
      'Practise the words and patterns',
      Icons.extension_outlined,
    ),
    FlowStep.use: (
      'Use',
      'Talk it through with Gatto',
      Icons.chat_bubble_outline,
    ),
    FlowStep.keep: ('Keep', 'Lock it in with cards', Icons.style_outlined),
  };

  @override
  Widget build(BuildContext context) {
    final (title, defaultSubtitle, icon) = _copy[step]!;
    final subtitle = this.subtitle ?? defaultSubtitle;
    final text = Theme.of(context).textTheme;
    final enabled = unlocked && !done;
    final Widget trailing = done
        ? Icon(Icons.check_circle, color: palette.accent)
        : unlocked
        ? Icon(Icons.arrow_forward, color: palette.accent)
        : const Icon(Icons.lock_outline);
    return Opacity(
      opacity: unlocked ? 1 : .45,
      child: Material(
        color: done ? palette.accentSoft : Colors.white.withValues(alpha: .7),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: enabled
                ? palette.accent
                : AppColors.ink.withValues(alpha: .2),
            width: enabled ? 2 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: enabled ? onOpen : null,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(icon, color: palette.accent),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: text.titleMedium),
                      Text(subtitle, style: text.bodySmall),
                    ],
                  ),
                ),
                trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
