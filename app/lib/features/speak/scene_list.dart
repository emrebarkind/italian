import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../app/providers.dart';
import '../../domain/progress/daily_flow.dart';
import '../../domain/progress/scene_access.dart';
import '../../ui/gatto_button.dart';
import '../../ui/gatto_says.dart';

/// "In the neighbourhood": the scenes, or Gatto's word while they load or
/// when they cannot.
class SceneSection extends StatelessWidget {
  const SceneSection({super.key, required this.scenes, required this.onRetry});

  final AsyncValue<List<CourseScene>> scenes;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: Text(
          'In the neighbourhood',
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      const SizedBox(height: GattoSpace.md),
      ...switch (scenes) {
        AsyncData(:final value) => [_SceneRows(value)],
        AsyncError() => [
          const GattoSays(
            "I can't find our scenes right now. Check your connection.",
          ),
          const SizedBox(height: GattoSpace.md),
          GattoButton(
            key: const ValueKey('scenes-retry'),
            label: 'Try again',
            kind: GattoButtonKind.quiet,
            onPressed: onRetry,
          ),
        ],
        _ => const [
          GattoSays(
            "One moment, I'm looking for our scenes.",
            key: ValueKey('scenes-loading'),
          ),
        ],
      },
    ],
  );
}

class _SceneRows extends ConsumerStatefulWidget {
  const _SceneRows(this.scenes);

  final List<CourseScene> scenes;

  @override
  ConsumerState<_SceneRows> createState() => _SceneRowsState();
}

class _SceneRowsState extends ConsumerState<_SceneRows> {
  /// The locked scene the learner tapped; Gatto suggests its lesson.
  String? _asked;
  final _suggestion = GlobalKey();

  void _open(CourseScene scene) {
    HapticFeedback.selectionClick();
    if (scene.access == SceneAccess.locked) {
      setState(() => _asked = _asked == scene.dayId ? null : scene.dayId);
      if (_asked != null) _showSuggestion();
      return;
    }
    if (scene.access == SceneAccess.fresh) {
      ref.read(flowTrackerProvider).stepStarted(scene.dayId, FlowStep.use);
    }
    context.push('/day/${scene.dayId}/chat');
  }

  /// What just opened may be below the edge.
  void _showSuggestion() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final opened = _suggestion.currentContext;
    if (opened == null || !opened.mounted) return;
    Scrollable.ensureVisible(
      opened,
      duration: GattoMotion.quick,
      curve: Curves.easeOutCubic,
      alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, scene) in widget.scenes.indexed) ...[
        if (i > 0) const SizedBox(height: GattoSpace.sm),
        _SceneRow(
          key: ValueKey('scene-${scene.dayId}'),
          scene: scene,
          onTap: () => _open(scene),
        ),
        if (scene.access == SceneAccess.locked && scene.dayId == _asked)
          Padding(
            key: _suggestion,
            padding: const EdgeInsets.symmetric(vertical: GattoSpace.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GattoSays(
                  "Let's do lesson ${scene.stop.number} first. "
                  'Then this one opens.',
                ),
                const SizedBox(height: GattoSpace.md),
                GattoButton(
                  key: const ValueKey('scene-to-course'),
                  label: 'Go to Course',
                  kind: GattoButtonKind.quiet,
                  onPressed: () => context.go('/course'),
                ),
              ],
            ),
          ),
      ],
    ],
  );
}

/// One scene: its stop's theme and whether it can be played.
class _SceneRow extends StatelessWidget {
  const _SceneRow({super.key, required this.scene, required this.onTap});

  final CourseScene scene;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    final theme = scene.stop.theme;
    final number = scene.stop.number;
    final locked = scene.access == SceneAccess.locked;
    final (String state, String spoken) = switch (scene.access) {
      SceneAccess.fresh => ('New', 'new'),
      SceneAccess.played => ('Play again', 'play again'),
      SceneAccess.locked => (
        'After lesson $number',
        'locked, after lesson $number',
      ),
    };
    final stateStyle = text.bodySmall?.copyWith(fontWeight: FontWeight.w600);

    return Semantics(
      container: true,
      button: true,
      label: '$theme, $spoken',
      onTap: onTap,
      child: GestureDetector(
        excludeFromSemantics: true,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ExcludeSemantics(
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(
              horizontal: GattoSpace.lg,
              vertical: GattoSpace.md,
            ),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(GattoRadius.control),
            ),
            child: Row(
              children: [
                Expanded(
                  // The state moves under a long theme.
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: GattoSpace.md,
                    runSpacing: GattoSpace.xs,
                    children: [
                      Text(
                        theme,
                        style: text.titleMedium?.copyWith(
                          color: locked ? c.textMuted : c.text,
                        ),
                      ),
                      if (scene.access == SceneAccess.fresh)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: c.accent,
                            borderRadius: BorderRadius.circular(
                              GattoRadius.control,
                            ),
                          ),
                          child: Text(
                            state,
                            style: stateStyle?.copyWith(color: c.onAccent),
                          ),
                        )
                      else
                        Text(state, style: stateStyle),
                    ],
                  ),
                ),
                const SizedBox(width: GattoSpace.md),
                Icon(
                  locked
                      ? CupertinoIcons.lock_fill
                      : CupertinoIcons.chevron_right,
                  size: 18,
                  color: c.textMuted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
