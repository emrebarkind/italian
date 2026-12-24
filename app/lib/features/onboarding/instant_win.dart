import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../ui/gatto_stage.dart';
import '../gatto/gatto_mood.dart';
import 'onboarding_script.dart';

/// The end of the onboarding first-words scene: a win, the phrases the learner
/// used, and one way forward. [onContinue] is the hook the paywall will
/// take over; today onboarding saves the profile and opens Course.
class InstantWin extends StatelessWidget {
  const InstantWin({
    super.key,
    required this.phrases,
    required this.onContinue,
    this.completed = true,
    this.busy = false,
  });

  final List<String> phrases;
  final VoidCallback onContinue;

  /// False when the time ran out before the last turn.
  final bool completed;

  /// Disables Continue, e.g. while the profile is saving.
  final bool busy;

  String get _headline {
    if (phrases.isNotEmpty) {
      final hero = phrases.last.replaceFirst(RegExp(r'[.!?]+$'), '');
      return 'You said "$hero" — in Italian!';
    }
    if (completed) return winLine.text;
    return "Time's up! You'll nail it next time.";
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final c = GattoColors.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return ColoredBox(
      color: c.stage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Gatto springs up: the one orchestrated moment of the win.
          Expanded(
            flex: 5,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.82, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.elasticOut,
              builder: (_, v, child) => Transform.scale(
                scale: v,
                alignment: Alignment.bottomCenter,
                child: child,
              ),
              child: const GattoStage(
                mood: GattoMood.happy,
                roundBottom: false,
                scrim: false,
              ),
            ),
          ),
          Expanded(
            flex: 6,
            child: Container(
              decoration: BoxDecoration(
                color: c.ground,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(GattoRadius.stage),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        GattoSpace.page,
                        GattoSpace.xl + 4,
                        GattoSpace.page,
                        GattoSpace.md,
                      ),
                      children: [
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: c.accent,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              phrases.isEmpty ? 'Nice try' : 'Bravo',
                              style: TextStyle(
                                fontFamily: gattoDisplayFont,
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: c.onAccent,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: GattoSpace.md),
                        Text(_headline, style: text.headlineMedium),
                        if (phrases.isNotEmpty) ...[
                          const SizedBox(height: GattoSpace.xl),
                          Text(
                            'Phrases you used',
                            style: text.bodyMedium?.copyWith(
                              color: c.textMuted,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: GattoSpace.sm),
                          for (var i = 0; i < phrases.length; i++)
                            _Phrase(phrases[i], index: i),
                        ],
                      ],
                    ),
                  ),
                  // Pinned, so the way forward is always in reach.
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      GattoSpace.page,
                      GattoSpace.sm,
                      GattoSpace.page,
                      GattoSpace.lg + bottom,
                    ),
                    child: FilledButton(
                      key: const ValueKey('win-continue'),
                      onPressed: busy ? null : onContinue,
                      child: const Text('Continue'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One phrase, sliding in after the one before it.
class _Phrase extends StatelessWidget {
  const _Phrase(this.phrase, {required this.index});

  final String phrase;
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + index * 140),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - v)),
          child: child,
        ),
      ),
      child: Container(
        margin: const EdgeInsets.only(bottom: GattoSpace.sm),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(GattoRadius.control),
        ),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: c.accent,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.check_rounded, size: 18, color: c.onAccent),
            ),
            const SizedBox(width: GattoSpace.md),
            Expanded(
              child: Text(
                phrase,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
