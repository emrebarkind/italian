import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoIcons;
import 'package:material_ui/material_ui.dart';

import '../../app/gatto_colors.dart';
import '../../domain/content/models.dart';
import '../../ui/gatto_button.dart';
import 'gloss_sheet.dart';

/// Bottom sheet for a tapped vocabulary word of the day.
class WordSheet extends StatelessWidget {
  const WordSheet({
    super.key,
    required this.word,
    required this.onAddToCards,
    required this.onAskGatto,
    this.onPlayAudio,
    this.chunk,
    this.onSaveChunk,
  });

  final Word word;
  final VoidCallback onAddToCards;
  final VoidCallback onAskGatto;

  /// Null when the word has no recording.
  final VoidCallback? onPlayAudio;

  /// The lesson chunk the word sits in, in the story; null when none.
  final LessonPattern? chunk;
  final VoidCallback? onSaveChunk;

  @override
  Widget build(BuildContext context) {
    final c = GattoColors.of(context);
    final text = Theme.of(context).textTheme;
    final shown = word.article == null
        ? word.italian
        : '${word.article} ${word.italian}';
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
            Row(
              children: [
                Expanded(child: Text(shown, style: text.headlineMedium)),
                if (onPlayAudio != null)
                  IconButton(
                    tooltip: 'Play pronunciation',
                    onPressed: onPlayAudio,
                    constraints: const BoxConstraints(
                      minWidth: 44,
                      minHeight: 44,
                    ),
                    icon: Icon(CupertinoIcons.speaker_2, color: c.text),
                  ),
              ],
            ),
            Text(
              word.ipa,
              style: text.bodyMedium?.copyWith(color: c.textMuted),
            ),
            const SizedBox(height: GattoSpace.md),
            Text(word.english, style: text.titleLarge),
            Text(
              word.partOfSpeech,
              style: text.bodySmall?.copyWith(fontStyle: FontStyle.italic),
            ),
            const SizedBox(height: GattoSpace.md),
            Text(word.exampleIt, style: text.bodyLarge),
            Text(
              word.exampleEn,
              style: text.bodyMedium?.copyWith(color: c.textMuted),
            ),
            if (chunk != null) ...[
              const SizedBox(height: GattoSpace.lg),
              LessonChunkBlock(chunk: chunk!, onSave: onSaveChunk),
            ],
            const SizedBox(height: GattoSpace.page),
            Row(
              children: [
                Expanded(
                  child: GattoButton(
                    label: 'Add to cards',
                    onPressed: onAddToCards,
                  ),
                ),
                const SizedBox(width: GattoSpace.md),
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
