import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../domain/content/models.dart';
import '../../ui/gatto_button.dart';

/// A small sheet for a story word that is not a marked vocabulary word but
/// has a gloss in the lesson: the day word with exactly this form, and/or
/// the lesson chunk it belongs to. Nothing here is translated on the
/// device; every line comes from approved content.
class GlossSheet extends StatelessWidget {
  const GlossSheet({
    super.key,
    required this.surface,
    required this.onAskGatto,
    this.word,
    this.chunk,
    this.onAddToCards,
    this.onSaveChunk,
  }) : assert(word != null || chunk != null);

  /// The word as it is written in the story.
  final String surface;

  /// The day word spelled exactly like [surface].
  final Word? word;

  /// The lesson chunk around the word (or one that uses it).
  final LessonPattern? chunk;
  final VoidCallback onAskGatto;
  final VoidCallback? onAddToCards;
  final VoidCallback? onSaveChunk;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final word = this.word;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          GattoSpace.xl,
          GattoSpace.sm,
          GattoSpace.xl,
          GattoSpace.page,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(surface, style: text.headlineMedium),
            if (word != null) ...[
              const SizedBox(height: GattoSpace.sm),
              Text(word.english, style: text.titleLarge),
            ],
            if (chunk != null) ...[
              const SizedBox(height: GattoSpace.lg),
              LessonChunkBlock(
                chunk: chunk!,
                onSave: onSaveChunk,
                primary: word == null,
              ),
            ],
            const SizedBox(height: GattoSpace.page),
            Row(
              children: [
                if (word != null && onAddToCards != null) ...[
                  Expanded(
                    child: GattoButton(
                      label: 'Add to cards',
                      onPressed: onAddToCards,
                    ),
                  ),
                  const SizedBox(width: GattoSpace.md),
                ],
                Expanded(
                  child: GattoButton(
                    label: 'Ask Gatto',
                    kind: GattoButtonKind.quiet,
                    onPressed: onAskGatto,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A lesson chunk (the Italian and its English) with "Save phrase".
class LessonChunkBlock extends StatelessWidget {
  const LessonChunkBlock({
    super.key,
    required this.chunk,
    this.onSave,
    this.primary = false,
  });

  final LessonPattern chunk;
  final VoidCallback? onSave;

  /// Cobalt when it is the sheet's one main action.
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    return Container(
      key: const ValueKey('lesson-chunk'),
      width: double.infinity,
      padding: const EdgeInsets.all(GattoSpace.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(GattoRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'In this phrase',
            style: text.bodySmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: GattoSpace.xs),
          Text(chunk.italian, style: text.titleMedium),
          Text(
            chunk.english,
            style: text.bodyLarge?.copyWith(color: c.textMuted),
          ),
          if (onSave != null) ...[
            const SizedBox(height: GattoSpace.md),
            GattoButton(
              label: 'Save phrase',
              icon: CupertinoIcons.bookmark,
              kind: primary ? GattoButtonKind.action : GattoButtonKind.ghost,
              onPressed: onSave,
            ),
          ],
        ],
      ),
    );
  }
}
